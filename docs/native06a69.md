# Foundation 06a69 — Commander map placement stability

Commander previously replaced the whole workspace during the two-second
state poll, losing focused controls or disturbing the inspector during
placement. It now defers full map redraws while an editor, selection draft,
pointer gesture or input is active; the latest host state is still received,
and unit markers, route overlays and command status update independently.
Verified order results refresh the draft when it is safe to do so.

Draft markers are above live objects, exact overlapping placements are
accepted in the draft, double-click zoom is suppressed while editing, and
explicit zoom retains inspector scroll. Escape ends the current placement
mode without deleting the draft. An actual campaign-session change clears
the prior campaign's draft; transient missing state does not.

The offline JS regression exercises the refresh and draft state paths.
A physical browser smoke test was unavailable in this execution environment.
