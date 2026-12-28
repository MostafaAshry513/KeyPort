# lsp_behind.inc.sh - the LSP-BEHIND decision, as a function of a capture and a bar text, so it can be measured without a device.
#
# WHY THIS EXISTS. The row reads two channels - the app's own `op=diags result=behind published=.. sent=..` line and the bar's
# "server behind" text - and until now nothing measured the decision itself: the row could only be exercised by a device run with
# a mutation applied (main's code-only backlog, item 4: "LSP-BEHIND - there is no permanent self-test").
#
# CONTRACT
#   lsp_behind_verdict CAPTURE BAR_TEXT
#     prints "PASS", "FAIL <why>" or "ABSTAIN <why>", and sets LSP_BEHIND_LINE to the first op=diags line it read.
#     ABSTAIN is the honest answer for every case where the state was not exercised or could not be read - the row must not pass
#     on the absence of the state, which is the rule the row's own comment states.
lsp_behind_verdict() { # capture bar-text
  local cap=$1 bar=$2 line count rc1=0 rc2=0
  LSP_BEHIND_LINE=""
  [ -r "$cap" ] || { echo "ABSTAIN the capture is not readable ($cap)"; return; }
  line=$(grep -m1 'op=diags result=' "$cap" 2>/dev/null) || rc1=$?
  count=$(grep -c 'op=diags result=behind' "$cap" 2>/dev/null) || rc2=$?
  if [ "${rc1:-0}" -ge 2 ] || [ "${rc2:-0}" -ge 2 ]; then
    echo "ABSTAIN the capture is there and the read failed (grep exit ${rc1}/${rc2}), so this run cannot say whether the server was behind"
    return
  fi
  if [ -z "$line" ]; then
    echo "ABSTAIN the capture holds no op=diags line at all, so the server published nothing in this run and the marker was never exercised"
    return
  fi
  LSP_BEHIND_LINE=$line
  if [ "${count:-0}" = 0 ]; then
    echo "ABSTAIN the server was never behind in this run - every push was about the current buffer ('$line') - so the marker had nothing to say"
    return
  fi
  case "$bar" in
    *"server behind"*) echo "PASS" ;;
    *) echo "FAIL the app logged the server behind ('$line') and the bar does not say so (bar text: '${bar:-nothing}'), so the product knows the list is old and does not tell the reader" ;;
  esac
}
