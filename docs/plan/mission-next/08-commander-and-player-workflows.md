# N08 · Commander and player workflows

15 December 2026 · Baseline 550f7aa7 · Design only

## 1. What a player sees

Keep the square-edged Commander and a large scrollable, zoomable map.
The persistent header shows campaign, admission stage, selected location,
last verified update, host power state and outstanding holds. One status
revision drives the header and in-game startup messages. Use an explicit
reason and a next action for every disabled control. Stale numbers retain
their age. Unknown counts never appear as zero.

| View | Primary workflow | Boundary |
|---|---|---|
| Map | select a site, group or delivery, inspect details, open an eligible action | projected positions are observations only |
| Inventory | choose location, inspect general supplies first, search and filter | distinguish local usable, local incoming and all-location usable |
| Market | choose aircraft or manifest, quantity and supported delivery option, review price and submit | quote against current stock, capacity, discount and HQ |
| Orders | see pending, accepted, en route, landed, awaiting verification, delivered and held | durable receipt determines outcome |
| Campaign | list saves, stage next host, inspect health and recover an eligible checkpoint | host only, exact revision and protected saves |
| Reference | generated marker grammar, cargo limits and current capability reasons | no separate handwritten command list |
| Diagnostics | host-only readiness, native test permissions and administration | isolated from player F10 menus and ordinary pricing |

Use one selected site ID across inventory and map. Clicking a group should
not reset map zoom. Show an unavailable location without enabling spending.
A user can inspect a saved balance while disconnected but cannot order from
that snapshot. Keep drafts visible after a refused submission, marking any
changed terms for review. Retain the user's selected model and location
where still valid. No historical statistics dashboard under D57.

## 2. Source audit

rebuild/Commander.html has separate procurement, inventory and dispatch
controls. rebuild/commander03.py 150–293 separates read endpoints and
local POST validation. Preserve local binding, exact origin, session,
request size and host checks. D05 makes friends read-only in Commander.
Keep Q22 remote publication unresolved. Do not expose a new listener
or include host credentials in a viewer document.

rebuild/market03.py 58–133 aggregates completed baskets and uses order
count as a revision. Completed deliveries do not track later consumption.
A status transition can also leave the order count unchanged. Use an
authority revision covering the actual inputs. The existing physical
aircraft purchase check supports plane and large parking profiles. Keep
unsupported delivery methods visibly unavailable pending native proof.
src/mission/campaign/orders.lua is an earlier supplier and HQ reference.
Keep one order identity across views, never a second dispatch writer.

rebuild/unitmap07.py limits legacy map input to 120,000 bytes and 2,000
rows. A full page or hidden layer cannot prove an empty area. Retain the
D121 aircraft-first reporting rule and N02B.9 audience filtering. Use
distinct revisions for static geometry, visibility policy and live overlays.

## 3. Read and write contracts

    ViewKey = (campaign, session, binding generation, audience, policy revision)
    Projection = (ViewKey, revision, generated time, coverage, age,
                  scope status, paged rows, next cursor)
    Command = (view identity, caller role, action ID, request ID,
               expected dependencies, payload digest, typed values)

    refresh(view, page):
        discard old session or revoked audience before merging
        accept only matching immutable revision and stable cursor
        reject conflicting duplicate, resnapshot on missing range
        redact before serialisation, including hidden result counts
        render partial pages as partial, preserve selection by stable ID

    submit(command):
        validate endpoint, actor, origin, scoped permission and exact input type
        reject unknown keys, malformed IDs, duplicate fields and caller prices
        if stored request exists: compare immutable input and replay allowed result
        require current session, gate, AC permit and operation capability
        re-read authoritative dependencies and the selected stable IDs
        on changed terms: return conflict and fresh terms without spending
        route to one N05 transaction, return request ID and accepted revision

