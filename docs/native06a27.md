# Foundation 06a27 — native aircraft warehouse isolation

The inherited warehouses member contains F-14BU records with initialAmount=100 despite zero campaign-owned F-14BUs. Prior runtime publication touched only known fleet types, leaving unowned aircraft visible to clients. Host preparation now zeroes every aircraft entry, disables unlimited aircraft stock, and preserves unrelated warehouse data. It fails closed if the template's aircraft record format is not fully covered. Dynamic slots are replenished exclusively by the verified Rayak fleet after startup.

Every native warehouse publication includes the actual aircraft keys returned by getInventory, not merely the campaign's purchased types. Unowned aircraft are zeroed even when normal positive stock synchronization is blocked by an unclaimed native aircraft. A player already in an unowned aircraft is not forcibly removed; leave that slot before rehosting. Existing paid aircraft, occupied records, and cargo stock are not changed. Start through the launcher, not the raw release template. Native multiplayer slot menu refresh remains a live verification item.

Restart required. Prepared warehouse format checked against inherited records; full native regression outstanding.
