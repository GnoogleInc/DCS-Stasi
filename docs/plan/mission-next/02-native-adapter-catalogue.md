# N02 · Native adapter catalogue and migration audit

15 December 2026 · Local design review at 335bffd1 · No production cutover

## 1. Evidence and reproducibility

Applied the repository implementation of rebuild/world04.py patch_runtime
to the checked-out source bytes of rebuild/lua/foundation.lua in an
isolated scratch tree. Used the real module order and data dependencies.
No live DCS install, new plugin, hosted session or playable mission was used.

1. Apply territory06, warehouse_catalog, opening_stock, ground06, enemy07,
   sandbox_economy11, frontline21, civilian12 and recovery26.
2. Apply player_menus, site_scenery, aircraft_manager and ground_manager.
   Run the source numeric concatenation check. Stop here before per-host
   world stamp and livery substitutions.
3. Repeat from fresh input and compare bytes. Compile as Lua text only
   with luaL_loadfilex using the available Lua 5.4 library. Never execute
   the mission chunk. Apply the same syntax check to StasiDebugHook.lua.
4. Count explicit spellings by line, inspect mutation sites and compare
   with family contracts. Repeat against the actual sealed release before
   migration, including generated substitutions and alternate entry points.

| Input or result | Bytes | SHA-256 |
|---|---:|---|
| foundation.lua | 192322 | d8f3ed4f00d54e383b5cd2a5eb93461f55d4f39f62d3e0e5d728dc80595a34c5 |
| assembled.lua, local intermediate | 448574 | bcda5d02cd3d1b1733f7595cd9637c2d0dc866b0e82f0be71bfbc36820e7dd50 |
| rebuild/StasiDebugHook.lua | 16148 | 533c1a371abf90fde291016a8ffec08d75b7c7103d612c65a26b5ddf815a33bd |

Both assemblies matched. The 7,207-line intermediate and hook passed
Lua 5.4 compile-only checks. This narrows the earlier source-only gap.
It does not establish DCS Lua version compatibility, template parity,
native call availability, callback ordering, live performance or complete
dynamic dispatch coverage. Verify final MIZ and actual runtime separately.

## 2. Registry composition and owner rules

Each linked operation table is incorporated by reference. Use one immutable
descriptor per operation and exact supported build/context/profile. The
same operation named by several documents has one owner. Internal verifier
steps cannot be dispatched as user commands. All native entries start
UNAVAILABLE. Preserve the N02A discovery, phase and permission rules. A
missing field, unsupported bound, failed conformance test or owner conflict
closes that entry. No generic command or script payload.

| Registry section | Input and writer | Scope, work and proof |
|---|---|---|
| [N02A](02a-native-foundation-pseudocode.md) and [host guard](02a-host-safety-pseudocode.md) | lifecycle, hook, authority, receipts and supervisor | context generation, local permits and stop latch. Control and diagnostics cannot grant gameplay. |
| [N02B.1](02b1-native-entity-lifecycle-pseudocode.md) | entity observations, create, restore, retirement and internal verifiers | one claim per representation, explicit survivor set and bounded deferred readback |
| [N02B.2](02b2-aircraft-airfield-pseudocode.md) | aircraft and field managers | typed aircraft options, geometry, occupancy and parking. Never grant ATC clearance. |
| [N02B.3](02b3-ground-static-pseudocode.md) | ground, static and territory managers | placement, build, service, recovery, field registration and component proofs |
| [N02B.4](02b4-warehouse-pseudocode.md) | warehouse manager | one exact item target or read page, native competition and separate settlement |
| [N02B.5](02b5-terrain-world-pseudocode.md) | mission observations | NORMAL placement dependencies, OPTIONAL previews, essential verification only under original request |
| [N02B.6](02b6-player-pseudocode.md) | GameGUI admission and mission identity, authority adoption | bounded census, exact seat and birth, protected handoff, no generic occupied retirement |
| [N02B.7](02b7-cargo-pseudocode.md) | cargo manager | NORMAL READY, carrier and paid receipt, separate mass and placement effects |
| [N02B.8](02b8-mission-settings-pseudocode.md) | host build, startup acceptance and mission reads | next launch, sealed identity, observed versus requested settings |
| [N02B.9](02b9-observations-and-player-io.md) | mission and hook producers, authority projections | audience-bound observations, markers, messages and group menus |

    admit(descriptor, intent):
        require registry match, exact context, capability and immutable class
        reject wrong phase, stale authority, denied lease or unbounded scope
        compare affected claims, predecessor holds and exact dependencies
        reserve input, receipt, verifier, evidence and service capacity first
        issue through one owning context only, subject to N02A final fences
        hold on ambiguous invocation and reconcile original receipt
        retire only after durable disposition and local release

