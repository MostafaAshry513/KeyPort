#!/usr/bin/env bash
# welcome_tree.inc.sh - the Welcome page's Ctrl+B row, as a decision over files the caller took.
#
# WHY THIS IS A LIBRARY AND NOT A BLOCK IN THE ROW
#   The row's defect was a read whose failure became a zero: `WEL0=$(grep -c ... 2>/dev/null); WEL0=${WEL0:-0}` turned a
#   grep exit 2 into "no Welcome node on screen" and the row then reported a verdict about the product. A self-test that
#   re-writes those reads beside the row would prove a copy and drift from it, so the reads and the branch that judges
#   them live here, the row calls them, and ux1_welcome_selftest.sh runs the same file against fixtures.
#
# THE CALLER PROVIDES the three files it took. This file READS and DECIDES; it writes no row and names no row id, because
#   ROW_INDEX is derived from the ids written in the row scripts and an id that moves into a library leaves the index. - the dump before the chord, the
#   dump after it, and the logcat capture. Nothing here touches a device: every read is a file path, which is what makes
#   the decision testable without an emulator.
#
# A READ THAT FAILED IS NOT A ZERO. grep -c exits 1 when the pattern is simply absent, which is a reading, and 2 when the
#   file could not be read, which is not one. rd() keeps the status, every branch below is skipped when a read failed,
#   and the row says which read it was.

WT_WEL0=0; WT_TREE0=0; WT_WEL1=0; WT_TREE1=0; WT_TREELOG=0
WT_RAN_CONTROL=0
WT_STATE=abstain; WT_OK=0; WT_WHY=""; WT_EVID=""
WT_CTL_STATE=abstain; WT_CTL_OK=0; WT_CTL_WHY=""; WT_CTL_EVID=""
RD_WHY=""

rd() { # file pattern [grep flags] -> sets RD_N (count) and appends to RD_WHY when the read itself failed
  RD_N=0
  local rc=0
  RD_N=$(grep -c ${3:-} -- "$2" "$1") || rc=$?
  if [ "${rc:-0}" -ge 2 ]; then RD_WHY="$RD_WHY; '$2' could not be read from $1 (grep exit $rc)"; fi
}

wt_bytes() { # file -> its size, or the word unreadable when it could not be read at all
  local n rc=0
  n=$(wc -c < "$1") || rc=$?
  if [ "${rc:-0}" -ne 0 ]; then printf 'unreadable'; else printf '%s' "$n"; fi
}

welcome_tree_read() { # before.xml after.xml log -> sets WT_STATE (verdict|abstain), WT_OK, WT_WHY or WT_EVID, WT_RAN_CONTROL
  local before=$1 after=$2 log=$3
  RD_WHY=""
  rd "$before" 'text="Welcome"'; WT_WEL0=$RD_N
  rd "$before" 'text="No folder"'; WT_TREE0=$RD_N
  rd "$after" '[Ww]elcome'; WT_WEL1=$RD_N
  rd "$after" 'text="No folder"'; WT_TREE1=$RD_N
  rd "$log" 'welcome.close reason=tree'; WT_TREELOG=$RD_N
  WT_RAN_CONTROL=0
  WT_STATE=abstain; WT_OK=0; WT_WHY=""; WT_EVID=""
  if [ -n "$RD_WHY" ]; then
    # THE READ FAILED, SO THIS RUN CANNOT ANSWER. A verdict here would be about a file that was never read, which is the
    # one thing this row must not produce.
    WT_WHY="not measured: a read this row judges with failed${RD_WHY}"
  elif [ ! -s "$before" ] || [ ! -s "$after" ]; then
    # A ROW THAT NEVER SAW THE SCREEN BEFORE THE CHORD CANNOT SAY THE CHORD CHANGED IT, and one that never read the screen
    # after it is judging an empty file. Both are named rather than counted as a pass.
    WT_WHY="not measured: one of this row's two dumps is empty ($before $(wt_bytes "$before") bytes, $after $(wt_bytes "$after") bytes), so the screen before or after the chord was never read"
  elif [ "$WT_WEL0" -lt 1 ]; then
    # THE PAGE HAS TO BE THERE FIRST. A fresh install that came up on something else (a restored tab, a different start
    # screen) would let a chord that did nothing look like a chord that closed a page nobody had opened.
    WT_WHY="not measured: the Welcome page was not on screen before the chord ($before carries $WT_WEL0 Welcome node(s) and $WT_TREE0 No-folder node(s)), so this is not a fresh install on the page the chord is advertised from"
  else
    WT_STATE=verdict
    WT_OK=$([ "$WT_WEL1" = 0 ] && [ "$WT_TREE1" -ge 1 ] && [ "$WT_TREELOG" -ge 1 ] && echo 1 || echo 0)
    WT_EVID="after ctrl b on a fresh install: Welcome nodes $WT_WEL0 -> $WT_WEL1 (expect 0, the page is gone), tree header No-folder nodes $WT_TREE0 -> $WT_TREE1 (expect 1+, the drawer is drawn), and the app logged welcome.close reason=tree $WT_TREELOG time(s) - the screen alone would also pass a page that closed for another reason"
    WT_RAN_CONTROL=1
  fi
}

