# Campaign economy, logistics and equipment — 14 December 2026

Current planning addendum for Foundation 06a30 and the host-side Red ledger.
This is a DCS game design record, not a statement of live game functionality.
Explicit owner requirements take precedence over earlier conflicting proposals.
All prices and capacities below are provisional game balance values, not
real-world equipment prices. Do not silently change existing saves.

## Owner requirements and current status

- Aircraft ammunition must be in native DCS warehouses so pilots can use the
  ground crew rearm interface. The current implementation tracks only AIM-120C,
  AIM-9X, GBU-12 and Mk-82 at Rayak. Expand to verified native items and bases;
  the saved count is a persistence snapshot, not a second spendable inventory.
- Host controls purchases in Commander. Players can use map markers for local
  ground deployment near friendly supplied locations; remote deployment requires
  physical CTLD transport. CIWS, NASAMS, Patriot and individual vehicles are
  requested catalogue candidates. Player CTLD access must not require host UI
  permission for each routine use of already purchased resources.
- General supplies are the chosen ground equipment currency: one finite stock
  per zone, bulk purchases, and construction from supplies without a separate
  equipment charge. Deployed equipment can be recovered into supplies.
  Aircraft remain individually owned; aircraft ammunition remains native.
- Support moving existing ground assets through Combined Arms and compatible
  CTLD. Recovery into supplies retires the asset exactly once; damaged or
  destroyed assets must not create value by repeated conversion. Exact refund
  valuation and native cargo limits remain open.
- Red uses shared income and prices, finite inventories and instantaneous
  purchases at its bases. Site upgrades improve defences only. Where earlier
  agreed proximity rules require physical delivery, use an actual helicopter
  arrival. Red's advanced fighter purchasing is already available from tier 1;
  higher tiers increase commitment rather than exclusively unlocking equipment.
  Enemy settings UI and purchase ledger exist; native sorties do not.
- Strategic missile game events: Scud early, Iskander later, native DCS weapon
  entities only. Retain native dispersion; no scripted impacts or custom
  missile guidance. Bomber purchase options Tu-95MS, Tu-160, Tu-22M3 already
  exist; physical bomber sorties and all missile events remain unimplemented.
- Keep all Blue deployed assets loaded; Red streaming is unit-dependent,
  with weapon proximity and host force-load extensions pending. Save every
  60 advancing simulation seconds, no offline progress.

## Proposed general supplies

One point costs $100 and weighs an abstract 5 kg when shipped as generic
supplies; already constructed equipment has its own native cargo compatibility
and mass. Example orders 50/200/500/2000 points cost $5,000/$20,000/$50,000/
$200,000 respectively. These supersede the inconsistent earlier $10/point
suggestion. Candidate capacities: HQ 10000, other airbase 5000, factory 3000,
outpost 1000, SAM and oil site 500, FARP 500. Check capacity versus construction
cost; a site with insufficient capacity needs an upgrade or a supported
construction delivery, not a bypass. Factories discount weapons under D33;
passive production of supplies was floated but is NOT approved. Fuel remains
unlimited. General supplies are not native aircraft ammunition.

Construction consumes the recipe's points. Supply storage can be expanded
through construction. No individual active ground repair system; preserve
damage across loading and rehosting if supported. An optional zone-wide
repair action consumes supplies, repairs surviving assets only, and requires
native feasibility tests. Destroyed components require replacement. Ground
asset recovery into supplies is allowed; valuation and anti-duplication rules
remain open. Native aircraft repair remains unchanged.

Default local placement radius proposed 2 km, configurable; validate owner,
eligible supplying zone, available supplies, terrain and occupancy, and
deduplicate commands. Same transaction handles CTLD, local construction and
repair. Supply cargo is removed at load, persisted in transit and credited
at verified unloading; lost cargo is lost. Existing receipts must migrate once
under a documented conversion. Save inventory, cargo and deployed unit IDs
atomically. No replay of ambiguous DCS changes.

## Latest ground equipment decisions (owner, 14 December)

- Catalogue: deployable air defence vehicles and SAM prefabs, and ground armour
  (tanks, APCs, IFVs, armed armoured reconnaissance). No purchasable/deployable
  ordinary ground transport vehicles, fuel trucks or ammunition trucks. This
  does not automatically cancel the earlier internal logistics carrier rule;
  that is a separate decision. Support structures and infantry remain open.
- Persist actual position and heading of every surviving deployed asset,
  including every member of a prefab and any movement through Combined Arms.
  Keep stable IDs, model, coalition, survival and observed condition; never
  restore destroyed units. Capture live transforms at each 60-second checkpoint
  and before any supported unloading/repacking. Restore last saved positions,
  not original construction positions. Preserve dormant Red records and keep
  friendly deployed equipment loaded.
