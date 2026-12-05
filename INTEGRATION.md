# LSP package for KeyPort, built against head 726b28c

Apply: `git apply keyport-lsp-all.patch` (or copy the files under app/). No build file or owner file is touched by the package itself.

## Files
Main (app/src/main/kotlin/app/keyport/ide/):
- LspClient.kt, LspJson.kt, LspFeatures.kt, LspTransport.kt: modified on head (fixes 1-7, plus `LspFraming.readResilient`).
- LspGuard.kt: StaleGuardTransport, LspGuard, FormatResult, LspEditorActions (hover, definition, format, completion, signatureHelp, documentSymbols, flattenOutline). New, optional.
- LspEditorBridge.kt: per-edit version and text mirror, per-line diagnostics, popup. New, optional.
- LspCodeActions.kt: code actions + ApplyEditTransport. New, optional, NOT wired. Verified against a real pylsp + pylsp-rope (see below).
- LspClient.kt also gained `ServerMessage`, `onServerMessage` and `serverMessages()` this round: the server's own log
  messages, user-facing messages, questions and progress updates are kept instead of dropped (see "Server-initiated
  requests").
Tests (app/src/test/kotlin/app/keyport/ide/): plain main() programs, no JUnit. Run each with `java -cp <classes>:kotlin-stdlib.jar app.keyport.ide.<File>Kt`; E2E files take a pylsp port.
- LspServerReqFixTest.kt: the server-initiated-request behaviour (17 checks). Was red first: 14 failed before the fix.
- LspServerMsgE2E.kt: counts the working path and the kept server messages; arg is a pylsp port or `pyright`.

## Close and reopen (this round)
- `LspEditorBridge.version(uri)` now keeps counting across close and reopen: `open()` starts at the last version used for that URI + 1 instead of restarting at 1, and `close()` does not clear that counter. `version()` keeps its `Int?` signature, so every existing `{ bridge.version(it) }` wiring becomes close/reopen-safe with no call-site change. A reopened file at version 3 no longer matches a reply built for version 3 of the document before it.
- The version sent in `didOpen` is therefore the continued number, not always 1 (the LSP spec only requires it to increase).
- **Contract change, deliberate:** `WorkspaceEdit.isStale(versionOf)` now treats a null version as stale, not as current. With `versionOf = bridge.version` (the intended wiring) null means the document is closed, so an edit into it is not fresh. This flips `LspFixTest.kt`'s old `!we.isStale { null }` expectation to `we.isStale { null }`; the two tests no longer contradict each other. If a caller ever passes `lspVersions` (MainActivity's map, which has no entry for a file it never synced), a rename into that file will now be refused rather than applied.
- `StaleGuardTransport` gets the same protection for free: diagnostics from before a reopen carry a version lower than the continued counter, so they are dropped.

## Stale transport (corrupt frames)
- A corrupt header block no longer ends the stream silently. `LspFraming.readResilient` reports it, scans forward to the next `Content-Length` header and keeps reading, so later messages still arrive.
- `StaleGuardTransport` exposes `corruptFrames`, `lastFrameError`, an `onError` hook and a `failure` field, and writes one stderr line per problem (first five). A clean EOF is not a failure; a real I/O failure is recorded instead of looking like a disconnect.
- Frames already lost cannot be recovered: one corrupt frame loses that frame, not the rest of the session.

## format()
- `LspEditorActions.format(uri, tabSize = 4, insertSpaces = true)` now takes the editor's tab settings (head's `lspFormat` passes `Settings.TAB_*` and `IndentStyle.insertSpaces` into `formatChecked`; pass the same two values here) and returns `FormatResult`, not a list:
  - `FormatResult.Edits(edits)`: apply. Empty list = formatter had nothing to change.
  - `FormatResult.Stale`: the document changed or closed while the request was in flight. Discard.
  - `FormatResult.Failed(message)`: no formatter plugin, timeout, or server error. Show it. A failure is no longer indistinguishable from "nothing to format".
- This is a signature change from the previous package's `format(uri): List<LspTextEdit>`. `LspEditorActions` is not wired in head, so nothing else changes.

