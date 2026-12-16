# hotexit_verdict.inc.sh - the F20-HOTEXIT-TAB verdict, one definition for the two scripts that ask it.
#
# WHY THIS IS A LIB AND NOT TWO COPIES. run_f01_f22.sh wrote the row and never defined its verdict; the function lived only in
# rotate_rows.sh, so in run 49792927337 the command substitution expanded to nothing and the row's four-argument call became a
# three-argument one: `res` read the evidence string as the ok flag and wrote FAIL with an EMPTY evidence cell, and the control
# beside it failed too because `[ "$(f20tab_hotexit_ok 0)" = 0 ]` was testing the empty string. A verdict that only exists in
# another script is not a verdict, and a second copy would be a second definition of the same name.
#
# The verdict itself is the one rotate_rows.sh has always used: a restart that shows at least one node holding the text is a
# pass, and zero nodes - or no reading at all - is not.
f20tab_hotexit_ok() { [ "${1:-0}" -ge 1 ] && echo 1 || echo 0; }   # $1 nodes holding the text after the restart
