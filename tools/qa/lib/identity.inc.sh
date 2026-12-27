# THE ONE PLACE THE COMMIT IDENTITY LIVES. Every push goes through push.sh, every push runs commit_identity_check.py,
# and both read this file, so a commit cannot inherit whatever identity the sandbox happens to have and still leave.
#
# WHY IT EXISTS. The rule is in memory since 2026-11-29, in exact words, including that the author name is "Mostafa Ashry"
# and the address is this noreply rather than mostafaashry115@gmail.com (a second account). The record was never the
# problem: nothing enforced it at push time, and on 2026-12-20 an audit found 130 of 2426 commits on main carrying
# another author or committer - integrator@local, fix-owner@keyport.invalid, agent@instinct.com, mostafa@keyport.local,
# QA harness, and four commits by "MustafaAshry513", the misspelling. A rule that is only written down is a rule that
# gets broken silently. This file plus the check is what makes it true.
IDENTITY_NAME='Mostafa Ashry'
IDENTITY_EMAIL='MostafaAshry513@users.noreply.github.com'
