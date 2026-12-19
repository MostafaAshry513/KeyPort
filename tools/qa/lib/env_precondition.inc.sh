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
  local ok=0 why i tries="${ENV_ADB_TRIES:-30}" adb="${ADB:-adb}"
  if [ "${ENV_SIM:-}" = noadb ]; then
    why="adb hidden by ENV_SIM=noadb"
  else
    for i in $(seq 1 "$tries"); do
      if "$adb" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r' | grep -q '^1$'; then ok=1; break; fi
      sleep 1
    done
    if [ "$ok" = 1 ]; then why="adb answered and the device reported sys.boot_completed=1"
    else why="adb never reported sys.boot_completed=1 within ${tries}s"; fi
  fi
  why="$why$(env_probe_file env-adb "sys.boot_completed read within ${tries}s: $([ "$ok" = 1 ] && echo 1 || echo never)" "$ok")"
  env_row ENV-ADB "adb answers and the device has finished booting" "$ok" "$why"
  [ "$ok" = 1 ]
}

env_app() { # $1 package, $2 a command that prints the current screen's texts for a dump name
  local pkg="$1" probe="$2" ok=0 why i tries="${ENV_APP_TRIES:-30}" adb="${ADB:-adb}"
  if [ "${ENV_SIM:-}" = noapp ]; then
    why="the app was hidden by ENV_SIM=noapp"
  else
    "$adb" shell am force-stop "$pkg" >/dev/null 2>&1
    "$adb" shell am start -n "$pkg/.MainActivity" >/dev/null 2>&1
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

env_sshd() { # the rows that drive the device over ssh need sshd listening
  local ok=0 why
  if [ "${ENV_SIM:-}" = nosshd ]; then
    why="sshd hidden by ENV_SIM=nosshd"
  elif (exec 3<>/dev/tcp/127.0.0.1/22) 2>/dev/null; then
    ok=1; why="sshd answered on 127.0.0.1:22"
  else
    why="nothing answered on 127.0.0.1:22, so the remote rows below cannot reach the server"
  fi
  env_row ENV-SSHD "sshd answers on 127.0.0.1:22" "$ok" "$why"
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
