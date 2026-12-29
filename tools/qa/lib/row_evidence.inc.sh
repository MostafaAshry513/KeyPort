# row_evidence.inc.sh - the one rule that a row cannot stand on a file this run never wrote.
#
# WHY IT IS ITS OWN FILE
#   res() in row_cells.inc.sh applies this rule, but 63 scripts under tools/qa roll their own res/resm/resn and never
#   reach that writer: measured on 8758af8f, 111 local writer definitions, and none of them called this check. So the
#   rule has to be reachable without adopting the shared writer - and a copy per script is exactly how this tree came
#   to have writers that disagree. row_cells.inc.sh sources this file, so the rule exists once.
#
# EVERY FILE A CELL NAMES MUST EXIST, AND BE NON-EMPTY, WHEN THE VERDICT IS WRITTEN. A row whose evidence names a file it never wrote
# is not evidence: on 2026-12-13 the nine-row certificate was checked against sixteen artifacts by hand partly because an evidence cell
# is a free-text string that nothing verifies. This gate reads the names back. A token with a slash is a device path (or a path inside
# the app) and is skipped; a token with a glob is a family of files and is skipped; a token that looks like a ledger file must be a
# non-empty file in $OUT or the row is not allowed to stand on it.
# PUNCTUATION IS NOT PART OF A FILE NAME, AND PROSE IS NOT A CLAIM THAT THIS RUN WROTE A FILE. Two false reds on 2026-12-13 came from
# the opposite readings: "(scrolled.xml" was read as a file name with a bracket in it, and a device path big-<tag>.txt named in a cell
# - the fact the row was reporting - was read as an output this run should have written. So a token is stripped of everything that is
# not a name character at both ends before it is matched, and when a script declares ROW_OUTPUTS the gate checks only those names: a
# file mentioned in prose is not a claim, while a declared dump that is missing still reds the row.
# ROW_OUTPUTS IS OPTIONAL, SO THE LIB SAYS SO. :49 reads $ROW_OUTPUTS inside `[ -n "${ROW_OUTPUTS:-}" ]`, and the guard
# above a read is the lib stating that a caller may not set it - but unassigned_reads_check.py can only see a default on the
# same line, so it reported the read in every one of the thirty-odd scripts that source this file: one line, 26 findings.
# Declaring the default here makes the lib's intent checkable instead of implicit, and clears all 26 without touching a row.
ROW_OUTPUTS=${ROW_OUTPUTS:-}

# CRASH_WHY IS THE READER'S WORD AND A CALLER MAY NOT HAVE SOURCED THE READER. This file puts it in a cell's evidence, so a
# script that sources this emitter without lib/anr.inc.sh would expand an unset name - unassigned_reads_check.py is right
# about that, and the answer is not to make every caller adopt the reader: it is to say here that the name is optional.
CRASH_WHY=${CRASH_WHY:-}

# A CITATION THAT PARSES IS THE LEAST THE CELL CAN CLAIM. Kept beside the tokeniser because it is the tokeniser's question:
# is this name a reading, or a file something stopped writing halfway. python3 is already how every row reads a dump.
row_cell_parses_xml() { # file -> 0 when the file is well-formed XML
  python3 -c 'import sys, xml.etree.ElementTree as E; E.parse(sys.argv[1])' "$1" >/dev/null 2>&1
}

