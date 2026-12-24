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
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [comma]=55 [period]=56 [slash]=76 [grave]=68 [tab]=61 [enter]=66 [esc]=111 [del]=67 [equals]=70 [minus]=69 [bsl]=73 [1]=8 [2]=9 [up]=19 [down]=20)

# keycode_of: the final key of a chord -> its keyevent code, or nothing (and a non-zero return) when this map cannot
# name it. Letters are KEYCODE_A..Z (29..54), function keys KEYCODE_F1..F12 (131..142), and the rest are spelled out.
keycode_of() { # final key of a chord -> the keyevent code, or nothing
  local k=$1 n
  case "$k" in
    [a-z]) printf '%s' $(( 29 + $(printf '%d' "'$k") - 97 )) ;;
    f[1-9]) n=${k#f}; printf '%s' $(( 131 + n - 1 )) ;;
    f1[0-2]) n=${k#f}; printf '%s' $(( 131 + n - 1 )) ;;
    tab) printf '61' ;;
    escape) printf '111' ;;
    space) printf '62' ;;
    end) printf '123' ;;   # KEYCODE_MOVE_END, the key a Ctrl+End chord sends
    enter) printf '66' ;;
    # THE FIVE THE FIRST MAP COULD NOT SEND, from the real table: ctrl+/ ctrl+` ctrl++ ctrl+- ctrl+, and the two arrows.
    # A chord this map cannot send is a refusal, and the generator's chord strings are KeyChord.toString()'s - ctrl+plus
    # arrives as ctrl++ and its final key is '+'.
    up) printf '19' ;;
    down) printf '20' ;;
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
    *) return 1 ;;
  esac
}
