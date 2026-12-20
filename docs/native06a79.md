# Foundation 06a79 — uninterrupted zone placement

Commander immediately previews and retains local corner edits instead of making
each click wait for a mission acknowledgement. The background sync sends the
latest layout for one zone at a time through the existing authenticated DCS
command bridge, coalescing changes made while a previous layout is in flight.
A successful acknowledgement advances that zone's revision without replacing
newer local edits. Pending outlines are amber; acknowledged outlines are cyan.
A conflicting DCS F10 edit or failed sync retains the local layout and offers
explicit retry or discard. New campaign sessions clear local drafts.

Use New zone or Add corners for consecutive placement, then Finish adding.
Visible corner markers are directly draggable without an editing mode; the
outline updates during the drag. Select a zone or zoom in to see its handles.
Equipment orders remain gated on an acknowledged zone geometry so purchases
cannot use stale native coordinates. Pending edits live in the current browser
tab, and their DCS outlines remain mission-session-local.

Offline browser-script queue tests cover rapid placements, coalescing, separate
zones, direct handles, and conflicting native revisions. Live DCS testing is
still needed.
