# Foundation 06a61 — native layered Red garrisons

The opening enemy defence catalogue now feeds the generated native garrison
profiles. Every opening Red airbase has the modern long-, medium-, short-range
and gun air-defence game categories, 37 equipment/infantry slots in total.
Dedicated SAM locations have 29 slots with extra local air defence and early
warning equipment. Red outposts, oil sites and factories have 13, 14 and 17
slots respectively, including local air defence. Neutral fields remain neutral
and empty until the existing capture systems are used; captured-neutral teams
retain their existing paid infantry capture roster.

Each site is still one native ground group with stable unit identities.
The existing safe terrain/airfield placement code is used, with a slightly
larger bounded candidate search for larger garrisons. Native garrisons use
the Excellent game skill setting. Optional heavy armour models fall back to
an existing BMP model if unavailable; air-defence models are not silently
substituted. Current-release paid replacement and casualty ledgers remain
unchanged. Replacement units cost 20,000 each under the existing policy.

Larger defence sites have an earlier simulator streaming threshold. The
existing limit of 12 active groups is retained; distant verified groups can
be retired to make space for a nearby site. This is a game streaming budget,
not a weapons range or a guarantee that every long-range system is loaded at
once. When fog of war is disabled, the Commander map location inspector shows
saved Red defender inventory separately from the native contact census.

For performance and predictable slot accounting the production opening
rosters are fixed by site kind, rather than varying by runtime parking counts.
The previous size-class planner remains separate. Stock DCS model availability,
native battery operation, actual terrain/parking clearance and host performance
still require live testing; the offline checks do not establish those facts.
A fresh campaign is required; old saves are preserved.
