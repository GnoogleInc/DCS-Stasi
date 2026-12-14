# Player F10 radio cleanup

The current rebuild already has a persistent, native cargo system in
`rebuild/lua/supply_transport.lua`. The pre-rebuild reference,
`src/mission/legacy/ctld.lua` (initF10RadioMenu), also offers physical
crates, troop and vehicle loading, unpacking and FARP commands. It depends
on the legacy commander/depot stack and is not a drop-in for the rebuild.

Keep the current supply-point ledger and verified native cargo mass; do
not initialise the old library in parallel or create an alternate stock
ledger. Rename the transport-only group menu to CTLD - Stasi supplies
and offer HQ supply stock alongside existing load/unload/status controls.
Refresh the menu if the claimed aircraft or group changes. Construction
and capture still use F10 map markers.

Strip ten legacy coalition-wide radio entries (supplier/runway/landing
toggles, redundant manual save and raw fleet status) in the normal host
mission preparation pipeline. The authenticated Commander diagnostics,
autosave and host save controls remain. The immutable release template
and campaign persistence format are unchanged. The prepared-world
fingerprint includes the cleanup so stale mission copies are invalidated.

Native DCS radio menu display, cargo handling and multiplayer behaviour
still need live verification. This is not a full third-party CTLD port:
physical crates, sling loading and troop transport are not enabled.