- All ordinary ground combat equipment uses finite native ammunition and
  the same free cooldown-based replenishment rule on exhaustion. Apply to
  both sides; duration and multi-unit handling remain open. Strategic missile
  systems (e.g. Scud) are a separate paid-per-launch exception; their game
  accounting and prices remain to be implemented.
  Save observed per-unit ammunition and remaining cooldown in simulation time.
  No offline advancement or free refill on restart, streaming or repacking.
  Never restore destroyed components or repair damage through rearming.
- Native Unit.getAmmo() can read ammunition; exact ground-unit ammo restoration
  and controlled native rearming are not verified. No general supported
  setAmmo() was identified. Test depletion, partial ammo, rearm timing,
  Combined Arms movement, rehost and streaming before enabling this feature.
  Do not silently substitute full ammo or claim exact restoration. Keep
  aircraft ammunition separately purchased and native warehouse-backed.

## Recovery, capture and zone rules (confirmed, 14 December)

- Capturing a zone transfers surviving supplies. Ground equipment left within
  captured territory converts to supplies for the new owner, symmetrically.
  Capture eligibility, asset boundaries, damage-adjusted conversion values,
  exclusions, capacity overflow and contested transitions need a rules review.
  Retire converted assets once, never credit destroyed assets or duplicate
  retained units. Aircraft are governed by separate fleet rules.
- FARPs may be constructed through CTLD where native support permits; players
  can load generic supplies into eligible aircraft and unload at destinations.
- Prefab recipes stay fixed. A zone can gain additional or better systems,
  rather than upgrade or mutate an existing prefab in place.
- On player disconnect away from an airbase, detect surviving aircraft,
  attempt an AI return to HQ with the identical model/airframe identity, using
  a replacement native representation only after the original is safely
  reconciled. No duplication, resurrection of confirmed losses or free rearm.
  Aircraft safely landed at another friendly airbase are stored and spawnable
  there, not automatically returned to HQ. Native handoff and failure recovery
  need testing.
- Friendly fire has the normal friendly-fire consequence: actual damage and
  permanent loss where destroyed, with no additional campaign penalty
  specified.

## Candidate deployable ground catalogue

All names are game catalogue candidates; verify exact DCS model IDs, coalition
availability, cargo support and native behavior before activating a recipe.
Values are supply points (multiply by $100 for proposed game value).

| Group | Blue candidates | Red candidates | Points |
|---|---|---|---:|
| APC | M113 | BTR-80 | 120 |
| Armoured reconnaissance | Verified armoured vehicle | Verified armoured vehicle | TBD |
| Wheeled vehicle | Stryker/LAV-25 | BTR variants | 180 |
| Basic IFV | Marder | BMP-1/2 | 250 |
| Advanced IFV | Bradley | BMP-3 | 300 |
| Older tank | M60 | T-55 | 250 |
| Main tank | Leopard 2/Challenger 2 | T-72/T-80 | 450 |
| Premium tank | Abrams | T-90 | 550 |
| Infantry | Standard infantry | Standard infantry | 10 |
| Infantry specialists | MG/AT/MANPADS/JTAC/engineer | Compatible equivalents | 15–80 |
| Artillery (scope not confirmed) | Native candidates | Native equivalents | TBD |
| Strategic event assets | ATACMS candidate | Scud/Iskander candidates | TBD |
| Basic AA | Stinger/Vulcan/Gepard/Avenger/Chaparral | Igla/ZU-23/Shilka/Strela | 50–300 |
| CIWS/short-range AA | C-RAM/Roland/Rapier | Osa/Tunguska/Tor/Pantsir | 400–1000 |
| Medium SAM prefab | Hawk/NASAMS/IRIS-T SLM | S-75/S-125/Kub/Buk | 750–2000 |
| Long-range SAM prefab | Patriot | S-300/S-200 | 3000–3500 |
| FARP | Campaign prefab | Campaign prefab | 250 |
| Field warehouse/workshop | Campaign prefab | Campaign prefab | 150/200 |
| Logistics depot | Campaign prefab | Campaign prefab | 300 |
| FOB | Campaign prefab | Campaign prefab | 650 |
| Early warning radar | Native candidate | Native candidate | 500 |

Specific initial prefab prices: CIWS 450, Avenger 250, NASAMS 1400,
IRIS-T SLM 2000, Patriot 3000, infantry squad 80. Prefab definitions must
describe native components and validated placement; no free individual
components in addition to the prefab. The proposed Prefabs tab edits
allowlisted models, recipe membership, supply price, cargo compatibility,
marker alias, coalition availability and deployment caps. Single vehicles
are recipes too. No ground model is active simply because listed here.

