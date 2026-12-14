# Learned things

Short development notes. Read before changing a related system. Keep entries
small: problem, what worked or did not, rule for future changes, and evidence.
**Observed** means reported in DCS or an audit; **code/API** means verified in
source or documentation; **pending** means the proposed fix still needs a live run.

## Aircraft and native spawning

- **Code/API — addGroup is asynchronous.** Do not read controllers/ammo or
  assume the native unit exists in the creation tick. Poll by name and verify
  identity on later safe ticks. Red launch now waits 10 s, retries until 40 s.
  Live fix pending. [Details](docs/enemy-delayed-spawn.md)
- **Observed — held Red aircraft froze unrelated operations.** One global
  blocked latch stopped CAP, UAVs and deliveries while purchases continued.
  Isolate uncertain aircraft; reserve their role capacity only if native
  objects may still exist. Removing the latch allowed more launch attempts,
  not proof of successful spawning. [Details](docs/enemy-quarantine.md)
- **Observed — 20 held, zero losses, 24 missiles issued.** A paid grant is not
  a confirmed sortie. Count active only after native verification. Diagnose
  using dcs.log BEFORE/AFTER addGroup and verification errors, not just UI
  totals. Do not automatically refund or recreate uncertain aircraft.
- **Code/API — serialize native mutations.** One group addition/removal per
  safe poll; reserve parking before creation and verify by name/ID. Keep
  uncertain mutations isolated rather than duplicate native aircraft.
- **Code/API — landing is not delivery failure.** Do not classify a missing
  aircraft immediately after touchdown as a loss. Observe the landing/settling
  state and settle cargo once. Check actual runway and compatible parking.
  [Landing investigations](docs/native06a24.md)

## Warehouse and rearming

- **Observed — exact IDs matter.** Rayak audit contained 1,328 resource IDs.
  Do not treat a CLSID or external database weapon name as a confirmed
  warehouse item; check Warehouse.getResourceMap and native getItemCount.
- **Observed — triple Maverick shortage not established.** Audit showed
  96 AGM-65D and 1,000 LAU-88 racks. One missile loading does not prove triple
  loading works. Test one versus three on the same pylon and rearm on ground;
  capture dcs.log and before/after counts. Root cause still pending.
- **Observed — prefix matching missed utilities.** LITENING, ECM pods and
  gun mounts appeared at zero. Use native wsType plus category and exact
  exceptions; do not make loaded explosive stores renewable.
- **Code/API — separate finite stores and reusable hardware.** Market ammo
  remains finite; racks, gun ammunition and verified utility stock replenish.
  Never set unlimitedMunitions to true as a rearm workaround. Native
  read-back verifies writes. FARP paid ammunition is a separate feature gap.
  [Audit notes](docs/rayak-native-audit.md)
- **Code/API — audit completeness matters.** Assemble all indexed records
  from a single mission session; a null count is unreadable, not zero.
  Verify session before using an older WarehouseAudit.json.

## Campaign, bridge and performance

- **Observed — heartbeat is not readiness.** Old sessions published a
  heartbeat without a working direct snapshot. Require verified campaign
  handshake, inventory/slot restoration and Campaign READY before joining.
  [Crash investigation](docs/investigation.md)
- **Code/API — keep save and native identity distinct.** Use session IDs,
  validated checkpoint data, atomic writes and a prepared mission stamp.
  A complete save does not prove aircraft checkout, delivery or clean exit.
- **Observed — do not merge different crash signatures.** The historical
  DCS.exe, dx11backend.dll and lua.dll failures are distinct until evidence
  links them. Record logs and compare one subsystem at a time.
- **Code/API — dynamic garrisons.** Load hostile groups by proximity and
  threat range; preserve stable loss slots. Optional scenery must not block
  unit placement; avoid roads, water, steep slopes and airfield surfaces.
  Live scenery verification pending. [Details](docs/site-scenery.md)
- **Code/API — mission options differ from map text.** Unit labels are
  mission forced options and label format, not territory markers. No
  supported independent 6x multiplayer daylight function established.
  Native label result pending. [Details](docs/unit-labels.md)
- **Owner rule — fresh campaign per playable change.** Launching changed
  runtime or Commander sources stages a new empty slot; same build resumes.
  Keep previous checkpoints, never silently delete or migrate them into a
  new feature test. Explicitly load an older save only for a restore test.

## How to add a lesson

Add one short bullet under the relevant section when a test exposes a
failure, confirms a fix or establishes a DCS constraint. Mark evidence and
link the detailed log/commit/doc if available. Update pending entries once
the owner verifies them live; do not promote assumptions to observed facts.
