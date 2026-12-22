"""Python diagnostics for KeyPort. Uses pyflakes; falls back to compile() syntax check."""
import json
import sys


def lint(source):
    out = []
    try:
        tree = compile(source, "<editor>", "exec", flags=0x400, dont_inherit=True)  # PyCF_ONLY_AST
    except SyntaxError as e:
        line = e.lineno or 1
        col = max((e.offset or 1) - 1, 0)
        return [{"line": line, "col": col, "severity": 1, "message": e.msg or "SyntaxError",
                 "source": "compile", "kind": "parse"}]
    except (ValueError, OverflowError, RecursionError) as e:
        return [{"line": 1, "col": 0, "severity": 1, "message": str(e), "source": "compile", "kind": "parse"}]
    try:
        from pyflakes import checker
    except ImportError:
        return out

    w = checker.Checker(tree, "<editor>")
    for m in sorted(w.messages, key=lambda m: (m.lineno, m.col)):
        out.append({
            "line": m.lineno,
            "col": m.col,
            "severity": 2,
            "message": m.message % m.message_args,
            "source": "pyflakes",
        })
    return out


def lint_json(source):
    return json.dumps(lint(source))


if __name__ == "__main__":
    print(lint_json(sys.stdin.read()))
