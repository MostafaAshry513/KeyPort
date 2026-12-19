# R14 open items

Named blockers for the debugger lane. A row that is MANUAL because of one of these says so in its own text; when the
item lands, the row becomes one that can fail.

## Debugger does not expose the current line (product)

VS Code marks the current line in the gutter while a program is paused under the debugger. KeyPort does not: the
app knows the session is live (`debugTerm`) but never learns, or shows, which line pdb is stopped on.

Two costs, one visible and one not:

- **Visible**: on a phone, with a small viewport and no gutter mark, "where am I" is answered only by reading pdb's
  own prompt in the terminal, which draws on a canvas and cannot be selected or read back.
- **Invisible**: it was the reason DBG5 (Shift+F11, step out) was MANUAL. pdb treats `r` from a body line containing
  a call as entering that call, so marker files cannot tell "returned from f" from "still inside open()". **Done**:
  the app now reads the paused line from pdb's frame line (`DebugKeys.pausedLine`), logs
  `op=debug result=paused line=N` and puts "Paused at line N" on the status line. DBG5 now asserts that the paused
  line after Shift+F11 is the line after the call, with its own control.
- **Done**: the gutter mark. The paused line is drawn as an arrow in the gutter, beside the breakpoint dots
  (`KpEditor.drawPausedLine`, fed by `pausedLineProvider`), so a stop is visible while reading the code and does not
  depend on a status message the next key clears.
- **Caveat on that commit**: the editor change is parse-clean but not type-checked in the lane's sandbox - it needs
  the app's own classpath, which only the gate build has. Nothing else may be stacked on it until that build is
  green.

Shape when someone builds it: the debug terminal already parses pdb output for its prompt (`debugSawPrompt`); the
stopped line is in the same stream (`> /path/file.py(12)f()`), so the parse exists. What is missing is (a) carrying
it to the editor as a marked line, and (b) exposing it where a row can read it - a content description on the line,
or a debug-gated log line in the same shape as `op=status`.

## Rerun Last (Shift+F5) has no row

`rerunLast` re-sends the last command and cwd to the terminal. Nothing asserts that the second run happens, or that
it is the same command rather than the current file's. Cheap row: run the fixture with F5, clear the markers, press
Shift+F5, and require all four to appear again - a build where the key does nothing leaves them cleared, and a build
that re-runs the wrong thing leaves a different mark set.
