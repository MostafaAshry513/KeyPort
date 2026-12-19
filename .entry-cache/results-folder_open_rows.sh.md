Tested build: product ae2c2203e918202b3bec9e413c9ec1cb58697238, build run 49926223227, harness 872de3b3b9b3d9fa538e120a12300062dfaba629, run 50501753510

| Step | Feature | Result | Evidence |
| --- | --- | --- | --- |
| ENV-KVM | the emulator is accelerated: /dev/kvm is usable | PASS | /dev/kvm is present and writable by this user (env-kvm.txt) |
| ENV-ADB | adb answers and the device has finished booting | PASS | adb answered and the device reported sys.boot_completed=1 (env-adb.txt) |
| FO-OPEN | Ctrl+Shift+O opens the system tree picker and the folder chosen there becomes the project (sidebar 'kp_saf_split': 1; tree rows a.py: 1, b.py: 1; the parent's own kp_saf_parent.py in the tree: 0) | PASS | picker-open.xml picker-downloads.xml picker-downloads-1.xml picker-inside.xml picker-done.xml fo-open.xml fo-open.png |
| FO-FILE | the tree row for a.py opens it in the editor with the fixture's own bytes ('value = 1' node: 1; status 'Ln 1, Col 1') | PASS | fo-file.xml fo-file.png |
| FO-OPEN-CTL | the tree reader reads a row's own text: the folder's screen says yes, the parent's says no, and a longer string that carries the name says no | PASS | three literal screens read by lib/text_attrs.inc.sh, the same reader the two rows above use: ctl-folder.xml -> 1, ctl-parent.xml -> 0, ctl-substr.xml -> 0 |
