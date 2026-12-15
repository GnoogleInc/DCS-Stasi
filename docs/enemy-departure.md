# Native enemy aircraft departure and landing recovery

For DCS game AI only. Verified Red-owned home airfield required. Choose
parking and native taxi first; if unavailable, use a clear runway;
if unavailable, create a real airborne aircraft above that airfield.
Fixed-wing combat, UAV and Mi-8 transport use the same departure planner.
Native payload verification and simultaneous sortie caps remain unchanged.
A confirmed stationary aircraft blocked before takeoff for 180 seconds
can be retired and retried at the next departure mode. A new sortie
requests its own paid stores, with no refund or reuse of uncertain stores.
When addGroup returns a group but both native identities remain absent
for at least 20 seconds across at least three verification polls, with no
observed birth or loss, the 40-second verification deadline advances
parking to runway or runway to airborne. No automatic retry after the
airborne attempt. Partial identity, observed birth followed by disappearance,
or uncertain addGroup return still holds with diagnostics. A positively
identified pending loss is recorded as lost, not retried. Reattempts use
new paid loadouts under the existing accounting rules.
On return, native landing and taxi remain in control; after stationary
home touchdown, retire after 15 seconds when native LAND is confirmed,
otherwise after 30 seconds at home. Never despawn while rolling.
Retirement requires verified disappearance over multiple ticks; an
uncertain retirement is held. Departure preference resets after recovery.
No automatic relocation to a different airfield. All timings simulation
seconds. Test the actual DCS runway and airborne behavior before relying
on it; native APIs and traffic can still refuse a departure.
