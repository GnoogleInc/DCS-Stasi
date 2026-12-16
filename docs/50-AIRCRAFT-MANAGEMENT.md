# Aircraft Management

This document covers aircraft fleet management, spawning, landing, and parking systems.

## Overview

Aircraft management handles the complete lifecycle of aircraft in the campaign:
- Fleet ownership and tracking
- Spawning and deployment
- Landing and delivery
- Parking and stand allocation
- Retirement and replacement

---

## Fleet Management

### Aircraft Ownership

**Acquisition:**
- Purchase from market
- Verify eligibility
- Pay from treasury
- Receive ownership receipt
- Register in warehouse

**Tracking:**
- Serial number assignment
- Base assignment
- Status (active, retired, in-flight)
- Maintenance state

### Parking System

**Stand Allocation:**
- Geometric footprint verification
- Ramp vs hangar distinction
- Stand reservation system
- Free ramp detection

**Challenges:**
- Native free ≠ allocatable
- Must use allocator logic
- Verify actual availability

**Documentation:**
- `docs/native06a28.md` - Parking shortage handling
- `docs/aircraft-manager.md` - Parking allocation

---

## Spawning & Deployment

### Blue Aircraft (Player)

**Spawn Flow:**
1. Purchase aircraft
2. Allocate parking stand
3. Generate callsign
4. Register in warehouse
5. Request native spawn
6. Verify in DCS
7. Complete handoff

**Native Integration:**
- Polling-based verification
- 10-40s spawn delay normal
- Retry on failure
- Handle offline scenarios

**Documentation:**
- `docs/native06a30.md` - Spawn issues
- `docs/native06a24.md` - Landing investigations

### Red Aircraft (Enemy)

**Spawn Modes:**
- **Airborne**: Start airborne (preferred)
- **Parking**: Start from parking
- **Runway**: Start from runway

**Issues:**
- Ground start failures common
- Ammunition readback nil for clean sorties
- Group leader removal timing

**Documentation:**
- `docs/native06a31.md` - Airborne starts
- `docs/enemy-delayed-spawn.md` - Spawn timing

---

## Landing & Delivery

### Landing Process

**Steps:**
1. Approach airfield
2. Request runway
3. Execute landing
4. Taxi to stand
5. Complete handoff

**ATC Considerations:**
- Requested runway may differ from actual
- Radio silence doesn't bypass checks
- Learn touchdown direction

### Delivery Validation

**Process:**
1. Verify landing success
2. Check stand assignment
3. Validate cargo receipt
4. Update inventory
5. Release aircraft

**Issues:**
- Missing aircraft ≠ delivery failure
- Verify runway compatibility
- Handle settlement state

---

## Testing

### Offline Tests
- `tests/garrison06a25.py` - Ground deployment
- `tests/enemy_departure.py` - Red modes
- `tests/enemy_ammo08.py` - Ammunition
- `tests/enemy_presence.py` - Verification

### Live Testing
1. Host mission
2. Test spawn/landing flow
3. Verify delivery validation
4. Check parking allocation

---

*For detailed implementation notes, see the individual `native*.md` files in the docs folder.*"}