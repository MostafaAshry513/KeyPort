| Step | Feature | Result | Evidence |
| --- | --- | --- | --- |
Tested build: product ae2c2203e918202b3bec9e413c9ec1cb58697238, build run 49926223227, harness 30722b045a2d6c11c61366d44d4b9b06f7d7f0d1, run 50322173433


geometry start: Physical size: 1080x2400 | Physical density: 420 | rotation=0 | accelerometer_rotation=0
| PALRAIL-CTRL | control: rail Settings, tap derived from the dump (target 60,932, layout width 121, exposed 121; rail Settings at 0,848 of a 2400px tall window; 2 Settings node(s) in the dump, 1 of them in the rail column; keyboard put down first: yes) opens the panel (Close settings nodes 1, expect 1+), Esc closes it (0, expect 0), typed 'zq' lands in the editor (Col 2 -> 4, expect +2) | PASS | palrail-ctrl-settings.png c1.xml c2.xml |
| PALRAIL-ESC | palette open (yes, expect yes), rail Settings target layout width 21 px, exposed past the palette 21 px (both recorded, tapped at 10,932, the middle of the exposed strip) -> tap reaches the rail and opens Settings (nodes 1, expect 1+) and the palette is gone (palette present no, expect no) -> Esc: Settings closed (0, expect 0), palette still gone (no, expect no) -> typed 'yy' lands in the editor (Col 5 -> 7, expect +2; palette after typing: no, expect no); IME after: yes (recorded) | PASS | palrail-palette-open2.png palrail-after-rail2.png palrail-after-esc2.png r1.xml r2.xml |
| PALRAIL-IME411 | with the keyboard up and no overlay, all 6 rail items are drawn at a 1429px window (items: Files@32,139,Search@20,296,Git@43,453,Run@38,610,Devices@16,767,Settings@12,930), so nothing is hidden behind the keyboard at this geometry | PASS | im0.xml im1.xml |

Tested build: run 49926223227 (product ae2c2203e918202b3bec9e413c9ec1cb58697238)
