# Foundation 03a — inert display experiment

Run `Start Stasi.cmd` normally and host `releases/DCS_Stasi_Foundation_03a.miz`. The released mission is already built; one parking attempt runs automatically after ten simulation seconds.

## Evidence

The packaged archive was checked against the pinned Foundation 02 SHA256, member layout, unchanged compressed payloads and CRCs for changed members. Native DCS verification and execution of the Lua regression suite are not established by this packaging check.

## Live test

1. Start 03a in multiplayer. Wait for startup, then confirm ordinary seat entry and release still work.
2. Stay stationary at Rayak or in spectators. Wait for the automatic parking attempt.
3. Expect candidate and reserved stand IDs, BEFORE and AFTER addStaticObject, then PASS inert display and clearance. A SKIP is a safe refusal, not a pass. If DCS crashes, preserve the final log entries and return to 02.
4. Check the inert aircraft is physically separate from the original player stand. Repeat the original slot cycle. Send [STASI-03a] lines and any crash evidence.

Only one automatic attempt is permitted per mission. No automatic retry, destruction, or fleet debit. The two delivery reservations are diagnostic geometric placeholders, not enforced native ATC reservations, and the 28 m large radius does not certify C-17 clearance. Static display heading and placement are provisional. A failed postcheck is reported; end the diagnostic rather than trying native cleanup. Actual display ownership, dynamic-slot handoff, hot start, stock swapping and delivery reservations remain subsequent gates.

Commander continues reading the original 02 heartbeat; its count does not include the experimental display.