## Proposed economy balance (not approved or applied)

Current 74 Red sites include 9 oil fields; Red earns $415,000 per 10 min
vs Blue $5,000, both start $250,000. Consider shared diminishing returns:
first 5 income-weighted sites $5000 each per 10 min, next 15 $2500 each,
beyond 20 $1000 each, total cap $125000. Oil counts twice. Retain factory
discount, review total purchasing power and loss recovery. No automatic
maintenance fee for idle aircraft. Native repair charges not yet approved.

Proposed game aircraft prices:
- Older fighters MiG-15/F-86 20k, MiG-19 30k, MiG-21 40k, F-5 45k,
  Mirage F1 55k, F-4 65k.
- MiG-29A 80k, M-2000C 85k, MiG-29S 95k, Su-27/F-15C 100k,
  J-11A/F-14 110k, Su-33 115k, JF-17 120k, F-16C 125k,
  F/A-18C 135k, F-15E 150k.
- L-39ZA/C-101CC 20k, MB-339 25k, Su-25 35k, A-10A 40k,
  Su-25T 45k, Viggen 60k, A-10C 75k, Harrier 90k.
- Gazelle 25k, Huey 35k, Kiowa 40k, Mi-8 45k, Mi-24P 60k,
  Ka-50 80k, Apache 95k, Chinook 100k, C-130J 120k, IL-76 180k.
- Existing Red bomber prices: Tu-22M3 150k, Tu-95MS 200k, Tu-160 250k.
  B-52/B-1 were discussed as catalogue candidates only; no friendly AI
  combat aviation and no new player slots for non-playable aircraft.

Proposed game ammunition category prices (not native IDs):
early/basic/modern IR 400/750/1500; standard/advanced/premium radar
2000/3500/5000; cannon replenishment 200, basic/heavy rocket replenishment
300/600; light/standard/heavy bomb 250/500/900; guided bomb 1500–2000;
guided/specialised weapon 3000–5000; strategic ammunition price TBD.
Candidate native weapon families discussed include R-3/R-60/R-73/R-27/R-77,
S-series rockets, FAB and KAB bombs, Kh-series weapons, and helicopter
weapons. Exact native IDs, compatible loadouts, ammunition accounting,
and native DCS rearm tests are required. Do not duplicate native deductions
with a second simulated deduction.

Existing tier thresholds 0/5/15/30/50 additional Blue sites; fighter
commitment 10/25/45/70/90, advanced weapon 5/15/35/65/90, bomber
0/5/15/40/80. These are stored policy previews, not actual sortie rates.
Default bomber purchasing begins at tier 4. Independent commitment is
distinct from ownership and affordability.

Economy tab proposal: shared price catalogue, income, starting balances,
supply prices, capacities and repair policy. Preserve historical paid
prices with a versioned ledger before any repricing. Do not invalidate
old saves. Test economic balance in simulation hours, not wall time.

## Implementation sequence

1. Expand verified native DCS warehouses and version save/restore.
2. Implement the confirmed generic supply model and finite per-zone supply
   transactions and migration from delivered historical crates.
3. Add tested ground recipes, CTLD loading, movement and persistence.
4. Add local map marker deployment, Commander inventory and Prefabs UI.
   Verify actual Combined Arms positions, individual survival and native ammo
   persistence; test time-only air defence rearm without restoring damage.
5. Add recovery, capture conversion, storage expansion and optional zone-wide
   repair; fixed prefab recipes; test aircraft disconnect and friendly-base storage.
6. Connect Red supply purchases, native dispatch and range-dependent streaming.
7. Validate native strategic game events separately with performance caps.

All new ground systems above are pending. Current source and native mission
are unchanged by this planning addendum. Verify in a live DCS session before
marking any feature playable.

## Warehouse price implementation — 14 December

Host update: four existing native warehouse entries retain the same wire protocol.
AIM-120C 3500, AIM-9X 1500, GBU-12 1500 (formerly 1200), Mk-82 500.
New freight orders carry price edition 2; old receipts without an edition use
edition 1. Existing cash, quantities, pending deliveries and historical order
costs are not rewritten. Freight requires a valid native warehouse report.
Staged additional game prices are in src/Commander/WeaponPricesNext.json;
not purchasable yet. No change to MIZ or native delivery mechanism. The wider
warehouse expansion, multi-base stock and live DCS rearm/restore validation
remain pending. Regression: python -B tests/warehouse_pricing.py; existing
native delivery harness: python -B tests/depot05.py.