## Code actions (verified against real pylsp)
- `actions()` returns `CodeActionResult`: `Actions(list)`, `None` (the server answered with nothing, or nothing matched the kind filter, or the document closed/changed) and `Failed(message)` (timeout, dead server, JSON-RPC error). A dead server no longer looks like a position with no actions. Show `None` as an empty menu and `Failed` as an error.
- pylsp ignores `context.only`, so `onlyKinds` filtering is client-side (15 actions -> 5 quickfixes in the run below).
- `resolveEdit()`: an action with an edit and a command applies the edit and runs the command (LSP order); an edit the command produces through `workspace/applyEdit` is merged into the returned `WorkspaceEdit`, so one apply gives the whole result. Command-only actions still resolve through `workspace/applyEdit` (pylsp-rope's only shape).
- Wire `ApplyEditTransport` outermost: `ApplyEditTransport(StaleGuardTransport(socket) { bridge.version(it) }) { codeActions.applyEditHandler(it) }`, and create `LspCodeActions` before the client factory runs.
- Real server, CPython 3.10 + pylsp 1.15.0 + pylsp-rope 0.1.18 + rope 1.16.0 + pyflakes 4.0.3: 15 actions at an undefined name (5 quickfix, 4 refactor.extract, 1 refactor.rewrite, 1 source.organizeImports), all command-only; command -> applyEdit -> the edit lands through `LspFeatures.applyEdits`; a timeout is `Failed` in ~700 ms; a killed server is `Failed` in 2 ms. pylsp never returns a literal `[]` (it answers code actions for any document), so that case is covered by a fake server.
- The package does not wire itself in. The UI entry lives in the separate patch series below; nothing in this tarball changed head, and nothing was merged or pushed.

## Server-initiated requests (this round)
Before this round every server->client request was answered `null`, so a server could believe in capabilities this
client does not have, and every server message (`window/logMessage`, `window/showMessage`, `$/progress`) was dropped,
so a server that broke looked like a server that said nothing. Measured first (see the evidence table below), then
fixed in `LspClient.dispatch`.

- `window/logMessage`, `window/showMessage`, `$/progress` and `window/showMessageRequest` are kept: `LspClient`
  appends a `ServerMessage(kind, type, text, token, at)` to a bounded buffer (`serverMessages()`, newest 200,
  `SERVER_MESSAGE_LIMIT`) and pushes it to `onServerMessage`. `kind` is `log`, `message`, `question` or `progress`;
  `type` is the LSP MessageType (1 error, 2 warning, 3 info, 4 log) and 0 for progress.
- `client/registerCapability` is answered `-32601` and the refusal is recorded as a warning `ServerMessage` naming
  the methods the server wanted. Reason: the client does not watch files, so accepting
  `workspace/didChangeWatchedFiles` would make the server expect change notifications that never arrive, and its
  diagnostics would go stale after an outside edit. Follow-up when file watching exists: accept the registration
  and send `workspace/didChangeWatchedFiles`.

  Tested against a real server that does ask: rust-analyzer 0.3.3138 (release 2026-11-30), over stdio, on a two-file
  cargo project with one real `E0308` error. It sends `client/registerCapability` for
  `workspace/didChangeWatchedFiles` with globs over the project (`**/*.rs`, `**/Cargo.{toml,lock}`,
  `**/rust-analyzer.toml`, `**/*.md`), twice during loading, and both were refused with `-32601`:

  | client | initialize | diagnostics | hover | completion | server requests | registrations | alive after the refusal |
  | --- | --- | --- | --- | --- | --- | --- | --- |
  | as shipped, no `workspace` capabilities | 71 ms | 1 | 646 chars | 127 | 1 (`workspace/diagnostic/refresh`) | 0 | yes |
  | declaring `didChangeWatchedFiles.dynamicRegistration`, `-32601` | 62 ms | 1 | 646 chars | 127 | 17 | 2, both refused | yes, later hover and completion answered |
  | same copy, `registerCapability` answered `null` | 78 ms | 1 | 646 chars | 127 | 17 | 2, accepted silently | yes, same numbers |

  rust-analyzer's stderr was empty, it did not retry the registration, and progress and flycheck diagnostics kept
  flowing. Answering `null` measures exactly the same, so the error costs nothing and buys nothing; `-32601` stays
  because it is true.

  In the client we actually ship this path cannot fire: initialize declares no `workspace` capabilities, so
  rust-analyzer asks for nothing, exactly like pylsp 1.15.0, pyright 1.1.414 and clangd 14.0.0. The refusal was
  tested on the one configuration where it can happen, a client that declares the capability. What it rejects is
  file watching, which this client does not implement, so it describes reality rather than removing a working
  feature; an outside change to `Cargo.toml` goes unnoticed whether the registration is refused, answered `null`, or
  never requested.

  Evidence: `keyport-rust-analyzer-check-v1.tar.gz` (probe, raw frames in both directions, the untruncated
  registrations, the capability-declaring client copy used to force the path).
- `client/unregisterCapability` is answered `-32601` (nothing was registered).
- An unknown request is answered `-32601` with `Method not found: <method>` (was `null`).
- `workspace/workspaceFolders` answers the folder initialize declared (`rootUri`, name `workspace`) instead of
  `null`, which contradicted the params the client itself sent.
- `workspace/configuration` is unchanged: one `null` per requested item. This is the one that must not be
  ignored: a mute copy of the client initialized pyright in 200 ms and then got zero diagnostics and a null hover
  for the rest of the session, because pyright waits for that answer before serving anything.
- `window/workDoneProgress/create` and the `workspace/*/refresh` requests still get `null`: void by spec.
- `window/showMessageRequest` answers a defined action instead of `null`: a dismissal-sounding title when the
  server offers one ("Not now", "Cancel", "Close", ...), else the last action, else no action.
  **Protocol-correct but not user-visible**: no UI asks the user, so the question only exists in
  `serverMessages()`, and the answer recorded with it is the default this client picked, not a choice a person
  made. Do not describe the prompt as working until a UI exists for it.

The one line that makes the messages visible (belongs in MainActivity, added in the wiring series, still
unverified):

    c.onServerMessage = { m -> android.util.Log.i("KeyPort", "lsp " + m.kind + "/" + m.type + ": " + m.text) }

`serverMessages()` is for a UI that attaches after the message arrived, e.g. a "Language server" log panel.

Before and after on the working path (same probe, same documents, `LspServerMsgE2E`):

| server | diagnostics | completion | hover | init | server messages kept |
| --- | --- | --- | --- | --- | --- |
| pyright 1.1.414 before | 1 | 386 | 1117 chars | 196 ms | none (dropped) |
| pyright 1.1.414 after | 1 | 386 | 1117 chars | 181 ms | 10 (all `log`) |
| pylsp 1.15.0 before | 1 | 453 | 1107 chars | 614 ms | none (dropped) |
| pylsp 1.15.0 after | 1 | 453 | 1107 chars | 399 ms | 2 (`message` + `question`) |

Tests: `LspServerReqFixTest` 17 checks (red first: 14 failed before the fix), the existing 113 checks unchanged,
`LspCrossProbe` 26 ok / 0 breaks, real pylsp `LspRealServerE2E` 12, `LspSigE2E` 7, `LspActionsE2E` 7,
`LspCodeActionsE2E` 22, dev D's `LspCloseReopenStaleTest` 6.

## Code actions wiring: separate patch series, not merged, not device-verified
Three patches on top of head 726b28c, in `wiring/`:

    0001-01-lsp-package.patch                    the package above, as one commit
    0002-02-code-actions-wiring-*.patch          MainActivity.kt only
    0003-03-code-actions-Alt-.-keybinding-*.patch Settings.kt only, one line, droppable

Apply with `git am wiring/000*.patch`. Checked: on a fresh 726b28c worktree the three patches `git am` clean and reproduce the review tree exactly (`git rev-parse HEAD^{tree}` = 2dcaafff5625bf12a3285871ce9c19228da6df80).

Not verified: the series was never compiled. There is no Android SDK or gradle in the review environment, so `MainActivity.kt` was never built as a whole; treat patch 02 as a reviewed plan in code form, not as working code. What was checked instead:
- Every call it makes into the package is type-checked by `wiring/WireApiCheck.kt`, compiled against the compiled package classes (kotlinc 2.0.21 / JVM 11) with stand-ins only for the Android and sora types: `LspEditorBridge(callbacks)`, `bridge.open/text/version`, `ApplyEditTransport(transport) { edit -> Boolean }`, `LspClient({ transport }, requestTimeoutMs = 15_000)`, `LspCodeActions(client.asRpc(), bridge, { uri -> diagnostics })`, `actions(uri, range)` switched over `Actions`/`None`/`Failed`, `resolveEdit`, `renamePlan`, `applyEdits`. It compiles clean (`wiring/WireApiCheck.compile.txt`).
- Every editor/cursor idiom is copied from existing head code: `cursor.isSelected/left/right/leftLine/leftColumn`, `text.indexer.getCharPosition`, `text.getLineString`, `text.lineCount`, `Fresh.ifUnchanged`, `showList(rows, info)`.
- The file parses: `kotlinc MainActivity.kt` alone reports only unresolved Android/Compose references and no syntax error.

What patch 02 does, following the data path:
- `caBridge`: an `LspEditorBridge` with empty callbacks. It sends nothing (`lspSync` still does didOpen/didChangeFull); it exists only so `LspCodeActions` can tell "the document moved" from "it did not". `lspSync` bumps it only when the text really changed, so a hover or format sync does not throw away an in-flight request. Its version counter is the same one the close/reopen fix already covers.
- `ensureLsp`: the transport is wrapped `ApplyEditTransport(openTransport()) { e -> caSvc?.applyEditHandler?.invoke(e) ?: false }`, outermost, so pylsp-rope's `workspace/applyEdit` during a command is captured instead of answered `applied: false`. `caSvc` is read lazily because it is built on the first code-action request, after the client exists.
- `lspCodeActions()`: Python-only for now (the service is built from the pylsp client; remote languages have no code-action path yet). Range = selection, else the word at the caret, else the whole line.
- `runCodeAction()`: resolves and applies off the UI thread, through `LspFeatures.renamePlan` + `applyEdits` under `Fresh.ifUnchanged`, the same policy as rename.
- Palette entry `Python: Code Actions at Cursor (pylsp)` and dispatch id `lsp.codeActions`; patch 03 binds it to `Alt+.`.
- `c.onServerMessage` is set in `ensureLsp`: the server's log lines, messages and progress go to Logcat instead of
  nowhere (the package side is the "Server-initiated requests" section above; Logcat is the app's only log surface
  until a panel reads `serverMessages()`).

How each outcome surfaces (no path ends in an empty menu):

| result | what the user sees |
| --- | --- |
| `Actions(list)` | the LIST palette, title "N code action(s)", each row `title   [kind]` |
| `None` | toast "No code actions here" |
| `Failed(message)` | toast "Code actions failed: <message>" |
| thrown exception | toast "Code action failed: <message>" |
| `resolveEdit` returned null | toast "Nothing to apply (or the file changed; run it again)" |
| action needs file create/rename/delete | toast "This action needs file operations (<op>); not applied" |
| action edits other files | toast "This action also edits a.py, b.py; not applied (cross-file edits are not supported yet)" |
| action has no edit for this file | toast "This action has no edit for this file" |
| text changed while resolving | toast "Not applied: the file changed meanwhile. Run it again" |
| edit produced no change | toast "No change" |
| applied | the buffer changes, toast "Applied: <title>" |

Gaps the next round has to close:
- `None` is proven on a fake server only. Real pylsp never answers with an empty list (it returns actions for any document, even a .txt), so on pylsp the empty-menu path is reachable mainly through the `bridge.version(uri) == null` case, i.e. a document that is not synced.
- The menu is the palette LIST mode; it is not the editor's own popup, and it does not show an action's `isPreferred` flag.
- `toast("Asking language server...")` fires on every request; on a slow server the user sees it before the result.
- Nothing here was run on a device, under Chaquopy, or against a real Android editor. The `alt+.` binding was checked by reading `KeyChord.parse` and `KeyBridge.kt` (`.` maps from `KEYCODE_PERIOD`), not by pressing the key.

## Required MainActivity change (one block, fixes the silent resource-op rename)
In lspRename(), right after `val plan = LspFeatures.renamePlan(we, uri)` add:

    if (plan.unsupported.isNotEmpty()) {
        runOnUiThread { toast("Rename needs file operations (${plan.unsupported.first()}); not applied") }
        return@lspPython
    }

Nothing else in MainActivity is required. All other public signatures are unchanged (new params and fields have defaults).

## versionOf wiring: optional, and not useful with the current sync
LspFeatures(rpc, timeoutMs, versionOf) discards rename/format results if the document version moved during the request.
MainActivity today syncs with didChangeFull and bumps lspVersions only inside lspSync (once per command, not per keystroke),
so versionOf = { lspVersions[it] } would not see typing. The typing case is already covered by Fresh.ifUnchanged(text snapshot).
Use versionOf only if the editor adopts LspEditorBridge (version +1 per edit):
    LspFeatures(c.asRpc(), 15_000) { uri -> bridge.version(uri) }

## Build files
- Nothing required for these fixes.
- Optional, for whole-file rename of all occurrences: install("pylsp-rope") plus its deps (rope, pylsp-rope are pure Python; Chaquopy install unproven; head's Chaquopy version is 3.11).
- Already present on head: pyflakes, pycodestyle, autopep8, python-lsp-server. pycodestyle diagnostics overlap lint.py: merge owner decides one source.

## Not done / unproven
- No device or Chaquopy run. Everything ran on desktop JVM (kotlinc 2.0.21, JVM 11) and CPython 3.10 pylsp 1.15.0.
- LspCodeActions: 20/20 unit checks (fake server) and 22/22 against real pylsp+rope (`LspCodeActionsE2E`), including `ApplyEditTransport`: a command -> `workspace/applyEdit` -> the edit lands through `applyEdits`. The literal empty-list answer is still fake-server-only (real pylsp never sends one). Its guard wiring is `bridge.version`, which is close/reopen-safe. Not wired into head: the UI entry is the separate series above, and it is not compiled or device-tested.
- head's JUnit LspAuditTest was not run (no junit here); its cases are covered in LspFixTest.
- LspCloseReopenStaleTest.kt (dev D's) is not in this package because it is already in the repo; it was run against these files: 6/6 PASS.
- Server-initiated requests: fixed and verified on desktop JVM against pylsp 1.15.0, pyright 1.1.414, clangd 14.0.0,
  rust-analyzer 0.3.3138 and gopls v0.24.0, plus a fake server. Not run on a device. `window/showMessageRequest` is answered with a
  defined default, but nothing shows the question to a person yet: the answer is this client's default, not a user's
  choice.
- gopls v0.24.0 was run (`keyport-gopls-check-v1.tar.gz`) on a single tiny Go module with one type error, on a
  capability-declaring copy of the client. It sent two `client/registerCapability` requests:
  `workspace/didChangeWatchedFiles` (globs `**/*.{mod,work}` and `<root>/**/*.{go,mod,sum,work}`) and
  `workspace/didChangeConfiguration`. Both were refused with `-32601`. Afterwards diagnostics (1), hover (26 chars) and
  completion (2 items) were unchanged, the server stayed alive and answered a second round, and answering `null`
  instead measured the same. As shipped (no `workspace` capabilities) gopls sends no registration. Caveat: desktop JVM
  and one tiny module, so this is a compatibility check, not a device measure.
- clangd 14 and rust-analyzer were also run: neither asks for dynamic registration unless the client declares
  `workspace.didChangeWatchedFiles.dynamicRegistration`, which this one does not, so in production
  `client/registerCapability` is never sent; the `-32601` answer is proven on a capability-declaring copy of the
  client, where rust-analyzer and gopls survive it with no measurable change.
