# Fixtures: what a payload may claim, and where its geometry comes from

Three device-red rows were host-green on 2026-12-12 because each reader was written against a model of the input and
then tested by a fixture built from the same model: a prompt strip that assumed a space after the dollar sign, a flip set
that only knew `==`/`!=`/`-eq`/`-ne`, and an include resolver that could not see a `$HERE/` prefix. In each case the only
thing that could disagree was the device, so the fixture could not fail. `tools/qa/fixture_lint.py` makes that question
mechanical: where did these bytes come from?

## The two legal payloads

A **payload** is any bytes a host test feeds a reader in place of a device artifact: a dump, a logcat window, a prefs
file, a fake `adb` response. Every payload site is either recorded or synthetic.

### Recorded: a file, a build, a row, and one line of assertion

```
tools/qa/fixtures/rec/<name>.xml          the bytes, exactly as captured
tools/qa/fixtures/rec/<name>.xml.assert   one line:
    kind=recorded build=<product sha> buildrun=<id> row=<ROW-ID> reader=<adapter> expect="<exact string>" [width=<n>] [wrap=required]
```

* `build` is the product sha the dump came from, and `buildrun` the CI run that built it. A recording from an old build
  therefore reads as a stale build, not as a green.
* `reader` names an adapter the lint owns (`pane_input_line`, `pane_desc`), never a command quoted from a data file.
* `expect` is what that reader must return from these bytes, character for character. `--check` runs the reader and
  compares, so a reader whose model disagrees with the recording reds **on the recording** instead of on a device.
* One line, no continuation: a sidecar with a second line is an error, not a merge.

### Synthetic: a model, with one sentence naming the assumption it encodes

```sh
# PAYLOAD kind=synthetic assumption="the device draws the idle line as 'keyport$' with no trailing space (run 48962848476)"
cat > "$OUT/pane.xml" <<'XML'
<hierarchy><node class="app.keyport.ide.TerminalPane" content-desc="keyport$" /></hierarchy>
XML
```

### Why the census keys on the bytes, not on how they are written

The first version of this lint counted a payload only where a line carried an emission verb - `printf`, `echo`, `cat >` -
and it reported 30 where the real population was 38. A screen fixture written as

```sh
SCREEN=$'keyport$ echo TXT1OK1\nTXT1OK1'
```

carries no verb at all, so it was invisible; the same scanner also counted a payload twice whenever the word `echo`
happened to sit inside the payload text, which is why one file looked like seven sites and is really ten. A payload is any
device-shaped string, assigned or emitted. If you extend this lint, key the census on the bytes; keying it on syntax makes
the count a fact about how the fixture was written rather than about what it claims.

Synthetic stays allowed, because most payloads test logic rather than rendering. It has to say so. The sentence is a
required field rather than a checkbox: `synthetic` with no sentence is a form to fill, not a fact to review. The lint
refuses a sentence shorter than six words, one carrying a placeholder (`TODO`, `TBD`, `FIXME`, `?`), and one that names
a `width=` without saying where the width came from.

## Terminal geometry comes from the capture, never from the fixture author

The pty fixture rendered one long line, so it could never wrap the way the device wraps at about 48 columns, and it went
on passing while seven rows were unmeasured (PTY0b, PTY2, GT5, HF4, PTY5, PTY6, PTY8 - run 48969726021).

So a payload a wrapping row depends on declares its geometry:

```
wrap=required width=<n>
```

* `width` is the width the capture states, or the widest line the device's own dump carries. It is never a number chosen
  by whoever wrote the fixture.
* The lint measures the payload's **rendered** lines - the pane's `content-desc` with `&#10;` split back into lines, not
  the XML source - and requires at least one line at that width. A payload that declares `wrap=required` and does not
  wrap reports its row **UNMEASURED**. Never a pass, and never a green that says the reader handled the wrap.
* A synthetic payload may declare `width=` only when its assumption sentence names the source: a run id, a capture or a
  dump. A width with no capture behind it is a number the author invented.

### A payload that is a program, not bytes

