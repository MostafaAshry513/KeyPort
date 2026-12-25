# THE EDITOR NODE'S TEXT, AND WHETHER IT REACHED THE END OF THE DOCUMENT.
#
# A preview dump is two surfaces in one window: the pane, and the editor it is composed over. The editor publishes its
# buffer as one text attribute, so a count over that attribute is a reading only when the attribute carries the end of
# the document - otherwise "not there" and "not rendered" are the same zero.
#
# THE NUMBERS THIS WAS BUILT ON, measured on the fixtures these rows write, and stated with their basis because a
# length without one is how a wrong comparison gets made. notes.md is 81 characters with 7 newlines; the dump
# serialises each newline as &#10;, so the same document is 109 characters in the attribute. mdi-preview.xml in run
# 51751167474 carried 93 of those 109 - a genuine prefix, ending one character before the buffer's first '%'
# ("](shot"), so the node stopped short and the cut is real. md-task.xml carried all 118 characters of its own
# 118-character buffer, so a whole buffer does arrive and the cut is not universal. Nothing here decides WHY a node
# stopped; it decides WHETHER it did.
# WHAT THIS GUARDS, STATED HONESTLY: a truncated text attribute. No case of one has ever been observed. The reading that
# started it - 93 characters in mdi-preview.xml - turned out to be a whole document 69 characters long, because the
# fixture that wrote it used printf and printf read the "%2" in "shot%20two.png" as a format directive and stopped after
# the redirect had already created the file. The node published everything it was given; the evidence for a cut was a
# fixture defect. The fixture is fixed in its own commit, with an assertion that would have caught it on the first run.
# This stays because the failure it covers is silent and has no other detector: if a node ever does publish less than its
# buffer, a zero read from it becomes a product verdict about a document nobody drew. The self-test proves the guard
# would catch that, on four cases, including a genuine prefix cut.
# AND IF IT EVER DOES HAPPEN, THE CONSEQUENCE IS WORTH NAMING: a TalkBack user could not read past the first screen of a
# long document. Nothing in the runs so far shows that. This is what it would look like.
ed_end_read() { # $1 = dump path -> "<chars><TAB><last line>", nothing when there is no editor node
  python3 - "$1" <<'PYE'
import html, re, sys
try:
    x = open(sys.argv[1], errors='ignore').read()
except OSError:
    raise SystemExit
for node in re.findall(r'<node[^>]*>', x):
    if 'rosemoe.sora.widget.CodeEditor' in node or 'content-desc="Code editor"' in node:
        t = re.search(r' text="([^"]*)"', node)
        if t:
            text = html.unescape(t.group(1))
            lines = text.splitlines()
            print('%d\t%s' % (len(text), lines[-1] if lines else ''))
            break
PYE
}

ed_end_ok() { # $1 = dump path, $2 = the document's last line -> 0 only when the node's text ends with it
  # NOT `local r`: lib_closure_check reads a bare single-letter name as a helper this driver has to define, and reported
  # r() as a call nothing in the three drivers' closures defines. The name was the finding, not a dependency.
  local read_out tab last
  read_out=$(ed_end_read "$1"); [ -n "$read_out" ] || return 1
  tab=$(printf '\t')
  last=${read_out#*"$tab"}
  [ -n "$last" ] && [ "$last" = "$2" ]
}

ed_end_dump() { # $1 = path, $2 = the buffer -> a minimal dump whose CodeEditor node carries it, escaped as a dump does
  python3 - "$1" "$2" <<'PYD'
import sys
path, text = sys.argv[1], sys.argv[2]
esc = text.replace('&', '&amp;').replace('"', '&quot;').replace('<', '&lt;').replace('\n', '&#10;')
open(path, 'w').write(
    '<hierarchy rotation="0">\n'
    '  <node index="0" text="" class="android.widget.FrameLayout" bounds="[0,0][1080,2249]">\n'
    '    <node index="0" class="rosemoe.sora.widget.CodeEditor" content-desc="Code editor" text="%s" bounds="[121,294][1080,2249]" />\n'
    '  </node>\n'
    '</hierarchy>\n' % esc)
PYD
}

ed_end_selftest() { # the guard is watched failing, on the cases that make it worth having
  local d doc last rc=0
  d=$(mktemp -d) || return 1
  doc='# Images

![shot](shot.png)

![space shot](shot%20two.png)'
  printf '%s\n' "$doc" > "$d/doc.md"
  last=$(tail -1 "$d/doc.md")

  ed_end_dump "$d/whole.xml" "$(cat "$d/doc.md")"
  if ed_end_ok "$d/whole.xml" "$last"; then echo "  ok   whole document: the node carries the end, so the guard passes"
  else echo "  FAIL whole document: the guard refused a node that carries the end"; rc=1; fi

  ed_end_dump "$d/cut.xml" "$(python3 -c 'import sys; s=open(sys.argv[1]).read(); print(s[:s.index("%")], end="")' "$d/doc.md")"
  if ed_end_ok "$d/cut.xml" "$last"; then echo "  FAIL cut node: the guard passed a node that stops one character before the first percent"; rc=1
  else echo "  ok   cut node: a genuine prefix is refused, which is the case mdi-preview.xml is in"; fi

  ed_end_dump "$d/cut-nonpct.xml" "$(python3 -c 'import sys; s=open(sys.argv[1]).read(); print(s[:len(s)//2], end="")' "$d/doc.md")"
  if ed_end_ok "$d/cut-nonpct.xml" "$last"; then echo "  FAIL half node: the guard passed a node cut with no percent anywhere near the cut"; rc=1
  else echo "  ok   half node: a cut that has nothing to do with a percent is refused too"; fi

  printf '<hierarchy><node text="not an editor" bounds="[0,0][1080,100]" /></hierarchy>\n' > "$d/none.xml"
  if ed_end_ok "$d/none.xml" "$last"; then echo "  FAIL no editor node: the guard passed a dump with no editor node in it"; rc=1
  else echo "  ok   no editor node: a dump with no editor is refused, not read as an empty document"; fi

  rm -rf "$d"
  return $rc
}

case "${1:-}" in --self-test) ed_end_selftest && echo "ed_end self-test: 4 of 4" ;; esac
