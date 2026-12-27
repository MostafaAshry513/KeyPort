# cell(): evidence text for a results.md table cell.
# A literal | inside evidence splits the cell, so a row that carries one is invisible to a strict reader that
# counts cells or stops at the first short row. diff_frames.sh's DFIT joined the three font scales with pipes and
# came out 8 cells against 6 for every other row, and DLAND came out 10; preview_rows.sh's PV16 wrote
# "(top 0|Head Small Title)". This is the one definition both scripts source, so they cannot drift apart.
cell() { printf '%s' "$1" | tr '|' '/'; }
