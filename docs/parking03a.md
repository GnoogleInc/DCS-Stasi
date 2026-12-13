# Foundation 03a — inert display experiment

Run `Start Stasi.cmd --parking-test` from the checkout. Host `dist/DCS_Stasi_Foundation_03a.miz`. The builder checks the pinned 02 hash and preserves its slot, runtime and mission geometry; the parking experiment is appended to its script. No automatic spawn at startup.

## Evidence

The exact committed rebuild/parking.lua and tests/parking.lua blobs were executed locally using Lua 5.4; all assertions passed. Blob SHA-256 values matched the repository. This verifies pure geometry, compatible stand selection, reservation separation, occupied/blocked stands and failure when no candidate exists. This is not a DCS Lua 5.1 or native mission test. The binary source mission was unavailable in the execution environment, so the generated MIZ and native APIs remain unverified.

## Live test

1. Start 03a in multiplayer. Confirm ordinary 02 seat entry and release work before invoking the test.
2. Stay stationary at Rayak or in spectators. Use F10 > Stasi 03a | Test one inert parked display.
3. Expect candidate and reserved stand IDs, BEFORE and AFTER addStaticObject, then PASS inert display and clearance. A SKIP is a safe refusal, not a pass. If DCS crashes, preserve the final log entries and return to 02.
4. Check the inert aircraft is physically separate from the original player stand. Repeat the original slot cycle. Send [STASI-03a] lines and any crash evidence.

Only one manual attempt is permitted per mission. No automatic retry, destruction, or fleet debit. The two delivery reservations are diagnostic geometric placeholders, not enforced native ATC reservations, and the 28 m large radius does not certify C-17 clearance. Static display heading and placement are provisional. A failed postcheck is reported; end the diagnostic rather than trying native cleanup. Actual display ownership, dynamic-slot handoff, hot start, stock swapping and delivery reservations remain subsequent gates.

Commander continues reading the original 02 heartbeat; its count does not include the experimental display.
