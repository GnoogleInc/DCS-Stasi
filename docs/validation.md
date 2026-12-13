# Offline validation | 13 December 2026

- The historical inventory covers 0.28b, 0.29, 0.30, 0.31x and G/H. Four additional build fingerprints are in sampled.json. The historical review covers 15 mission sessions.
- All 26 uncompressed MIZ entries in the rebuilt 031x package matched tests/parity.json from the supplied bugfix. Two builds in the same environment yielded the same package hash. A compression change can change the outer hash.
- All 18 Python test programs passed their enabled checks under Linux and Lua 5.4. The optional Chromium test was skipped because the local launcher points to an absent binary. The Node dashboard test used simulated fetch and DOM objects. Campaign defaults matched.
- Foundation 01 changed only the two Lua resources. The simulated run executed 240 callbacks at 15-second intervals, checked the F10 status and exercised exclusive checkout, stale revisions, replay and return. These tests use mocks. They do not simulate a full hour in DCS.
- The evidence test rejected incomplete and corrupt chunks, separated two missions in one log and rejected a bare log-close marker as evidence of clean exit.
- Windows launcher, DCS Lua runtime, multiplayer lifecycle and save restoration remain unverified for the new builds. The legacy crash is unresolved.

Release SHA-256 values are in releases/SHA256SUMS.
