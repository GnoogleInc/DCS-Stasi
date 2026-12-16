# Foundation 06a46 — Verified game operation evaluation

Completed native sorties now retain separate counters for recovery, loss,
uncertain hold, abort, positive contacts, assessed game milestones and verified
game milestones.

- CAP/QRF: a verified native aircraft reaches the assigned game station.
- UAV: a native controller returns a valid observation list at the actual
  assigned game survey point (an empty list is not a positive contact).
- Transport: a native upgrade receipt is applied, or the purchased ground
  team is separately verified. Arrival alone and ambiguous creation do not
  earn a delivery milestone.
- Strike: combat effect is not established from return or contact, so no
  milestone is assessed. Aircraft reassignment follows the existing final-duty
  accounting; it does not count as two completed sorties.

Counters extend the existing optional receipt vector from five to seven.
Legacy counters remain readable and their milestones remain unassessed.
Session-specific cumulative deltas are validated, rejecting duplicate and
regressing counts or unsupported milestone increments. An aircraft can
complete its game milestone and subsequently be lost; these are intentionally
distinct metrics. Completed surveyed sites temporarily yield routine survey
priority to other locations in the same session.

A bounded, smoothed milestone shortfall term affects the existing airframe
model purchase score; it is not a permanent blacklist or machine learning.
Purchase budget, fleet size and simulator concurrency remain unchanged.

Paid ground operations record resolution on the observing checkpoint. A
repeated result cannot refresh the retry clock, while a later independently
verified capture can supersede an inconclusive result. Recent failure penalties,
retry cooldown and recovery posture use resolution time (legacy rows fall back
to deployment/purchase time). Commander reports aggregate results and the
recorded resolution clock.

Live check: compare native survey at the requested game point, unsuccessful
return, and confirmed or ambiguous delivery; ensure each completed sortie is
counted once after saving, re-read the same checkpoint and rehost. Verify
inconclusive ground results decay from their resolution time. Native controller
behavior and actual DCS flight outcomes remain untested offline.