Some payloads are not text at all: `pty_vline_selftest.sh` builds a fake `adb` that renders its pane at run time. For
those the lint can require the sentence but cannot measure the geometry, because there is no static text to measure. So
the sentence is mandatory **with content** there: it must carry the wrap width and the run that proved it, and it must say
that the geometry is unmeasurable. `wrap=required width=<n>` stays enforced where the bytes are static - a recorded dump,
a file payload.

## The lint

```
python3 tools/qa/fixture_lint.py              # lint the tree against the baseline, exit 1 on any finding
python3 tools/qa/fixture_lint.py --report     # the population split by kind, the debt per file, every UNMEASURED row
python3 tools/qa/fixture_lint.py --check      # also run the equality check for every recorded payload
python3 tools/qa/fixture_lint.py --self-test  # prove each rule can red, on a tree built to break it
```

Rules, each proven by the self-test:

| code | what it refuses |
| --- | --- |
| `assertion` | a payload file under `fixtures/` with no one-line `.assert` beside it |
| `field` | a recorded payload missing `build`, `buildrun`, `row`, `reader` or `expect` |
| `build` | a `build` that is not a product sha |
| `reader` | a reader name the lint does not own |
| `equality` | a reader whose output differs from `expect` on the recording (`--check`) |
| `recorded-inline` | a block inside a test claiming to be recorded: a recording is a file |
| `undeclared`/growth | a payload site with no declaration, beyond the retrofit baseline |
| `assumption` | a synthetic payload with no sentence, a placeholder sentence, or one too short to name an assumption |
| `width-source` | a `width=` whose assumption does not say which capture it came from |
| `geometry` | `wrap=required` without an integer `width=` |
| `sidecar` | an `.assert` that is not exactly one line |

The retrofit baseline is `tools/qa/fixture_baseline.txt`: one count per file, and the count may only shrink. A removal
names its proof in the same commit. A file that is not listed may not join.

## What this does not do

It does not record dumps, and it cannot make a recording exist. Until the fix owner records a dump against a build, every
payload in the tree is a model, and the lint says so in one number rather than leaving it implied.

## A guard needle names whose UI it means

Three guards in one night each matched the wrong node, and none of them was caught by a check: the needle check asks
whether a needle matches *anywhere*, and nothing asks whether it matched the *right thing*.

- `subfolder_restart_dirty.sh` asked a folder dump for `sub/` where the app renders `text = row.name`. It matched
  nowhere, so the row read NO-SIGNAL for three days. (The needle check catches this one now.)
- The same script asked the palette for `File: Open Subfolder` and matched the palette's own echo of what had just been
  typed, so a missing command read as present and the row went red on keys that reached the editor.
- The same script's picker guard asked for `text="Files"` and matched the app's own explorer side rail - "Files",
  "Search", "Git", "Run", "Devices", "Settings" are all the app's own labels - so four dispatches stopped on a picker
  that had already closed.

The rule that would have caught all three: **a guard that asserts what is on screen names whose UI it means.** For
anything that is not our own window - the system picker, another app, a dialog - match on `package="..."` or a
`resource-id`, never on bare text. For our own UI, match the node's own attributes rather than a word that also appears in
a label, a palette echo, or a status line. A negative guard ("this is up", "this is not the editor") is the shape that
needs it most: it fires on a coincidence, and a coincidence is what a word match is.

## A red on an old build says "old build", not "product gap"

Three dispatches on the night of 16 December read `land_keyboard_flow`'s palette stop - "the palette has no command
matching `File: Open Folder at Path`" - as a product gap and reached for a deferral allowance naming an unmerged branch.
The command had been in main since 568243d0. What was old was the build: the dispatches named `product_sha` 07c15ab8
(pre-rewrite sha; tree-identical today at `492395a5`), the
app-caller cherry-pick, which predates that commit, while the row's own gate entry records its pass on product
0f648853, which is main. A row's `product_sha` has to be checked against the tree its entry was certified on before a red
is read as anything at all: a build older than the entry's `product_commit` can only ever say "this build is old", and a
red on it is not evidence about the product, the harness, or the row.

The rule: **before reading a row's red, compare the run's `product_sha` with the entry's `product_commit` and with
`git merge-base --is-ancestor`.** If the build predates the commit the entry was certified on, the dispatch is the defect,
not the row. Dispatch the row on a build of the commit that carries the capability it needs (here, a build of main,
49237876535) before concluding anything about the row.
