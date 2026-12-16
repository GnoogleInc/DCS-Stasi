# Foundation 06a57 — Commander game fire support

Use the existing supply market and Commander ground placement to deploy individual
Scud-B, M270, BM-21 and M109 game units. The prices are campaign balance values
(1200, 800, 400 and 300 supply points respectively), not real-world prices.
Each must be a dedicated single-unit group. Existing exact-location placement
and native model availability checks apply.

Select a live player-owned fire support unit, choose Set firing points, click
the game map, and add further points if desired. Assign game fire order sends a
finite native DCS task with one requested expenditure per point. It replaces
the previous native order. Cancel native order clears the task. The map shows
the last assigned game points; this is not confirmation of any shot or result.
The ordinary native ammo stock is used, without a new rearm loop or extra
per-shot economy. Orders are transient on rehost; launcher ownership persists.

The native game controller may reject or fail to execute individual tasks.
Actual firing and task sequencing require a live DCS test. Design reference:
https://wiki.hoggit.us/view/DCS_task_fireAtPoint (game scripting task).