# A RUN THAT LOSES ITS DEVICE SAYS SO ONCE, IN A FILE THE SUMMARY CAN READ. The writer can only mark the moment; a results
# file that lists the rows it did not measure is the runner's statement, and this is what gives it one to make. Written
# once per run, with the time and the first row that found the device gone, so a reader of results.md can tell a complete
# run of failures from a run that stopped being able to measure anything.
row_device_lost() { # row-id
  [ -n "${OUT:-}" ] && [ -d "$OUT" ] || return 0
  [ -e "$OUT/device-lost.txt" ] && return 0
  printf '# written by lib/row_cells.inc.sh\n%s row=%s the device was not reachable when this row wrote its verdict\n' \
    "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1" > "$OUT/device-lost.txt" 2>/dev/null || true
  # AND THE LEDGER ITSELF SAYS IT, AS A COMMENT SO NO COUNTER READS IT. A results.md whose last rows are all NO-SIGNAL still
  # looks like a run that finished; this line states, in the artifact, that the rows below it were not measured - which is
  # the difference between a run that failed and a run that stopped being able to look. It is an HTML comment because every
  # reader here parses table rows, so it cannot be mistaken for a verdict or counted as one.
  printf '<!-- device lost at %s at row %s: the rows after this one in this script were not measured -->\n' \
    "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1" >> "$OUT/results.md" 2>/dev/null || true
  echo "DEVICE LOST at row $1: the rest of this script was not measured" >&2
}

# A SCREENSHOT OR A SCREENCAP BUFFER THAT WAS CUT OFF MID-WRITE IS NOT A READING, AND -s CANNOT TELL. Both formats carry
# their own completeness proof, so the writer asks for it: a raw screencap is a 12-byte width/height/format header and four
# bytes per pixel, so its length is exact; a PNG has a signature, an IHDR whose dimensions are stated, and an IEND that must
# be the last chunk. Measured in the gate: 192 .png and 32 .raw citations, none of which -s could check beyond "has bytes".
row_cell_raw_ok() { # file -> 0 when the buffer is a whole frame; when it is not, prints the reason for the cell
  # AN EXACT LENGTH IS NOT A TEST OF A FRAME. This used to require len == 12 + w*h*4, which is one device's header size and
  # one pixel format: on a device whose screencap writes a 16-byte header or a format other than RGBA_8888 the equation can
  # never hold, so four GAP rows abstained on every run while their fixtures and their driver were working - the row
  # measured nothing and said "its length is not 12 + width*height*4", which names an arithmetic nobody can act on. What
  # the cell actually claims is that a frame was written, so the check is the frame's own structure: a header that parses
  # to a real display, a pixel format this reader knows, pixels that are all there, and no tail no header explains. When it
  # fails it says which of those, in bytes and in words.
  python3 - "$1" <<'PYRAW'
import struct, sys
try:
    d = open(sys.argv[1], "rb").read()
except OSError as e:
    print("it could not be read (%s)" % e)
    sys.exit(1)
if len(d) < 16:
    print("it holds %d bytes, too few for a screencap header (12) and any pixel row" % len(d))
    sys.exit(1)
w, h, fmt = struct.unpack("<III", d[:12])
if not (0 < w <= 20000 and 0 < h <= 20000):
    print("its header reads %dx%d, which is not a display" % (w, h))
    sys.exit(1)
# AndroidPixelFormat: 1 RGBA_8888, 2 RGBX_8888, 3 RGB_888, 4 RGB_565, 5 BGRA_8888.
bpp = {1: 4, 2: 4, 3: 3, 4: 2, 5: 4}.get(fmt)
if bpp is None:
    print("its header names pixel format %d, which this reader does not know" % fmt)
    sys.exit(1)
need = w * h * bpp
have = len(d) - 12
if have < need:
    print("its header says %dx%d format %d, so the pixels are %d bytes and the file holds %d - short by %d, a frame cut "
          "off mid-write" % (w, h, fmt, need, have, need - have))
    sys.exit(1)
if have - need > 16:
    print("its header says %dx%d format %d (%d pixel bytes) and the file holds %d, %d bytes more than any header explains"
          % (w, h, fmt, need, len(d), have - need))
    sys.exit(1)
sys.exit(0)
PYRAW
}

row_cell_png_ok() { # file -> 0 when the PNG is complete to its IEND
  python3 - "$1" <<'PYPNG'
import struct, sys
try:
    d = open(sys.argv[1], "rb").read()
except OSError:
    sys.exit(1)
if not d.startswith(b"\x89PNG\r\n\x1a\n") or len(d) < 33:
    sys.exit(1)
if d[12:16] != b"IHDR":
    sys.exit(1)
w, h = struct.unpack(">II", d[16:24])
if not (0 < w <= 20000 and 0 < h <= 20000):
    sys.exit(1)
sys.exit(0 if d[-8:-4] == b"IEND" else 1)
PYPNG
}

