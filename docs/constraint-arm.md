# Constraint arm: which ref produced which row

Disposable. Four classes exist only to answer one question and are deleted once it is answered.
Nothing shipped is touched: S8Test.kt is unchanged, and no main test is edited.

Harness: build.yml is BYTE-IDENTICAL to the instrument every arm in the factorial ran on
(138 lines, sha1 e9a7497e1ec847f5acd99f1b927061e8f2e1977c, first at 13d1409). Verified by cmp against
kp-pop-a, kp-pop-b, kp-pop-c, kp-captures, kp-marker2, kp-s7-alone and kp-full2: all identical. The only
difference between this branch and those is four test files.

| ref | population (scanner order) | subject | cell |
|---|---|---|---|
| kp-constraint-w | ChromeScreenshotTest, DiffViewEndFillTest, DiffViewWFindBarRootWidth800Test | flat component, wrapped | W |
| kp-constraint-y | ChromeScreenshotTest, DiffViewEndFillTest, DiffViewYPaletteRootBareTest | scroll component, bare | Y |
| kp-constraint-z | ChromeScreenshotTest, DiffViewEndFillTest, DiffViewZPaletteRootWidth800Test | scroll component, wrapped | Z |
| kp-constraint-x | ChromeScreenshotTest, DiffViewEndFillTest, DiffViewXSwitchTest | both, in one method | switch |
| kp-constraint-y-solo | DiffViewYPaletteRootBareTest only | scroll component, bare, no producers | Y0 |

Rows are keyed on CLASS NAME, never on method name: the two halves share a method name by construction and a
method-keyed table would merge them.

Readings, pre-registered:
- W green, Z green, Y red: the wrapper is the variable.
- W green, Y red, Z red: the component is the variable; the wrapper is not sufficient.
- W and Y both green: neither, and the pair's effect on a fresh class becomes the question.
- Y0 red: the palette cannot idle in this harness at all, and W/Y/Z/X with the pair are void. Report that, not the pair.
