#!/usr/bin/env bash
# keycodes.inc.sh - the one keycode map, and the chord reader over it.
#
# WHY THIS IS A LIBRARY AND NOT A LINE IN EACH SCRIPT. Twelve scripts carried the same 34-entry associative array,
# copied by hand, and one more script read `$K` without ever declaring it: `keycombination $CTRL ${K[p]}` sent an empty
# key, so the row pressed nothing and looked like it had measured 52 chords. unassigned_reads_check caught it before a
# push, which is the only reason it is a library now instead of a device run that measured nothing. A map that lives in
# one place can be empty in exactly one place, and the script that uses it can assert it is not.
#
# THE NUMBERS ARE ANDROID'S KeyEvent codes. A chord's FINAL key is one of these; the modifiers are named separately
# (ctrl 113, shift 59, alt 57) because `input keycombination` takes them as arguments, not as parts of the code.
# THE FOUR NAMES ANDROID GIVES THE ARROWS ARE IN THE MAP, because they are the names a person writes. `dpad_right` stopped a
# device leg three rows into landing_rows.sh with "has no keycode for 'dpad_right'" while `right` sat in this same map: the
# row wrote KEYCODE_DPAD_RIGHT's own name, the map knew only the abbreviation, and the leg stopped. The abbreviation stays
# and the Android name joins it - a map that answers both cannot refuse the spelling the platform prints.
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [comma]=55 [period]=56 [slash]=76 [grave]=68 [tab]=61 [enter]=66 [esc]=111 [del]=67 [back]=4 [equals]=70 [minus]=69 [bsl]=73 [0]=7 [1]=8 [2]=9 [end]=123 [home]=122 [left]=21 [right]=22 [rb]=72 [rbracket]=72 [lbracket]=71 [fdel]=112 [pagedown]=93 [space]=62 [3]=10 [4]=11 [5]=12 [6]=13 [7]=14 [8]=15 [9]=16 [up]=19 [down]=20 [dpad_up]=19 [dpad_down]=20 [dpad_left]=21 [dpad_right]=22)

