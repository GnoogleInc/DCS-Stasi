# Rayak native audit and site label update

The supplied audit contained 1,328 exact resource identifiers: 464 market, 544
renewable and 320 unmanaged. It showed 96 AGM-65D, 1,000 weapons.adapters.lau-88,
and 1,000 each of the two LAU-117 adapter IDs. This establishes stock at the
audit time, not successful aircraft rearm. AAQ-28, ALQ-184, numerous other pods,
gun containers and gunmounts were at zero; the old prefix rules missed them.

Use native wsType classifications for reusable hardware rather than relying
only on names. Gunmounts and sensor, ECM, gun, rack and countermeasure hardware
are renewable; exact adapter counterparts may also be serviced. Loaded missile
and rocket containers and takeoff boosters are not made free. Market keys
always take priority. This also permits audited hardware variants on other
installations when their native types match. A gunmount write may still be
rejected by DCS; the existing per-item error logging isolates that case.

Six additional reported nonzero-wsType airborne weapon identifiers are added
with provisional game prices and masses; no new opening stock. The remaining
unmanaged missile entries are mostly surface/naval missiles, and the seven
all-zero bomb type records are not promoted. The existing 478-entry saves
are accepted and missing entries start at zero. The actual DCS support mask
continues to govern ordering.

Red native F10 site labels are name-only; friendly/neutral labels retain kind.
Commander map labels already display site names. Internal identities unchanged.

Offline regression cases added. Live rearm and DCS placement remain unverified.
