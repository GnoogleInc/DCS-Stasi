# Roadmap & Development Status

This document tracks development progress, priorities, and the path to future releases.

## Current Status: Foundation 02

**Date**: December 16, 2026

### Definition of Playable Achieved ✅

The project has implemented end-to-end gameplay:
- ✅ End-to-end campaign with save/restore
- ✅ Aircraft purchases and deliveries
- ✅ Territory capture mechanics
- ✅ Economy and market systems
- ✅ Commander functionality

---

## Development Priorities

### Priority 1: Core Gameplay (COMPLETE)
- Native DCS integration
- Campaign gameplay loop
- Aircraft ownership and spawning
- Economy, market, deliveries
- Territory capture and ground forces
- Commander functionality
- Campaign persistence

### Priority 2: Advanced Features (IN PROGRESS)
- **Enemy AI** - Autonomous behavior, threat assessment
- **Performance** - Large-scale scenario optimization
- **Terrain Caching** - Efficient navigation data

### Priority 3: Future Enhancements (PLANNED)
- External AI engine integration
- Advanced multiplayer features
- Cross-platform compatibility
- Enhanced debugging tools

---

## Implementation Roadmap

### Phase 01: Foundation (COMPLETE)
- Native DCS bridge
- Basic campaign loop
- Simple economy

### Phase 02: Gameplay (COMPLETE)
- Aircraft management
- Territory system
- Deliveries and market

### Phase 03: Intelligence (IN PROGRESS)
- Enemy AI behavior
- Sensor integration
- Intelligence reports

### Phase 04: Polish (PLANNED)
- Performance optimization
- UI improvements
- Bug fixes and stability

---

## Testing Strategy

### Offline Testing
- Syntax validation
- Logic verification
- Interface testing

### Live Testing
- Integration testing
- Performance validation
- User acceptance testing

### Release Process
1. Build mission package
2. Run validation tests
3. Create release notes
4. Publish to releases/

---

## Key Decisions

### D08-D67: Owner Gameplay Decisions
These decisions supersede generated-job proposals and define the core gameplay loop.

**Notable Decisions:**
- Stasi is player-directed, not contract-based
- No fixed victory condition
- Losing last airbase = defeat
- Reuse existing modules where practical

---

## Next Steps

### Immediate Goals
1. Complete Enemy AI implementation
2. Optimize performance for large campaigns
3. Finalize Commander UI features

### Upcoming Releases
- Foundation 03: Enhanced Enemy AI
- Foundation 04: Performance Improvements
- Foundation 05: Polish and Stability

---

## Resources

### Documentation
- **Main**: `README.md`, `ARCHITECTURE.md`
- **Plan**: `docs/plan/`
- **Native**: `docs/native*.md`
- **Learned**: `LEARNED.md`

### Code
- **Source**: `src/`
- **Tests**: `tests/`
- **Build**: `rebuild/`

---

*This is a living document. Status updates will be made as development progresses.*