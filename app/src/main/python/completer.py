"""Python completion for KeyPort, powered by jedi (runs inside the app via Chaquopy)."""
import jedi

# THE EDITOR'S LINE NUMBERING IS THE REFERENCE. str.splitlines() and parso also break on a stray '\r', on '\x0c' and on
# '\u2028', which the editor does not: one stray '\r' made every line number one higher here than the position the editor
# sent, so a request about line N was answered for N-1 and clamped into range - a plausible list of globals where the
# members after a dot were asked for. keyport_lines holds the normalisation and its own reasons; the import is guarded so
# a build whose python assets are older than this file still completes instead of failing to import at all.
try:
    from keyport_lines import one_line_break, lines_of, clamp_position
except Exception:                                                # pragma: no cover - only an older asset set
    def one_line_break(text):
        return text

    def lines_of(text):
        return text.splitlines() or [""]

    def clamp_position(rows, line, column, source_shorter=False):
        # The guarded import is for a build whose python assets predate this file; without it there is no policy to
        # apply, so the old clamping behaviour is kept rather than failing every request.
        rows = rows or [""]
        ln = line if line >= 1 else 1
        if ln > len(rows):
            ln = len(rows)
        col = column if column >= 0 else 0
        return ln, min(col, len(rows[ln - 1])), ""


SIG_MAX = 90


def _description(c):
    """The line the popup shows beside the name.

    jedi's own description of a function is "def join" - the word "def" and the name the popup is already showing, so the
    second line carried nothing the first line did not. Its signature is what a reader wants before committing the row:
    "join(path: StrPath, /, *paths: StrPath) -> str". One overload, trimmed, and every failure falls back to jedi's
    description - an older jedi without get_signatures(), or a completion whose signature cannot be resolved, must not
    turn the popup into an error.
    """
    if c.type in ("function", "method"):
        try:
            sigs = c.get_signatures()
            if sigs:
                s = sigs[0].to_string()
                return s if len(s) <= SIG_MAX else s[:SIG_MAX - 1] + "\u2026"
        except Exception:
            pass
    return c.description


def _clamp(source, line, column, source_shorter=False):
    """jedi's line/column for a position inside this source, clamped to what the source actually has.

    jedi REJECTS a position outside the line it names - "column 9 is not in a valid range (0-4) for line 2" - and it
    raises rather than returning nothing. The caller turns any exception from here into a fallback to the base language,
    so one position jedi does not like costs the whole popup, not one item. The editor's own position should always be
    inside the source it passes; this keeps a caller's off-by-one, or a source that lost its last line on the way across
    the bridge, from being paid for by the user.

    Measured on jedi 0.19.2: complete('import os\\nos.p', 2, 9) raises ValueError; clamped, it answers the 32 items
    column 4 answers.
    """
    # THE POLICY LIVES IN keyport_lines SO IT CAN BE DRIVEN WITHOUT jedi. A position that clamping cannot honestly
    # name comes back as a reason instead of a moved position, and complete() then answers nothing: an empty popup is
    # obvious, while members for a line the user is not on look right.
    return clamp_position(lines_of(source), line, column, source_shorter)


def _script(source, path, root):
    """A jedi Script for this buffer, asked in the project the file lives in when the app can name one.

    ONE CONSTRUCTION, BECAUSE THERE ARE TWO QUESTIONS. complete() and signature() ask jedi about the same buffer at the
    same position, and only complete() was given the root: measured on jedi 0.19.2, in /tmp/proj/sub/app.py with
    `import mymodule` and mymodule.py at /tmp/proj, get_signatures answered 0 signatures without the project and
    ['greet(name, punct="!")'] with it, while complete answered 0 and 6 items the same way. The signature bar was
    empty in exactly the files where the popup worked, and nothing said so - an empty bar reads as "not inside a call".
    """
    project = None
    if root:
        try:
            project = jedi.Project(root)
        except Exception:
            project = None
    # project=None IS NOT THE SAME AS OMITTING IT: passing it disables the inference jedi does from the path and the
    # working directory, and the popup emptied - measured, `os.pa` answered 32 items without the keyword and 0 with
    # project=None. The keyword is passed only when there is a root to pass.
    if project is None:
        return jedi.Script(source, path=path or None)
    return jedi.Script(source, path=path or None, project=project)


def complete(source, line, column, path, fuzzy=False, root=None, source_shorter=False):
    """line is 1-based, column is 0-based. Returns a list of (name, type, description).

    fuzzy=True asks jedi to match a subsequence rather than a prefix. It is a SECOND question, asked by the caller only
    after the exact one came back empty: jedi's fuzzy answer for a two-letter prefix is hundreds of names ("os.p" answers
    146), so asking it first would bury the exact matches the popup exists to show.

    root is the folder the file lives in, when the app can name it. jedi answers `import mym` from the document's own
    directory or from the environment's sys.path, and the app handed it the tab's NAME - "sp.py" - which has no directory
    at all: measured on jedi 0.19.2, `import mym` with a path whose folder does not exist answers nothing, and the same
    call with project=<the folder> answers "mymodule". A module in a subfolder importing one at the project root needs the
    root rather than its own directory, which is why this is a project and not a path.
    """
    source = one_line_break(source)          # jedi must count the same lines the editor counted
    line, column, why = _clamp(source, line, column, source_shorter)
    if why:
        return []
    script = _script(source, path, root)
    out = []
    for c in script.complete(line, column, fuzzy=fuzzy)[:80]:
        out.append((c.name, c.type, _description(c)))
    return out



def signature(source, line, column, path, root=None):
    """The signature of the call the caret is inside, or "" when it is not inside one.

    line is 1-based and column is 0-based, the same convention as complete(). This is the in-process answer for the case
    where the language server is not there: a plain folder, a server still starting, or a folder with no Python project
    at all. jedi answers the same question the server does, from the same stubs, without a process to wait for.

    root is the folder the file lives in, the same value complete() takes and for the same reason: a call into a module
    that lives at the project root resolves only when jedi is told the root, so the bar stayed empty in the files where
    the popup already worked.
    """
    try:
        source = one_line_break(source)      # the same numbering fix as complete(): parso breaks where the editor does not
        # THE SAME POSITION RULE AS THE POPUP. Without a clamp, jedi raises for a column past the end of the caret's own
        # line and the catch below turns that into an empty bar - so a one-character off-by-one cost the signature in
        # exactly the files where the popup answered, the shape this file has already recorded once for the project root.
        # Clamped, that case answers; a position the clamp cannot honestly name still answers nothing, because the reason
        # comes back and there is no signature for a position that is not the caret.
        line, column, why = _clamp(source, line, column)
        if why:
            return ""
        sigs = _script(source, path, root).get_signatures(line, column)
    except Exception:
        return ""
    if not sigs:
        return ""
    try:
        return sigs[0].to_string()
    except Exception:
        return ""


def warmup():
    jedi.Script("import os\nos.pa", path=None).complete(2, 5)
    return True