# keycode_of: the final key of a chord -> its keyevent code, or nothing (and a non-zero return) when this map cannot
# name it. Letters are KEYCODE_A..Z (29..54), function keys KEYCODE_F1..F12 (131..142), and the rest are spelled out.
keycode_of() { # final key of a chord -> the keyevent code, or nothing
  local k=$1 n
  case "$k" in
    [a-z]) printf '%s' $(( 29 + $(printf '%d' "'$k") - 97 )) ;;
    # THE DIGITS, because two populations already send Ctrl+1 and Ctrl+2 and they spell it differently: 21 calls in
    # split_rows and 6 in caret_rows pass the map key `1`, which K below answers with 8, and the thirteen files that took
    # a raw code passed 8 itself. Adding the digit here aligns the two spellings instead of merging them - K[1]=8 and
    # keycode_of 1=8 are the same statement, and a call site that says `ctrl 1` means KEYCODE_1 either way. The digit
    # calls were not converted and did not need to be.
    [0-9]) printf '%s' $(( 7 + k )) ;;
    f[1-9]) n=${k#f}; printf '%s' $(( 131 + n - 1 )) ;;
    f1[0-2]) n=${k#f}; printf '%s' $(( 131 + n - 1 )) ;;
    tab) printf '61' ;;
    escape|esc) printf '111' ;;   # both spellings: the rows press Escape with `key esc` and the chords name it escape
    space) printf '62' ;;
    end) printf '123' ;;   # KEYCODE_MOVE_END, the key a Ctrl+End chord sends
    enter) printf '66' ;;
    # THE FIVE THE FIRST MAP COULD NOT SEND, from the real table: ctrl+/ ctrl+` ctrl++ ctrl+- ctrl+, and the two arrows.
    # A chord this map cannot send is a refusal, and the generator's chord strings are KeyChord.toString()'s - ctrl+plus
    # arrives as ctrl++ and its final key is '+'.
    shift) printf '59' ;;   # KEYCODE_SHIFT_LEFT, the modifier a chord is written with
    ctrl) printf '113' ;;   # KEYCODE_CTRL_LEFT, the other one
    up) printf '19' ;;
    down) printf '20' ;;
    # THE THREE THE ARROWS LEGS PRESS AND THE MAP NEVER NAMED. Measured on the tip: keycode_of right, keycode_of left and
    # keycode_of home each exited 1 and printed nothing, while ten call sites press them through a bare
    # `"$(keycode_of right)"` that discards both the status and the emptiness. The word became empty, adb received
    # `shell input keyevent ""`, adb exited 255 and the leg refused before any cell ran. KEYCODE_DPAD_LEFT 21,
    # KEYCODE_DPAD_RIGHT 22, KEYCODE_MOVE_HOME 122 from the platform table, the same table up and down came from.
    left) printf '21' ;;
    right) printf '22' ;;
    home) printf '122' ;;
    # THREE NAMES THE PRIVATE COPIES IN ROW SCRIPTS ALREADY USE AND THE LIBRARY NEVER LEARNED, so a file that
    # sources this library instead of carrying its own map would send nothing for them. The numbers are the copies'
    # own, and each carries its Android constant because a bare digit is a claim nobody can check.
    fdel) printf '112' ;;      # KEYCODE_FORWARD_DEL
    pagedown) printf '93' ;;   # KEYCODE_PAGE_DOWN
    rb) printf '72' ;;         # KEYCODE_RIGHT_BRACKET
    lbracket) printf '71' ;;   # KEYCODE_LEFT_BRACKET
    rbracket) printf '72' ;;   # KEYCODE_RIGHT_BRACKET, the same key as rb under the name run_f01_f22.sh uses
    slash) printf '76' ;;
    grave|backtick) printf '68' ;;
    minus) printf '69' ;;
    comma) printf '55' ;;
    plus) printf '81' ;;
    # THE KEY A CHORD ENDS WITH WHEN IT IS SPELLED THE WAY THE APP SPELLS IT. KeyChord.toString() renders the backslash
    # key as a single \, so ctrl+backslash reaches the table - and this row - as `ctrl+\`, and the map answered every
    # name for that key except the one the app prints: [bsl] is in K, `backslash` is in K, and `\` was in neither. A
    # chord this map cannot send is a refusal, and it would have refused the whole leg for two bindings that work.
    '\') printf '73' ;;   # KEYCODE_BACKSLASH
    # THE KEY A CHORD ENDS WITH WHEN IT IS SPELLED THE WAY THE APP SPELLS IT. KeyChord.toString() prints the right
    # bracket as `]`, so the select-enclosing-brackets chord reaches the table - and this row - as `ctrl+alt+]`. The map
    # answered `rb` and `rbracket` and not the character the table prints, and a chord this map cannot send is a
    # refusal: it would have refused the whole leg for a binding that works.
    ']') printf '72' ;;   # KEYCODE_RIGHT_BRACKET
    '+') printf '81' ;;
    '-') printf '69' ;;
    ',') printf '55' ;;
    '/') printf '76' ;;
    '`') printf '68' ;;
    *)
      # THE MAP IS THE DATA AND THIS CASE IS THE LOGIC, so a name that is in the map is a name this function answers.
      # Before this, `key esc` failed while K[esc]=111 sat in the same file: the case knew `escape`, the map knew `esc`,
      # and a leg that pressed Escape aborted with "keycode_of knows 49 names and none is that" while one of those names
      # was exactly what it asked for. A second table beside this one has now cost four legs, so the map answers first
      # and the case only computes what a table cannot hold.
      if [ -n "${K[$k]:-}" ]; then printf '%s' "${K[$k]}"; return 0; fi
      return 1 ;;
  esac
}

