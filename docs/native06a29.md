# Foundation 06a29 — normal paired arrivals

Special landing test controls, cosmetic supplier spawn and simulated receipt buttons are removed from Commander. The host no longer accepts landing test commands, and normal airfield controls remain available. Offline diagnostic fixture helpers are retained for development regression coverage.

Paid and free Market cargo orders now acknowledge queue acceptance immediately, like purchased airframes. Matching cargo carrier orders or matching purchased transport models accepted within 30 simulation seconds form native groups of two, with wider offshore spacing. Compatible fighters retain groups of up to four. Actual grouped routes set native landing option 36 to paired mode (1); singles retain straight-in (0). Orders retain individual manifests, receipt IDs, aircraft identities, touchdown observations and retirement. No mixing cargo and aircraft purchases in one formation. Cargo guarantee still applies if transport fails. The Orders ferry-flight column reports group size for cargo as well. Native ATC may still sequence aircraft; paired mode is a request, not forced simultaneous landings. Once dispatched, an airborne group cannot safely merge with another.

To test: start through launcher after restart, select IL-76MD as cargo carrier, send a small basket, wait for queued acknowledgement, refill and submit a second within 30 simulation seconds. Or select IL-76MD in aircraft delivery and choose quantity 2 if available. Use free Debug Market if desired. No artificial test flights are needed.

Source/packaging checks and new offline fixture assertions; actual DCS landing and full regression execution remain unverified.