Warehouse generator follow-up: the launcher now derives the native depot wire
from the configured catalogue when preparing the next host MIZ, fingerprinted
in the existing world handshake. The packaged control remains unchanged. The
current four items are still the only purchasable ammunition. The generated
mission performs a read-only candidate audit via the native resource map and
item counts; Commander Warehouse shows the results and staged prices for 40
additional weapon IDs already present in our compatibility reference. This
does not validate native credit, rearming, or restore for those items. New
candidate IDs cannot consume money until explicitly activated in a tested
price edition and catalogue. No new save or release directory is required.
Tests: python -B tests/generated_warehouse.py and tests/warehouse_pricing.py.

## Opening stock discussion — 14 December

Confirmed: add two Ka-50 (original module) to the fresh Rayak fleet. Opening
fleet now 4 Su-25T, 4 A-10A, 4 MiG-21Bis, 2 Apache, 2 Ka-50, 1 C-130J
(17 total). The configured opening_fleet generates the fresh host mission
and Commander preview. Preserve existing saved fleet serials and native
warehouse counts. Pinned legacy defaults and release template remain unchanged.

Proposed opening generic supplies (not activated): Blue Rayak 2000, Red
ordinary airbase 500, Red factory 400, Red SAM site 250, Red outpost 100,
Red oil site 100, neutral sites 0. Red preplaced garrisons remain distinct
from unspent supplies; no automatic free aircraft at every enemy airfield.
Captured locations retain surviving supplies and converted equipment under
D74; never regenerate an opening allocation on capture. Opening aircraft
ammunition at Rayak remains the existing four tracked items (16 AIM-120C,
16 AIM-9X, 12 GBU-12, 24 Mk-82). Proposed expanded opening ammunition should
prioritise existing starter aircraft over advanced weapons; native activation
and balancing quantities remain pending. No initial ammo is invented for
unreported secondary airbases. Keep enemy stocks hidden from Commander (D66).

## Player opening ammunition review — Su-25T

Confirmed scope is the shared player HQ stock, not a new allocation at every
site. Earlier site supply values remain proposals only. Opening gameplay
should accommodate learning, missed shots and multiple sorties before a
purchase becomes necessary. Unlimited reusable pods, gun ammunition and
countermeasures at servicing; retain normal native onboard load limits.
Do not set the entire weapon warehouse to unlimited. Fuel remains unlimited.

Proposed contribution from the four Su-25Ts to the single Rayak opening
warehouse, pending owner approval (game inventory quantities only):
- R-60: 32; R-73: 16 (self-defence).
- Vikhr: 96 (only guided air-to-ground option in opening Su-25T allocation).
- FAB-250: 80; FAB-500: 24 (unguided bombs).
- Basic S-8 rockets: 480 individual rounds, subject to verification of native
  inventory unit/variant; not 480 pods.
- Other guided air-to-ground items: zero in the Su-25T opening allocation
  (Kh-25, Kh-29, Kh-58, KAB-500Kr, S-25L). No permanent purchase ban.
- Specialist unguided bombs/rockets can be purchased later; no opening grant
  proposed. Native gun ammunition and countermeasures remain unlimited.

Review shared R-60, FAB and Vikhr counts again when balancing MiG-21 and
Ka-50. Do not create separate per-aircraft or duplicate native stock.
Actual opening counts and unlimited resource rules have not been activated.
The existing compatibility reference omits some Su-25T items, including
Vikhr; Eagle Dynamics Su-25T manual confirms its in-game compatibility,
not its native warehouse ID or round accounting. Validate before activation.

## Five-player opening stock preset

Owner direction: generous basic ammunition for all starter aircraft. Aim for
multiple sessions of initial gameplay rather than a single sortie before
resupply. Shared stock, not per aircraft. Staged machine-readable preset:
[src/Commander/OpeningStockNext.json](../../src/Commander/OpeningStockNext.json).
Supersedes the earlier provisional Su-25T quantities; preserves D83–D84.

| Item | Shared opening quantity |
|---|---:|
| R-60 | 96 |
| R-73 | 16 |
| R-3S | 48 |
| R-3R | 32 |
| R-13M | 48 |
| AIM-9M | 64 |
| Vikhr | 240 |
| AGM-65D | 96 |
| AGM-114K | 160 |
| FAB-250-M62 | 160 |
| FAB-250M54TU | 48 |
| FAB-500 | 48 |
| OFAB-100-120TU | 64 |
| Mk-82 | 160 |
| Mk-82 AIR | 48 |
| Mk-84 | 32 |
| S-8 basic | 1600 |
| Hydra 70 M151 | 1200 |
| Hydra 70 M229 | 400 |

