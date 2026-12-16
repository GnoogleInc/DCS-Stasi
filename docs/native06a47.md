# Foundation 06a47 — Aircraft response to detected game air defence

Red airborne aircraft (including transports) use the existing native controller
sensor adapter to recognize current identified SAM/air-defence contacts. A
currently visible identified contact may interrupt the assigned game duty even
when its location is unknown. Old, unidentified or ordinary ground reports do
not trigger interruption. The bounded aircraft scan runs every ten simulation
seconds, and the first observation makes the existing return check eligible
immediately. No unrestricted Blue unit lookup or range estimate is used.

An interrupted assignment temporarily enters a game cooldown, and the existing
native return controller is requested. A refusal or missing controller does
not mark a flight as returning. A successful return assignment is marked as
aborted, not a completed strike or delivery. The existing verified landing,
airframe identity, paid loadout and concurrency rules still apply. A delivery
aircraft can contribute sensor reports with its own recognized airframe ID.

The cooldown belongs to the interrupted game assignment (or off-site survey
reference), not an inferred position of the SAM. CAP selection, queued game
assignments, QRF, strike, survey and helicopter delivery respect the temporary
hold. Ground delivery alternatives remain available. Commander reports a
detected contact awaiting a return task and accepted avoidance return
separately. The cooldown is session-local.

This is a conservative game withdrawal rule, not a geometric SAM-avoidance
planner. DCS still flies the existing return route; it does not guarantee
separation from a threat, and an aircraft already returning is not repeatedly
retasked. Live test with a DCS-controlled aircraft and known native sensor
contact: verify the decision changes to detected/returning, that an ordinary
ground contact does not trigger it, and that the original assignment is
temporarily held. Native maneuver execution remains unverified offline.
