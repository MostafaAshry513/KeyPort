# THE HARNESS ROWS. Does this run exist in a position to judge the build at all?
#
# A control leg that cannot boot an emulator, reach adb or start the app does not measure the build - it measures the
# host. Without a row saying so, that failure arrives as two app rows quietly missing from the table, and a count
# expectation reports it as "4 of the 6 PASS rows this leg requires passed", which reads like a product finding and
# is not one. These rows put the harness in the table under its own name, classed PRECONDITION, so a starved host
# withholds a verdict instead of manufacturing one.
#
# A PRECONDITION row exits 2 in tools/qa/lib/exit_tail.inc.sh and is refused by control_assert.py before any count,
# so the leg cannot be green while its harness is missing and cannot be red for something the build did not do.
#
# ENV_KVM_PATH overrides the device the KVM row reads, so the row can be exercised on a host that has no /dev/kvm
# (the self-test does exactly that). It is a test hook, not a configuration: a run that sets it is not measuring a
# real device.
#
# ENV_SIM is the guard that lets these rows be tested without a starved host: ENV_SIM=nokvm|noadb|noapp|nosshd
# makes that one check fail on purpose, and the row it produces says which simulation it honoured, so a leg where
# the variable was set and the check still passed is visible as a simulation that did not apply rather than as a
# clean PASS.

# THE ROW NAMES THE FILE IT WAS READ FROM. A cell that states a reading and names no file is the shape
# evidence_token_check.py reds: a reader holding the artifact cannot open the probe, so the reading is not evidence,
# whatever the Result column says (run 49960703647, ENV-KVM). The probe writes its own readings into the run's output -
# which is what the artifact uploads - and the cell names that file by basename, so the name resolves in the archive
# that holds the ledger. The file is written on every path, including the simulated ones, because a probe that only
# records its success is the cell this replaces.
# ADB IS A COMMAND AND ITS ARGUMENTS, not one program name. The boot read and the app start below are the two call
# sites in this file that quoted it whole, and a quoted two-word ADB is exit 127 - see lib/adb_argv.inc.sh.
. "$(dirname "${BASH_SOURCE[0]}")/adb_argv.inc.sh"

env_probe_file() { # $1 = file stem, $2 = the readings, one per line, $3 = 1 when the probe passed
  local f="${OUT:-}/$1.txt"
  [ -n "${OUT:-}" ] || return 0            # no output dir, no claim to make: the cell keeps the reading and no name
  printf '%s\nresult %s\n' "$2" "$([ "$3" = 1 ] && echo ok || echo unmet)" > "$f" 2>/dev/null || return 0
  printf ' (%s.txt)' "$1"
}

env_row() { # id what ok why
  local r=PASS why="$4"
  [ "$3" = 1 ] || r=MANUAL
  if [ "$3" = 1 ]; then
    printf '| %s | %s | %s | %s |\n' "$1" "$2" "$r" "$why" >> "$OUT/results.md"
  else
    case "$1" in
      ENV-KVM)  [ "${ENV_SIM:-}" = nokvm ]  && why="$why; honoured ENV_SIM=nokvm" ;;
      ENV-ADB)  [ "${ENV_SIM:-}" = noadb ]  && why="$why; honoured ENV_SIM=noadb" ;;
      ENV-APP)  [ "${ENV_SIM:-}" = noapp ]  && why="$why; honoured ENV_SIM=noapp" ;;
      ENV-SSHD) [ "${ENV_SIM:-}" = nosshd ] && why="$why; honoured ENV_SIM=nosshd" ;;
    esac
    printf '| %s | %s | %s | PRECONDITION: %s |\n' "$1" "$2" "$r" "$why" >> "$OUT/results.md"
  fi
  echo "$1 $r $why"
}

