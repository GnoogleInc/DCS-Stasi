# Foundation 06a78 — live Commander deploy zones

- Create deployment zones on Commander by clicking map corners; edit existing corners using drag or Move, remove individual corners, or remove the entire outline. Each accepted change is published to the Blue DCS F10 map as numbered markers, with the convex hull drawn once valid.
- F10 marker changes are reported back to Commander, including incomplete zones. Revision checks prevent conflicting edits. A website edit replaces the zone's numbered markers, not its equipment; removing an outline never sells, deletes or relocates units.
- Manage up to 128 numbered zones (16 corners each). Select or locate zones in the map inspector. Previously assigned equipment retains the same site/zone group identity; recreate a deleted outline to expand that group.
- Zone outlines remain mission-session-local; purchased equipment remains in campaign saves. Native terrain and construction checks still determine actual deployability. Website edits remain host-only.
- Offline checks cover typed commands, partial reports and native mock marker edits; actual DCS map rendering awaits live testing.

New Foundation releases start a fresh campaign.
