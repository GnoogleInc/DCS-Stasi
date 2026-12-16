# Enemy AI & Intelligence

This document covers autonomous enemy behavior, sensor detection, and intelligence systems.

## Overview

The enemy AI system provides:
- Autonomous enemy decision making
- Sensor detection and reporting
- Intelligence gathering and analysis
- Counterattack planning and execution

---

## Enemy Behavior

### Autonomous Decisions

**Decision Process:**
1. Monitor threat levels and activity
2. Evaluate available resources
3. Select appropriate response
4. Execute sorties or deployments

**Response Types:**
- **CAP**: Combat Air Patrol (baseline coverage)
- **QRF**: Quick Reaction Force (urgent response)
- **Recon**: Intelligence gathering missions
- **Counterattack**: Offensive operations

**Documentation:**
- `docs/plan/enemy-ai-design.md` - AI architecture
- `docs/plan/enemy-ai-scenarios.md` - Scenario design
- `docs/plan/enemy-ai-pseudocode.md` - Implementation

### Spawn Mechanics

**Blue Aircraft:**
- Purchase → Spawn → Register → Verify
- Ramp allocation required
- Native verification polling

**Red Aircraft:**
- AI decides → Select mode → Spawn → Verify
- Modes: Airborne → Parking → Runway
- Delayed spawn (10-40s) normal

**Issues & Fixes:**
- **Ground Start Failures**: Prefer airborne start
- **Ammunition Readback**: Handle nil for clean sorties
- **Group Retention**: Don't remove lead while wingman airborne

---

## Intelligence System

### Sensor Detection

**Detection Methods:**
- Visual observation
- Optical scanning
- Radar detection
- IRST tracking
- RWR (Radar Warning Receiver)
- Datalink sharing

**API Usage:**
- `Controller.isTargetDetected` - Check detection status
- `getDetectedTargets` - Get contact list
- Filter by sensor mode if needed

**Characteristics:**
- Detection without visual contact possible
- Last-known position may be stale
- Type identification not guaranteed
- Aggregate observations from multiple sources

**Documentation:**
- `docs/native06a34.md` - Native detection

### Intelligence Reports

**Report Types:**
- **Live Observations**: Recent sensor data (60s memory)
- **Verified Reports**: Checkpointed campaign data
- **AI Proposals**: Predictive assessments

**Fusion Logic:**
- Combine reports from multiple sources
- 512 contact correlation limit
- 30s window for changed intelligence
- Ground reports = site-local
- Air reports = defensive area

**Documentation:**
- `docs/native06a35.md` - Reactive decisions

---

## Counterattack System

**Phases:**
1. Threat assessment
2. Resource allocation
3. Sortie planning
4. Execution
5. Evaluation

**Factors:**
- Site threat level
- Available aircraft
- Mission priority
- Resource costs

---

## Testing

### Offline Tests
- `tests/enemy_delayed_spawn.py` - Spawn timing
- `tests/enemy_ammo08.py` - Ammunition handling
- `tests/enemy_presence.py` - Native verification
- `tests/enemy_uav14.py` - UAV integration

### Live Verification
1. Host mission
2. Observe enemy activity
3. Verify sensor reports
4. Test counterattack flow
5. Check intelligence display

---

## Key Learnings

From `LEARNED.md`:

1. **Spawn Delays**: Red aircraft have 10-40s native verification delay
2. **Sensor Data**: Use unit controllers, not group controllers
3. **Detection**: Last-known position may be stale; don't use for verification
4. **Fusion**: Combine reports; one source doesn't erase another
5. **Counterattack**: Paid loadouts require exact ammo counts

---

## Quick Reference

### Core Documentation
- `docs/plan/enemy-ai-design.md` - Design
- `docs/plan/enemy-ai-scenarios.md` - Scenarios
- `docs/plan/enemy-ai-pseudocode.md` - Pseudocode

### Implementation Notes
- `docs/native06a35.md` - Reactive AI
- `docs/native06a34.md` - Detection
- `docs/enemy-delayed-spawn.md` - Spawn timing
- `docs/enemy-departure.md` - Departure modes
- `docs/enemy-quarantine.md` - Held aircraft

---

*For detailed implementation details, see the specific documentation files linked above.*