row_evidence_missing() { # evidence text : sets ROW_EVIDENCE_MISSING to a comma list, returns 0 when nothing is missing
  local tok t
  ROW_EVIDENCE_MISSING=""
  ROW_EVIDENCE_GLOBS=""
  ROW_EVIDENCE_DEVICE=""

  # A NAME INSIDE QUOTES IS SOMETHING THE ROW READ, NOT A FILE THE ROW STANDS ON. Run 50792902840's R11A-PART-STAGE
  # measured PASS - "index blob equals the expected four lines byte for byte=1; git status reads 'MM notes.txt'" - and
  # this function tokenised the cell, found notes.txt, looked for it in $OUT, did not find it, and rewrote the row to
  # NO-SIGNAL. notes.txt is a line of porcelain output the row quoted; three more rows lost their verdicts the same way
  # in that run (R11A-NEW-STAGE from FAIL, R11A-PART-CTL, R11A-PART-NEW).
  #
  # THE RULE THAT FAILED: any word in a cell that ends in a file extension was treated as a citation. The rule now is
  # that a citation is a name the row wrote as its own, OUTSIDE quotes - a quoted name is a reading of something else,
  # which is exactly what a row's evidence is full of. This is the harness's own syntax, not a heuristic about content:
  # the cell quotes what it saw with ' or ", and it cites what it stands on without them.
  local scan
  scan=$(printf '%s' "$1" | sed "s/'[^']*'/ /g; s/\"[^\"]*\"/ /g")
  for tok in $scan; do
    # THE LEADING SLASH IS READ BEFORE IT IS STRIPPED, because stripping it is what turned a device path into a relative
    # one: the sed below removes the leading non-name character, so /sdcard/u.xml became sdcard/u.xml and was then looked
    # for under $OUT. The absolute form is the tell, and it is read here, off the token as the cell wrote it.
    # A PATH UNDER $OUT IS A HOST OUTPUT EVEN WHEN IT IS ABSOLUTE, and it usually is: a cell written "$OUT/foo.txt" inside
    # double quotes is expanded before this function sees it, so the token arrives as /tmp/run-123/foo.txt. Treating every
    # absolute path as a device path would have waved exactly the files this check exists for through the gate, so the
    # run's own directory is recognised first and its prefix dropped.
    case "$tok" in
      "${OUT:-/nonexistent-out}/"*) tok=${tok#"${OUT}/"} ;;
    esac
    case "$tok" in
      /*) ROW_EVIDENCE_DEVICE="${ROW_EVIDENCE_DEVICE}${ROW_EVIDENCE_DEVICE:+, }$tok"; continue ;;
    esac
    # A HOST OUTPUT CITED WITH ITS OWN PREFIX IS THE SAME CITATION. A row that writes "$OUT/foo.txt" into its cell is naming
    # the file a bare foo.txt names; without this the token arrived as OUT/foo.txt and was looked for under $OUT/OUT/. The
    # prefix is dropped and nothing else changes - the file still has to exist, which is the check three cells in
    # completion_ime_rows were bypassing when the slash skip waved them through.
    case "$tok" in
      '$OUT/'*) tok=${tok#'$OUT/'} ;;
      '${OUT}/'*) tok=${tok#'${OUT}/'} ;;
    esac
    t=$(printf '%s' "$tok" | sed 's/^[^A-Za-z0-9_.-]*//; s/[^A-Za-z0-9_.-]*$//')
    [ -n "$t" ] || continue
    # A DECLARED DEVICE PATH IS NOT CHECKED HERE, AND THE DECLARATION IS THE ROW'S OWN. files/settings.json cannot be told
    # from gap/results.md by looking at the string - assuming otherwise is how the slash skip got written - so the row that
    # read a name off the phone says so: ROW_DEVICE_FILES="files/settings.json" before its call. There is no shared list to
    # append to and no default: a row that declares nothing has every name checked, and the declared names are printed in
    # the failure message under ROW_EVIDENCE_DEVICE so a reader sees what the cell stood on that no host check can open.
    if [ -n "${ROW_DEVICE_FILES:-}" ]; then
      case " $ROW_DEVICE_FILES " in
        *" $t "*) ROW_EVIDENCE_DEVICE="${ROW_EVIDENCE_DEVICE}${ROW_EVIDENCE_DEVICE:+, }$t (declared a device path by ROW_DEVICE_FILES)"; continue ;;
      esac
    fi
    case "$t" in
      # A PATH IS NOT ONE THING. This line was `*/*) continue`, so any name with a slash in it was skipped - the same free
      # pass the glob line used to be, one case up. Two different names were being treated as one: a DEVICE path, which is
      # where the row wrote on the phone and never a host output this run has to contain ("/sdcard/u.xml", "/data/local/tmp/x"),
      # and a RELATIVE path, which is an output this run wrote in a subdirectory of $OUT ("sub/x.xml") and is exactly as
      # checkable as a bare name. An absolute path is recorded as what it is - a device path - so a reader can see the row
      # stands on something no host check can open; a relative one is checked below like every other citation.
      # A URI IS NOT A PATH EITHER, AND ITS EXTENSION IS NOT A CLAIM. `uri=content://com.android.externalstorage...%2Fx.txt`
      # ends in .txt, so the rule below would read it as an output this run wrote. The scheme is what says it is a URI the
      # app handed back.
      *://*) continue ;;
      # A SLASH IS NOT ENOUGH TO MAKE A TOKEN A FILE. `uri=content://com.android.externalstorage...` in one cell and the
      # prose pair `popup-hide/popup-pos` in another were both read as relative paths under $OUT, both were missing, and
      # both turned a measured row into NO-SIGNAL naming a file that is a phrase. The rule is the sweep's own: a token
      # with a slash is a device path or a path inside the app unless it carries an artifact extension, which is the only
      # shape this run can have written.
      *'*'*.xml|*'*'*.png|*'*'*.txt|*'*'*.md|*'*'*.raw|*'*'*.json|*'*'*.log)
        # A GLOB IS RESOLVED AGAINST THIS RUN'S OUTPUT, NOT REFUSED OUTRIGHT. A cell that names reg-*/results.md is citing
        # the ledgers the run wrote; refusing it rewrote a real FAIL row as NO-SIGNAL at W14, which is the gate turning a
        # verdict into an abstention. So the glob is expanded against $OUT with nullglob: if it matches at least one
        # NON-EMPTY file the citation stands and the row keeps its verdict; if it matches nothing, that is its own reason
        # and the row fails naming it. An empty file is not a match - a file with no bytes is not a reading.
        # RESOLVED AGAINST $OUT AND NOTHING ELSE. With `${OUT:-.}` an unset OUT made the glob resolve against the
        # caller's cwd, which can be an earlier run's directory - a citation satisfied by another run's file is the
        # defect this whole function exists to catch. No OUT means the glob cannot be resolved, and that is its reason.
        if [ -z "${OUT:-}" ]; then
          ROW_EVIDENCE_GLOBS="${ROW_EVIDENCE_GLOBS}${ROW_EVIDENCE_GLOBS:+, }$t (a glob, and this run has no OUT to resolve it against)"
          continue
        fi
        _ge_was=$(shopt -p nullglob 2>/dev/null || echo 'shopt -u nullglob')
        shopt -s nullglob
        _ge_hits=( "$OUT"/$t )
        eval "$_ge_was" 2>/dev/null || shopt -u nullglob
        _ge_n=${#_ge_hits[@]}
        _ge_ok=0
        for _ge_h in ${_ge_hits[@]+"${_ge_hits[@]}"}; do [ -s "$_ge_h" ] && { _ge_ok=1; break; }; done
        # TWO REASONS, NOT ONE. A glob that matched nothing and a glob that matched only empty files are different facts:
        # the first is a citation to a file the run never wrote, the second is a citation to a file the run wrote with no
        # bytes in it - and a file with no bytes is not a reading.
        if [ "$_ge_ok" = 0 ]; then
          if [ "$_ge_n" -gt 0 ]; then
            ROW_EVIDENCE_GLOBS="${ROW_EVIDENCE_GLOBS}${ROW_EVIDENCE_GLOBS:+, }$t (a glob that matched $_ge_n file(s) under $OUT and every one is empty)"
          else
            ROW_EVIDENCE_GLOBS="${ROW_EVIDENCE_GLOBS}${ROW_EVIDENCE_GLOBS:+, }$t (a glob that matches no file under $OUT)"
          fi
        fi
        continue ;;
      */*) case "$t" in
             *.xml|*.png|*.txt|*.md|*.raw|*.json|*.log|*.py|*.sh) ;;
             *) continue ;;
           esac ;;
      # A GLOB USED TO BE A FREE PASS AND THEN A GUARANTEED FAILURE, AND BOTH WERE WRONG. The first version was
      # `*'*'*) continue`, so a cell naming picker-folder*.xml was skipped whether or not one byte was written. The second
      # refused every glob outright, which rewrote a real FAIL row as NO-SIGNAL at W14 - the gate turning a verdict into an
      # abstention. Neither is a reading. The rule now is: resolve the glob against this run's own output and let the files
      # decide.
      # ONLY A FILENAME GLOB IS REFUSED. A '*' inside prose - "~$((ATT*6))s", a wildcard in a sentence - is not a claim
      # about a file, and refusing it would red a row for the way it worded its evidence. A token that carries a '*' AND
      # ends in one of the extensions below is a glob over this run's outputs, and that is what may not stand.
      *.xml|*.png|*.txt|*.md|*.raw|*.json) ;;
      *) continue ;;
    esac
    if [ -n "${ROW_OUTPUTS:-}" ]; then
      case " $ROW_OUTPUTS " in *" $t "*) ;; *) continue ;; esac
    fi
    # A FILE THAT EXISTS IS NOT A READING. -s asks whether bytes were written, and a uiautomator dump killed mid-write
    # leaves a file with a few hundred bytes and no closing tag - a dump this row cites as what it saw, which no reader can
    # parse. The check is now what the cell claims: an .xml citation has to parse as XML. The other extensions keep the
    # -s test, because a PNG or a log has no such structure to appeal to.
    if [ ! -s "${OUT:-}/$t" ]; then
      ROW_EVIDENCE_MISSING="${ROW_EVIDENCE_MISSING}${ROW_EVIDENCE_MISSING:+, }$t"
    else
      case "$t" in
        *.xml) row_cell_parses_xml "${OUT:-}/$t" || ROW_EVIDENCE_MISSING="${ROW_EVIDENCE_MISSING}${ROW_EVIDENCE_MISSING:+, }$t (written, but does not parse as XML - a dump cut off mid-write)" ;;
        *.raw)
          # THE REASON TRAVELS FROM THE READER, so a cell names what is wrong with the frame instead of quoting an equation.
          if ! _rawwhy=$(row_cell_raw_ok "${OUT:-}/$t" 2>&1); then
            ROW_EVIDENCE_MISSING="${ROW_EVIDENCE_MISSING}${ROW_EVIDENCE_MISSING:+, }$t (written, but not a whole frame: ${_rawwhy:-the reader gave no reason})"
          fi ;;
        *.png) row_cell_png_ok "${OUT:-}/$t" || ROW_EVIDENCE_MISSING="${ROW_EVIDENCE_MISSING}${ROW_EVIDENCE_MISSING:+, }$t (written, but not a complete PNG - signature, IHDR or the trailing IEND is wrong)" ;;
      esac
    fi
  done
  # THE DEVICE PATHS TRAVEL WITH THE REASON, so a cell that fails says both what was missing and what it was standing on
  # that this run could not check at all.
  if [ -n "${ROW_EVIDENCE_DEVICE:-}" ] && [ -n "$ROW_EVIDENCE_MISSING" ]; then
    ROW_EVIDENCE_MISSING="${ROW_EVIDENCE_MISSING} [also cited, device paths this run cannot open: ${ROW_EVIDENCE_DEVICE}]"
  fi
  # THE GLOB TOKENS ARE ADDED TO THE MISSING LIST SO THE ROW FAILS AND THE CELL NAMES THEM, and the count travels so a
  # reader can see how many tokens were refused rather than only which files were absent.
  # THE GLOB TOKENS CARRY THEIR OWN REASON NOW (they were resolved against the run's output), so this appends them as they
  # are instead of pasting a second sentence over them.
  [ -z "$ROW_EVIDENCE_GLOBS" ] || ROW_EVIDENCE_MISSING="${ROW_EVIDENCE_MISSING}${ROW_EVIDENCE_MISSING:+, }${ROW_EVIDENCE_GLOBS}"
  [ -z "$ROW_EVIDENCE_MISSING" ]
}

# THE FRAME READER IS PROVABLE WITHOUT A DEVICE, because the predicate it replaces could not be satisfied on one: four GAP
# rows abstained for a whole run on a length equation that one device's header never matches. These cases write frames of
# the shapes a device produces and require the reader to accept the whole ones and name the fault in the others.
row_evidence_selftest() {
  local bad=0 n=0 t
  t=$(mktemp -d)
  python3 - "$t" <<'PYSEED'
import os, struct, sys
d = sys.argv[1]
w, h = 4, 3
open(os.path.join(d, 'good.raw'), 'wb').write(struct.pack('<III', w, h, 1) + b'\0' * (w * h * 4))
open(os.path.join(d, 'hdr16.raw'), 'wb').write(struct.pack('<IIII', w, h, 1, 0) + b'\0' * (w * h * 4))
open(os.path.join(d, 'rgb565.raw'), 'wb').write(struct.pack('<III', w, h, 4) + b'\0' * (w * h * 2))
open(os.path.join(d, 'short.raw'), 'wb').write(struct.pack('<III', w, h, 1) + b'\0' * (w * h * 4 - 5))
open(os.path.join(d, 'empty.raw'), 'wb').write(b'')
open(os.path.join(d, 'nodisplay.raw'), 'wb').write(struct.pack('<III', 0, 0, 1) + b'\0' * 64)
open(os.path.join(d, 'unknownfmt.raw'), 'wb').write(struct.pack('<III', w, h, 99) + b'\0' * (w * h * 4))
PYSEED
  _c() { n=$((n+1)); if ! eval "$2"; then bad=$((bad+1)); echo "FAIL $1"; fi; }
  _c 'a whole frame passes'                       'row_cell_raw_ok "$t/good.raw"'
  _c 'a 16-byte header frame passes'              'row_cell_raw_ok "$t/hdr16.raw"'
  _c 'an RGB_565 frame passes'                    'row_cell_raw_ok "$t/rgb565.raw"'
  _c 'a frame short of its pixels is refused'     '! row_cell_raw_ok "$t/short.raw" 2>/dev/null'
  _c 'and it says how short'                      'row_cell_raw_ok "$t/short.raw" 2>&1 | grep -q "short by 5"'
  _c 'an empty file is refused'                   '! row_cell_raw_ok "$t/empty.raw" 2>/dev/null'
  _c 'a 0x0 header is refused'                    '! row_cell_raw_ok "$t/nodisplay.raw" 2>/dev/null'
  _c 'an unknown pixel format is refused'         '! row_cell_raw_ok "$t/unknownfmt.raw" 2>/dev/null'
  _c 'and it names the format'                    'row_cell_raw_ok "$t/unknownfmt.raw" 2>&1 | grep -q "format 99"'
  # WHAT A CELL NAMES, AND WHAT IT MERELY MENTIONS. A token with a slash was read as a relative path whatever it was, so
  # two rows that had measured their subject went NO-SIGNAL naming a phrase: `logcat popup-hide/popup-pos lines` and
  # `uri=content://...`. Both are in cells that also cite a real file, which is why the four cases below keep the real
  # citation in every one of them: the rule has to skip the prose WITHOUT skipping the file beside it.
  _c 'a prose pair with a slash is not a citation'  'OUT=$t row_evidence_missing "see x.png; logcat a/b lines" ; [ "$ROW_EVIDENCE_MISSING" = x.png ]'
  _c 'a URI in a cell is not a citation'           'OUT=$t row_evidence_missing "the answer named uri=content://com.android.externalstorage.documents/document/primary%3ADownload%2Fx.txt" ; [ -z "$ROW_EVIDENCE_MISSING" ]'
  _c 'and neither is a file:// URI'                'OUT=$t row_evidence_missing "the app opened file:///data/x/app.py and the caret moved" ; [ -z "$ROW_EVIDENCE_MISSING" ]'
  _c 'a relative path with an artifact extension still is' 'OUT=$t row_evidence_missing "see sub/missing.txt" ; [ "$ROW_EVIDENCE_MISSING" = "sub/missing.txt" ]'
  # THE GLOB RULE, BOTH WAYS. A glob that resolves to a written file is a citation and the row keeps its verdict; a glob
  # that resolves to nothing is a failure with its own reason. The first case is the one that matters: it is the W14 row
  # that a blanket refusal rewrote as NO-SIGNAL.
  _c 'a glob that matches a written file stands'   'mkdir -p "$t/reg-a"; printf x > "$t/reg-a/results.md"; OUT=$t row_evidence_missing "reg-*/results.md" ; [ -z "$ROW_EVIDENCE_MISSING" ]'
  _c 'a glob that matches nothing is refused'      'OUT=$t row_evidence_missing "reg-*/nothing.md" ; case "$ROW_EVIDENCE_MISSING" in *"matches no file under"*) true;; *) false;; esac'
  _c 'and an empty match is its own reason'        'mkdir -p "$t/reg-b"; : > "$t/reg-b/results.md"; OUT=$t row_evidence_missing "reg-b/*.md" ; case "$ROW_EVIDENCE_MISSING" in *"every one is empty"*) true;; *) false;; esac'
  _c 'no OUT means the glob cannot resolve'        'row_evidence_missing "reg-*/results.md" ; case "$ROW_EVIDENCE_MISSING" in *"no OUT to resolve it against"*) true;; *) false;; esac'
  # THE W14 CELL ITSELF, IN BOTH DIRECTIONS: it cites reg-*/results.md and reg-*.log together, and a blanket refusal of
  # either one turned a real FAIL row into NO-SIGNAL.
  _c 'the W14 pair stands when both exist'         'mkdir -p "$t/reg-c"; printf x > "$t/reg-c/results.md"; printf y > "$t/reg-c.log"; OUT=$t row_evidence_missing "reg-*/results.md reg-*.log" ; [ -z "$ROW_EVIDENCE_MISSING" ]'
  _c 'the W14 pair names the log when it is absent' 'mkdir -p "$t/out-d/reg-d"; printf x > "$t/out-d/reg-d/results.md"; OUT=$t/out-d row_evidence_missing "reg-*/results.md reg-*.log" ; case "$ROW_EVIDENCE_MISSING" in *"reg-*.log (a glob that matches no file under"*) true;; *) false;; esac'
  rm -rf "$t"
  echo "row evidence selftest: $((n-bad)) passed, $bad failed"
  [ "$bad" = 0 ]
}

if [ "${ROW_EVIDENCE_SELFTEST:-}" = 1 ]; then row_evidence_selftest; exit $?; fi
