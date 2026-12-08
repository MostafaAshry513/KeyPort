# The chrome budget, in dp, in one place. Two rows assert it - the matrix's terminal-open chrome and ux2's landscape
# chrome above the editor - and both used to write their own number, first as 22% of the height and then as 88dp.
# A percentage of the height measured the screen rather than the chrome: the same 84dp passed on land411 (22% of
# 1080px at density 420 = 90dp) and failed on land360 (22% of 720px at density 320 = 79dp). 88dp is current
# behaviour (84dp: an app bar plus a tab bar) plus headroom, so the rows guard a regression instead of asserting a
# design opinion.
#
# One definition, read by both: helper_defs_check catches a duplicated function but not a duplicated constant, so a
# second copy here could drift with nothing noticing. Same reason anr.inc.sh and row_population_check.py exist.
CHROME_BUDGET_DP=88
