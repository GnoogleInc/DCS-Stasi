# Foundation 06a2 — faster native supplier arrivals

Scope: DCS simulation only. Keep the existing offshore origin, terrain clearance, AI protection, native landing, three-transport limit, guaranteed cargo and independent release saves. Do not apply the faster transit profile to purchased airframes.

- Supplier/debug transports request 95% of the DCS model descriptor's speedMax, or the prior 155 m/s setting when missing. The initial route point locks speed, not ETA. Native landing still uses the existing requested landing speed and DCS AI manages the descent/circuit.
- Direct Land is the default for cargo, not LandReFuAr; the old cargo round trip is available through an F10 switch. Compact approach remains optional and disabled by default. No forced touchdown, teleports, controller calls or instant runway removal.
- Direct suppliers retire after verified stationary arrival with a shorter parking dwell. A blocked runway stop still has a prolonged fallback dwell and clearance/identity checks. Cargo guarantees and restart behaviour are unchanged.
- Log spawn profile, first touchdown elapsed time, observed maximum transit speed, airborne-after-touchdown observations and ground handoff timing.
- Reference: src/mission/campaign/suppliers.lua uses both native Land (diagnostic) and LandReFuAr (normal round trip), with delayed observation. Retain that conservative native integration rather than inventing an unsupported descent command. 06a1 standard routing remains the fallback baseline.

Verification: archive member and SHA checks plus static source checks. Regression assertions added to tests/aircraft05g.lua; actual Lua execution and live simulator timing remain outstanding. No measured claim that this is the fastest possible AI route.
