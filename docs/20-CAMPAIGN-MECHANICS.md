# Campaign Mechanics

This document covers the core gameplay systems: economy, deliveries, territory, and player management.

## Overview

The campaign system provides a persistent strategic layer where players:
- Manage resources through purchases and deliveries
- Capture and defend territory
- Operate aircraft for missions
- Progress through campaign objectives

---

## Economy System

### Market & Purchases

**Purchase Flow:**
1. Browse aircraft/equipment in Commander Market
2. Verify ownership eligibility
3. Pay from campaign treasury
4. Receive ownership receipt
5. Spawn aircraft or deploy equipment

**Pricing:**
- Factory discounts applied server-side
- Receipts retain original prices
- No retroactive price changes

**Documentation:**
- `docs/plan/economy-logistics-equipment.md` - Full design
- `docs/native06a23.md` - Debug order validation

### Deliveries

**Delivery Process:**
1. Purchase delivery order
2. Load cargo at origin warehouse
3. Navigate to destination
4. Complete delivery at target
5. Receive payment

**Validation:**
- Checkpoint verification required
- Route validation against plan
- Cargo receipt matching
- Warehouse capacity checks

**Documentation:**
- `docs/plan/09-economy-and-scheduler.md` - Implementation
- `docs/rayak-native-audit.md` - Warehouse details

### Territory & Income

**Capture Mechanics:**
- Deploy ground forces to sites
- Verify uncontested status
- Register capture
- Begin income generation

**Income Sources:**
- Territory control bonuses
- Delivery route fees
- Resource sales
- Strategic position advantages

**Documentation:**
- `docs/native06a26.md` - Ownership verification
- `docs/plan/campaign.md` - Territory capture

---

## Player Management

### Slot Assignment

**Joining Flow:**
1. Commander assigns available modules
2. Verify aircraft availability at base
3. Check for urgent deliveries
4. Assign appropriate player role

**Role Hiding:**
- Hide unsupported pilot slots
- Explain unavailability reasons
- Prevent module ownership inference

**Documentation:**
- `docs/plan/campaign.md` - Module assignment
- `docs/plan/08-commander-and-player-workflows.md` - Workflows

### Aircraft Checkout

**Process:**
1. Verify ownership
2. Check availability at base
3. Confirm no conflicting missions
4. Assign to player slot

**Restrictions:**
- Only one module per pilot
- Verify actual availability
- Prevent duplicate assignments

---

## Campaign Persistence

### Save/Restore

**Checkpoint System:**
- Automatic saves every 60 sim seconds
- Verified generation recovery
- Chunk count and checksum validation
- Schema and digest verification

**Restore Process:**
- Load campaign state
- Restore warehouse inventory
- Sync enemy/airfield data
- Verify native stock
- Gate admission to players

**Documentation:**
- `docs/plan/05-canonical-state-and-recovery.md` - State recovery
- `docs/investigation.md` - Crash analysis
- `docs/consistency-audit.md` - Data integrity

### Campaign State

**State Components:**
- Treasury balance
- Territory ownership
- Aircraft fleet
- Delivery contracts
- Player assignments

**State Boundaries:**
- Fresh campaign per playable change
- Keep previous checkpoints
- Explicit restore tests only

---

## Testing

### Offline Validation
- `tests/economy*.py` - Economy flows
- `tests/delivery*.py` - Delivery validation
- `tests/territory*.py` - Capture mechanics
- `tests/persistence*.py` - Save/restore

### Live Testing
1. Host campaign mission
2. Test purchase and delivery flow
3. Verify territory capture
4. Check persistence across sessions
5. Validate player assignments

---

## Key Learnings

From `LEARNED.md`:

1. **Deliveries**: Reuse existing order ledger and stock handoff
2. **Purchases**: Use single native helicopter ferry from offshore origin
3. **Territory**: Query Blue ground first, shortlist eligible sites
4. **Persistence**: Separate receipt identity from native proof
5. **Ownership**: Lock before constructing bridge
6. **Receipts**: Distinguish configuration from native effect

---

## Quick Reference

### Core Systems
- **Economy**: `docs/plan/economy-logistics-equipment.md`
- **Deliveries**: `docs/plan/09-economy-and-scheduler.md`
- **Territory**: `docs/native06a26.md`
- **Players**: `docs/plan/08-commander-and-player-workflows.md`

### Implementation Notes
- `docs/native06a23.md` - Debug orders
- `docs/native06a22.md` - Queued orders
- `docs/native06a27.md` - Aircraft stock leaks

---

*For detailed implementation details, see the specific subsystem documentation linked above.*