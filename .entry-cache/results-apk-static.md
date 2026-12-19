| Step | Feature | Result | Evidence |
| --- | --- | --- | --- |
| APK-STATIC | apk_check.py on the exact APK (no device): 14 PASS, 0 FAIL (expect 0); the release-APK check DBG1 FAILS by itself when no release APK is given, it is not skipped; converter_tests.py --self-check: 0 FAIL row(s) (expect 0) | PASS | apk-check.txt, converter-check.txt |
apk-static: 1 rows

Tested build: product ae2c2203e918202b3bec9e413c9ec1cb58697238, build run 49926223227, harness 37200589d13a3928b0514bbddc899273573fd5f2, run 50458056024

Tested build: run 49926223227 (product ae2c2203e918202b3bec9e413c9ec1cb58697238)