Zero opening advanced stock: AIM-120C, AIM-9X, GBU-12 and non-Vikhr guided
Su-25T air-to-ground items. No permanent market ban. Basic Mavericks for A-10A,
Hellfire for Apache, shared Vikhr for Su-25T/Ka-50. C-130J uses shared general
supplies, proposed 2,000 points; no separate ammunition allocation. Unlimited
servicing categories per D83. Existing $250,000 treasury unchanged.

Quantities are game-balancing defaults, not tested sortie consumption.
Native IDs, compatibility and individual rocket accounting need verification.
No change to live catalogue, existing saves or native warehouse quantities.

## Approved opening preset — Mi-24P addition

Owner approved the preceding five-player ammunition profile. Add two Mi-24P
Hinds to the fresh fleet (19 total). Keep all existing aircraft and baseline
ammunition quantities; extend the shared staged stock with 96 AT-6 Shturm,
40 additional FAB-250-M62 (200 total) and 800 additional basic S-8 rounds
(2,400 total). These Hind quantities are developer balance choices; no Ataka
in the opening allocation. Gun ammunition and servicing follow D83. Opening
configuration and preview use 19 aircraft. Native ammunition remains staged,
not active, and no existing campaign stock is overwritten. See D86.

## Expanded native aircraft ammunition — implementation

Activate the approved 5,496-item opening preset for new campaigns only. Legacy
four-entry saves are expanded by SKU with zero new stock; pre-inventory saves
use the original four quantities. Catalogue price edition 3 includes all
50 configured game ammunition types, with earlier freight price editions preserved.
Packed masses are rounded gameplay classes. FAB-500 and S-8 OFP2 are candidate
native IDs, not verified on the owner's installation. Native resource map and
count checks produce an availability mask: unsupported items keep intended
checkpoint counts but cannot be ordered or displayed as live available. All
manifest entries are preflighted before additive credit; the existing
absolute-restore fallback for paid deliveries is retained. Mission preparation
sets finite munitions, never global unlimited weapons. Current implementation
covers Rayak; secondary base persistence and the explicit free servicing-item
allowlist remain to be completed and tested. Do not claim live DCS validation.

## Secondary airbase ammunition

Version-5 checkpoints optionally include airbase_inventory, keyed by captured
friendly airbase site ID. Existing saves require no field migration. The
native runtime reads independent inventories at captured bases, restores
saved quantities on rehost, and includes them in the regular checkpoint.
Unverified bases retain saved quantities and do not report invented zeros.
Commander aggregates known ammunition across bases. External deliveries
still go to HQ only. Enemy stock is not exposed. Aircraft relocation and
internal ammo transfers remain separate work. Native validation pending.

## Free servicing and checkpoint corrections

Mission preparation enables unlimited fuel while keeping munitions finite.
Owned native warehouses clear inherited unpriced items in the missile, bomb
and rocket namespaces on initialization, to prevent regenerated free paid
expendables. Free servicing uses a renewable 1,000-unit reserve for recognised
native shell/countermeasure/drop-tank namespaces and explicitly selected
reusable pod IDs, refreshed every 60 simulation seconds. It is not a global
unlimited-munitions switch. Actual installed-module identifiers and whether
native DCS exposes gun ammo/countermeasures through those keys need live tests.
Other loaded pods are not automatically granted. Older untracked external
munition stocks were not persisted; only tracked catalogue stock is retained.
Correct the current live checkpoint envelope to seven semicolons, matching
fleet, receipts, weather/flight/stands, loss/capture ledgers and inventory.

Follow-up: explicit warehouse flag substitution is fixture-testable; no unbounded munitions flag. Free round reserves are 100,000 per recognised native key, reusable items 1,000. Native submission repeats the host unsupported-item check. Added expanded warehouse mock, wire/price migration, and cross-base aggregation tests; full DCS and repository regression remain outstanding.

## Player supply ledger — implementation

Opening grant 2,000 points at Rayak for fresh campaigns, zero retroactive grant
for existing saves. Capacity: HQ 10,000, other airbases 5,000, factories
3,000, outposts 1,000, SAM/oil sites 500. New captured zones have zero supply
points until enemy supply and capture conversion are connected. No automatic
production. A point costs $100 and uses 5 kg abstract freight weight. Orders
use existing paid supplier flight and treasury journal; credit only after
verified completion checkpoint, once per order ID. Outstanding orders reserve
HQ storage capacity. Price edition 4 retains older receipts. New paid legacy
component orders are replaced by supply purchases; historical receipts remain
valid. Debug legacy orders are retained for test fixtures.

