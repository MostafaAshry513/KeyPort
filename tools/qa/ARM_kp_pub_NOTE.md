# kp-pub is an EXPERIMENT, not a candidate fix

Measured tree: ba72e4c (one commit above 5b2e2d8, plus the bisect instrument). This note is a later commit and
changes no code, so the run's result still belongs to ba72e4c.

kp-pub replaced DiffViewState's Compose state with plain @Volatile fields to isolate the background snapshot write.

DO NOT OFFER IT AS A FIX. The DiffView composable reads s.diff at :183 and :246, s.status at :177 and :185 and
s.top at :203. With plain fields the pane never recomposes, so a device build would sit on "Reading HEAD..."
forever. If this arm had gone green, the fix would be a snapshot-safe publish (withMutableSnapshot, or post to
main), never plain fields.

Result: RED (47630328428, 100 tests, 1 failure, S7Test.tappingATabSelectsIt). Compose snapshot writes are not the
producer.
