# Native DCS Integration

This document covers the integration between DCS-Stasi and DCS World, including aircraft spawning, landing, handoff, and territory capture.

## Overview

The Native Bridge (`rebuild/`) acts as the communication layer between the campaign logic and DCS World's native systems. It handles:

- **Aircraft Spawning**: Creating Blue and Red aircraft in DCS
- **Landing & Handoff**: Managing runway approaches and cargo delivery
- **Ground Units**: Deploying and tracking ground forces
- **Territory Capture**: Verifying site control and ownership
- **Timer Management**: Polling-based system updates (F10)

---

## Aircraft Spawning

### Blue Aircraft (Player-Controlled)

**Spawn Process:**
1. Purchase aircraft in Market
2. Allocate parking stand via `Fleet.aircraft.spawn`
3. Generate callsign and register in warehouse
4. Wait for native verification (polling)

**Key Considerations:**
- Ramp allocation uses geometric footprint checks
- Stand reservations prevent conflicts
- Native spawn confirmation required before handoff
- Retirement requires both warehouse and native absence

**Documentation:**
- `docs/aircraft-manager.md` - Architecture
- `docs/native06a30.md` - Spawn issues
- `docs/native06a24.md` - Landing investigations
- `docs/native06a28.md` - Parking management

### Red Aircraft (Enemy)

**Spawn Process:**
1. Enemy AI decides on sortie
2. Select departure mode (parking → runway → airborne)
3. Execute `addGroup` with appropriate parameters
4. Poll for native verification

**Known Issues & Solutions:**
- **Spawn Delays**: 10-40s for native group appearance
- **Ground Start Failure**: Some Red departures fail on ground; prefer airborne start
- **Ammunition Readback**: Clean sorties (no weapons) return nil; require special handling
- **Group Retention**: Remove group leader only after all members are verified

**Documentation:**
- `docs/native06a31.md` - Neutral country, unarmed sorties, airborne starts
- `docs/native06a29.md` - Paired landing requests
- `docs/enemy-delayed-spawn.md` - Spawn timing issues
- `docs/enemy-quarantine.md` - Held aircraft isolation

---

## Landing & Delivery

### Landing Process

1. Approach airfield with destination waypoint
2. Request runway (22 preferred over 04 if ATC allows)
3. Execute straight-in or paired landing (option 36)
4. Taxi to assigned stand
5. Complete handoff validation

**ATC Considerations:**
- Requested runway ≠ actual landing runway
- Radio silence doesn't bypass ATC checks
- Learn actual touchdown direction from observations

**Documentation:**
- `docs/native06a18.md` - Runway preference learning
- `docs/native06a21.md` - Controller speed changes
- `docs/native06a29.md` - Paired landing

### Delivery Validation

1. Aircraft arrives at destination airfield
2. Verify landing success and stand assignment
3. Check cargo receipt against purchase order
4. Update inventory and receipts
5. Release aircraft for next mission

**Issues:**
- Missing aircraft post-touchdown ≠ delivery failure
- Verify runway compatibility with parking
- Handle landing settlement state properly

---

## Territory Capture

### Capture Mechanics

**Requirements:**
- Blue ground presence verified
- Site uncontested (no active defenders)
- Census complete and current
- Hold timer active

**Process:**
1. Deploy ground units to site
2. Verify uncontested status
3. Register capture
4. Begin income generation

**Documentation:**
- `docs/native06a26.md` - Ownership verification
- `docs/site-scenery.md` - Terrain-aware deployment

### Ground Unit Deployment

**Deployment:**
- Queue native deployment (don't spawn directly)
- Pay supplies when loading
- Deploy via radio menu
- Track unloading for receipt transfer

**Considerations:**
- Use constructed unit IDs
- Queue rather than immediate spawn
- Preserve stable loss slots
- Stream removal for casualties

---

## Sensor & Intelligence

### Native Detection

**API:**
- `Controller.isTargetDetected` - Detection status
- `getDetectedTargets` - Contact list
- Modes: visual, optics, radar, IRST, RWR, datalink

**Behavior:**
- Detection without visual contact possible
- Last-known position may be stale
- Aggregate observations, don't infer from single source

**Documentation:**
- `docs/native06a34.md` - Detection systems

### Intelligence Reports

**Types:**
- Live sensor observations (up to 60s memory)
- Verified campaign site reports (checkpointed)
- AI-generated proposals

**Fusion:**
- Combine reports from multiple sources
- 512 contact correlation limit
- 30s expiration for changed intelligence

**Documentation:**
- `docs/native06a35.md` - Reactive game AI

---

## Performance Considerations

### Polling Optimization

- **Aircraft Observations**: Cache static model descriptions
- **Ramp Allocation**: Reuse geometric checks within selection
- **Ground Polls**: Query Blue before Red, skip census without candidates
- **Traffic Geometry**: Broad phase exclusion, per-poll reuse

### Known Bottlenecks

- Red spawn verification (10s minimum delay)
- Large-scale territory capture (many ground unit polls)
- Sensor data aggregation (512 contact limit)

---

## Testing

### Offline Tests
- `tests/garrison06a25.py` - Ground unit deployment
- `tests/enemy_departure.py` - Red departure modes
- `tests/enemy_ammo08.py` - Ammunition readback
- `tests/enemy_presence.py` - Native verification

### Live Verification
1. Host generated mission
2. Verify aircraft spawning and landing
3. Test territory capture flow
4. Check sensor detection reports
5. Validate persistence across rehosts

---

## Key Learnings

From `LEARNED.md`:

1. **Native Spawning**: Red ground departures often fail; prefer airborne start
2. **Ammunition**: Clean sorties return nil ammo; require special handling
3. **Group Management**: Don't remove lead while wingman airborne
4. **Parking**: Native free ≠ allocatable; use allocator
5. **Territory**: Ground units required for capture; aircraft don't count
6. **Persistence**: Separate native and campaign identity
7. **Detection**: Use unit controllers, not group controllers

---

## Quick Reference

### Common Issues
- **Aircraft not spawning**: Check native verification, retry modes
- **Landing failures**: Verify runway compatibility, ATC behavior
- **Delivery failures**: Check handoff state, cargo receipt
- **Capture delays**: Verify ground presence, uncontested status

### Commands
- `Start Stasi.cmd` - Launch host
- `F10` - Timer-based polling
- `DebugBridge` - Direct API calls

### Files to Know
- `rebuild/` - Native bridge
- `src/mission/campaign/` - Campaign logic
- `src/commander/` - Commander interface
- `tests/` - Test suite

---

*This is a living document. For detailed implementation notes, see the individual `native*.md` files in the docs folder.*