env_kvm() { # the emulator is accelerated, or every timing row on this run is suspect
  local ok=1 why dev="${ENV_KVM_PATH:-/dev/kvm}"
  if [ "${ENV_SIM:-}" = nokvm ]; then
    ok=0; why="$dev hidden by ENV_SIM=nokvm"
  elif [ ! -e "$dev" ]; then
    ok=0; why="$dev is absent, so the emulator runs unaccelerated and slow rows time out instead of measuring"
  elif [ ! -r "$dev" ] || [ ! -w "$dev" ]; then
    ok=0; why="$dev is present but this user cannot read and write it"
  else
    why="$dev is present and writable by this user"
  fi
  why="$why$(env_probe_file env-kvm "device $dev
exists $([ -e "$dev" ] && echo yes || echo no)
readable $([ -r "$dev" ] && echo yes || echo no)
writable $([ -w "$dev" ] && echo yes || echo no)" "$ok")"
  # probe rows: kvm=ENV-KVM adb=ENV-ADB app=ENV-APP sshd=ENV-SSHD
# THE MAPPING IS WRITTEN DOWN SO A POPULATION CAN BE COUNTED WITHOUT GUESSING. A script that sources this file writes only
# the rows for the probes it invokes - caret_rows.sh calls `env_precondition kvm adb` and its ledger carries exactly
# ENV-KVM and ENV-ADB - so a reader that counts every row this file can write over-declares, and one that counts none of
# them under-declares by the number it invokes. row_population_check reads this line and the script's own invocation, and
# nothing is derived from the env_row calls below: a probe whose row becomes conditional would make a derivation quietly
# wrong, where this line can be read and checked against them in five seconds.
env_row ENV-KVM "the emulator is accelerated: /dev/kvm is usable" "$ok" "$why"
  [ "$ok" = 1 ]
}