Refer to N02A for the 32 MiB arena, 16,384 B record, 11,264 B payload,
2,048 B receipt, 2,048 B inline evidence, 512 B critical slot, 64 KiB bulk
and provisional 1 ms/eight-step scheduler. These are shared budgets.
An essential verifier cannot create, reissue, spend or become a new normal
request. The old runtime stays sole writer until a scoped, proven transfer.
Never run the new design alongside a legacy writer for the same scope.

## 3. Mutation and caller audit

Locations below refer to the exact intermediate above. Counts are source
locations, not calls per second. Keep the shared creation boundaries and
migrate the remaining independent writes explicitly.

| Locations | Current path | Required disposition |
|---|---|---|
| 492 via 877, 1128, 2844, 3259, 3344, 6121, 6761 | seven aircraft spawn callers | N02B.1–2, player replacement also N02B.6. Keep test roles isolated. |
| 646 via 1622, 4262, 5758 | three ground spawn callers | N02B.1–3 shared registration and paid origin |
| 1512, 4181 | scenery and field static creation | different role proofs under N02B.3 |
| 535 via 897, 1073, 6044, 6671 | shared aircraft retirement | preserve exact role and membership, require player exclusion |
| 1525, 1704 | prop and garrison removal | tracked retirement and continuous absence |
| 3383, 3449, 3575 | test blocker and test group cleanup | test-only exact owned identities or disable |
| 3673, 3797, 3834 | supplier formation and flight cleanup | require frozen membership and role disposition. No automatic runway-stop exception. |
| 4211, 4269, 6224 | field, partial ground and aircraft cleanup | quarantine ambiguous creation. Never destroy on first incomplete read. |
| 4404 | component removal | N02B.3 member-only proof, recovered mask and one refund |
| 1090, 3619, 4707 | recovery, test realignment and ground assignment | separate typed role profiles. Never expose raw controller task input. |
| 1781–1782 | automatic capture mode and ownership | separate territory operations below |
| 1212, 2002, 2016, 2082, 2135 | four absolute item writes and one addition | N02B.4. Preserve frozen baseline and never replay an uncertain increment. |
| 4536 | field liquid service | dedicated liquid profile below, no implicit item equivalence |
| 5171 | cargo mass setter | N02B.7 exact carrier and independent mass proof |
| 2603–2604, 4332–4351 | legacy arrival module loading and string-based repair probe/write | exclude generic evaluation from new interface. Repair remains disabled without supported typed proof. |
| 2764, 3319, 3763 | experimental speed, radio and visual test effect | experimental effects disabled. Radio profile under N02B.2 has no traffic-control implication. |
| 357–363, 4554, 4893–4907, 5320–5350, 6529 | overlays, marker and menu changes | N02B.9 ownership and generation. No historical coalition debug registrations found by direct token search. |
| Hook 44–55, 88, 144, 196, 213, 225, 244, 291, 305 | chat, spectator request, six mission relay sites and hook registration | N02B.6/9 and N03. One registered owner. Typed bridge only. |

There are 13 direct removal sites including the shared one. Two use
a passed method reference. A scan limited to colon syntax misses both.
No assertion that every source path is reachable in the current release.

### Additional scoped entries

All use one target per request, a proposed 256 B identity header, up to
eight 64 B references and 256 B typed arguments (1,024 B payload), plus
the normal receipt and evidence limits. If the profile needs more, keep
it unavailable until separately reviewed. Use original execution identity
for verification, not a timer-triggered rewrite.

