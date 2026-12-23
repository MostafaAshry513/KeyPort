"""Run a Python file for the terminal, inside the app's own interpreter.

IN-PROCESS, NOT A PROCESS. Chaquopy ships Python as a native library with no standalone binary, so there is no `python3`
on PATH to exec: this runs the file inside the app. What that buys is that the terminal can run a script at all; what it
costs is that there is no child process - no pipes, no redirection and no `$?` in the shell - and the shell function that
calls this refuses those forms rather than dropping them silently.

STREAMING, NOT BUFFERING. stdout and stderr are replaced with sinks that hand each write to Kotlin as it happens, so a
script that prints for ten seconds shows ten seconds of output, and a script that hangs looks hung instead of blank.

stdin IS NOT AVAILABLE. Chaquopy's sys.stdin always returns EOF, which would surface as a bare EOFError traceback. input()
gets a named sentence instead, so the user is told what is missing rather than handed a stack trace to decode.

The return value is the exit code: SystemExit(n) gives n, an exception gives 1 after its traceback, and success gives 0.
"""
import sys
import traceback


class _Sink:
    """A file-like object that hands every write to Kotlin as it happens."""

    def __init__(self, write):
        self._write = write

    def write(self, s):
        if s:
            self._write(str(s))
        return len(s)

    def flush(self):
        pass

    def isatty(self):
        return False

    def fileno(self):
        raise OSError("this stream has no file descriptor: it is the app's terminal, not a pipe")


class _NoStdin:
    """Reading stdin is refused by name rather than raising a bare EOFError."""

    def _refuse(self):
        raise RuntimeError("stdin is not available in this terminal yet - write the script to read a file instead")

    def read(self, *a):
        self._refuse()

    def readline(self, *a):
        self._refuse()

    def readlines(self, *a):
        self._refuse()

    def __iter__(self):
        self._refuse()


def run(path, write):
    """Run [path] with __name__ == '__main__' and return its exit code."""
    old_out, old_err, old_in = sys.stdout, sys.stderr, sys.stdin
    sys.stdout = _Sink(write)
    sys.stderr = _Sink(write)
    sys.stdin = _NoStdin()
    code = 0
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            source = f.read()
        g = {"__name__": "__main__", "__file__": path, "__builtins__": __builtins__}
        exec(compile(source, path, "exec"), g)
    except SystemExit as e:
        code = e.code if isinstance(e.code, int) else (0 if e.code is None else 1)
    except SyntaxError as e:
        traceback.print_exception(type(e), e, e.__traceback__)
        code = 1
    except FileNotFoundError:
        write("python3: can't open file '%s': [Errno 2] No such file or directory\n" % path)
        code = 2
    except BaseException:
        traceback.print_exc()
        code = 1
    finally:
        sys.stdout, sys.stderr, sys.stdin = old_out, old_err, old_in
    return code