env_adb() { # adb answers and the device says it finished booting
  local ok=0 why i tries="${ENV_ADB_TRIES:-30}" rc=0 last=""
  local -a adb; adb_argv adb
  if [ "${ENV_SIM:-}" = noadb ]; then
    why="adb hidden by ENV_SIM=noadb"
  else
    # THREE OUTCOMES, TOLD APART, because "never reported 1" covered all of them and named none: a command that could
    # not run, a shell that answered nothing, and a device that answered something other than 1. On 2026-12-26 a box read
    # `adb shell getprop sys.boot_completed` as 1 by hand while this probe ran 30 tries and then 90 and reported "adb
    # never reported sys.boot_completed=1" - a row about the device, over a fault in the probe. The read is kept whole
    # (its exit status, its output with the CR and the padding removed) so the reason is the answer rather than a guess.
    for i in $(seq 1 "$tries"); do
      out=$("${adb[@]}" shell getprop sys.boot_completed 2>"$OUT/env-adb.err"); rc=$?
      last=$(printf '%s' "${out:-}" | tr -d '\r' | tr -d '\n' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
      [ "$rc" = 0 ] && [ "$last" = 1 ] && { ok=1; break; }
      sleep 1
    done
    if [ "$ok" = 1 ]; then why="adb answered and the device reported sys.boot_completed=1"
    elif [ "$rc" != 0 ]; then why="adb could not be run for the boot read (exit $rc): $(head -1 "$OUT/env-adb.err" 2>/dev/null | cut -c1-120)"
    elif [ -z "$last" ]; then why="adb ran and the shell answered nothing for sys.boot_completed within ${tries}s, so the property never came back - not a device that is still booting"
    else why="adb ran and sys.boot_completed read '${last}' after ${tries}s: the device answered, and the answer is not 1"; fi
  fi
  why="$why$(env_probe_file env-adb "sys.boot_completed read within ${tries}s: $([ "$ok" = 1 ] && echo 1 || echo "${last:-<no output>} (adb exit $rc)")" "$ok")"
  env_row ENV-ADB "adb answers and the device has finished booting" "$ok" "$why"
  [ "$ok" = 1 ]
}

env_app() { # $1 package, $2 a command that prints the current screen's texts for a dump name
  local pkg="$1" probe="$2" ok=0 why i tries="${ENV_APP_TRIES:-30}"
  local -a adb; adb_argv adb
  if [ "${ENV_SIM:-}" = noapp ]; then
    why="the app was hidden by ENV_SIM=noapp"
  else
    "${adb[@]}" shell am force-stop "$pkg" >/dev/null 2>&1
    "${adb[@]}" shell am start -n "$pkg/.MainActivity" >/dev/null 2>&1
    for i in $(seq 1 "$tries"); do
      if $probe boot 2>/dev/null | grep -qE 'Ln [0-9]+, Col'; then ok=1; break; fi
      sleep 1
    done
    if [ "$ok" = 1 ]; then why="the app started and printed its status line within ${tries}s"
    else why="the app never printed 'Ln N, Col' within ${tries}s, so no row below could read the editor"; fi
  fi
  env_row ENV-APP "the app starts and prints its status line" "$ok" "$why"
  [ "$ok" = 1 ]
}

env_sshd() { # the rows that drive a host over ssh need THE FIXTURE's sshd, not any listener on 22
  # A LISTENER ON 22 IS NOT THE FIXTURE. A GitHub-hosted runner already runs its own sshd on port 22, so the old probe -
  # "something answered on 127.0.0.1:22" - read PASS on runs where the qa account the remote rows log in as did not exist
  # at all, and nine rows behind it failed with "user 'qa' not found". The row asserts the fixture itself: the account,
  # its .ssh directory, and sshd's effective config.
  #
  # THE LOG IS ONE WITNESS, NOT THE ONLY ONE. qa-multi.yml starts a second sshd with `-E /tmp/sshd.log`, but on a runner
  # whose own sshd already holds port 22 that start cannot bind and the log never records "Server listening" - so this
  # probe wrote MANUAL for a listener that was never going to exist, while the rows behind it ran fine over the runner's
  # sshd with the qa account and the key the script authorized (r11a_hunk_rows.sh does exactly that, and its rows passed
  # in the same run where r11a_newfile_rows.sh and r11a_partial_rows.sh reported this row MANUAL - run 50730698302,
  # jobs 156543851690 against 156543851686 and 156543851764). The fixture is proven by what the rows actually need: the
  # account exists, its .ssh exists, and the effective config authenticates it. The log still counts when it is there,
  # and the cell names which witness proved it, so a reader can see that the fixture sshd did not start rather than
  # having to guess.
  local ok=0 why listening=0 log=/tmp/sshd.log started=0 keyok=0
  if [ "${ENV_SIM:-}" = nosshd ]; then
    why="sshd hidden by ENV_SIM=nosshd"
  else
    (exec 3<>/dev/tcp/127.0.0.1/22) 2>/dev/null && listening=1
    { grep -q 'Server listening' "$log" 2>/dev/null || sudo -n grep -q 'Server listening' "$log" 2>/dev/null; } && started=1
    # WHAT THE ROWS NEED IS A KEY, NOT A PASSWORD, AND NO CONFIG FILE CAN PROVE EITHER. Every remote row here
    # authenticates with the app's key written into /home/qa/.ssh/authorized_keys (lib/sshkey.inc.sh), and no script in
    # the tree sends a password. The term this replaces read `sshd -T | grep '^passwordauthentication yes'`, which
    # reports the FIRST value sshd finds - and Ubuntu's sshd_config puts `Include /etc/ssh/sshd_config.d/*.conf` near the
    # top, so a drop-in saying `PasswordAuthentication no` beats the setup step's sed at the bottom of the file. Run
    # 50773545175 measured what that costs: job 156682114947 read "effective passwordauthentication 0" and the whole
    # partial lane went dark, while the same run's r11a_hunk_rows.sh job logged 'Accepted publickey for qa' over the same
    # fixture and ran its rows. A term that can be false while the rows work is not a precondition, it is a coin flip.
    # So the probe now logs in the way the rows do: a throwaway key, authorized for qa exactly as sshkey.inc.sh
    # authorizes the app's, a BatchMode login, and the key removed again - and it names "no ssh client here" rather than
    # guessing if the runner has none.
    if command -v ssh >/dev/null 2>&1 && command -v ssh-keygen >/dev/null 2>&1 \
       && [ "$listening" = 1 ] && id qa >/dev/null 2>&1 && [ -d /home/qa/.ssh ]; then
      local kd; kd=$(mktemp -d)
      if ssh-keygen -q -t ed25519 -N '' -f "$kd/id" >/dev/null 2>&1 \
         && sudo -u qa tee -a /home/qa/.ssh/authorized_keys < "$kd/id.pub" >/dev/null 2>&1 \
         && ssh -i "$kd/id" -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
              -o ConnectTimeout=10 qa@127.0.0.1 'id -un' 2>/dev/null | grep -qx qa; then
        keyok=1
      fi
      sudo -u qa sed -i "\|$(cut -d' ' -f2 "$kd/id.pub" 2>/dev/null)|d" /home/qa/.ssh/authorized_keys 2>/dev/null
      rm -rf "$kd"
    fi
    if [ "$listening" != 1 ]; then
      why="nothing answered on 127.0.0.1:22, so the remote rows below cannot reach the server"
    elif ! id qa >/dev/null 2>&1; then
      why="something answers on 127.0.0.1:22 but the qa account the remote rows log in as does not exist - that listener is the runner's own sshd, not the fixture"
    elif [ ! -d /home/qa/.ssh ]; then
      why="/home/qa/.ssh is missing, so the key the remote rows authorize cannot be written"
    elif ! command -v ssh >/dev/null 2>&1; then
      why="this runner has no ssh client, so the key channel every remote row uses cannot be proven from here"
    elif [ "$keyok" != 1 ]; then
      why="a throwaway key authorized for qa did not log in as qa on 127.0.0.1:22 - the channel every remote row uses; sshd's PasswordAuthentication is not consulted because no row in this tree sends a password"
    elif [ "$started" = 1 ]; then
      ok=1; why="the fixture answered: 'id qa' succeeded, /home/qa/.ssh exists, sshd's own log records its start and a throwaway key logged in as qa over the channel the rows use (127.0.0.1:22)"
    else
      ok=1; why="the fixture answered: 'id qa' succeeded, /home/qa/.ssh exists and a throwaway key logged in as qa over the channel the rows use (127.0.0.1:22); sshd's own log records no start, because the runner's own sshd holds port 22 and the second one cannot bind it - the account, its .ssh and the config are the witnesses here"
    fi
  fi
  why="$why$(env_probe_file env-sshd "listener on 22 $listening
id qa $([ "$(id qa >/dev/null 2>&1 && echo 1 || echo 0)" = 1 ] && echo ok || echo missing)
home qa ssh $([ -d /home/qa/.ssh ] && echo present || echo missing)
log $log $([ -e "$log" ] && echo "size $(wc -c < "$log" 2>/dev/null)" || echo absent)
log records a start $started
key login as qa $keyok" "$ok")"
  env_row ENV-SSHD "the fixture's own sshd answers on 127.0.0.1:22 (qa account, /home/qa/.ssh, sshd log and config)" "$ok" "$why"
  [ "$ok" = 1 ]
}

env_precondition() { # checks... : kvm adb app:<pkg>:<probe> sshd ; returns 1 if any row is not PASS
  local rc=0 c
  for c in "$@"; do
    case "$c" in
      kvm)  env_kvm  || rc=1 ;;
      adb)  env_adb  || rc=1 ;;
      sshd) env_sshd || rc=1 ;;
      app:*) local pkg="${c#app:}"; local probe="${pkg##*:}"; pkg="${pkg%%:*}"
             env_app "$pkg" "$probe" || rc=1 ;;
      *) echo "env_precondition: unknown check '$c'" >&2; rc=1 ;;
    esac
  done
  return $rc
}