| Entry | Class and context | Guards and completion |
|---|---|---|
| TERRITORY.MODE | NORMAL mission READY or explicit RESTORE_ONLY variant | exact field, owner revision, supported automatic-capture mode and independent readback. Unverified mode blocks dependent change. |
| TERRITORY.OWNER | NORMAL mission READY or separate restore variant | verified eligible capture or restore proof, target side, original side and exact field. Observe same generation and intended side independently. |
| WH.FIELD_LIQUID | OPTIONAL mission READY | verified living field, permitted service, exact channel and units, independent baseline, no competing consumption and absolute readback. Disabled if exclusive scope unproven. |
| WORLD.ENVIRONMENT | NORMAL mission dependency or OPTIONAL preview | one validated map conversion or wind observation with frame, units, age and map revision. No write. |
| ROLE.ASSIGN | NORMAL mission READY | reference to a separately approved semantic role and bounded native template, exclusive control, independent role readback. No open-ended task input. Unreviewed roles unavailable. |
| SESSION.BIND | startup and closure control | exact owned callbacks, current challenge and generation, no replacement while old binding uncertain |
| SESSION.DIAGNOSTIC | OPTIONAL status or internal fault capture | bounded reason, scope and age, no raw native handles or mutation power |

    transfer_field(intent):
        validate N02B.3 capture and N02B.2 field identity
        reserve territory transition and close dependent stock and entry
        verify intended mode through its own operation first
        if mode uncertain: hold transition without changing ownership
        if side already matches: require current independent identity proof
        else invoke one ownership change and observe same field again
        on verified side: commit authority transition once
        reopen each dependent service only after its own reconciliation
        on conflict: retain hold, do not flip side back blindly

Field mode and ownership are not atomic with DCS. Losing control between
them requires a new observation and an explicit disposition of the first
step. Never derive a treasury transfer solely from a map colour. The
liquid profile may not project a paid item or infer infinite supply from
the source threshold. No silent extension of an airfield service to every
captured site.

## 4. Migration gates and tests

| IDs | Fixture | Expected |
|---|---|---|
| NA01–03 | duplicate owner, unsupported operation, oversized evidence | no grant in each case |
| NA04–06 | source patch mismatch, unexpected extra removal, dynamic alias | block migration until classified |
| NA07–09 | unknown capture mode, field rebound, already matching owner | hold, stale, verify without redundant change |
| NA10–12 | ownership verified but stock stale, competing liquid change, missing role readback | hold service, no blind refill, no repeated assignment |
| NA13–15 | wrong callback generation, raw evaluation request, test role in normal mission | reject all |
| NA16–18 | lost reply at cutover, service after stop, old writer still active | reconcile original, deny new work, refuse cutover |

Reload rules. A compatible external worker can change behind the authority
under D153. Unchanged typed profiles can take versioned parameters only
after validation. New native operations, changed callback ownership, Lua
adapter code and mission settings require their applicable context reload
or new prepared mission. No live DLL replacement or template rerun implied.
Keep the existing file/log route as the N03 comparison baseline.

N02 local design gate complete. NA01–18 are unexecuted specifications.
Open implementation gates include native loader and ABI proof, actual MIZ
comparison, syntax in the target environment, caller coverage through
aliases and generated branches, measured bounds, N03 encoding, N04 startup,
N05 durability and N10 fault injection. These are tracked dependencies.
Any unmapped active write blocks migration. No production change approved.

## 5. Reproducible lexical index

The following index covers 103 source-token/file pairs. Search explicit
DCS namespaces, colon getter/setter names and selected method references,
excluding whole-line comments. Count each token at most once per line.
Constants, presence checks and strings can also match. The index supports
review of the caller table above, not runtime coverage or a complete AST.

### assembled.lua

