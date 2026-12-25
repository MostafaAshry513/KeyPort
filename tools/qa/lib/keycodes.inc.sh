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
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [comma]=55 [period]=56 [slash]=76 [grave]=68 [tab]=61 [enter]=66 [esc]=111 [del]=67 [back]=4 [equals]=70 [minus]=69 [bsl]=73 [0]=7 [1]=8 [2]=9 [3]=10 [4]=11 [5]=12 [6]=13 [7]=14 [8]=15 [9]=16 [up]=19 [down]=20)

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
    up) printf '19' ;;
    down) printf '20' ;;
    # THE CARET-MOVEMENT KEYS, because two rows drive the caret with them and spelled the numbers themselves:
    # lsp_typedef_rows.sh and lsp_highlight_rows.sh wrote K[home]=122, K[right]=22, K[left]=21 beside this map. A name
    # this map cannot answer is a refusal, so the names go in the map rather than beside it.
    home) printf '122' ;;   # KEYCODE_MOVE_HOME, the line start - NOT KEYCODE_HOME (3), which leaves the app
    left) printf '21' ;;
    right) printf '22' ;;
    slash) printf '76' ;;
    grave|backtick) printf '68' ;;
    minus) printf '69' ;;
    comma) printf '55' ;;
    plus) printf '81' ;;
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
