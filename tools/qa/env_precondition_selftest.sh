#!/usr/bin/env bash
# THE THREE LEGS, WITHOUT A DEVICE.
#
# env_precondition.inc.sh decides whether a run is in a position to judge a build, and the only way to know the row
# goes red when it should is to make the harness fail on purpose. Three scenarios, one per leg:
#   healthy       every check passes, every ENV row reads PASS, the caller is told to carry on
#   honoured      ENV_SIM names the check that must fail: that row reads PRECONDITION with the simulation named in
#                 its evidence, the caller is told to stop before writing an app row
#   not applied   ENV_SIM is set to something no check honours: the rows read PASS. That is the input the matrix's
#                 precondition: expect must refuse as "the simulation did not apply" - this script proves the writer
#                 side of that, control_assert --self-test proves the assert side.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=$(mktemp -d)
trap 'rm -rf "$OUT"' EXIT
fails=0
n=0
check() { n=$((n+1)); if [ "$2" = "$3" ]; then echo "  ok   $1"; else echo "  FAIL $1 (want $3, got $2)"; fails=$((fails+1)); fi; }
grep_row() { grep "^| $1 |" "$OUT/results.md" 2>/dev/null | head -1; }

# a device that is up, so only the checks under test can fail
adb() { case "$*" in *getprop\ sys.boot_completed*) echo 1 ;; *) : ;; esac; }
export -f adb 2>/dev/null || true
probe() { echo "Ln 1, Col 1"; }
KVMFILE=$(mktemp); chmod 600 "$KVMFILE"

run() { # $1 = ENV_SIM value ('' for none)
  : > "$OUT/results.md"
  ENV_SIM="$1" ENV_KVM_PATH="$KVMFILE" . "$HERE/lib/env_precondition.inc.sh"
  ENV_SIM="$1" ENV_KVM_PATH="$KVMFILE" env_precondition kvm adb app:app.keyport.ide:probe >/dev/null 2>&1
  echo $?
}

echo "healthy harness:"
rc=$(run '')
# SABOTAGE=1 flips this case's expectation: mutation_harness.py requires every self-test to be able to fail.
WANT_ENV=0; if [ "${SABOTAGE:-0}" = 1 ]; then WANT_ENV=9; fi
check "the caller is told to carry on" "$rc" "$WANT_ENV"
check "ENV-KVM reads PASS" "$(grep_row ENV-KVM | cut -d'|' -f4 | tr -d ' ')" PASS
check "ENV-APP reads PASS" "$(grep_row ENV-APP | cut -d'|' -f4 | tr -d ' ')" PASS

echo "the guard honoured (ENV_SIM=nokvm):"
rc=$(run nokvm)
check "the caller is told to stop before the app rows" "$rc" 1
check "ENV-KVM reads MANUAL, the status every resn-style precondition row uses" \
      "$(grep_row ENV-KVM | cut -d'|' -f4 | tr -d ' ')" MANUAL
check "the row carries PRECONDITION and names the simulation it honoured" yes \
      "$(grep_row ENV-KVM | grep -q 'PRECONDITION:.*honoured ENV_SIM=nokvm' && echo yes || echo no)"
check "and the other rows still passed, so the failure is attributed" \
      "$(grep_row ENV-ADB | cut -d'|' -f4 | tr -d ' ')" PASS

echo "the simulation did not apply (ENV_SIM names no check):"
rc=$(run bogus)
check "every row reads PASS, which is what the assert must refuse" "$rc" 0
check "ENV-KVM reads PASS with the variable still set" "$(grep_row ENV-KVM | cut -d'|' -f4 | tr -d ' ')" PASS
check "and nothing claims a simulation was honoured" no \
      "$(grep -q 'honoured' "$OUT/results.md" && echo yes || echo no)"


# THE BOOT READ HAS THREE OUTCOMES, AND THE PROBE USED TO NAME ONE OF THEM. On 2026-12-26 a box read
# `adb shell getprop sys.boot_completed` as 1 by hand while this probe reported "adb never reported sys.boot_completed=1"
# over 30 tries and then 90 - the row blamed the device for a fault in the probe. Three cases, one per outcome, each with
# a two-try bound so the fixture does not sleep for the retry window.
echo "the boot read, three outcomes:"
export ENV_ADB_TRIES=2
# 1. the same answer with the CR adb adds on some builds - a device that is up
adb() { case "$*" in *getprop\ sys.boot_completed*) printf '1\r\n' ;; *) : ;; esac; }
rc=$(run '')
check "a CR after the 1 is the device saying 1, not a failed read" "$(grep_row ENV-ADB | cut -d'|' -f4 | tr -d ' ')" PASS
# 2. a device that answers something other than 1: a row about the device, quoting what it read
adb() { case "$*" in *getprop\ sys.boot_completed*) echo 0 ;; *) : ;; esac; }
rc=$(run '')
check "a device that answers 0 reds the row and the row quotes the answer" yes \
      "$(grep_row ENV-ADB | grep -q "read '0'" && echo yes || echo no)"
# 3. a command that cannot run: the probe's fault, said as the probe's fault
adb() { return 1; }
rc=$(run '')
check "an adb that cannot run is named as a failed read, not as a device that never booted" yes \
      "$(grep_row ENV-ADB | grep -q 'could not be run' && echo yes || echo no)"
unset ENV_ADB_TRIES
# a device that is up again, for the checks below this block
adb() { case "$*" in *getprop\ sys.boot_completed*) echo 1 ;; *) : ;; esac; }

rm -f "$KVMFILE"
# The wiring, statically. A script that sources the include and never calls it writes no harness row at all, and the
# leg it guards goes back to reporting a starved host as a shortfall - which is what happened when this cut landed
# with restore_enc_rows.sh sourced but unwired. The functions can be perfect and the leg still blind.
echo "the wiring: every script that sources the include calls it"
for s in run_f01_f22 restore_enc_rows python_lsp_rows r05_copy_rows term_text_rows f19_pair_rows; do
  check "$s.sh sources the include" "$(grep -q 'lib/env_precondition.inc.sh' "$HERE/$s.sh" && echo yes || echo no)" yes
  check "$s.sh calls env_precondition" "$(grep -q 'env_precondition kvm adb' "$HERE/$s.sh" && echo yes || echo no)" yes
done
echo "and the two that need more ask for it"
check "run_f01_f22.sh asks for sshd (it drives a host sshd over 10.0.2.2)" \
      "$(grep -q 'env_precondition kvm adb sshd' "$HERE/run_f01_f22.sh" && echo yes || echo no)" yes
check "restore_enc_rows.sh asks for sshd" \
      "$(grep -q 'env_precondition kvm adb sshd' "$HERE/restore_enc_rows.sh" && echo yes || echo no)" yes
check "restore_enc_rows.sh asks for the app row: it is the only script wired for ENV-APP" \
      "$(grep -q 'env_precondition app:\$PKG:texts' "$HERE/restore_enc_rows.sh" && echo yes || echo no)" yes

echo "env_precondition self-test: $n checks, $fails failed"
[ "$fails" = 0 ]
