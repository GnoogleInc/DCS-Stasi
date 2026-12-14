# Site scenery and grouped placement

The legacy zone_handler.lua tracked linked native statics and created communications
towers/ammunition depots via MIST on validated clear ground. The rebuild uses
native coalition.addStaticObject directly, without a MIST dependency. Model/shape
identifiers were checked against DCS World Schema structure records (FARP Tent,
Barracks 2, Container brown, Comms tower M, Oil derrick, Fuel tank, Repair workshop,
Small werehouse 1; all Fortifications). No optional mod-specific objects required.

Field sites use separate outpost, factory, oil and SAM scenery profiles. Compound
rotation and alternative locations are deterministic by site ID, with bounded
terrain, footprint, existing-object and nearby airfield clearance tests.
Defenders retain their original stable loss slots and use the compound when
possible, otherwise the previous placement fallback. Airbases retain native
infrastructure and original safe placement; no extra objects on runways.

Up to 12 nearby compounds, at most seven objects each, are dynamically loaded
within 30 km and removed after 90 seconds beyond 50 km. Native additions/removals
are serialized with the existing safe-tick mutation budget. Failed scenery never
blocks the garrison; individual failures are logged. Neutral country is preferred
where available. On the current mission, destroyed confirmed scenery stays
destroyed across dynamic unload/reload. Decorative scenery is not saved across
rehosts and is not tied to ownership, supply/income or capture prerequisites.
These are visual props, not additional military units. Native DCS placement
and model availability still require live testing.
