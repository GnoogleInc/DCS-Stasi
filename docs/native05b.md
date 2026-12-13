# Foundation 05b · Rayak parking

The 04a log showed a Rayak LAND event at 18:41:47, a native No parking place warning for C-130 at 18:41:51 and a missing handle at 18:41:53. No scripted retirement occurred. The two subsequent dispatch requests were rejected. Stasi had set aside stand 2 while fleet displays used 6, 12, 4 and 11. A geometric reserve does not guarantee DCS taxi allocation.

The pre-rebuild src/mission/campaign/suppliers.lua atStand function and 03g through 05a foundation.lua accepted a stopped aircraft within 65 m of a non-runway terminal. That separate weakness could permit a false receipt. The 05b builder retains the 05a native landing task, player protections and warehouse checks.

Before dispatch, temporarily clear only verified Stasi fleet displays one per safe poll using the existing retirement routine. Keep fleet quantities and remember stand preferences. Check for a clear large stand and reject dispatch if none is available. Suspend new displays during arrival and resume normal ramp allocation afterwards. Players and other traffic can still occupy stands. DCS makes the final choice.

Require Rayak landing, a stop outside the buffered runway rectangle and 20 seconds at the same aircraft stand within 12 m, with at most 2 m drift. Missing runway data prevents retirement. A missing post-landing handle gets 60 seconds to recover before review. This releases the debug flight slot without granting cargo. Paid orders in review still require reconciliation. Do not repeat an uncertain order. A confirmed crash remains a loss.

Run python rebuild/build05b.py from the repository root to reproduce the release. Tests simulate the four occupied display stands, rejection with no large stand, the observed landing sequence, a runway stop, interrupted parking, warehouse receipts and rehosting.

For live validation close DCS, pull main, run Start Stasi.cmd and use the new 05b Next host path. Check for an already restored flight before dispatch. Observe a single arrival through taxi and parking. Verify clearing display, arrival ramp clear, arrival stand and retirement entries in dcs.log. Check the fleet returns to the ramp. Save the log before restarting if a native parking warning recurs. Debug flights carry no inventory.