# keycode_checked <name> - the checked spelling of keycode_of, for call sites that build an argv word directly.
# `adb_input "right" input keyevent "$(keycode_of right)"` discards the resolver's exit status and its emptiness, so an
# unknown name reaches adb as an empty word and adb refuses the whole call; that is a harness fault reported as adb's.
# keycode_checked refuses here instead, with the name in the sentence, and never lets an empty word out.
# _keycode_names - every name this map answers, one per line. Both halves are read: the case's own arms and the map's
# keys, so a name added to either one is a name the refusal can name back.
_keycode_names() {
  # QUOTED, BECAUSE THESE ARE NAMES AND NOT CALLS. helper_defs_check reads a bare word followed by an argument as a call to a
  # helper, and an unquoted list of names is exactly that shape: it read `grave` here as a call to a function nothing defines.
  # The quotes say what the line means - a list of the names the map answers - instead of adding the list to a baseline.
  { printf '%s\n' 'left' 'right' 'up' 'down' 'home' 'escape' 'esc' 'space' 'enter' 'end' 'tab' 'fdel' 'pagedown' 'rb' \
      'lbracket' 'rbracket' 'slash' 'grave' 'backtick' 'minus' 'comma' 'plus';
    printf '%s\n' ']' '+' '-' ',' '/' '`' '\';
    printf '%s\n' "${!K[@]}"; } | sort -u
}

_lev() { # <a> <b> -> the edit distance between them, as a number
  local a=$1 b=$2 i j cost m d1 d2 d3 la=${#1} lb=${#2}
  local -a prev cur
  for ((j=0; j<=lb; j++)); do prev[j]=$j; done
  for ((i=1; i<=la; i++)); do
    cur[0]=$i
    for ((j=1; j<=lb; j++)); do
      cost=1; [ "${a:i-1:1}" = "${b:j-1:1}" ] && cost=0
      d1=$((prev[j] + 1)); d2=$((cur[j-1] + 1)); d3=$((prev[j-1] + cost))
      m=$d1; [ "$d2" -lt "$m" ] && m=$d2; [ "$d3" -lt "$m" ] && m=$d3
      cur[j]=$m
    done
    prev=("${cur[@]}")
  done
  printf '%s' "${prev[lb]}"
}

_keycode_suggestion() { # an unknown name -> the closest name this map answers, or nothing
  local k=$1 stripped cand d best="" bestd=99
  # A PREFIX IS THE COMMONEST WAY TO SPELL A KEY WE ALREADY KNOW - dpad_right, key_esc, keycode_home. Strip the prefix the
  # platform puts in front and ask again before measuring any distance.
  stripped=$(printf '%s' "$k" | sed -E 's/^(dpad|keycode|key)[_-]//')
  if [ "$stripped" != "$k" ] && keycode_of "$stripped" >/dev/null 2>&1; then printf '%s' "$stripped"; return 0; fi
  while IFS= read -r cand; do
    [ -n "$cand" ] || continue
    d=$(_lev "$k" "$cand")
    if [ "$d" -lt "$bestd" ]; then bestd=$d; best=$cand; fi
  done <<< "$(_keycode_names)"
  # A SUGGESTION THAT IS NOT CLOSE IS NOISE. Two edits is a typo; five is a different word, and naming it would teach a
  # reader to trust a guess.
  [ "$bestd" -le 2 ] && printf '%s' "$best"
  return 0
}

keycode_checked() {
  local c sug
  # A REFUSAL THAT SAYS ONLY "NO" MAKES THE READER SEARCH. dpad_right stopped a device leg three rows in while `right` sat
  # in the same map: the name was one line away and the sentence did not say so. The suggestion closes the gap in a second
  # instead of in a run, and the two sentences differ so a reader knows whether there is a candidate at all.
  if ! c=$(keycode_of "$1"); then
    sug=$(_keycode_suggestion "$1")
    if [ -n "$sug" ]; then
      echo "harness: keycode_checked has no keycode for '$1' - the map in lib/keycodes.inc.sh answers ${#K[@]} names and none of them is that; did you mean '$sug'? an empty keycode is a word that presses nothing, not a key that did nothing" >&2
    else
      echo "harness: keycode_checked has no keycode for '$1' - the map in lib/keycodes.inc.sh answers ${#K[@]} names and none of them is that, and no name in it is within two edits; an empty keycode is a word that presses nothing, not a key that did nothing" >&2
    fi
    exit 2
  fi
  printf '%s' "$c"
}
