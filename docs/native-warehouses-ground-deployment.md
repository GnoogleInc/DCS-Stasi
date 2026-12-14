# Native warehouse and player ground deployment design

Status: agreed direction / implementation pending. **Update 14 December:** the [confirmed supply-only model](plan/economy-logistics-equipment.md) supersedes equipment-specific ground stock and separate component charges. Native warehouse authority and local/remote deployment boundary remain unchanged. All equipment and commands
refer solely to virtual DCS campaign assets.

## Inventory authority
- DCS airbase warehouses are the runtime authority for aircraft-rearmable
  ammunition. The host saves observed quantities and restores them at rehost.
  Never maintain a competing spendable ammunition count or periodically
  overwrite a running warehouse with stale save values.
- Expand the existing four-item Rayak depot protocol to a versioned catalogue
  of verified DCS item identifiers and per-airbase stocks. Check warehouse
  limits and native rearming in a test mission; do not assume that every
  weapon or AI loadout is supported. Purchases enter the actual warehouse.
- Ground construction and CTLD share one finite generic supply stock per zone.
  Construction consumes supplies; recovered equipment converts back into
  supplies exactly once. Delivered-to-date totals are not available stock.
  Migrate historical receipts once. No duplicated CTLD or marker pool.

## Local marker deployment
Proposed user-facing syntax (not yet implemented):
    deploy ciws
    deploy apc
    deploy help

Use Blue-only F10 map marker commands, with allowlisted catalogue aliases.
A marker represents a request to place a virtual ground asset in the game,
not an order to purchase equipment. The host still handles all spending.

Proposed default local construction radius: 2 km around owned airbases,
configurable and shown in Commander. Other owned sites may gain local
construction permission if they have their own supplied stock; ownership
alone does not create equipment. Use the selected/nearest eligible supplying
location and verify its current ownership at acceptance. No direct deployment
outside the authorised local area; use CTLD transport and unloading there.

Single vehicles and complete predefined game groups use explicit recipes.
A CIWS alias must refer to an actual tested ground unit in the DCS catalogue;
multi-unit systems consume the fixed recipe's supply cost atomically. Validate
in-game terrain and placement, reject occupied or invalid locations, and
check the requester is an authorised Blue player. Use confirmation before
committing a marker request, especially for complete groups. Show clear
success/failure notices and remaining stock. Editing/deleting a processed
marker or receiving the event twice must not repeat a deployment.

## Persistence and consistency
Both CTLD and the local marker path use the same reserve/commit/release
transaction. The cargo transfer path removes available stock when loading,
keeps it in transit, and commits deployment when unloaded and verified.
Failed placement releases reservations; lost cargo does not refund stock.
A successful placement creates a persistent unique game group ID with
position, model/recipe, ownership and surviving unit state. Deletion of
a marker does not delete the unit. Save alongside existing campaign
checkpoints; restore exactly once on rehost. No refund by destroying units. Recover surviving equipment into supplies;
zone capture transfers surviving supplies and converts stranded ground assets
for the new owner. Exact valuation and capture edge cases remain open.
Blue deployed units stay loaded under the previously agreed streaming rule.
Save each actual unit position and heading, including Combined Arms movement,
plus observed ammunition and cooldown. Exclude purchasable ordinary ground
transports. Ordinary ground ammunition rearms for free after cooldown; strategic missile
launches are a separate paid exception. Preserve damage if native support
allows; no individual repair system, optional zone-wide paid-in-supplies repair.
Fixed prefab definitions; storage capacity expands through construction.
CTLD supply loading and FARP construction require native tests. See D70–D81.

## Delivery order
1. Version the warehouse protocol and test real in-game rearm/restore.
2. Add finite ground stock, recipes, and checkpoint validation.
3. Connect CTLD loading/unloading to that stock.
4. Add local F10 marker deployment and authorization/confirmation.
5. Add Commander stock, construction area overlays, command help and tests.

Test native rearm, deliveries, rehost, duplicate marker events, insufficient
stock, invalid placement, out-of-area rejection, ownership changes, CTLD
cargo loss, and stock conservation across both deployment paths. The current
release does not yet implement any of these new marker/CTLD behaviours.
