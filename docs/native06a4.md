# Foundation 06a4 — supplier transit speed and catalogue

Restore the 06a2 request of 95% of the DCS model's declared speedMax for supplier transport transit, while preserving the terrain-planned four-point inbound route introduced in 06a3. The ordinary transit waypoint locks that speed, approach and landing retain their separate speed settings, and purchased fleet aircraft retain the previous profile. Remove IL-78M from the supplier choices in Commander, host debug validation and Lua dispatch validation; retain the IL-76MD cargo transport. The IL-78M reference model remains in the general aircraft reference database, unpriced and unavailable for dispatch.

Reference: legacy src/mission/campaign/suppliers.lua uses a fixed transit speed and native landing, and does not access a fresh controller. Continue to use spawn-route instructions rather than new controller calls. No livery changes in this release: exact installed livery IDs have not been verified, and custom texture distribution is a separate decision.

Verification: archive identity and static checks; updated mocked Lua assertions. Live DCS and Lua test execution remain outstanding. DCS can override speed and altitude.
