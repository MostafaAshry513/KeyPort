"""Python completion for KeyPort, powered by jedi (runs inside the app via Chaquopy)."""
import jedi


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


def complete(source, line, column, path):
    """line is 1-based, column is 0-based. Returns a list of (name, type, description)."""
    script = jedi.Script(source, path=path or None)
    out = []
    for c in script.complete(line, column)[:80]:
        out.append((c.name, c.type, _description(c)))
    return out



def signature(source, line, column, path):
    """The signature of the call the caret is inside, or "" when it is not inside one.

    line is 1-based and column is 0-based, the same convention as complete(). This is the in-process answer for the case
    where the language server is not there: a plain folder, a server still starting, or a folder with no Python project
    at all. jedi answers the same question the server does, from the same stubs, without a process to wait for.
    """
    try:
        sigs = jedi.Script(source, path=path or None).get_signatures(line, column)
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
