# Rearming investigation

The legacy warehouse manager restored native inventory by exact identifier and
skipped equal counts. The rebuild keeps finite market ammunition and renewable
utility stock separate. The previous utility classifier rejected all LAU-family
container/pod identifiers, even empty racks. Allow a conservative set of exact
bare rack names in those categories; never grant a loaded rack merely because
its name starts with LAU. Actual simulator identifiers remain to be verified.

The Rayak resource-map audit now reports native weapon identifiers, current
count, wsType and policy in batches after Campaign READY. The host writes
Saved Games/DCS/StasiDebug/WarehouseAudit.json only after receiving every
indexed row for the same mission session. This is read-only and does not
change paid ammunition. A null count is unreadable, not proof of zero stock.

Test single and triple loadouts at Rayak and compare inventory before spawning
and after rearm. If rearming fails, send the JSON plus dcs.log and the
airfield/aircraft used. FARPs currently do not receive paid ammunition through
the supply-point system, so FARP rearm is a separate feature gap. Native
multiplayer synchronization and rack availability still require live verification.
