# doc_sts.inc.sh - reading the editor's status line: the position it carries, and the language in front of it.
#
# WHY THIS EXISTS. `status()` in lib/screen.inc.sh (and the 52 private copies the lib census counted) returns the POSITION
# and nothing else:
#
#   status() { texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
#
# Four guards in completion_ime_rows.sh asked it for the language:
#
#   DOC_STS=$(status stsopen);  case "$DOC_STS" in *Python*Ln*) DOC_OK=1 ;; esac
#
# `*Python*Ln*` can never match a string that is only "Ln 1, Col 1". So on a build where the document WAS open as Python -
# measured on 95bc479f, build 51987075198, `stsopen.xml` reading "Python  Ln 1, Col 1  1 problems  UTF-8  LF" - DOC_OK
# stayed 0 and the script wrote 25 rows saying the document was not open, with the Welcome-document sentence, which is a
# reason about something else entirely. Four guards, one impossible pattern, and every one of them failed silently in the
# direction that looks like a product failure.
#
# THE FIX IS IN THE GUARD, NOT IN status(). Fifty-two copies of status() exist; changing one of them would fix one script
# and leave the rest reading the old shape, which is how this class of defect survives. The guard now asks status() for what
# status() returns, and asks the dump for the language - one dump, both readings, so the two cannot describe different
# screens.
#
# CONTRACT
#   doc_sts_line DUMP          the whole status line, as the app drew it ("Python  Ln 1, Col 1  1 problems  UTF-8  LF"),
#                              or empty when the screen carries no position at all
#   doc_sts_pos LINE           just the position ("Ln 1, Col 1"), or empty
#   doc_sts_verdict LINE       python | nolang | other:<language> | nopos
#                                python   a language is named and it is Python
#                                nolang   a position with nothing in front of it - the Welcome-document shape (scope null,
#                                         EmptyLanguage), which is a fact about the harness's fixture, not the product
#                                other    a position with a DIFFERENT language named in front of it
#                                nopos    no position at all: the editor is not showing a document
# A SABOTAGE SWITCH, because a guard that cannot fail in the other direction is invisible: DOC_STS_SABOTAGE=1 makes any
# line carrying a position read as python. doc_sts_selftest.sh runs the refusing cases with it set and requires them to red.

doc_sts_line() { # DUMP -> the status line, language and position, or empty
  texts "${1:-}" 2>/dev/null | grep -m1 -E 'Ln [0-9]+, Col [0-9]+'
}

doc_sts_pos() { # LINE -> "Ln N, Col M", or empty
  printf '%s' "${1:-}" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1
}

doc_sts_verdict() { # LINE -> python | nolang | other:<language> | nopos
  local line=${1:-} pos lang
  pos=$(doc_sts_pos "$line")
  if [ -z "$pos" ]; then echo nopos; return 0; fi
  # THE SABOTAGE ACCEPTS ANY POSITION AS PYTHON, which is what the old pattern effectively did in the other direction: it
  # accepted nothing. The selftest requires the refusing cases to go red under it.
  if [ "${DOC_STS_SABOTAGE:-0}" = 1 ]; then echo python; return 0; fi
  lang=$(printf '%s' "$line" | sed -E 's/ *Ln [0-9]+, Col [0-9]+.*$//' | sed -E 's/[[:space:]]+$//')
  if [ -z "$lang" ]; then echo nolang; return 0; fi
  case "$lang" in
    *Python*) echo python ;;
    *) echo "other:$lang" ;;
  esac
}