Use local role checks for every read and write. Friends may still use
permitted in-game player actions. UI visibility grants no rights. After
timeout look up the existing ID. Never mint another request just because
the browser refreshed. A server acceptance means pending verification.
A late HTTP response cannot roll a completed order back to pending.

Use proposed 8 KiB general commands, 2 KiB small actions and separately
bounded, validated import handling, consistent with the source's distinct
limits. Bound row count and encoded bytes for every response. Long exports
use paged jobs outside simulation callbacks. No unbounded polling while
hidden or on battery. A viewer cannot reach debug, save mutation, live
worker controls or unfiltered native diagnostics.

## 4. Inventory and logistics

    localUsable = sum(verified spendable stock at selected location)
    localIncoming = sum(open verified entitlements assigned there)
    allUsable = sum(verified spendable stock by distinct current location)
    unavailable = held, occupied, reserved or unverified stock by reason

Deduplicate aircraft by canonical serial. A ramp display, parked serial
and warehouse projection can describe one aircraft. Never add all three.
Show quantities in the item's declared unit. If any location lacks coverage,
label the aggregate partial and name unavailable locations where permitted.
Show pending orders separately from confirmed incoming entitlement.

    transfer(source, destination, manifest):
        require distinct eligible owned locations and supported transfer type
        verify stock, capacities, transport availability and source generation
        reserve outgoing items and destination capacity in one transaction
        on verified dispatch move quantity to one transit record
        on verified arrival consume transit and post once at destination
        on verified loss of vulnerable transit post loss once
        on capture or unknown outcome retain hold and reconcile original identity

One-off internal transfers are distinct from guaranteed supplier purchases.
The latter retain their entitlement through parking or projection delays.
Keep HQ designation separate from physical inventory. Reuse N02B.7 for
player cargo. A helicopter field does not automatically offer fixed-wing
slots, a road base, market fulfilment or every transfer type.

## 5. Player workflows and checks

- **Join.** Enter Blue Observer if required, unpause, wait for the current
  READY revision. A hot or cold start consumes one verified serial. A
  second seat never consumes another.
- **Return.** Service through supported ground crew or park and release.
  Display verifying until N02B.6 settles. A last-position marker alone
  cannot return an aircraft.
- **Place.** Reference shows plan, build, deploy, recover, capture and
  help only when supported. Preview footprint, exact source and cost.
  Confirmation uses one draft revision across marker and web paths.
- **Deliver.** Cargo menu is generated from current group eligibility.
  Show actual loaded, pending or unknown state and reason for refusal.
- **Recover.** On disconnect or replacement show the original order or
  aircraft as held until verified. Do not invite repeated dispatch.

| IDs | Fixture | Expected |
|---|---|---|
| UI01–03 | two host tabs, viewer POST, stale session | one winning revision, deny, refresh |
| UI04–06 | dropped reply, browser restart, duplicate ID with changed body | same receipt, resume status, conflict |
| UI07–09 | one serial in three projections, missing location, partial viewport | count once, flag partial, no absence inference |
| UI10–12 | price changes without row count change, new HQ, capacity filled | requote, revalidate, refuse excess |
| UI13–15 | lost internal cargo, delayed paid delivery, partial native registration | one loss, preserve entitlement, hold |
| UI16–18 | unsupported slot, old menu, changed marker owner | explain limitation, reject, preserve replacement |
| UI19–21 | power revoked, visibility narrowed, corrupt save | cached only, clear stale view, protect original |

Trace. A warehouse contains four usable units and two incoming. One order
arrives and settles both. Usable becomes six and incoming zero. A delayed
prior response cannot restore the old values. A later use reduces usable
to five even though the completed basket remains unchanged.

Offline seven-Boolean write filter checked 128 combinations of host,
origin, token, session, revision, readiness and stock. 112 denied,
12 stale, three waiting and one eligible. UI01–21, actual HTTP enforcement,
layout, multiple tabs and multiplayer permissions remain implementation
checks. No frontend or live endpoint changed.