Optional version-5 supply_ledger stores the original grant and owned-zone
balances; validated against completed supply receipts. Commander Inventory,
Supplies and Prefabs expose stock, incoming, capacity, and construction-cost
preview. GroundCatalogue.json contains 30 proposed game recipes and capacities.
No physical construction, transfer, conversion, repair or Red supply ledger
is activated yet. Native composition and deployment/recovery transactions
must be verified before allowing supply expenditure. No new MIZ protocol
required for supply freight: host validates total cargo mass, native mission
uses the existing guaranteed shipment acknowledgement with zero ammunition
for supply-only orders. Live integration not yet verified.

Regression fixtures: `python -B tests/supply06.py`, `node tests/inventory_ui.js` and `python -B tests/warehouse_pricing.py`. The JS inventory and supply display assertions passed in isolation; Python and the complete native delivery suite still require execution in a checkout. Legacy component fixtures that submit paid orders must use the debug route or the new general supply SKU.

## Initial native ground construction implementation

Twelve single-unit game recipes have candidate native model IDs. Rayak only
until supplies can be transferred: Blue coalition F10 marker `deploy <recipe>`
(or `deploy help`), within 2 km of the native airbase position, subject to
native descriptor, dry terrain, runway/parking exclusion and collision checks.
One queued native mutation per safe poll; 300 persistent identities maximum.
The host provides session-bound cumulative verified supply credit. The mission
subtracts fixed recipe costs only after a native spawn is verified. Ground
records and supply deductions are committed in the same checksummed snapshot;
all destroyed records remain charged. Uncertain native spawn pauses further
construction; no additional points are deducted. Positions, heading, observed
condition and destruction persist; surviving native units are recreated on
rehost with stable names and Combined Arms playerCanDrive enabled. Exact
native damage restoration is not implemented; recorded damage never silently
improves. Candidate types and runtime behaviour require live DCS validation.
Recovery/refunds, multi-unit SAM recipes, CTLD, supply transfers, and cooldowns
remain separate work. No changes to historical campaign grants or orders.

Follow-up: construction waits until all surviving saved identities are restored; road surfaces are accepted for restoration only. Added offline ground ledger/movement/loss/overspend tests and updated Commander UI tests. JavaScript rendering tests passed; Python fixture and native DCS spawn tests remain unexecuted here. The first 12 native type IDs are runtime candidates, not live-verified models. A 300-record cap includes destroyed records; later recovery/compaction will need explicit migration. Recipe costs for persisted identities must not be silently repriced.

## Approved expanded air-defence catalogue

All 32 agreed DCS air-defence entries are now represented in GroundCatalogue.json (48 total construction recipes). Existing Blue costs and IDs are unchanged; 18 Red entries are added. Early warning radar is shared by both faction reference lists. Range bands are gameplay labels, not native engagement parameters. The Blue M6 Linebacker is added to the single-unit runtime candidate pool using the DCS vehicle ID from pydcs. All Red entries remain non-deployable by players; their catalogue is separate and read-only, with no enemy stock disclosure. The existing ground generator is explicitly restricted to Blue/shared recipes. Multi-unit sites, MANPADS teams, Red procurement/spawning, and additional candidate native IDs require later integration. No native spawn or balance verification performed here. References: https://github.com/pydcs/dcs/blob/master/dcs/vehicles.py and https://forum.dcs.world/topic/386712-currenthill-assets-currently-added-to-dcs-core/ .

## Whole-battery construction

Six Blue DCS battery candidates (Hawk, NASAMS, IRIS-T, Patriot, Roland, Rapier) now use one F10 marker and one existing fixed price. Component counts are compact gameplay package choices, not real-world organizational tables. Native model IDs are checked at placement; all components must pass placement and spawn verification before any records are appended. Component records are contiguous, with a stable parent package and exactly one charge on the first record. Destroyed components remain charged and cannot respawn. Restore recreates surviving components together under the original native group identity. Existing single-vehicle records remain compatible. Generic placement is for game-object collision avoidance only. Red batteries are still catalogue entries, not active procurement. Sources for game IDs: pydcs vehicles.py and DCS-CTLD AA templates. Native IDs and combat operation require testing in DCS; Rapier IDs in particular are candidates. Native F10 fog-of-war is a mission setting; no reliable live multiplayer setter has been verified. Commander map and native F10 visibility are separate. No visibility toggle is introduced in this commit.

## Development and campaign F10 visibility

`Start Stasi.cmd` retains unrestricted native F10 visibility for testing. `Start Campaign.cmd` passes `--fog-of-war` and selects DCS Fog of War (`optview_allies`). The generated MIZ forces the chosen native map visibility; its archive difficulty setting is also updated if present. Visibility participates in the world stamp so a mismatched generated mission cannot resume. No player settings, saved campaign state, enemy simulation or Commander map information are changed. Normal play should use the campaign launcher; do not attempt to hot-switch the native F10 setting. Reference: https://github.com/dcs-retribution/dcs-retribution/blob/dev/game/settings/settings.py (Views.Allies) and pydcs forcedoptions.py.

