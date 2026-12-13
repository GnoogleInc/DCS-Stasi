--**UNIT HANDLER**--
-- AS_NATIVE_IDENTITY_BEGIN
AS_NATIVE_IDENTITY = {}
function AS_NATIVE_IDENTITY.resolve(registry,name,id)
    if not name or id==nil then return nil end
    local obj=registry.getByName(name)
    if not obj or not obj:isExist() or obj:getID()~=id then return nil end
    return obj
end
-- AS_NATIVE_IDENTITY_END
UnitHandler = {}
do
    ---@param zone ZoneHandler
    ---@param max_tries number|nil
    ---@param clear_radius number|nil
    ---@param runway_clear_radius number|nil -- for taxiways also
    ---@return vec2
    function UnitHandler.findClearPoint(zone, max_tries, clear_radius, runway_clear_radius, strict)
        max_tries = max_tries or 6
        clear_radius = clear_radius or 50
        local last
        local runway=land.SurfaceType.RUNWAY
        local r=runway_clear_radius or 0
        local offsets={{0,0},{-r,r},{-r,-r},{r,r},{r,-r}}
        for i=1,max_tries do
            local p=mist.getRandomPointInZone(zone.name,Config.unit_spawn_inner_radius)
            if p then
                -- MIST's terrain validator mutates vec3 inputs. Always pass a fresh vec2.
                local candidate={x=p.x,y=p.z or p.y}
                if land.getSurfaceType(candidate)==land.SurfaceType.LAND then
                    last=candidate
                    local blocked=false
                    if r>0 then
                        for j=2,#offsets do
                            local o=offsets[j]
                            if land.getSurfaceType({x=candidate.x+o[1],y=candidate.y+o[2]})==runway then blocked=true break end
                        end
                    end
                    if not blocked then
                        local center={x=candidate.x,y=land.getHeight(candidate),z=candidate.y}
                        local vol={id=world.VolumeType.SPHERE,params={point=center,radius=clear_radius}}
                        AS_TRACE.call("crossfire:20189 world.searchObjects",world.searchObjects,{Object.Category.UNIT,Object.Category.STATIC},vol,function() blocked=true return false end)
                        if not blocked then return candidate end
                    end
                end
            end
        end
        -- Legacy garrison callers retain their previous fallback; structures may not.
        if strict then return nil end
        return last or mist.utils.makeVec2(zone.zone.point)
    end

    ---@param group_name string
    ---@param from_zone ZoneHandler
    function UnitHandler.abortHeliCapture(group_name, from_zone)
        local group = Group.getByName(group_name)
        if not group or not group:isExist() then return end

        local HELO_LZ_TO_MAX_RADIUS_FROM_CENTER = 200 --meters
        local max_radius = from_zone.zone.radius or 200
        if from_zone.zone.radius > HELO_LZ_TO_MAX_RADIUS_FROM_CENTER then max_radius = HELO_LZ_TO_MAX_RADIUS_FROM_CENTER end

        local safe_lz_pos = utils.rndPointFromCenter(from_zone.zone.point,15,max_radius)
        for i=0,10 do
            if from_zone:isPointClearOfUnits(safe_lz_pos,30) then
                break
            else safe_lz_pos = utils.rndPointFromCenter(from_zone.zone.point,15,max_radius) end
        end

        local helo_controller = AS_TRACE.method("crossfire:20217 getController",group,"getController")

        if not helo_controller then return end
        local group_id=group:getID()
        helo_controller:resetTask()

        AS_TRACE.schedule("crossfire:20221",function ()
            local current=AS_NATIVE_IDENTITY.resolve(Group,group_name,group_id)
            if not current then return end
            local controller=AS_TRACE.method("aborted capture fresh controller",current,"getController")
            if not controller then return end
            AS_TRACE.method("crossfire:20222 setTask",controller,"setTask",{
                id = "Land",
                params = {
                    x = safe_lz_pos.x,
                    y = safe_lz_pos.z
                }
            })
        end, {}, timer.getTime()+2)


        helo_controller:setOption(AI.Option.Air.id.REACTION_ON_THREAT,
            AI.Option.Air.val.REACTION_ON_THREAT.PASSIVE_DEFENCE)

        -- set aborted flag if not already set
        local heli = EnrouteManager:findByGroup(group_name)
        if heli then  heli.aborted = true end

    end

    ---@param potential_birth_zone ZoneHandler
    function UnitHandler.checkRedirectAbortedCaptureHeli(potential_birth_zone)
        -- MissionLogger:info("Checking for potential aborted heli redirect")
        for _,heli in ipairs(EnrouteManager.enroutes) do
            if heli.from_zone.name == potential_birth_zone.name and heli.aborted then
                local closest_zone, _ = potential_birth_zone:getClosestZone(heli.side)
                if closest_zone then
                    UnitHandler.abortHeliCapture(heli.group_name, closest_zone)
                    heli.from_zone = closest_zone
                    MissionLogger:info("Aborted Helo capture redirected to closest zone: " ..heli.group_name .. " to zone: " .. closest_zone.zone.name)
                else
                    MissionLogger:info("Aborted Helo capture could not be redirected, no closest zone found, destroying it: " ..heli.group_name)
                    local group = Group.getByName(heli.group_name)
                    if group and group:isExist() then AS_TRACE.method("crossfire:20254 destroy",group,"destroy") end
                    EnrouteManager:remove(heli.group_name)
                end
            end
        end
    end

    ---@param convoy_group Group
    ---@return boolean
    function UnitHandler.checkConvoyMoving(convoy_group)
            -- group must exist
            if not convoy_group or not convoy_group.isExist or not convoy_group:isExist() then return false end

            local units = convoy_group.getUnits and convoy_group:getUnits() or {}
            if #units == 0 then return false end

            for _, un in ipairs(units) do
                if un and un.isExist and un:isExist() then
                    local vel = un.getVelocity and un:getVelocity()
                    if vel then
                        if (mist.vec.mag(vel) or 0) > 0.1 then
                            return true
                        end
                    end
                end
            end
            return false
    end

    --- Update the units in the zone depending on tier and side
    ---@param zone ZoneHandler
    function UnitHandler.updateZoneUnits(zone)
        if zone and zone.side == coalition.side.BLUE then return end
        local survivors=Anti.redCount(zone)
        if AS_GROUND_STREAM then AS_GROUND_STREAM.forgetZone(zone) end
        -- first remove all existing units
        for _, group_name in pairs(zone.linked_groups) do
            local group = Group.getByName(group_name)
            if group and group:isExist() then
                AS_TRACE.method("crossfire:20292 destroy",group,"destroy")
            end
        end
        zone.linked_groups = {}

        -- then respawn new units
        UnitHandler.initZoneUnits(zone,survivors,false)

    end

    local function bumpZoneStat(zone, spawned_any)
        if not spawned_any then return end
        local red = (zone.side == coalition.side.RED)
        local zt = zone.zone_type
        if zt == ZoneTypes.STRONGPOINT then
            if red then stats.red_strongpoints = stats.red_strongpoints + 1
            else stats.blue_strongpoints = stats.blue_strongpoints + 1 end
        elseif zt == ZoneTypes.LOGISTICS then
            if red then stats.red_logistics_zone = stats.red_logistics_zone + 1
            else stats.blue_logistics_zone = stats.blue_logistics_zone + 1 end
        elseif zt == ZoneTypes.SAMSITE then
            if red then stats.red_sam_sites = stats.red_sam_sites + 1
            else stats.blue_sam_sites = stats.blue_sam_sites + 1 end
        elseif zt == ZoneTypes.COMMS then
            if red then stats.red_comms_zones = stats.red_comms_zones + 1
            else stats.blue_comms_zones = stats.blue_comms_zones + 1 end
        elseif zt == ZoneTypes.EWSITE then
            if red then stats.red_ew_zones = stats.red_ew_zones + 1
            else stats.blue_ew_zones = stats.blue_ew_zones + 1 end
        elseif zt == ZoneTypes.AIRBASE then
            if red then stats.red_airbases = stats.red_airbases + 1
            else stats.blue_airbases = stats.blue_airbases + 1 end
        elseif zt == ZoneTypes.FARP then
            if red then stats.red_farp_zones = stats.red_farp_zones + 1
            else stats.blue_farp_zones = stats.blue_farp_zones + 1 end
        end
    end

    ---@param zone ZoneHandler
    function UnitHandler.initZoneUnits(zone,allowed,restore)
        if zone and zone.side == coalition.side.BLUE and zone.name ~= (scenario and scenario.blue_airbase) then return end
        if not zone or zone.side == coalition.side.NEUTRAL then return end
        if zone.zone_type == nil then return end

        local budget=Anti.redLimit(zone,allowed)
        if budget then budget.restore=restore end
        local compositions = UnitComposer.compose(zone)
        local spawned_any = false

        local spawn_country = (zone.side == coalition.side.BLUE)
            and country.id.CJTF_BLUE or country.id.CJTF_RED

        for _, comp in ipairs(compositions) do
            local gt = comp.group_table
            if gt and gt.units and Anti.limitGroup(gt,budget) then
                local deferred = AS_GROUND_STREAM and AS_GROUND_STREAM.register(zone,gt,spawn_country,comp.role,
                    comp.role=='sam_supply' and ((zone.zone_type==ZoneTypes.SAMSITE and (({SHORTRANGE=70000,MEDIUMRANGE=110000,LONGRANGE=205000})[zone.sam_classification] or 205000)) or 110000) or nil)
                local grp
                if not deferred then grp = AS_TRACE.call("crossfire:20347 coalition.addGroup",coalition.addGroup,spawn_country, Group.Category.GROUND, gt) end
                if deferred or (grp and grp:getUnit(1)) then
                    Anti.recordGroup(zone,gt,budget)
                    table.insert(zone.linked_groups, gt.name)
                    spawned_any = true
                else
                    MissionLogger:error("[UnitHandler] addGroup failed for ".. tostring(gt.name) .. " (" .. tostring(comp.country) .. ")")
                end
            end
        end

        bumpZoneStat(zone, spawned_any)
    end

    ---@param zone ZoneHandler
    ---@return boolean
    function UnitHandler.initStatics(zone)
        if zone.side == coalition.side.NEUTRAL
        and not (zone.zone_type == ZoneTypes.COMMS and zone.comms_tower_intact == true) then
            return false
        end
        local country_name = 82 -- UN Peace Keepers

        if zone.zone_type == ZoneTypes.LOGISTICS or zone.zone_type == ZoneTypes.AIRBASE
        or zone.zone_type == ZoneTypes.FARP then
            if zone.ammo_depot_intact == false then return false end

            local depot_point = UnitHandler.findClearPoint(zone,30,200,40,true)
            if not depot_point then
                zone.ammo_depot_intact=false
                zone.ammo_depot_last_destroyed=timer.getTime()-(Config.ammo_depot_respawn_time or 65*60)
                MissionLogger:info("Placement deferred: no clear depot position in "..zone.name)
                return false
            end

            local supply_static = EraSystem.getSupplyStatic()

            local ammo_depot = AS_TRACE.call("crossfire:20378 mist.dynAddStatic",mist.dynAddStatic,{
                type = supply_static.type,
                country = country_name,
                category = supply_static.category,
                x = depot_point.x,
                y = depot_point.y
            })
            if ammo_depot then
                zone.ammo_depot_intact = true
                zone.linked_ammo_depot = ammo_depot.name
                zone.ammo_depot_last_destroyed = nil
                table.insert(zone.linked_statics, ammo_depot.name)
                return true
            end

        elseif zone.zone_type == ZoneTypes.COMMS then
            if zone.comms_tower_intact == false then return false end
            local point = UnitHandler.findClearPoint(zone,30,50,nil,true)
            if not point then
                zone.comms_tower_intact=false
                zone.comms_tower_last_destroyed=timer.getTime()-Config.comms_tower_respawn_time
                MissionLogger:info("Placement deferred: no clear comms position in "..zone.name)
                return false
            end

            local comms_tower = AS_TRACE.call("crossfire:20397 mist.dynAddStatic",mist.dynAddStatic,{
                type = "Comms tower M",
                country = country_name,
                category = "Fortifications",
                x = point.x,
                y = point.y})
            if comms_tower then
                zone.comms_tower_intact = true
                zone.linked_comms_tower = comms_tower.name

                utils.editCommsAntennasCount(zone.side, 1)

                table.insert(zone.linked_statics, comms_tower.name)
                return true
            else
                MissionLogger:error("Could not spawn comms tower for ".. zone.name)
            end
        end
        return false
    end

    ---@return table<string, boolean> set of late-activated group names -> true
    local function getLateActivatedGroupNames()
        local names = {}
        local mission = env and env.mission
        local coalitions = mission and mission.coalition
        if not coalitions then return names end
        for _, coal in pairs(coalitions) do
            if type(coal) == "table" and coal.country then
                for _, country in pairs(coal.country) do
                    if type(country) == "table" then
                        for _, cat in pairs(country) do
                            if type(cat) == "table" and cat.group then
                                for _, group in pairs(cat.group) do
                                    if type(group) == "table" and group.name
                                       and group.lateActivation then
                                        names[group.name] = true
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
        return names
    end

    local function isLogisticsAssetUsed(asset_key)
        if asset_key == "capture_helicopter"
        or asset_key == "reinforcement_helicopter"
        or asset_key == "LHA_capture_helicopter" then
            return EraSystem.isHelicopterEraCapable()
        end
        if asset_key == "resupply_aircraft" then
            return EraSystem.isAirResupplyEraCapable()
        end
        return true
    end

    ---@return table[] list of { name=string, path=string, own_entry=boolean }
    local function collectCommonAssetTemplateRefs()
        local refs = {}
        local assets = GroupData and GroupData.COMMON_ASSETS
        if not assets then return refs end
        for side_key, side_tbl in pairs(assets) do
            if type(side_tbl) == "table" then
                for asset_key, asset_val in pairs(side_tbl) do
                    if isLogisticsAssetUsed(asset_key) then
                        -- The actual spawn target (with fallback) ...
                        local resolved = EraSystem.resolveTaskTemplateName(asset_val)
                        -- ... and whether it is the active era's OWN entry.
                        local strict = EraSystem.resolveTaskTemplateNameStrict(asset_val)
                        if type(resolved) == "string" then
                            refs[#refs + 1] = {
                                name = resolved,
                                path = "COMMON_ASSETS." .. tostring(side_key) .. "." .. tostring(asset_key),
                                own_entry = (strict ~= nil),
                            }
                        end
                    end
                end
            end
        end
        return refs
    end

    ---@return boolean ok true when every referenced group was found
    function UnitHandler.validateGroupTemplates()
        local refs = collectCommonAssetTemplateRefs()
        local coalitions = env.mission and env.mission.coalition
        local matches = true
        for _, ref in ipairs(refs) do
            local p = AS_STATIC_DATA.templates[ref.name]
            local coal = p and coalitions and coalitions[p[1]]
            local country = coal and coal.country and coal.country[p[2]]
            local category = country and country[p[3]]
            local group = category and category.group and category.group[p[4]]
            if not group or group.name ~= ref.name or not group.lateActivation then matches=false;break end
        end
        if matches then
            MissionLogger:info("Build-time group template registry verified: "..#refs.." references.")
            return true
        end
        MissionLogger:info("Template registry differs from mission; running full validation.")
        local present = getLateActivatedGroupNames()

        local missing_paths = {}   -- name -> { path, ... }
        local missing_own = {}     -- name -> boolean (any ref was an own-entry)
        local missing_order = {}   -- preserves first-seen order for stable output
        for _, ref in ipairs(refs) do
            if not present[ref.name] then
                if not missing_paths[ref.name] then
                    missing_paths[ref.name] = {}
                    missing_order[#missing_order + 1] = ref.name
                end
                table.insert(missing_paths[ref.name], ref.path)
                missing_own[ref.name] = missing_own[ref.name] or ref.own_entry
            end
        end

        if #missing_order == 0 then
            MissionLogger:info("Group template validation passed: all referenced late-activated groups exist.")
            return true
        end

        for _, name in ipairs(missing_order) do
            local paths = table.concat(missing_paths[name], ", ")
            local advice
            if missing_own[name] then
                advice = "Create that group in the mission editor (Late Activation, exact name), "
                    .. "OR remove the per-era entry so it falls back to the base/MODERN group."
            else
                advice = "Check the mission editor for a missing/renamed/typo group name. "
                    .. "It must match EXACTLY and be set to Late Activation."
            end
            env.error(string.format(
                "CONFIG ERROR: late-activated group '%s' referenced by %s was not found in the mission. %s",
                tostring(name), paths, advice), true)
        end

        MissionLogger:error(string.format(
            "Group template validation FAILED: %d referenced group(s) missing from the mission.", #missing_order))
        return false
    end

    ---@param zone ZoneHandler
    ---@param restock boolean
    function UnitHandler.initFARP(zone,restock)
        if zone.zone_type ~= ZoneTypes.FARP then return end
        if zone.side == coalition.side.NEUTRAL then return end

        local country_name_id
        if zone.side == coalition.side.BLUE then
            country_name_id = country.id.CJTF_BLUE
            stats.blue_farp_zones = stats.blue_farp_zones +1
        else 
            country_name_id = country.id.CJTF_RED
            stats.red_farp_zones = stats.red_farp_zones +1
        end

        -- Base coordinates for the zone center (where the FARP pad goes)
        local base_x = zone.zone.point.x
        local base_y = zone.zone.point.z -- DCS world Z coordinate is Lua's Y

        -- Unique callsign/frequency per FARP zone so pads don't collide on ATC.
        local heliport_callsign_id = ((zone.zone.id - 1) % 10) + 1
        local heliport_frequency = string.format("%.1f", 127.5 + (heliport_callsign_id - 1))

        -- Statics to spawn, laid out on the pad itself
        local farp_statics_to_spawn = Config.farp_assets.statics

        -- Spawn the Statics
        for _, static_data in ipairs(farp_statics_to_spawn) do
            local static_point = {
                x = base_x + static_data.offset_x,
                y = base_y + static_data.offset_y
            }

            -- Skip re-spawning the pad if this zone already has one linked (e.g. on restock).
            if not (zone.linked_farp and static_data.type == "FARP") then

                if static_data.type ~= "FARP" then
                    local new_static = AS_TRACE.call("crossfire:20565 mist.dynAddStatic",mist.dynAddStatic,{
                            type = static_data.type,
                            shape_name = static_data.shape_name,
                            country = country_name_id,
                            category = static_data.category,
                            x = static_point.x,
                            y = static_point.y,
                            heading = 0
                    })
                    if new_static and new_static.name then
                        table.insert(zone.linked_statics, new_static.name)
                    end
                else
                    local new_static = AS_TRACE.call("crossfire:20578 coalition.addStaticObject",coalition.addStaticObject,country_name_id, {
                        ["category"] = static_data.category,
                        ["shape_name"] = static_data.shape_name,
                        ["type"] = static_data.type,
                        ["unitId"] = mist.getNextUnitId(),
                        ["x"] = static_point.x,
                        ["y"] = static_point.y,
                        ["name"] = "FARP " .. zone.name,
                        ["heading"] = 0,
                        ["dead"] = false,
                        ["dynamicSpawn"] = true,
                        ["allowHotStart"] = true,
                        ["heliport_frequency"] = heliport_frequency,
                        ["heliport_modulation"] = 0,
                        ["heliport_callsign_id"] = heliport_callsign_id
                    })

                    if new_static and new_static.getName then
                        zone.linked_farp = new_static:getName()
                    end
                end
            end
        end

        -- Add to warehouse
        if zone.linked_farp then
            if restock then
                AS_TRACE.schedule("crossfire:20605",function()
                    WarehouseManager:clearWarehouse(zone.linked_farp)
                    WarehouseManager:attributeAirbaseStock(zone.linked_farp, zone.side, {StockTypes.FARP})
                end, {}, timer.getTime()+1)
            end
            WarehouseManager:addLiquids(zone.linked_farp)
        end

        local group_spawn_point = {
            x = base_x + Config.farp_assets.vehicles.offset_x,
            y = base_y + Config.farp_assets.vehicles.offset_y
        }
        
        -- Vehicle group
        local group_template_name_side
        if zone.side == coalition.side.RED then
            group_template_name_side = GroupData.COMMON_ASSETS.RED.farp
        else
            group_template_name_side = GroupData.COMMON_ASSETS.BLUE.farp
        end
        local group_template_name = EraSystem.resolveTaskTemplateName(group_template_name_side)

        if group_template_name then
            local vehicles_gr = mist.teleportToPoint({
                groupName = group_template_name,
                point = group_spawn_point,
                action = 'clone',
                disperse = false,
                initTasks = true,
                anyTerrain = true
            })

            if vehicles_gr and vehicles_gr.name then
                table.insert(zone.linked_groups, vehicles_gr.name)
            end
        end
    end

    function UnitHandler.carrierCheck()

        local function destroyShip(unit_name, label)
            if not unit_name then return end

            local ship_unit = Unit.getByName(unit_name)
            if not ship_unit or not ship_unit:isExist() then return end

            local ship_group = ship_unit:getGroup()
            if ship_group and ship_group:isExist() then
                MissionLogger:info("Destroying " .. label .. " as per scenario settings...")
                AS_TRACE.method("crossfire:20654 destroy",ship_group,"destroy")
            end
        end

        local carrier_data = Config.carrier_setup
        if carrier_data and not carrier_data.enabled then
            destroyShip(carrier_data.carrier_unit_name, "carrier")
        end

        local lha_data = Config.lha_setup
        if lha_data and not lha_data.enabled then
            destroyShip(lha_data.lha_unit_name, "LHA")
        end
    end

    ---@param group_name string|nil cargo group to despawn after the drop; nil for an instant (aircraft-less) resupply
    ---@param airbase_name string
    ---@param side coalition.side
    ---@param stock_types StockTypes[]|nil if none are provided, a random stock type will be chosen
    function UnitHandler.simulateResupply(group_name,airbase_name, side, stock_types)
        local possible_stocks_rnd =
            {
                {
                    out_text = "AA Aircraft, AA Long Range and AA Short Range missiles",
                    stocks = {
                        StockTypes.AA_AIRCRAFT,
                        StockTypes.AIR_AIR_LONG_RANGE,
                        StockTypes.AIR_AIR_SHORT_RANGE,
                    },
                },
                {
                    out_text = "AG and Cargo Aircraft",
                    stocks = {
                        StockTypes.CARGO_AIRCRAFT,
                        StockTypes.AG_AIRCRAFT,
                    },
                },
                {
                    out_text = "AG Missiles and Rockets",
                    stocks = {
                        StockTypes.AIR_GROUND_GUIDED_MISSILES,
                        StockTypes.AIR_GROUND_ROCKETS,
                    },
                },
                {
                    out_text = "AG Unguided and Guided Bombs",
                    stocks = {
                        StockTypes.AIR_GROUND_BOMBS,
                        StockTypes.AIR_GROUND_GUIDED_BOMBS,
                    },
                },
                {
                    out_text = "ECM, TGPs and Misc Equipment",
                    stocks = {
                        StockTypes.ECM,
                        StockTypes.TGP,
                        StockTypes.MISC,
                    },
                },
            }

        if not stock_types then
            stock_types = stock_types or {}
        end

        local stock_type_choice = possible_stocks_rnd[math.random(1,#possible_stocks_rnd)]

        local out_text = ""
        local chosen_stocks = {}
        if #stock_types == 0 and Config.random_resupply_types then
            chosen_stocks = stock_type_choice.stocks
            out_text = stock_type_choice.out_text
        elseif #stock_types == 0 and not Config.random_resupply_types then
            chosen_stocks = {StockTypes.INITIAL}
            out_text = "Initial Stock Package"
        else
            chosen_stocks = mist.utils.deepCopy(stock_types)
            local stock_descs = {
                [StockTypes.AA_AIRCRAFT] = "AA Aircraft",
                [StockTypes.AIR_AIR_LONG_RANGE] = "A/A Long Range Missiles",
                [StockTypes.AIR_AIR_SHORT_RANGE] = "A/A Short Range Missiles",
                [StockTypes.CARGO_AIRCRAFT] = "Cargo Aircraft",
                [StockTypes.LOGISTICS_HELICOPTER] = "Logistics Helicopters",
                [StockTypes.ATTACK_HELICOPTER] = "Attack Helicopters",
                [StockTypes.FUEL_TANKS] = "Fuel Tanks",
                [StockTypes.AG_AIRCRAFT] = "AG Aircraft",
                [StockTypes.AIR_GROUND_GUIDED_MISSILES] = "A/G Missiles",
                [StockTypes.AIR_GROUND_ROCKETS] = "A/G Rockets",
                [StockTypes.AIR_GROUND_BOMBS] = "A/G Unguided Bombs",
                [StockTypes.AIR_GROUND_GUIDED_BOMBS] = "A/G Guided Bombs",
                [StockTypes.ECM] = "ECM Equipment",
                [StockTypes.TGP] = "TGP",
                [StockTypes.MISC] = "Misc Equipment",
                [StockTypes.INITIAL] = "Initial Stock Package",
            }
            for _, stock in ipairs(chosen_stocks) do
                if out_text ~= "" then out_text = out_text .. ", " end
                out_text = out_text .. (stock_descs[stock] or "Misc equipment or aircraft")
            end
        end
        if #chosen_stocks ~= 0 then
            local prefix = (side == coalition.side.RED) and "RED" or "BLUE"
            trigger.action.outTextForCoalition(side, "RESUPPLY Airdrop packaged secured at " .. airbase_name.."\nAssets received: " ..out_text, 10)
            trigger.action.outSoundForCoalition(side, "supply_package_received.ogg")

            MissionLogger:info(prefix .. " Resupply airdrop delivered at " .. airbase_name)

            
            if side == coalition.side.RED then
                WarehouseManager:attributeAirbaseStock(airbase_name, coalition.side.RED, chosen_stocks or {StockTypes.INITIAL})
            else
                local stocks = chosen_stocks or {StockTypes.INITIAL}
                WarehouseManager:attributeAirbaseStock(airbase_name, coalition.side.BLUE, stocks)
            end
        end
        -- group_name is nil for an instant (aircraft-less) resupply: nothing to
        -- de-register or despawn in that case.
        if group_name then
            EnrouteManager:remove(group_name)

            AS_TRACE.schedule("crossfire:20774",function()
                local g = Group.getByName(group_name)
                if g and g:isExist() then
                    MissionLogger:info("Despawning resupply aircraft enroute.")
                    AS_TRACE.method("crossfire:20778 destroy",g,"destroy")
                end
            end, {}, timer.getTime() + 60)
        end
    end

end

---@param zone ZoneHandler
---@param attributes string[]
---@return boolean
function UnitHandler.checkIfZoneHasUnitWithAttributes(zone, attributes)
    local groups_in_zone = zone.linked_groups
    if not groups_in_zone or #groups_in_zone == 0 then return false end
    for _, group_name in ipairs(groups_in_zone) do
        local group = Group.getByName(group_name)
        if group and group:isExist() then
            local units = group:getUnits()
            for _, unit in ipairs(units) do
                if unit and unit:isActive() and unit:isExist() then
                    for _, attr in ipairs(attributes) do
                        if unit:hasAttribute(attr) then
                            return true
                        end
                    end
                end
            end
        end
    end
    return false
end

---@param zone ZoneHandler
---@return Object[]
function UnitHandler.findObjectsInZone(zone)
    local objects = {}
    local volume = zone:calcVolume()
    if not volume then return objects end
    AS_TRACE.call("crossfire:20816 world.searchObjects",world.searchObjects,{Object.Category.CARGO, Object.Category.UNIT, Object.Category.STATIC}, volume, function(obj)
        if obj and obj:isExist() and obj.getVelocity and obj.getTypeName then
            table.insert(objects,obj)
        end
        return true
    end)
    return objects
end

