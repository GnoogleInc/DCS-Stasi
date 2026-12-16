# DCS-Stasi Project Overview

## What is DCS-Stasi?

DCS-Stasi is a campaign mode for DCS World that simulates running a covert intelligence organization. Players take on roles within a modern Stasi-inspired agency, managing territory, aircraft, personnel, and resources in a persistent strategic campaign.

### Core Concept
- **Territory Control**: Capture and defend strategic locations (airbases, SAM sites, etc.)
- **Aircraft Operations**: Purchase, maintain, and deploy aircraft for missions
- **Economy Management**: Generate income through deliveries, sales, and resource management
- **Enemy Intelligence**: Track, detect, and counter enemy movements
- **Campaign Progression**: Persistent state with save/restore capabilities

### Technical Stack
- **Platform**: DCS World (Digital Combat Simulator)
- **Scripting**: Lua 5.1/5.4
- **Mission Format**: 031x MIZ container
- **Architecture**: Two-tier with rebuild/campaign.lua (schema) and rebuild/dcs.lua (timer/F10)

---

## Current Development Status

### Foundation 02 - Playable Definition Achieved

The project has implemented end-to-end gameplay systems. The definition of "playable" includes:
- ✅ End-to-end campaign with save/restore
- ✅ Aircraft purchases and deliveries
- ✅ Territory capture mechanics
- ✅ Economy and market systems

### Implementation Tiers

**Tier 1: Complete & Verified**
- Native DCS integration (spawning, landing, handoff)
- Campaign gameplay loop
- Economy, deliveries, and market
- Territory capture and ground forces
- Commander functionality
- Campaign persistence

**Tier 2: In Progress**
- Enemy autonomous AI (basic behavior exists)
- Performance optimization for large scenarios
- Advanced terrain caching

**Tier 3: Future**
- External AI engine integration
- Cross-platform features
- Enhanced multiplayer capabilities

---

## System Map

### Core Modules

```
┌─────────────────────────────────────────────────────────────┐
│                      DCS-Stasi System                        │
├─────────────────────────────────────────────────────────────┤
│                                                               │
│  ┌──────────────────┐  ┌──────────────────┐                 │
│  │   Native Bridge  │  │   Campaign Core  │                 │
│  │  (rebuild/*.lua) │  │ (src/mission/)   │                 │
│  │  • Aircraft      │  │  • Economy       │                 │
│  │  • Territory     │  │  • Deliveries    │                 │
│  │  • Ground Units  │  │  • Purchases     │                 │
│  └──────────────────┘  └──────────────────┘                 │
│                                                               │
│  ┌──────────────────┐  ┌──────────────────┐                 │
│  │   Commander UI   │  │   Enemy AI       │                 │
│  │ (src/commander/) │  │ (src/ai/)        │                 │
│  │  • Maps          │  │  • Sensors       │                 │
│  │  • Fleet Status  │  │  • Intelligence  │                 │
│  │  • Save/Restore  │  │  • Counterattack │                 │
│  └──────────────────┘  └──────────────────┘                 │
│                                                               │
└─────────────────────────────────────────────────────────────┘
```

---

## Key Features

### Aircraft Management
- Fleet tracking with serial numbers
- Ramp allocation and parking reservations
- Aircraft retirement and replacement
- Cargo transport capabilities
- Offshore helicopter ferry support

### Territory System
- Airbase capture and defense
- Ground unit deployment
- Site scoring with hold timers
- Territory income generation
- Dynamic garrison AI

### Economy & Logistics
- Supply purchase and sales
- Delivery route validation
- Warehouse management (Rayak)
- Resource tracking and receipts
- FARP placement and support

### Enemy Intelligence
- Autonomous enemy behavior
- Sensor detection and reporting
- Counterattack planning
- Intelligence gathering
- Reactive decision making

### Commander Interface
- Campaign overview and status
- Map visualization and intelligence
- Fleet management and assignments
- Save/restore controls
- Debug tools and diagnostics

---

## Documentation Structure

This project uses a modular documentation approach:

### Core Documentation
- **README.md** - Project overview and quick start
- **ARCHITECTURE.md** - System design and rebuild decisions
- **ROADMAP.md** - Development priorities and phases

### Subsystem Documentation
- **Native Integration** - DCS World interaction, spawning, landing
- **Campaign Mechanics** - Economy, territory, deliveries
- **Enemy AI** - Autonomous behavior, intelligence systems
- **Commander UI** - Interface design, player controls
- **Persistence** - Save/restore, checkpoints, data integrity

### Implementation Notes
- **native*.md** - Specific native integration issues and fixes
- **LEARNED.md** - Lessons from development iterations
- **INVESTIGATION.md** - Problem analysis and solutions

---

## Quick Links

### Essential Reading
1. `README.md` - Get started
2. `docs/architecture.md` - Understand the system
3. `docs/plan/roadmap.md` - See what's next

### By Topic
- **Getting Started**: `docs/startup-gate.md`, `docs/plan/mission-next/05-canonical-state-and-recovery.md`
- **Aircraft**: `docs/aircraft-manager.md`, `docs/native06a30.md`, `docs/native06a24.md`
- **Economy**: `docs/plan/economy-logistics-equipment.md`, `docs/rayak-native-audit.md`
- **Enemy**: `docs/plan/enemy-ai-design.md`, `docs/native06a35.md`, `docs/native06a34.md`
- **Territory**: `docs/native06a26.md`, `docs/enemy-departure.md`
- **Commander**: `docs/commander-ui.md`, `docs/commander03.md`

---

## Getting Help

### For Developers
- Review test suites in `tests/` for usage examples
- Check `tools/` for build and validation scripts
- See `releases/` for example mission packages

### For Players
- Join multiplayer sessions via the Commander interface
- Explore the game through available tutorials and missions
- Report bugs through the issue tracker

---

## Version Information

- **Current Version**: Foundation 02
- **Last Updated**: December 16, 2026
- **Next Milestone**: Full Enemy AI Implementation

---

*For detailed technical information, refer to the specific subsystem documentation or the comprehensive DOCUMENTATION_GUIDE.md in the project root.*