| Source token | Lines | Locations |
|---|---:|---|
| `.destroy` | 2 | 1704, 3383 |
| `:addItem` | 1 | 2135 |
| `:autoCapture` | 1 | 1781 |
| `:destroy` | 11 | 535, 1525, 3449, 3575, 3673, 3797, 3834, 4211, 4269, 4404, 6224 |
| `:getAmmo` | 2 | 6137, 6691 |
| `:getCategory` | 3 | 747, 787, 5493 |
| `:getCoalition` | 26 | 385, 505, 661, 747, 788, 804, 1782, 1783, 1819, 2183, 4146, 4188, 4285, 4313, 4434, 4513, 4687, 4876, 5157, 5295, 5493, 5782, 5995, 6222, 6358, 6476 |
| `:getController` | 6 | 739, 1089, 2763, 3618, 4707, 6135 |
| `:getDesc` | 6 | 429, 685, 986, 1759, 4189, 5498 |
| `:getDetectedTargets` | 1 | 741 |
| `:getFuel` | 2 | 987, 6339 |
| `:getGroup` | 11 | 506, 985, 1070, 1084, 4689, 5160, 5314, 5511, 6041, 6223, 6697 |
| `:getID` | 63 | 385, 387, 507, 531, 532, 560, 581, 756, 805, 869, 888, 892, 919, 929, 1004, 1073, 1636, 1637, 1643, 1646, 2890, 3132, 3288, 3289, 3299, 3303, 3340, 3365, 3368, 3378, 3379, 3429, 3439, 3446, 3530, 3531, 3541, 3544, 3589, 3596, 3613, 3652, 3662, 3690, 3732, 3733, 3972, 4190, 4349, 4882, 5161, 5316, 5494, 5513, 5646, 6031, 6044, 6181, 6286, 6358, 6471, 6495, 6697 |
| `:getInventory` | 4 | 1194, 1993, 4192, 4524 |
| `:getItemCount` | 15 | 1209, 1213, 1914, 1985, 2000, 2003, 2012, 2017, 2034, 2069, 2083, 2136, 4203, 4527, 4529 |
| `:getLife` | 26 | 804, 934, 993, 1049, 1496, 1643, 1647, 1816, 3556, 3654, 3735, 4225, 4282, 4289, 4313, 4352, 4434, 4513, 4687, 5025, 5034, 5157, 5782, 6069, 6331, 6714 |
| `:getLife0` | 4 | 993, 4289, 4352, 5033 |
| `:getLiquidAmount` | 2 | 4533, 4537 |
| `:getName` | 43 | 387, 426, 505, 507, 660, 994, 1058, 1072, 1073, 1246, 1642, 1759, 1767, 2886, 3034, 3302, 3364, 3379, 3435, 3538, 3594, 3657, 3734, 3814, 3966, 3982, 4690, 5028, 5042, 5171, 5319, 5326, 5328, 5336, 5339, 5340, 5341, 5342, 5343, 5513, 6042, 6224, 6471 |
| `:getParking` | 6 | 411, 624, 673, 1025, 1162, 2340 |
| `:getPlayerName` | 17 | 508, 888, 1041, 1071, 1643, 2891, 3289, 3303, 3364, 3379, 3439, 3540, 3596, 3662, 3733, 4319, 4688 |
| `:getPoint` | 66 | 428, 588, 685, 917, 963, 968, 984, 1000, 1022, 1023, 1086, 1759, 1817, 2315, 2323, 2394, 2564, 2588, 2715, 2733, 2892, 2908, 3042, 3055, 3290, 3304, 3370, 3545, 3546, 3592, 3597, 3599, 3747, 3760, 3771, 3774, 3776, 3814, 3986, 4129, 4150, 4286, 4314, 4315, 4434, 4513, 4582, 4583, 4586, 4672, 4691, 4837, 4841, 5026, 5191, 5223, 5229, 5256, 5497, 5626, 5656, 5782, 6081, 6082, 6242, 6713 |
| `:getPosition` | 2 | 984, 4287 |
| `:getRadioSilentMode` | 1 | 3314 |
| `:getRunways` | 6 | 565, 614, 673, 2395, 2588, 3329 |
| `:getSize` | 1 | 4690 |
| `:getTarget` | 1 | 785 |
| `:getTypeName` | 22 | 505, 661, 960, 1643, 3364, 3540, 3663, 3734, 4285, 4313, 4688, 5031, 5042, 5157, 5159, 5226, 5253, 5313, 5327, 5331, 6222, 6476 |
| `:getUnit` | 3 | 3031, 3363, 3378 |
| `:getUnits` | 17 | 533, 658, 813, 995, 1071, 1085, 1109, 1640, 1813, 3033, 3301, 3430, 3532, 3590, 3653, 5024, 5781 |
| `:getVelocity` | 16 | 552, 984, 1086, 2323, 2892, 3290, 3304, 3369, 3545, 3747, 3771, 3774, 3986, 4318, 5166, 5656 |
| `:getWarehouse` | 8 | 1193, 2059, 2091, 2127, 2184, 2215, 4191, 4523 |
| `:inAir` | 22 | 551, 920, 964, 994, 1083, 1098, 1819, 3289, 3303, 3370, 3379, 3546, 3596, 3744, 5165, 5482, 5655, 5782, 6073, 6181, 6332, 6714 |
| `:isExist` | 81 | 427, 467, 473, 501, 502, 523, 603, 656, 659, 685, 747, 787, 804, 813, 885, 892, 915, 929, 983, 1039, 1071, 1085, 1109, 1490, 1629, 1635, 1640, 1641, 1812, 1816, 3030, 3034, 3288, 3289, 3299, 3358, 3362, 3364, 3378, 3379, 3419, 3434, 3518, 3527, 3540, 3589, 3596, 3650, 3654, 3690, 3691, 3715, 4146, 4188, 4211, 4222, 4269, 4282, 4313, 4352, 4418, 4434, 4513, 4687, 4882, 5023, 5025, 5157, 5295, 5359, 5492, 5512, 5728, 5780, 5782, 6012, 6031, 6042, 6222, 6358, 6711 |
| `:setCoalition` | 1 | 1782 |
| `:setItem` | 4 | 1212, 2002, 2016, 2082 |
| `:setLiquidAmount` | 1 | 4536 |
| `:setRadioSilentMode` | 1 | 3319 |
| `:setSpeed` | 1 | 2764 |
| `:setTask` | 3 | 1090, 3619, 4707 |
| `Airbase.Category` | 3 | 685, 1760, 4189 |
| `Airbase.getByName` | 10 | 384, 1320, 1751, 4145, 4167, 4187, 4210, 4221, 4522, 5293 |
| `Group.Category` | 13 | 464, 646, 811, 875, 1120, 1809, 2844, 3259, 3344, 5017, 5652, 6306, 6761 |
| `Group.getByName` | 30 | 466, 499, 521, 638, 655, 891, 916, 1106, 1117, 1627, 3287, 3298, 3356, 3377, 3418, 3516, 3588, 3687, 3854, 4241, 4268, 5635, 5727, 5743, 5778, 6010, 6220, 6280, 6357, 6743 |
| `Object.Category` | 7 | 422, 423, 424, 602, 747, 787, 5493 |
| `StaticObject.getByName` | 4 | 1489, 4167, 4210, 4223 |
| `Unit.Category` | 14 | 402, 403, 644, 1608, 4246, 4446, 4479, 4624, 5238, 5505, 5507, 5570, 5574, 5745 |
| `Unit.getByName` | 25 | 472, 500, 522, 641, 884, 909, 982, 1038, 1117, 4255, 4281, 4312, 4417, 4433, 4512, 4686, 5156, 5358, 5635, 6011, 6030, 6221, 6280, 6686, 6743 |
| `Unit.getDescByName` | 11 | 400, 643, 1607, 4245, 4445, 4478, 4623, 5237, 5569, 5572, 5744 |
| `a_unit_set_life_percentage` | 2 | 4333, 4351 |
| `atmosphere.getWind` | 3 | 2594, 2716, 2734 |
| `coalition.addGroup` | 2 | 492, 646 |
| `coalition.addStaticObject` | 2 | 1512, 4181 |
| `coalition.getCountries` | 4 | 1478, 1479, 6567, 6568 |
| `coalition.getCountryCoalition` | 1 | 6579 |
| `coalition.getGroups` | 4 | 812, 1809, 4881, 5021 |
| `coalition.getPlayers` | 4 | 809, 955, 5162, 5311 |
| `coalition.neutrals` | 1 | 6573 |
| `coalition.side` | 26 | 127, 789, 801, 819, 1479, 1792, 1857, 4874, 4923, 5019, 5483, 5485, 5486, 5493, 5772, 5782, 5995, 6044, 6132, 6222, 6358, 6476, 6568, 6580, 6671, 6760 |
| `coord.LLtoLO` | 1 | 2909 |
| `env.info` | 2 | 143, 1226 |
| `env.mission` | 2 | 4018, 6573 |
| `env.warning` | 1 | 145 |
| `land.getClosestPointOnRoads` | 3 | 4698, 4699, 4700 |
| `land.getHeight` | 18 | 595, 709, 712, 1385, 1391, 2594, 3068, 3098, 3103, 3163, 3775, 4176, 4694, 5630, 5659, 6255, 6259, 6646 |
| `land.getSurfaceType` | 10 | 706, 1390, 2818, 2823, 2911, 3155, 3207, 4175, 4659, 5269 |
| `loadstring` | 2 | 2603, 2604 |
| `missionCommands.addCommandForGroup` | 7 | 5328, 5336, 5339, 5340, 5341, 5342, 5343 |
| `missionCommands.addSubMenuForGroup` | 2 | 5324, 5330 |
| `missionCommands.removeItemForGroup` | 2 | 5320, 5350 |
| `net.dostring_in` | 3 | 4332, 4333, 4351 |
| `setfenv` | 2 | 2603, 2607 |
| `timer.getTime` | 27 | 132, 380, 794, 979, 994, 1181, 1225, 1247, 1250, 2279, 2280, 2592, 2713, 2897, 3989, 4229, 4301, 4575, 4739, 5977, 5981, 6481, 6490, 6501, 6888, 6893, 6908 |
| `timer.scheduleFunction` | 2 | 380, 7206 |
| `trigger.action.circleToAll` | 2 | 361, 4567 |
| `trigger.action.lineToAll` | 1 | 6534 |
| `trigger.action.markToCoalition` | 1 | 4746 |
| `trigger.action.outText` | 2 | 6914, 6915 |
| `trigger.action.outTextForCoalition` | 4 | 1847, 1848, 4118, 4119 |
| `trigger.action.outTextForGroup` | 1 | 5152 |
| `trigger.action.quadToAll` | 1 | 359 |
| `trigger.action.removeMark` | 5 | 357, 4554, 4893, 4907, 6529 |
| `trigger.action.setUnitInternalCargo` | 2 | 5170, 5171 |
| `trigger.action.signalFlare` | 2 | 3762, 3763 |
| `trigger.action.textToAll` | 2 | 363, 4571 |
| `world.VolumeType` | 2 | 425, 602 |
| `world.addEventHandler` | 5 | 841, 1242, 3962, 4976, 6464 |
| `world.event` | 2 | 781, 1241 |
| `world.getAirbases` | 3 | 682, 1758, 2050 |
| `world.getMarkPanels` | 1 | 4900 |
| `world.searchObjects` | 2 | 425, 602 |

### rebuild/StasiDebugHook.lua

| Source token | Lines | Locations |
|---|---:|---|
| `DCS.getModelTime` | 4 | 136, 137, 176, 177 |
| `DCS.getRealTime` | 1 | 164 |
| `DCS.isServer` | 5 | 114, 120, 123, 129, 163 |
| `DCS.setUserCallbacks` | 1 | 305 |
| `io.open` | 10 | 39, 148, 173, 186, 205, 217, 237, 247, 275, 294 |
| `lfs.writedir` | 10 | 4, 19, 20, 173, 186, 205, 217, 237, 275, 294 |
| `net.dostring_in` | 6 | 144, 196, 213, 225, 244, 291 |
| `net.force_player_slot` | 1 | 88 |
| `net.get_player_info` | 3 | 77, 78, 80 |
| `net.get_player_list` | 2 | 45, 96 |
| `net.send_chat` | 1 | 55 |
| `net.send_chat_to` | 1 | 44 |