## Equipment recovery

Recover a surviving unit with `recover <ID>` in a Blue F10 marker within 100 m of the unit at Rayak. Stop and leave it first. A provisional 50% condition-adjusted refund is recorded only after verified native removal. Individual battery components have deterministic shares of the original package cost. Destruction and recovery are distinct irreversible states; legacy records remain readable. Refunds enter spendable stock only after a verified save, and overflow recovery points wait outside usable storage until capacity opens. Native ground budget uses the capped ledger plus cumulative construction cost, preserving monotonic credit. CTLD and captured equipment conversion remain pending. JS regression passed; Python fixtures and live DCS remain unverified.

## Commander native group and unit map

A five-simulation-second, checksummed, bounded native census exposes physically spawned groups and individual live units (ground, fixed-wing, helicopter, ship), with position, type, condition and tracked construction ID. Enemy live unit positions are omitted from the host web response in campaign fog mode. Dormant strategic garrisons remain site records, not fictitious unit positions. Missing/stale census falls back to labelled saved friendly construction records only. Reports cap at 2,000 units or 120,000 bytes and identify truncation. The map has group and individual selection, cursor-centred wheel zoom, drag panning, layer filters, and a host-only per-unit recovery action (including individual battery members). Recovery uses the existing typed request spool and rechecks current native identity, stationarity, occupancy and Rayak radius; supply credit remains checkpoint-based. No automatic group-wide deletion: select each member to recover it. Native census and recovery require DCS validation. Existing saved format unchanged.

Map servicing follow-up: group recovery and unit/group repair use the typed host bridge. All surviving relevant components preflight; per-unit verified changes persist, and a later failure stops the group with an explicit partial outcome. Repair price is provisional: ceil(50% of allocated construction share times missing health). Native trigger capability is probed; unsupported installations cannot repair. The internal life-percentage action is attempted only on a living eligible game object; read-back must show full life before health and expenditure are committed. No respawn or resurrection. Native hit points are not a guarantee of full subsystem restoration. Repair expenses are cumulative in optional record fields; old records remain compatible. Live DCS and Python checks pending. Reference: https://forum.dcs.world/topic/354648-add-setlife-function-to-lua-api/ .

## Native ammunition trucks

Blue uses the DCS M818 (`M 818`); new batteries use distinct versioned component identities with 1/2/3 included trucks for small/medium/large categories. Legacy batteries retain original component identities and allocation. Individual air defence checks nearby surviving tracked suppliers at construction and can provision one separately priced M818 (80 points, provisional). If funds, model or safe placement are unavailable, leave the unit intact and report that a truck is needed. The check is construction-only, not a loss-driven respawn loop. Trucks are ordinary persistent construction units and inherit existing map recovery/repair capabilities. DCS itself supplies ammunition; no fabricated ammunition count or forced rearm. Existing placement rejects non-land surfaces and known runway/parking buffers, but complete taxiway geometry is not verified. No global coverage optimization or retroactive allocation. Enemy and depot quantities are staged metadata. Source: https://github.com/ciribob/DCS-CTLD/blob/master/CTLD.lua and https://forum.dcs.world/topic/163879-no-bug-ground-vehicle-ammo-replenishment-unavailable-seemingly-at-random/ . JS rendering regression passed; native and Python tests pending.

## Helicopter-only FARP foundation

No separate road base or FOB. Target: 250 supplies, 2,000 local capacity, four helicopter pads, finite ammo, free fuel. The initial `deploy farp` Blue F10 marker is limited to the existing Rayak construction area, using the same saved ground identity, cost and loss ledger. It creates a standard native four-pad FARP and verifies native airbase registration and empty aircraft/weapon inventory before recording expenditure. Uncertain native creation pauses construction. Native dynamic slots are deliberately disabled; no aircraft or ammunition is minted or moved, and local capacity is a catalogue target, not a functional ledger. The saved foundation is listed on the Commander map. CTLD transport, construction outside Rayak, per-location supplies, service objects, parking verification, native helicopter slot publication and ownership transfer are subsequent work. Native FARP destruction behavior and registration need DCS tests. No fixed-wing support. Native creation example: https://forum.dcs.world/topic/381126-tsd-showing-enemy-farps-ignoring-map-options/ .