WC_STATE=abstain; WC_WHY=""
WC_W0=0; WC_T1=0; WC_U1=0; WC_T2=0; WC_U2=0; WC_T3=0

welcome_counts() { # uw0 uw1 uw2 uw3 -> sets WC_W0/T1/U1/T2/U2/T3 and WC_STATE (verdict|abstain), WC_WHY
  # THE WELCOME ROW'S OWN SIX COUNTS, READ THE SAME WAY THE TREE ROW READS ITS FIVE. They were written as bare
  # `grep -c ... 2>/dev/null` with `${n:-0}` at every comparison, and grep exits 2 when the file cannot be read - so a
  # dump this run never wrote and a screen with no Welcome tab both arrived as 0, and the row reported a verdict about
  # the product from a file it had not read. rd() keeps the status, and one failed read abstains the whole row rather
  # than zeroing the count it stands for.
  local d0=$1 d1=$2 d2=$3 d3=$4
  RD_WHY=""
  rd "$d0" 'text="Welcome"'; WC_W0=$RD_N
  rd "$d1" 'welcome' -i; WC_T1=$RD_N
  rd "$d1" 'untitled' -i; WC_U1=$RD_N
  rd "$d2" 'welcome' -i; WC_T2=$RD_N
  rd "$d2" 'untitled' -i; WC_U2=$RD_N
  rd "$d3" 'welcome' -i; WC_T3=$RD_N
  WC_STATE=verdict; WC_WHY=""
  if [ -n "$RD_WHY" ]; then
    WC_STATE=abstain
    WC_WHY="not measured: a read this row counts with failed${RD_WHY}, so the counts W0 $WC_W0, T1 $WC_T1, T2 $WC_T2, T3 $WC_T3 are the silence of a dump that was never read rather than the app's behaviour"
  fi
}

welcome_tree_control_read() { # ctl.xml log before_log_count -> sets WT_CTL_STATE, WT_CTL_OK, WT_CTL_WHY or WT_CTL_EVID
  # THE CONTROL IS WHAT MAKES THE ROW A MEASUREMENT. A second fresh install, read the same way and given the same two
  # seconds, with no chord pressed: the page has to still be there. A page that closes by itself would make the row above
  # pass on a build where Ctrl+B does nothing at all.
  local ctl=$1 log=$2 before=$3 welc tcfg
  RD_WHY=""
  rd "$ctl" '[Ww]elcome'; welc=$RD_N
  rd "$log" 'welcome.close reason=tree'; tcfg=$RD_N
  WT_CTL_STATE=abstain; WT_CTL_OK=0; WT_CTL_WHY=""; WT_CTL_EVID=""
  if [ -n "$RD_WHY" ]; then
    WT_CTL_WHY="not measured: a read this control judges with failed${RD_WHY}"
  elif [ ! -s "$ctl" ]; then
    WT_CTL_WHY="not measured: the control's own dump ($ctl) is empty, so the page it judges was never read"
  else
    WT_CTL_STATE=verdict
    WT_CTL_OK=$([ "$welc" -ge 1 ] && [ "$tcfg" = "$before" ] && echo 1 || echo 0)
    WT_CTL_EVID="with no chord pressed: Welcome nodes $welc (expect 1+, the page is still there) and the welcome.close reason=tree line is at $tcfg, the same count as before the control ran ($before) - a page that closed itself, or a tree close this row never caused, reds here and not above"
  fi
}
