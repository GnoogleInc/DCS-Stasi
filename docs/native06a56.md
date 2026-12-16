# Foundation 06a56 — live game helicopter charter routes

Commander shows the active helicopter capture charters, their current game
position, calculated route, and fixed landing destination. The initial route
uses straight segments and sampled native game terrain heights. The map shows
the remaining plan in cyan and unsent waypoint edits in gold.

Select an active charter, edit, add or move intermediate points on the map,
remove unnecessary points, then apply. The native controller receives a new
route starting at the live helicopter position; the landing task is preserved.
Edits cost nothing and do not spawn a replacement. The route version and
estimated next waypoint prevent an old draft overwriting a changed flight.
Progress is estimated from proximity, not confirmed by DCS waypoint events.
Terrain sampling is approximate and not a guarantee of obstacle clearance.
No threat optimisation is included in this charter planner.

The current game transport lifecycle and four-infantry arrival remain unchanged.
Routes are transient live session data. Each release starts a fresh campaign.
Offline tests cover the route wire, game route generation and release packaging;
live DCS flight and landing still need owner testing.