Test in a disposable campaign: Blue F10 marker `deploy farp` on flat unoccupied land in the Rayak construction radius; confirm the pad appears, 250 points deducted on checkpoint, saved position is retained after rehost, no spawnable aircraft are added, and no duplicate pad appears. A native failure should leave the ledger unchanged and report why construction was paused. UI mock regression passed; Python/native verification pending.

## Player supply transport (first slice)

Claim a Mi-24P at Rayak; while stopped on the ground use F10 Other > Stasi supplies > Load 25/50/100 supply points. The native internal-cargo API receives 125/250/500 kg respectively. Fly to a verified friendly FARP, stop and select Unload at FARP. FARP capacity 2,000. The saved transfer ledger conserves stock: every issued load is deducted once, only delivered receipts credit a living FARP, destruction or interrupted cargo loses stock. Loaded cargo is discarded on rehost because player slots do not survive. Native commands and weight behavior still need live testing. Commander Supplies and Logistics show checkpoint stock and history. No external CTLD library, slingload crates, remote FARP construction, local spending, helicopter slot relocation, reverse transfer or AI transfer in this slice. Native APIs: https://wiki.hoggitworld.com/view/DCS_func_setUnitInternalCargo and https://wiki.hoggitworld.com/view/DCS_func_addCommandForGroup .

## Field deposits and expanded transports

Cargo menu is available on the claimed Mi-24P (100 points), UH-1H (200), Mi-8MT (500), CH-47Fbl1 (1,000) and C-130J-30 (2,000). These are provisional game caps, not certified aircraft payloads. No aircraft are added to the opening fleet. At a suitable stopped position use Unload field supplies; the virtual cache is saved and displayed in Logistics, with coordinates. A Blue `deploy farp` marker outside Rayak's construction radius can use 250-2,250 points within 150 m, consuming 250 and crediting the remainder to the new FARP. Generic terrain/obstruction checks apply, including nearby native airfield parking/runway buffers. No roadbase or fixed-wing spawn support; C-130 may only unload where it can actually land and the field checks succeed. No slingload or physical destructible cache yet, no FARP equipment spending, return cargo, automated transfer or ammo cargo. Native testing required. UI mock regression passed.

## Local FARP construction

Use a Blue marker `deploy <recipe> farp <ID>`; the Prefabs view shows the exact command for a selected FARP. Each component must be inside the 150–1,000 m construction annulus and pass native terrain/obstruction checks. All ordinary existing recipes retain their price; FARP creation itself is excluded from local spending. No fallback to Rayak. Origin 1000+FARP ID is reserved in the existing ground wire; saved components remain linked to the same origin even after moving or losing the base. Local stock equals verified receipts minus field foundation charge and locally constructed equipment. Shared ammo truck purchase uses local stock where applicable. Destroying a base removes its stock but does not delete deployed vehicles. HQ servicing continues to charge/refund HQ only. Native DCS and Python test execution pending; Commander mock regression passed.

## Native FARP helicopter ground servicing (candidate)

Included service vehicles are Hummer (communications), M978 HEMTT Tanker (fuel) and M 818 (ground crew, power and repair candidate). Native models and placement checked before spawning; the existing ground checkpoint stores all three service records, including permanent losses. Existing FARPs receive the package once when safely registered. No extra supply charge, no salvage or replacement of these included assets yet. Service vehicles must remain near the native heliport for the scripted fuel/free-stock refresh. Jet fuel is topped up to 100,000 litres once per minute as a renewable reserve, not a native unlimited flag. Only the existing renewable item list is refreshed; paid ammunition and airframes stay empty until transfer and fleet publication exist. Ground crew radio interaction and aircraft repair are native, not scripted or confirmed. No scripted aircraft slots or fixed-wing support. The Ground forces tab reports saved support vehicle presence/loss/range, not verified service availability. Native references: https://wiki.hoggitworld.com/view/FARPs and https://wiki.hoggitworld.com/view/DCS_func_setLiquidAmount . Dynamic FARPs may have simulator service limitations: https://forum.dcs.world/topic/385818-no-dynamic-cargo-on-dynamically-spawned-farps/ . Native and Python testing pending; JS rendering regression passed.

## Opening F-15C addition

Fresh campaigns now start with four F-15Cs at Rayak, making 23 airframes. Native type `F-15C` already exists in the aircraft price and parking catalogue. Existing shared AIM-9M stock remains 64; no additional starting missiles are granted. Existing saved fleets are unchanged. Opening parity test updated; native and Python execution pending.

## Opening A-10 split

Fresh campaigns now start with two A-10As and two original A-10Cs at Rayak. The total remains 23 aircraft. Shared existing ammunition quantities and saved fleets are unchanged. Native verification and Python execution pending.
