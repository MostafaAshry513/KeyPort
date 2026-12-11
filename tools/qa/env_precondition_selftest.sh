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
