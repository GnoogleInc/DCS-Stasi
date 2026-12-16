# DCS-Stasi Documentation Guide

A comprehensive reference for understanding the DCS Antistasi Syria private mod.

## Quick Navigation

- **[Project Overview](#project-overview)** - What is this project?
- **[Current Status](#current-status)** - Where are we now?
- **[System Architecture](#system-architecture)** - How the pieces fit together
- **[Subsystems](#subsystems)** - Detailed breakdown by feature area
- **[Implementation Status](#implementation-status)** - What's done vs pending

---

## Project Overview

**DCS-Stasi** is a campaign mode for DCS World (Digital Combat Simulator) that simulates running a covert intelligence organization similar to East Germany's Stasi.

### Core Gameplay
- **Territory Control**: Capture and defend airbases and strategic sites
- **Aircraft Operations**: Purchase, maintain, and deploy aircraft for missions
- **Economy Management**: Manage resources through deliveries, sales, and income
- **Enemy Intelligence**: Track and counter enemy movements and deployments
- **Campaign Progression**: Persistent save/load with evolving strategic situation

### Platform & Architecture
- **Engine**: DCS World Lua scripting environment
- **Mission Container**: 031x MIZ format
- **Structure**: Two-tier architecture with `rebuild/campaign.lua` (schema) and `rebuild/dcs.lua` (timer/F10)
- **Development Stage**: Foundation 02 (playable gameplay implementation phase)

---

## Current Status

### Foundation 02 - Definition of Playable
The project has reached a stage where core gameplay systems are implemented and functional:

**Completed Systems:**
- ✅ Native DCS integration (aircraft spawning, landing, handoff)
- ✅ Campaign gameplay loop (missions, objectives, progression)
- ✅ Aircraft ownership, spawning, and inventory management
- ✅ Economy, market, and delivery systems
- ✅ Territory capture and ground forces
- ✅ Commander functionality and UI
- ✅ Campaign persistence (save/restore)

**Systems Awaiting Live Testing:**
- 🔄 Enemy autonomous AI
- 🔄 Performance optimization at scale
- 🔄 Additional polish and edge cases

### Development Velocity
The project prioritizes **meaningful gameplay implementation** over:
- Excessive safety infrastructure
- Redundant validation layers
- Over-engineered architectures
- Isolated test suites without integration value

---

## System Architecture

### High-Level Design

```
┌─────────────────────────────────────────────────────────┐
│                    DCS-Stasi System                      │
├─────────────────────────────────────────────────────────┤
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐     │
│  │   Native    │  │  Campaign   │  │   Commander  │     │
│  │   DCS       │  │  Gameplay   │  │   Interface │     │
│  │   Bridge    │  │  Logic      │  │   Controls  │     │
│  └─────────────┘  └─────────────┘  └─────────────┘     │
└─────────────────────────────────────────────────────────┘
```

### Key Components

1. **Native Bridge** (`rebuild/`)
   - Communicates with DCS World
   - Handles aircraft spawning, landing, and handoff
   - Manages territory capture and ground units
   - Implements timer-based polling (F10)

2. **Campaign Manager** (`src/mission/campaign/`)
   - Oversees campaign progression
   - Manages economy, deliveries, and purchases
   - Tracks territory and airbase ownership
   - Handles enemy AI and intelligence

3. **Commander Interface** (`src/commander/`)
   - Provides player-facing controls
   - Displays maps, intelligence, and fleet status
   - Manages player slot assignments
   - Handles save/restore operations

---

## Subsystems

### 1. Aircraft Management

**Documentation:**
- `docs/aircraft-manager.md` - Architecture and design
- `docs/native06a30.md` - Native spawning issues
- `docs/native06a24.md` - Landing investigations
- `docs/native06a28.md` - Parking shortage handling

**Key Features:**
- Fleet management with serial number tracking
- Ramp allocation and stand reservations
- Aircraft retirement and replacement
- Cargo transport capabilities

**Implementation Status:**
- ✅ Basic spawning and landing
- ✅ Stand allocation logic
- ⚠️ Native spawn delays (10-40s)
- ⚠️ Ammunition readback issues

### 2. Territory Capture

**Documentation:**
- `docs/native06a26.md` - Ownership verification
- `docs/enemy-departure.md` - Enemy movement handling
- `docs/site-scenery.md` - Terrain integration

**Key Features:**
- Airbase capture and defense
- Ground unit deployment
- Site scoring and hold timers
- Territory income generation

**Implementation Status:**
- ✅ Capture mechanics
- ✅ Hold timer system
- ⚠️ Dynamic garrison AI
- ⚠️ Terrain-aware deployment

### 3. Economy & Logistics

**Documentation:**
- `docs/plan/economy-logistics-equipment.md` - Design specs
- `docs/plan/09-economy-and-scheduler.md` - Implementation plan
- `docs/rayak-native-audit.md` - Warehouse audits

**Key Features:**
- Supply purchase and sales
- Delivery routes and validation
- Warehouse management (Rayak)
- Resource tracking and receipts

**Implementation Status:**
- ✅ Market transactions
- ✅ Delivery validation
- ⚠️ FARP placement
- ⚠️ Advanced rearming

### 4. Enemy AI & Intelligence

**Documentation:**
- `docs/plan/enemy-ai-design.md` - AI architecture
- `docs/native06a35.md` - Reactive decisions
- `docs/native06a34.md` - Native detection
- `docs/enemy-delayed-spawn.md` - Spawn timing

**Key Features:**
- Autonomous enemy behavior
- Sensor detection and reporting
- Counterattack planning
- Intelligence gathering

**Implementation Status:**
- ✅ Basic sensor integration
- ✅ Reactive decision making
- ⚠️ Full autonomous AI
- ⚠️ Advanced threat assessment

---

## Implementation Status

### Priority 1: Core Gameplay (Foundation 02)

| System | Status | Notes |
|--------|--------|-------|
| DCS Integration | ✅ Complete | Aircraft spawning, landing, handoff |
| Campaign Loop | ✅ Complete | Mission execution, objectives |
| Economy | ✅ Complete | Purchases, deliveries, income |
| Territory | ✅ Complete | Capture, defense, income |
| Persistence | ✅ Complete | Save/restore, checkpoints |

### Priority 2: Advanced Features

| System | Status | Notes |
|--------|--------|-------|
| Enemy AI | 🔄 In Progress | Basic behavior working, needs refinement |
| Performance | ⚠️ Needs Work | Large-scale scenario optimization |
| Commander UI | ✅ Complete | All features implemented |
| Debug Tools | ✅ Complete | Comprehensive testing suite |

### Priority 3: Future Enhancements

- External AI engine integration
- Advanced terrain caching
- Enhanced multiplayer features
- Cross-platform compatibility

---

## Learning Resources

### Essential Reading Order

1. **Start Here**: `README.md` - Project overview and quick start
2. **Architecture**: `docs/architecture.md` - System design and rebuild decisions
3. **Roadmap**: `docs/plan/roadmap.md` - Development priorities and phases
4. **Campaign Design**: `docs/plan/campaign.md` - Gameplay mechanics and flow
5. **Decisions**: `docs/plan/decisions.md` - Key design choices (D08-D67+)

### Deep Dives by Topic

**Aircraft & Native Integration:**
- `docs/native06a30.md` - Spawn issues and fixes
- `docs/native06a24.md` - Landing behavior
- `docs/native06a28.md` - Parking management

**Enemy & Intelligence:**
- `docs/native06a35.md` - Reactive AI
- `docs/native06a34.md` - Detection systems
- `docs/enemy-delayed-spawn.md` - Spawn timing

**Economy & Logistics:**
- `docs/plan/economy-logistics-equipment.md` - Full design
- `docs/rayak-native-audit.md` - Warehouse implementation

**Persistence & Startup:**
- `docs/startup-gate.md` - Admission controls
- `docs/investigation.md` - Crash analysis
- `docs/consistency-audit.md` - Data integrity

---

## Quick Reference: File Locations

### Core Source Files
- **Mission Logic**: `src/mission/campaign/`
- **Native Bridge**: `rebuild/`
- **Commander**: `src/commander/`
- **Tests**: `tests/`

### Build Artifacts
- **Pre-built Missions**: `releases/`
- **Launchers**: `Start Stasi.cmd`

### Documentation
- **Main Docs**: `docs/`
- **Plan Docs**: `docs/plan/`
- **Native Docs**: `docs/native*.md`

---

## Getting Started

### For Developers
1. Review `README.md` for setup instructions
2. Study `docs/architecture.md` for system overview
3. Run tests in `tests/` directory
4. Build mission using provided scripts

### For Players
1. Read `README.md` for game overview
2. Join multiplayer sessions via Commander
3. Explore available aircraft and missions
4. Participate in territory capture campaigns

---

## Notes for Documentation Contributors

When adding new documentation:
- Keep entries focused and actionable
- Include both "Observed" (live-verified) and "Pending" (untested) status
- Link to related files and implementation notes
- Update the roadmap when priorities change

This modular approach allows users to quickly find relevant information without reading the entire codebase. Each subsystem has its own dedicated documentation, making it easier to understand specific features while maintaining a comprehensive overview.

Would you like me to expand on any particular section or create additional documentation templates for specific subsystems?