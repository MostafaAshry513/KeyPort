"""Python completion for KeyPort, powered by jedi (runs inside the app via Chaquopy)."""
import jedi


def complete(source, line, column, path):
    """line is 1-based, column is 0-based. Returns a list of (name, type, description)."""
    script = jedi.Script(source, path=path or None)
    out = []
    for c in script.complete(line, column)[:80]:
        out.append((c.name, c.type, c.description))
    return out


def warmup():
    jedi.Script("import os\nos.pa", path=None).complete(2, 5)
    return True
