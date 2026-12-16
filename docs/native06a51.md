# Foundation 06a51 – map-first construction

- New updates always start a fresh campaign. Current-release saves can still
  be restored; prior releases are not listed, imported, migrated or parsed
  as live telemetry. Previous files remain on disk.
- Commander opens on the map. Choose the supply source, a single equipment
  type and heading; click one exact location per individual item. Repeat
  types as desired and submit up to 24 items as one native group. The group
  persists with its individual positions and construction charges. Each
  item uses the existing game supply costs (package components receive a
  proportional cost). Invalid positions, overlaps or insufficient supply
  reject the draft, never reposition it.
- Map-only move, recovery and repair commands use the authenticated
  local-host bridge. Player marker build/capture/recovery commands and
  in-game unit cargo placement are disabled. CTLD supply transport remains.
- No automatic player battery, ammunition truck or FARP service placement.
  Included FARP service vehicles must be manually placed (one of each).
  Field FARP foundations can be built at an exact selected point using nearby
  deposited supplies. Existing HQ/FARP construction constraints remain.
- Runway polygons and parking positions come from native DCS game data.
  They appear when zoomed in; taxiway/building meshes are not available.
  The airbase footprint and ownership zones remain separate.
- Group movement submits a native ground waypoint; it is not guaranteed
  that every model is mobile or that DCS accepts/pathfinds every location.
  Mixed system components share a native group so DCS can evaluate it;
  arbitrary combinations have not been verified live.
