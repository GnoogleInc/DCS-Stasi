# Foundation 06a3 — terrain-planned simulated supplier arrivals

Replaces the 06a2 speed-lock experiment for AI suppliers with a four-waypoint route. Use native DCS runway geometry and wind vector to estimate the landing direction, with the native runway direction as calm-wind default. Sample the simulated terrain along the route and calculate waypoint elevations backwards. Spawn at the highest planned altitude, level transit, descending approach, native Land. The ordinary route points have explicit speed and altitude; final landing stays native and DCS may override the predicted runway, descent or flight path. Retain the earlier direct fallback if terrain/runway data is invalid. Purchased aircraft keep their prior conservative route; cargo guarantee, cosmetic flares, previous round-trip option and no fresh controller calls remain unchanged.

References: legacy src/mission/campaign/suppliers.lua, which creates native Land/LandReFuAr routes and avoids new controller access; DCS getRunways/getWind documentation (Hoggit) and MOOSE GetRunwayIntoWind. Use DCS geometry rather than hard-coded runway headings. The sampled corridor is not a guarantee of safe native AI flight.

Verification: source/archive identity and other member checks; added mocked Lua assertions for wind reversal, terrain ceiling and route shape. Live simulator validation and Lua execution outstanding.
