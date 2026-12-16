# Foundation 06a53 — Site air defence groups

- Commander groups individual air-defence game objects by their Rayak/FARP supply site. An air defence draft is deployed separately from ordinary ground units, without moving any chosen object.
- New batches each receive their own native DCS group. All surviving air-defence records for the same site are consolidated into one native group when the mission is rehosted through the normal save system. Existing live groups are never destroyed merely to append hardware. No extra native health/ammunition reset is performed during play.
- Site groups retain individual unit IDs, health records and supply accounting. Whole-group movement/service is disabled for the special native group; individual services remain available.
- Commander checks existing simulator catalogue presets against each live group, and separately against an unsubmitted draft. Missing preset items and their individual supply prices can be selected for manual placement. A complete preset does not verify native operation, live ammunition or minimum requirements.
- Red static garrisons already spawn a native group per site. When visible in game telemetry, the UI checks those groups too; hidden Red sites are not inspected.

This is not a live native append API. DCS replaces a same-named group, so an incremental deployment may require a save/rehost to place all surviving units into the same native group. Current construction is limited to Rayak and player FARPs. Actual component operation, restoration and grouped native behaviour require a live DCS test.
