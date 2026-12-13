--**PERSISTENCE MANAGER**--
---@diagnostic disable: lowercase-global, undefined-global

--[[
    Persistence Manager
    
    Inspired by Dzsek's Pretense persistence script
]]
PersistenceManager = {}
do 

    local codecOK, JSON = false,nil
    if not codecOK then JSON=nil end
    PersistenceManager.codecReady=JSON~=nil
    PersistenceManager.enabled = false
    PersistenceManager.data = {}

    local function cleanJSON(json_text)
        if not json_text or json_text == "" then
            return json_text
        end

        local indent = 0
        local output = {}
        local stack = {}
        local in_string = false
        local escaped = false

        local function append(chunk)
            output[#output + 1] = chunk
        end

        local function current_frame()
            return stack[#stack]
        end

        local function start_value()
            local frame = current_frame()
            if frame and frame.pending_indent then
                append("\n")
                append(string.rep("    ", indent))
                frame.pending_indent = false
            end
            if frame then
                frame.has_content = true
            end
        end

        for i = 1, #json_text do
            local char = json_text:sub(i, i)

            if in_string then
                append(char)
                if escaped then
                    escaped = false
                elseif char == "\\" then
                    escaped = true
                elseif char == '"' then
                    in_string = false
                end
            elseif char == '"' then
                start_value()
                in_string = true
                append(char)
            elseif char == '{' or char == '[' then
                start_value()
                append(char)
                indent = indent + 1
                stack[#stack + 1] = {
                    close = char == '{' and '}' or ']',
                    has_content = false,
                    pending_indent = true
                }
            elseif char == '}' or char == ']' then
                local frame = current_frame()
                if frame then
                    if frame.has_content then
                        append("\n")
                        indent = math.max(indent - 1, 0)
                        append(string.rep("    ", indent))
                    else
                        indent = math.max(indent - 1, 0)
                    end
                    append(char)
                    stack[#stack] = nil
                else
                    append(char)
                end
            elseif char == ',' then
                append(char)
                local frame = current_frame()
                if frame then
                    frame.pending_indent = true
                end
            elseif char == ':' then
                append(": ")
            elseif char:match("%s") then
                -- Skip insignificant whitespace from the compact encoder.
            else
                start_value()
                append(char)
            end
        end

        return table.concat(output)
    end

    local function copyTable(source_table)
        local copied = {}
        for key, value in pairs(source_table or {}) do
            copied[key] = value
        end
        return copied
    end

    local function restoreIntegerKeys(value, seen)
        if type(value) ~= "table" then return value end

        seen = seen or {}
        if seen[value] then return value end
        seen[value] = true

        local remapped = {}
        for key, child in pairs(value) do
            restoreIntegerKeys(child, seen)

            if type(key) == "string" and key:match("^%-?%d+$") then
                local numeric_key = tonumber(key)
                if numeric_key ~= nil and value[numeric_key] == nil then
                    remapped[numeric_key] = child
                    value[key] = nil
                end
            end
        end

        for numeric_key, child in pairs(remapped) do
            value[numeric_key] = child
        end

        return value
    end

    -- Recovery works with the original io/lfs permissions; os is optional.
    local readRaw=AS_SHARED.read

    local function decode(raw)
        if not raw or raw == "" or not JSON then return nil end
        local ok, data = pcall(function() return JSON:decode(raw) end)
        if ok and type(data) == "table" then return data end
        return nil
    end

    local function validFor(path, data)
        if type(data) ~= "table" then return false end
        if data._crossfire_reset == true then return path:match("mission%.json$") ~= nil end
        if path:match("mission%.json$") then
            return Anti and Anti.validSave(data)
        elseif path:match("config%.json$") then
            return type(data.Config) == "table"
        elseif path:match("user_data%.json$") then
            for key, entry in pairs(data) do
                if type(key) ~= "string" or type(entry) ~= "table" or
                    (type(entry.experience_manager_data) ~= "table" and type(entry.saved_settings) ~= "table") then return false end
            end
        end
        return true
    end

    -- 0.8 verified snapshots
    local function readJSONFile(path)
        local found,best,source=false,nil,nil
        local mission=path:match("mission%.json$")
        for _,suffix in ipairs({"",".bak",".bak2",".tmp"}) do
            local raw=readRaw(path..suffix)
            if raw then
                found=true
                local d=decode(raw)
                if validFor(path,d) then
                    if d._crossfire_reset then
                        if not best then return nil,"reset" end
                    elseif suffix=="" or not mission then return d,"ok"
                    elseif not best or (d.revision or 0)>(best.revision or 0) then best,source=d,suffix end
                end
            end
        end
        if best then
            PersistenceManager.recoveredFrom=source
            MissionLogger:warn("Recovered "..path.." from "..source)
            return best,"ok"
        end
        return nil,found and "invalid" or "missing"
    end

    local writeRaw=AS_SHARED.write

    local function writeJSON(path, data)
        if not JSON then return false end
        local mission=path:match("mission%.json$")
        local ok, raw = pcall(function()
            local encoded=JSON:encode(data)
            if mission then return encoded end
            return cleanJSON(encoded)
        end)
        if not ok or not validFor(path, decode(raw)) then return false end
        -- Protect a recovered stage before reusing its path.
        if mission and PersistenceManager.recoveredFrom==".tmp" then
            local staged=readRaw(path..".tmp")
            if not validFor(path,decode(staged)) or not writeRaw(path,staged) then return false end
            PersistenceManager.recoveredFrom="staged copy"
        end
        -- Stage and verify before changing the last known-good primary.
        if not writeRaw(path .. ".tmp", raw) then return false end
        local old = readRaw(path)
        if validFor(path, decode(old)) then
            local older = readRaw(path .. ".bak")
            if validFor(path, decode(older)) and not writeRaw(path .. ".bak2", older) then return false end
            if not writeRaw(path .. ".bak", old) then return false end
        end
        -- DCS normally sanitizes os. Use atomic replacement where available;
        -- otherwise a verified copy plus the independent backups protects recovery.
        if os and os.rename then
            local moved = os.rename(path .. ".tmp", path)
            if moved then return true end
        end
        return writeRaw(path, raw)
    end

    local dashboardPrevious = nil
    local dashboardTime = nil
    local function dashboardSnapshot(data)
        local now = timer.getTime()
        local prev = dashboardPrevious or {}
        local elapsed = (prev.elapsed_seconds or 0) + math.max(0, now - (dashboardTime or 0))
        local history = prev.history or {}
        local count = {blue=0, red=0, neutral=0}
        for _, z in pairs(data.zones) do
            local k = z.side == coalition.side.BLUE and "blue" or z.side == coalition.side.RED and "red" or "neutral"
            count[k] = count[k] + 1
        end
        local last = history[#history]
        if not last or elapsed - (last.t or 0) >= 600 or last.blue ~= count.blue or last.red ~= count.red or last.neutral ~= count.neutral then
            history[#history+1] = {t=math.floor(elapsed), blue=count.blue, red=count.red, neutral=count.neutral}
            while #history > 480 do table.remove(history,1) end
        end
        local events = prev.events or {}
        local ownership = {}
        for name, z in pairs(data.zones) do
            ownership[name] = z.side
            if prev.ownership and prev.ownership[name] ~= nil and prev.ownership[name] ~= z.side then
                events[#events+1] = {t=math.floor(elapsed), site=name, from=prev.ownership[name], to=z.side}
            end
        end
        while #events > 300 do table.remove(events,1) end
        local taskCounts = {blue={},red={}}
        for _, task in pairs(EnrouteManager.enroutes or {}) do
            local side = task.side == coalition.side.BLUE and "blue" or task.side == coalition.side.RED and "red" or nil
            if side and task.ai_task_type then
                local counts = taskCounts[side]
                counts[task.ai_task_type] = (counts[task.ai_task_type] or 0) + 1
            end
        end
        return {elapsed_seconds=elapsed, history=history, events=events, ownership=ownership, registered_tasks=taskCounts}, now
    end

    local function buildConfigExport()
        return {
            Config = copyTable(Config),
            stats = copyTable(stats),
            GroupData = copyTable(GroupData),
        }
    end

    ---@param theatre_name string
    ---@return string
    function PersistenceManager:fetchDir(theatre_name)
        return (Anti and Anti.path and Anti.path~="" and Anti.path) or (lfs.writedir() .. "Missions/DCS Antistasi Syria/Saves/")
    end

    local function ensurePackagedSaveDir()
        -- 0.21 resolved folder
        if Anti and Anti.root then
            for _,dir in ipairs({Anti.path,Anti.path..'Orders/'}) do
                if lfs.attributes(dir,'mode')~='directory' then
                    lfs.mkdir(dir)
                    if lfs.attributes(dir,'mode')~='directory' then return false end
                end
            end
            return true
        end
        local dir = lfs.writedir()
        for part in string.gmatch("Missions/DCS Antistasi Syria/Saves/", "[^/]+") do
            dir = dir .. part .. "/"
            if lfs.attributes(dir, "mode") ~= "directory" then
                local ok, err = lfs.mkdir(dir)
                if not ok and lfs.attributes(dir, "mode") ~= "directory" then
                    MissionLogger:error("Cannot create Crossfire save directory: " .. dir .. " (" .. tostring(err) .. ")")
                    return false
                end
            end
        end
        return true
    end

    function PersistenceManager:loadUserOverrides()
        if not lfs or not io or not Config or not Config.persistence then return end

        local theatre_name = PersistenceManager:fetchTheatre()
        if not theatre_name then return end

        if not ensurePackagedSaveDir() then return end
        local dir = PersistenceManager:fetchDir(theatre_name)

        local config_path = dir .. "config.json"

        if not lfs.attributes(config_path) and not lfs.attributes(config_path .. ".bak") and not lfs.attributes(config_path .. ".bak2") and not lfs.attributes(config_path .. ".tmp") then
            writeJSON(config_path, buildConfigExport())
            MissionLogger:info("No user config override found, created default file at " .. config_path)
            return
        end

        local config_file = readJSONFile(config_path)

        if not config_file or type(config_file) ~= "table" then
            MissionLogger:error("User config override at " .. config_path .. " is missing or corrupt, using mission defaults.")
            trigger.action.outText("Crossfire: your config.json could not be read and was ignored. Mission defaults are in use.", 30)
            return
        end

        if type(config_file.Config) ~= "table" then
            MissionLogger:error("User config override at " .. config_path .. " is missing its Config table, using mission defaults.")
            trigger.action.outText("Crossfire: your config.json is incomplete and was ignored. Mission defaults are in use.", 30)
            return
        end

        if not config_file.Config._enable_external_config then
            MissionLogger:info("User config override at " .. config_path .. " is disabled via _enable_external_config, using mission defaults.")
            return
        end

        if not PersistenceManager:isCompatibleOverride(config_file, config_path) then
            return
        end

        Config = restoreIntegerKeys(config_file.Config)
        if type(config_file.stats) == "table" then
            stats = restoreIntegerKeys(config_file.stats)
        end
        if type(config_file.GroupData) == "table" then
            GroupData = restoreIntegerKeys(config_file.GroupData)
        end
        MissionLogger:info("Loaded user config override from " .. config_path)
    end

    ---@param config_file table parsed override file
    ---@param config_path string path used for log messages
    ---@return boolean compatible true if safe to apply the override
    function PersistenceManager:isCompatibleOverride(config_file, config_path)
        local file_mission_version = config_file.Config._mission_version
        local file_config_version = config_file.Config._config_file_version

        if file_mission_version ~= Config._mission_version
            or file_config_version ~= Config._config_file_version then

            local detail = string.format(
                "file mission v%s / config v%s, mission expects mission v%s / config v%s",
                tostring(file_mission_version), tostring(file_config_version),
                tostring(Config._mission_version), tostring(Config._config_file_version))

            MissionLogger:warn("User config override at " .. config_path
                .. " is from an older/incompatible mission version (" .. detail
                .. "). Ignoring it and using mission defaults. Delete this file (or back up your edits) to regenerate a fresh, compatible config.")

            trigger.action.outText(
                "Mission info: config settings set to default.\n"
                .. "(A config.json from an older version of this mission was found and skipped.)", 45)

            return false
        end

        return true
    end

    function PersistenceManager:isEnabled()
        if not Config or not Config.persistence then return false end

        if Config.persistence.enable and lfs and io then
            PersistenceManager.enabled = true
            if PersistenceManager:checkPath() then return true end
            PersistenceManager.enabled = false
            trigger.action.outText("Crossfire persistence disabled: could not create campaign Saves folder.", 60)
        elseif Config.persistence.enable then
            PersistenceManager.enabled = false
            trigger.action.outText("Persistence disabled, could not access io or lfs.", 60)
        elseif not Config.persistence.enable then
            trigger.action.outText("Persistence disabled in config.", 60)
        end
        return false
    end


    --- Gathers all mission data into the data table.
    function PersistenceManager:fetchState()
        if not PersistenceManager.enabled then return end
        PersistenceManager.data = {} -- Clear old data
        if Anti and Anti.state then
            if Anti.snapshotCargo then Anti.snapshotCargo() end
            PersistenceManager.data.antistasi = Anti.state
        end

        MissionLogger:info("Attempting save")

        PersistenceManager.data.eras = mist.utils.deepCopy(Config.era_system.eras_selected)
        PersistenceManager.data.scenario = scenario

        PersistenceManager.data.stats = stats

        PersistenceManager.data.zones = {}
        for _, z in ipairs(zones) do
            local zone_data = {
                -- Identity & Configuration
                name = z.name,
                map_point = z.zone and z.zone.point and {x=z.zone.point.x, z=z.zone.point.z} or nil,
                side = z.side,
                level = z.level,
                zone_type = z.zone_type,
                
                -- Type-specific properties
                airbase_name = z.airbase_name,  -- Only for airbases
                sam_classification = z.sam_classification,  -- Only for SAM sites
                
                heli_avail = z.heli_avail or 0,
                attack_convoy = z.attack_convoy or 0,
                
                -- State tracking
                ammo_depot_intact = z.ammo_depot_intact,
                ammo_depot_time_since_destroyed = z.ammo_depot_last_destroyed and (timer.getTime() - z.ammo_depot_last_destroyed) or nil,
                local_supplies = z.local_supplies or 0,

                comms_tower_intact = z.comms_tower_intact,
                comms_tower_time_since_destroyed = z.comms_tower_last_destroyed and (timer.getTime() - z.comms_tower_last_destroyed) or nil,

                -- Zone FARPs are dynamically recreated and may get new object names on restore.
                -- Persist their warehouse inventory with the zone record so we can remap it.
                farp_warehouse_inventory = nil
            }

            if z.zone_type == ZoneTypes.FARP and z.linked_farp then
                local farp_airbase = Airbase.getByName(z.linked_farp)
                if farp_airbase then
                    local farp_warehouse = farp_airbase:getWarehouse()
                    if farp_warehouse then
                        zone_data.farp_warehouse_inventory = AS_TRACE.method("crossfire:13513 getInventory",farp_warehouse,"getInventory")
                    end
                end
            end

            zone_data.redRegular=Anti.redCount(z)
            if AS_GROUND_STREAM then AS_GROUND_STREAM.snapshot(z,zone_data) end
            PersistenceManager.data.zones[z.name] = zone_data
        end

        PersistenceManager.data.warehouses = {}
        for _, z in ipairs(zones) do
            if z.zone_type == ZoneTypes.AIRBASE and z.airbase_name then
                local airbase = Airbase.getByName(z.airbase_name)
                if airbase then
                    local warehouse = airbase:getWarehouse()
                    if warehouse then
                        PersistenceManager.data.warehouses[z.airbase_name] = AS_TRACE.method("save warehouse "..z.airbase_name,warehouse,"getInventory")
                        if z.side==coalition.side.BLUE then PersistenceManager.data.warehouses[z.airbase_name].aircraft={} end -- omit spawn menu counts
                    end
                end
            end
            if z.zone_type == ZoneTypes.FARP and z.linked_farp then
                local farp = Airbase.getByName(z.linked_farp)
                if farp then
                    local warehouse = farp:getWarehouse()
                    if warehouse then
                        PersistenceManager.data.warehouses[z.linked_farp] = AS_TRACE.method("crossfire:13539 getInventory",warehouse,"getInventory")
                    end
                end
            end
        end

        if Config.carrier_setup.enabled and Config.carrier_setup.carrier_unit_name then
            local carrier_names = { Config.carrier_setup.carrier_unit_name }
            if Config.carrier_setup.supercarrier_unit_name then
                table.insert(carrier_names, Config.carrier_setup.supercarrier_unit_name)
            end
            for _, carrier_name in ipairs(carrier_names) do
                local carrier = Airbase.getByName(carrier_name)
                if carrier then
                    local warehouse = carrier:getWarehouse()
                    if warehouse then
                        PersistenceManager.data.warehouses[carrier_name] = AS_TRACE.method("crossfire:13555 getInventory",warehouse,"getInventory")
                    end
                end
            end
        end

        -- Save LHA warehouse
        if Config.lha_setup and Config.lha_setup.enabled and Config.lha_setup.lha_unit_name then
            local lha = Airbase.getByName(Config.lha_setup.lha_unit_name)
            if lha then
                local warehouse = lha:getWarehouse()
                if warehouse then
                    PersistenceManager.data.warehouses[Config.lha_setup.lha_unit_name] = AS_TRACE.method("crossfire:13567 getInventory",warehouse,"getInventory")
                end
            end
        end

        -- Save constructed FARP warehouses and FARP registry
        PersistenceManager.data.ctld_farps = {}
        if ctld.FARPs then
            for _, farp_data in ipairs(ctld.FARPs) do
                if farp_data.farp_name then
                    local farp = Airbase.getByName(farp_data.farp_name)
                    if farp then
                        local warehouse = farp:getWarehouse()
                        if warehouse then
                            PersistenceManager.data.warehouses[farp_data.farp_name] = AS_TRACE.method("crossfire:13581 getInventory",warehouse,"getInventory")
                        end
                    end
                    table.insert(PersistenceManager.data.ctld_farps, {
                        farp_name = farp_data.farp_name,
                        display_name = farp_data.display_name,
                        point = farp_data.point,
                        coalition = farp_data.coalition,
                        linked_zone_name = farp_data.linked_zone and farp_data.linked_zone.name or nil,
                        linked_group = farp_data.linked_group
                    })
                end
            end
        end

        PersistenceManager.data.placed_assets = {}
        if Config.persistence.enable_ctld_persistence then
            for _, asset in ipairs(ctld.placed_assets) do
                -- Handle groups (SAM systems, etc.)
                if asset.is_group and asset.group_name then
                    local group = Group.getByName(asset.group_name)
                    if group and group:isExist() then
                        local units = group:getUnits()
                        local group_units_data = {}
                        
                        -- Check if all units are alive and collect their data
                        for _, unit in ipairs(units) do
                            if unit and unit:isExist() and unit:getLife() > 1
                            and unit.inAir and not unit:inAir() then
                                    table.insert(group_units_data, {
                                        type = unit:getTypeName(),
                                        name = unit:getName(),
                                        point = unit:getPoint(),
                                        heading = mist.getHeading(unit, true) or 0
                                    })
                            end
                        end
                        
                        -- Save group if all units are alive
                        if #group_units_data > 0 then
                            table.insert(PersistenceManager.data.placed_assets, {
                                is_group = true,
                                group_name = asset.group_name,
                                asset_name = asset.asset_name,
                                type = asset.type,
                                coalition = asset.coalition,
                                units = group_units_data
                            })
                        end
                    end
                else
                    -- Handle individual units and statics
                    local obj = nil
                    local obj_exists = false
                    
                    -- Check if it's a static object (cargo crates, FARPs)
                    if asset.type == ctld.AssetTypes.CARGO_CRATES or asset.type == ctld.AssetTypes.STATIC then
                        obj = StaticObject.getByName(asset.unit_name)
                        if obj and obj.isExist and obj:isExist() then
                            obj_exists = true
                        end
                    -- Check if it's a unit (troops, vehicles, unpacked units)
                    elseif asset.type == ctld.AssetTypes.TROOPS or asset.type == ctld.AssetTypes.VEHICLES then
                        obj = Unit.getByName(asset.unit_name)
                        if obj and obj:isExist() and obj:getLife() > 1 then
                            obj_exists = true
                        end
                    end
                    
                    -- Save if object exists and is alive
                    if obj_exists and obj then
                        if asset.type == ctld.AssetTypes.STATIC then
                            
                            table.insert(PersistenceManager.data.placed_assets, {
                                unit_name = asset.unit_name,
                                asset_name = asset.asset_name,
                                category = asset.category,
                                shape_name = asset.shape_name,
                                type = asset.type,
                                point = obj:getPoint(),
                                coalition = asset.coalition,
                                heading = mist.getHeading(obj, true) or 0
                            })
                        elseif not obj:inAir() and (asset.type~=ctld.AssetTypes.CARGO_CRATES or
                            (not obj:getName():match("^CRG:") and (not obj.getLife or obj:getLife()>0))) then
                            table.insert(PersistenceManager.data.placed_assets, {
                                haulId=asset.haulId,
                                part_name=asset.part_name,
                                unit_name = asset.unit_name,
                                asset_name = asset.asset_name,
                                type = asset.type,
                                point = obj:getPoint(),
                                coalition = asset.coalition or obj:getCoalition(),
                                heading = mist.getHeading(obj, true) or 0
                            })
                        end
                    end
                end
            end
            PersistenceManager.data.ctld_last_group_id = mist.getNextGroupId()
            PersistenceManager.data.ctld_last_unit_id = mist.getNextUnitId()
        end
    end

    function PersistenceManager:enroutesRefund()
        local returned={} -- 0.12 survivor inventory

        for _, enroute in ipairs(EnrouteManager.enroutes) do
            local zone_data = nil
            if enroute.from_zone then
                zone_data = PersistenceManager.data.zones[enroute.from_zone.name]
            end

            if zone_data then
                -- Refund Asset Counts to the Save Data
                if enroute.ai_task_type == AITaskTypes.CAPTURE_HELO then
                    zone_data.heli_avail = (zone_data.heli_avail or 0) + 1
                elseif enroute.ai_task_type == AITaskTypes.REINFORCEMENT_HELO
                or enroute.ai_task_type == AITaskTypes.REINFORCEMENT_CONVOY then
                    zone_data.heli_avail = (zone_data.heli_avail or 0) + 1

                    local required_supplies = (Config.operations and Config.operations.upgrade_required_supplies) or 300
                    local level = zone_data.level or 1
                    local cap = (Config.supplies and Config.supplies.supplies_cap and Config.supplies.supplies_cap[level]) or 0
                    zone_data.local_supplies = math.min((zone_data.local_supplies or 0) + required_supplies, cap)
                elseif enroute.ai_task_type == AITaskTypes.ATTACK_CONVOY then
                    zone_data.attack_convoy = (zone_data.attack_convoy or 0) + 1
                end
            end

            -- Refund Aircraft & Payloads to the Warehouse Data
            -- (Skip ground assets that don't use warehouses)
            if enroute.ai_task_type ~= AITaskTypes.CAPTURE_HELO
            and enroute.ai_task_type ~= AITaskTypes.REINFORCEMENT_HELO
            and enroute.ai_task_type ~= AITaskTypes.REINFORCEMENT_CONVOY
            and enroute.ai_task_type ~= AITaskTypes.ATTACK_CONVOY
            and enroute.ai_task_type ~= AITaskTypes.RESUPPLY_CARGO then
                
                if enroute.from_zone and enroute.from_zone.airbase_name then
                    -- Find the warehouse data in our Save Table
                    local wh_root = PersistenceManager.data.warehouses[enroute.from_zone.airbase_name]
                    
                    if wh_root then
                        -- Ensure categories exist in save data if they were empty
                        if not wh_root["aircraft"] then wh_root["aircraft"] = {} end
                        if not wh_root["weapon"] then wh_root["weapon"] = {} end

                        -- 1. Refund the Airframe
                        local side = enroute.side
                        local acft_name = WarehouseManager:getAircraftTypeForTask(side, enroute.ai_task_type)
                        if side==coalition.side.RED then
                            if zone_data and zone_data.side==side then Anti.redSurvivors(enroute,wh_root.aircraft,returned) end
                        elseif acft_name then
                            -- Add to "aircraft" category in save data
                            wh_root["aircraft"][acft_name] = (wh_root["aircraft"][acft_name] or 0) + 1
                        end

                        -- 2. Refund the Payload
                        if WarehouseManager.AIPayloads[enroute.side] and WarehouseManager.AIPayloads[enroute.side][enroute.ai_task_type] then
                            local payload_def = WarehouseManager.AIPayloads[enroute.side][enroute.ai_task_type]
                            if payload_def then
                                for wpn_id, amount in pairs(payload_def) do
                                    -- Add to "weapon" category in save data
                                    wh_root["weapon"][wpn_id] = (wh_root["weapon"][wpn_id] or 0) + amount
                                end
                            end
                        end
                    end
                end
            end
        end
    end


    --- Create the folder if it doesn't exist
    function PersistenceManager:checkPath()
        if not PersistenceManager.enabled then return end
        if not Config or not Config.persistence then return end

        local theatre_name = PersistenceManager:fetchTheatre()
        if not theatre_name then return end

        if not ensurePackagedSaveDir() then return false end
        local dir = PersistenceManager:fetchDir(theatre_name)

        PersistenceManager.mission_save_file_path = dir .. "mission.json"
        PersistenceManager.user_data_file_path = dir .. "user_data.json"
        return true
    end

    --- Serializes self.data and writes it to the save file.
    function PersistenceManager:saveMissionToFile()
        if not PersistenceManager.enabled then return end
        if not PersistenceManager:checkPath() then return end

        AS_TRACE.call("save fetchState",self.fetchState,self)

        AS_TRACE.call("save enroutesRefund",self.enroutesRefund,self)
        AS_TRACE.call("save redRegister",Anti.redRegister,self.data)

        local snapshot, now = AS_TRACE.call("save dashboard snapshot",dashboardSnapshot,PersistenceManager.data)
        PersistenceManager.data.dashboard = snapshot
        if CFMissiles then PersistenceManager.data.missile_operations = CFMissiles.snapshot() end
        self.data.revision=(self.revision or 0)+1
        self.data.recoveredFrom=self.recoveredFrom
        if AS_TRACE.call("save writeJSON",writeJSON,PersistenceManager.mission_save_file_path,PersistenceManager.data) then
            self.revision=self.data.revision
            dashboardPrevious, dashboardTime = snapshot, now
            MissionLogger:info("Mission state saved to " .. PersistenceManager.mission_save_file_path)
            return true
        else
            MissionLogger:error("Mission save failed; recovery copies retained.")
        end
    end

    function PersistenceManager:deleteSaveFile()
        if not self:checkPath() then return false end
        local path = self.mission_save_file_path
        -- A reset marker prevents backup recovery from undoing an intentional reset.
        if not writeJSON(path, {_crossfire_reset=true}) then return false end
        for _, suffix in ipairs({".bak", ".bak2", ".tmp"}) do
            if not writeRaw(path .. suffix, '{"_crossfire_reset":true}') then
                MissionLogger:warn("Could not reset recovery file " .. path .. suffix)
            end
        end
        self.enabled = false
        return true
    end

    function PersistenceManager:loadFromFile()
        if not self.enabled or not self:checkPath() then return false end
        local data, status = readJSONFile(self.mission_save_file_path)
        if data then
            self.data=data
            self.revision=data.revision or 0
            if self.recoveredFrom then trigger.action.outText("Campaign recovered from "..self.recoveredFrom,30) end
            return true
        end
        if status == "invalid" then
            self.enabled = false
            trigger.action.outText("Crossfire: world saves unreadable. Persistence disabled to protect files; check Saves and backups.", 60)
            MissionLogger:error("All world save copies invalid; persistence disabled.")
        end
        return false
    end

    ---
    --- Applies the loaded self.data to the running mission.
    ---
    function PersistenceManager:restoreJournal()
        if not PersistenceManager.enabled then return false end


        if not PersistenceManager.data or not PersistenceManager.data.zones then
            MissionLogger:error("PERSISTENCE RESTORE ERROR: No data loaded.")
            return false
        end
        
        MissionLogger:info("PERSISTENCE: Applying loaded mission state...")

        if not PersistenceManager.data.scenario
        or not PersistenceManager.data.scenario.name
        or not PersistenceManager.data.scenario.blue_airbase
        or not PersistenceManager.data.scenario.red_airbase then
            MissionLogger:error("PERSISTENCE RESTORE ERROR: Save file is missing scenario metadata.")
            return false
        end

        local eras_math = false
        for _, era in pairs(PersistenceManager.data.eras or {}) do
            if not utils.tableContains(Config.era_system.eras_selected, era) then
                eras_math = false
                break
            end
            eras_math = true
        end

        if not eras_math then
            env.error("PERSISTENCE RESTORE ERROR: Incompatible eras in save and config file.",true)
            PersistenceManager.enabled = false
            return false
        end

        scenario = PersistenceManager.data.scenario

        ---@type ZoneHandler[]
        local avail_zones = available_zones[PersistenceManager.data.scenario.theater]

        for _, zone in pairs(avail_zones) do
            if zone.name == PersistenceManager.data.scenario.blue_airbase then
                blue_airbase = zone
            elseif zone.name == PersistenceManager.data.scenario.red_airbase then
                red_airbase = zone
            end
            if blue_airbase and red_airbase then break end
        end
        
        if not (blue_airbase and red_airbase) then
            MissionLogger:error("PERSISTENCE RESTORE ERROR: Could not find home airbases.")
            return false
        end

        -- 2. Restore Stats
        stats = PersistenceManager.data.stats
        stats.blue_comms_antennas = 0
        stats.red_comms_antennas = 0
        stats.blue_ammo_depots = 0
        stats.red_ammo_depots = 0
        MissionLogger:info("Stats table restored.")

        -- 3. Restore Zones
        local new_zones = {}
        for _, saved_zone in pairs(PersistenceManager.data.zones) do
            local zone = ZoneHandler.getFromName(saved_zone.name)
            for _, avail_zone in pairs(avail_zones) do
                if avail_zone.name == saved_zone.name then
                    zone = avail_zone
                    break
                end
            end

            if zone then -- Ensures not available zones get ignored
                -- Restore identity & configuration
                zone.side = saved_zone.side
                zone.level = saved_zone.level
                zone.zone_type = saved_zone.zone_type
                zone.airbase_name = saved_zone.airbase_name
                zone.sam_classification = saved_zone.sam_classification
                
                -- Restore dynamic counters
                zone.heli_avail = saved_zone.heli_avail or saved_zone.capture_heli_avail or 0
                zone.attack_convoy = saved_zone.attack_convoy or 0
                
                -- Restore state tracking
                zone.ammo_depot_intact = saved_zone.ammo_depot_intact
                if saved_zone.ammo_depot_time_since_destroyed then
                    zone.ammo_depot_last_destroyed = timer.getTime() - saved_zone.ammo_depot_time_since_destroyed
                else
                    zone.ammo_depot_last_destroyed = nil
                end
                zone.local_supplies = saved_zone.local_supplies or 0
                
                zone.comms_tower_intact = saved_zone.comms_tower_intact
                if saved_zone.comms_tower_time_since_destroyed then
                    zone.comms_tower_last_destroyed = timer.getTime() - saved_zone.comms_tower_time_since_destroyed
                else
                    zone.comms_tower_last_destroyed = nil
                end
                
                -- Clear runtime tracking arrays - will be repopulated by spawn functions
                zone.linked_groups = {}
                zone.linked_statics = {}


                -- Legacy snapshots have no survivor count.
                UnitHandler.initZoneUnits(zone,saved_zone.redRegular,true)
                UnitHandler.initStatics(zone)
                UnitHandler.initFARP(zone,false)

                -- Restore zone FARP warehouse by zone mapping (not old FARP object name).
                if zone.zone_type == ZoneTypes.FARP and zone.linked_farp and saved_zone.farp_warehouse_inventory then
                    local farp_airbase = Airbase.getByName(zone.linked_farp)
                    if farp_airbase then
                        local farp_warehouse = farp_airbase:getWarehouse()
                        if farp_warehouse then
                            if WarehouseManager and WarehouseManager.clearWarehouse then
                                WarehouseManager:clearWarehouse(zone.linked_farp)
                            end
                            for category, items_table in pairs(saved_zone.farp_warehouse_inventory) do
                                if type(items_table) == "table" and category ~= "liquids" then
                                    for item_name, count in pairs(items_table) do
                                        AS_TRACE.method("crossfire:13952 setItem",farp_warehouse,"setItem",item_name, count)
                                    end
                                end
                            end
                        end
                    end
                end
                
                -- Post-spawn check for destroyed statics
                if not zone.ammo_depot_intact and zone.linked_ammo_depot then
                    local depot = StaticObject.getByName(zone.linked_ammo_depot)
                    if depot and depot:isExist() then AS_TRACE.method("crossfire:13963 destroy",depot,"destroy") end
                end

                if not zone.comms_tower_intact and zone.linked_comms_tower then
                    local comms = StaticObject.getByName(zone.linked_comms_tower)
                    if comms and comms:isExist() then AS_TRACE.method("crossfire:13968 destroy",comms,"destroy") end
                end

                -- Set airbase coalition
                if zone.zone_type == ZoneTypes.AIRBASE and zone.airbase_name then
                    local airbase = Airbase.getByName(zone.airbase_name)
                    if airbase then
                        airbase:autoCapture(false)
                        airbase:setCoalition(zone.side)
                    end
                end
                
                -- Redraw the F10 map
                zone:drawF10()
                table.insert(new_zones, zone)
            else
                MissionLogger:warn("Restore skipped missing zone: " .. tostring(saved_zone.name))
            end
        end
        zones = new_zones


        MissionLogger:info("Zone states and units restored.")

        -- 4. Pre-spawn CTLD FARP statics
        if PersistenceManager.data.placed_assets then
            for _, saved_asset in ipairs(PersistenceManager.data.placed_assets) do
                if saved_asset.type == ctld.AssetTypes.STATIC then
                    local country_id = saved_asset.coalition == coalition.side.BLUE and country.id["CJTF_BLUE"] or country.id["CJTF_RED"]
                    AS_TRACE.call("crossfire:13997 mist.dynAddStatic",mist.dynAddStatic,{
                        type = saved_asset.asset_name,
                        shape_name = saved_asset.shape_name,
                        name = saved_asset.unit_name,   -- preserve original name so warehouse key matches
                        country = country_id,
                        category = saved_asset.category or "Fortifications",
                        x = saved_asset.point.x,
                        y = saved_asset.point.z,
                        heading = saved_asset.heading or 0
                    })
                end
            end
        end

        -- Restore ctld.FARPs registry
        if PersistenceManager.data.ctld_farps then
            ctld.FARPs = {}
            for _, saved_farp in ipairs(PersistenceManager.data.ctld_farps) do
                local farp_name, linked_group = ctld.spawnFARPAssets(
                    saved_farp.coalition, saved_farp.point, saved_farp.farp_name)

                if farp_name then
                    ---@type ConstructedFARP
                    local farp = {
                        farp_name = farp_name,
                        display_name = saved_farp.display_name,
                        point = saved_farp.point,
                        coalition = saved_farp.coalition,
                        linked_zone = saved_farp.linked_zone_name and ZoneHandler.getFromName(saved_farp.linked_zone_name) or nil,
                        linked_group = linked_group
                    }

                    table.insert(ctld.FARPs, farp)
                    ctld.displayConstructedFarp(farp)
                else
                    MissionLogger:warn(string.format("Failed to restore CTLD FARP %s.", tostring(saved_farp.display_name or saved_farp.farp_name)))
                end
            end
            MissionLogger:info(string.format("Restored %d CTLD FARPs.", #ctld.FARPs))
        end

        -- 5. Restore Warehouses
        for airbase_name, saved_inventory in pairs(PersistenceManager.data.warehouses) do
            local airbase = Airbase.getByName(airbase_name)
            if airbase then
                local warehouse = airbase:getWarehouse()
                if warehouse then

                    -- A compact journal omits zero balances.
                    WarehouseManager:clearWarehouse(airbase_name)
                    -- Restore saved stock
                    if saved_inventory then
                        Anti.clearAbsentRedStock(PersistenceManager.data,airbase_name,warehouse,saved_inventory)
                        for category, items_table in pairs(saved_inventory) do
                            if type(items_table) == "table" and category ~= "liquids" then
                                for item_name, count in pairs(items_table) do
                                    AS_TRACE.method("crossfire:14053 setItem",warehouse,"setItem",item_name, count)
                                end
                            end
                        end
                    end
                end
            end
        end
        MissionLogger:info("Warehouses restored")
        
        -- 6. Restore Placed Assets (CTLD cargo, troops, vehicles, groups)
        mist.nextGroupId = PersistenceManager.data.ctld_last_group_id or mist.getNextGroupId()
        mist.nextUnitId = PersistenceManager.data.ctld_last_unit_id or mist.getNextUnitId()

        if PersistenceManager.data.placed_assets then
            ctld.placed_assets = {} -- Clear current list
            for _, saved_asset in ipairs(PersistenceManager.data.placed_assets) do
                
                -- Handle groups (SAM systems, etc.)
                if saved_asset.is_group and saved_asset.units and saved_asset.coalition then

                        local country_id = saved_asset.coalition == coalition.side.BLUE and country.id["CJTF_BLUE"] or country.id["CJTF_RED"]
                        
                        -- Build units table for the group
                        local units_table = {}
                        for _, unit_data in ipairs(saved_asset.units) do
                            local u_id = mist.getNextUnitId()
                            table.insert(units_table, {
                                type = unit_data.type,
                                unitId = u_id,
                                name = unit_data.name,
                                x = unit_data.point.x,
                                y = unit_data.point.z,
                                heading = unit_data.heading or 0,
                            })
                        end
                        
                        -- Spawn the group with all its units
                        local spawned_group = AS_TRACE.call("crossfire:14091 mist.dynAdd",mist.dynAdd,{
                            units = units_table,
                            country = country_id,
                            category = Group.Category.GROUND,
                            groupName = saved_asset.group_name,
                        })
                        
                        if spawned_group then
                            table.insert(ctld.placed_assets, {
                                is_group = true,
                                group_name = saved_asset.group_name,
                                asset_name = saved_asset.asset_name,
                                type = saved_asset.type,
                                coalition = saved_asset.coalition,
                                unit_count = #units_table,
                                units = saved_asset.units
                            })
                            MissionLogger:info(string.format("Restored group %s with %d units", saved_asset.group_name, #units_table))
                        end
                    
                else
                    -- Handle individual units and statics
                    if not saved_asset.point or not saved_asset.asset_name or not saved_asset.coalition then
                        MissionLogger:warn("Skipping invalid placed asset: missing required data")
                    else
                        if saved_asset.type==ctld.AssetTypes.CARGO_CRATES then
                            local ok,result=pcall(Anti.restoreCrate,saved_asset)
                            if not ok or not result then MissionLogger:warn("CTLD crate restore failed "..tostring(saved_asset.unit_name)) end
                        elseif saved_asset.type == ctld.AssetTypes.STATIC then
                            table.insert(ctld.placed_assets, {
                                unit_name = saved_asset.unit_name,
                                asset_name = saved_asset.asset_name,
                                category = saved_asset.category,
                                shape_name = saved_asset.shape_name,
                                type = saved_asset.type,
                                point = saved_asset.point,
                                coalition = saved_asset.coalition,
                                heading = saved_asset.heading
                            })
                        else
                            local part = nil
                            for _, p in ipairs(ctld.parts) do
                                if p.name == saved_asset.asset_name then
                                    part = p
                                    break
                                end
                            end
                            
                            if part then
                                -- Determine country from coalition
                                local country_id = saved_asset.coalition == coalition.side.BLUE and country.id["CJTF_BLUE"] or country.id["CJTF_RED"]

                                if saved_asset.type == ctld.AssetTypes.TROOPS or saved_asset.type == ctld.AssetTypes.VEHICLES then
                                    -- Respawn as unit with "unpacked" prefix for vehicles to enable unitAttack
                                    local u_id = mist.getNextUnitId()
                                    local unit_name = saved_asset.type == ctld.AssetTypes.VEHICLES
                                        and Config.ctld.unpacked_asset_prefix ..part.name .. "_" .. u_id
                                        or part.name .. "_" .. u_id

                                    local spawned_group = AS_TRACE.call("crossfire:14150 mist.dynAdd",mist.dynAdd,{
                                        units = {{
                                            type = part.name,
                                            unitId = u_id,
                                            name = unit_name,
                                            x = saved_asset.point.x,
                                            y = saved_asset.point.z,
                                            heading = saved_asset.heading or 0,
                                        }},
                                        country = country_id,
                                        category = Group.Category.GROUND,
                                    })

                                    if spawned_group then
                                        table.insert(ctld.placed_assets, {
                                            haulId=saved_asset.haulId,
                                            unit_name = unit_name,
                                            asset_name = part.name,
                                            point = saved_asset.point,
                                            type = saved_asset.type,
                                            coalition = saved_asset.coalition,
                                            heading = saved_asset.heading
                                        })
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end

        dashboardPrevious = PersistenceManager.data.dashboard
        dashboardTime = timer.getTime()
        MissionLogger:info("Mission state successfully restored.")
        --trigger.action.outText("Persistence, restored from last save.", 10)
        return true
    end


    function PersistenceManager:restoreState()
        if not PersistenceManager.enabled then return false end


        if not PersistenceManager.data or not PersistenceManager.data.zones then
            MissionLogger:error("PERSISTENCE RESTORE ERROR: No data loaded.")
            return false
        end
        
        MissionLogger:info("PERSISTENCE: Applying loaded mission state...")

        if not PersistenceManager.data.scenario
        or not PersistenceManager.data.scenario.name
        or not PersistenceManager.data.scenario.blue_airbase
        or not PersistenceManager.data.scenario.red_airbase then
            MissionLogger:error("PERSISTENCE RESTORE ERROR: Save file is missing scenario metadata.")
            return false
        end

        local eras_math = false
        for _, era in pairs(PersistenceManager.data.eras or {}) do
            if not utils.tableContains(Config.era_system.eras_selected, era) then
                eras_math = false
                break
            end
            eras_math = true
        end

        if not eras_math then
            env.error("PERSISTENCE RESTORE ERROR: Incompatible eras in save and config file.",true)
            PersistenceManager.enabled = false
            return false
        end

        scenario = PersistenceManager.data.scenario

        ---@type ZoneHandler[]
        local avail_zones = available_zones[PersistenceManager.data.scenario.theater]

        for _, zone in pairs(avail_zones) do
            if zone.name == PersistenceManager.data.scenario.blue_airbase then
                blue_airbase = zone
            elseif zone.name == PersistenceManager.data.scenario.red_airbase then
                red_airbase = zone
            end
            if blue_airbase and red_airbase then break end
        end
        
        if not (blue_airbase and red_airbase) then
            MissionLogger:error("PERSISTENCE RESTORE ERROR: Could not find home airbases.")
            return false
        end

        -- 2. Restore Stats
        stats = PersistenceManager.data.stats
        MissionLogger:info("Stats table restored.")

        -- 3. Restore Zones
        local new_zones = {}
        for _, saved_zone in pairs(PersistenceManager.data.zones) do
            local zone = ZoneHandler.getFromName(saved_zone.name)
            for _, avail_zone in pairs(avail_zones) do
                if avail_zone.name == saved_zone.name then
                    zone = avail_zone
                    break
                end
            end

            if zone then -- Ensures not available zones get ignored
                -- Restore identity & configuration
                zone.side = saved_zone.side
                zone.level = saved_zone.level
                zone.zone_type = saved_zone.zone_type
                zone.airbase_name = saved_zone.airbase_name
                zone.sam_classification = saved_zone.sam_classification
                
                -- Restore dynamic counters
                zone.heli_avail = saved_zone.heli_avail or saved_zone.capture_heli_avail or 0
                zone.attack_convoy = saved_zone.attack_convoy or 0
                
                -- Restore state tracking
                zone.ammo_depot_intact = saved_zone.ammo_depot_intact
                if saved_zone.ammo_depot_time_since_destroyed then
                    zone.ammo_depot_last_destroyed = timer.getTime() - saved_zone.ammo_depot_time_since_destroyed
                else
                    zone.ammo_depot_last_destroyed = nil
                end
                zone.local_supplies = saved_zone.local_supplies or 0
                
                zone.comms_tower_intact = saved_zone.comms_tower_intact
                if saved_zone.comms_tower_time_since_destroyed then
                    zone.comms_tower_last_destroyed = timer.getTime() - saved_zone.comms_tower_time_since_destroyed
                else
                    zone.comms_tower_last_destroyed = nil
                end
                
                -- DCS supplies the saved world. Reconnect by name without spawning duplicates.
                zone.linked_groups=saved_zone.linked_groups or {}
                if AS_GROUND_STREAM then AS_GROUND_STREAM.restore(zone,saved_zone) end
                zone.linked_statics=saved_zone.linked_statics or {}
                zone.linked_farp=saved_zone.linked_farp
                zone.linked_ammo_depot=saved_zone.linked_ammo_depot
                zone.linked_comms_tower=saved_zone.linked_comms_tower
                -- Set airbase coalition
                if zone.zone_type == ZoneTypes.AIRBASE and zone.airbase_name then
                    local airbase = Airbase.getByName(zone.airbase_name)
                    if airbase then
                        airbase:autoCapture(false)
                        airbase:setCoalition(zone.side)
                    end
                end
                
                -- Redraw the F10 map
                zone:drawF10()
                table.insert(new_zones, zone)
            else
                MissionLogger:warn("Restore skipped missing zone: " .. tostring(saved_zone.name))
            end
        end
        zones = new_zones


        MissionLogger:info("Zone states and units restored.")

        ctld.placed_assets=PersistenceManager.data.placed_assets or {}
        ctld.FARPs=PersistenceManager.data.ctld_farps or {}
        ctld.nextGroupId=PersistenceManager.data.ctldSeq or ctld.nextGroupId
        for _,f in ipairs(ctld.FARPs) do
            if f.linked_zone_name then f.linked_zone=ZoneHandler.getFromName(f.linked_zone_name) end
        end
        -- 5. Restore Warehouses
        for airbase_name, saved_inventory in pairs(PersistenceManager.data.warehouses) do
            local airbase = Airbase.getByName(airbase_name)
            if airbase then
                local warehouse = airbase:getWarehouse()
                if warehouse then

                    -- Restore saved stock
                    if saved_inventory then
                        Anti.clearAbsentRedStock(PersistenceManager.data,airbase_name,warehouse,saved_inventory)
                        WarehouseManager:restoreNativeStock(warehouse,saved_inventory)
                    end
                end
            end
        end
        MissionLogger:info("Warehouses restored")
        
        dashboardPrevious = PersistenceManager.data.dashboard
        dashboardTime = timer.getTime()
        MissionLogger:info("Mission state successfully restored.")
        --trigger.action.outText("Persistence, restored from last save.", 10)
        return true
    end

    local function constructUserData()
        local export = {}

        for player_name, user_data in pairs(ExperienceManager.user_data or {}) do
            export[player_name] = export[player_name] or {}
            export[player_name].experience_manager_data = user_data
        end

        return export
    end

    function PersistenceManager:saveUserDataToFile()
        if not PersistenceManager.enabled then return end
        if not PersistenceManager.user_data_file_path then return end
        if not JSON then return end

        if not self.user_save_blocked and not writeJSON(self.user_data_file_path, constructUserData()) then
            MissionLogger:error("Player save failed; recovery copies retained.")
        end
    end

    ---@return Theatres|nil
    function PersistenceManager:fetchTheatre()
        if env.mission and env.mission.theatre then
            for _, theatre in pairs(Theatres) do
                if theatre == env.mission.theatre then
                    return theatre
                end
            end
        end
        return nil
    end

    ---@return boolean
    function PersistenceManager:loadUserData()
        if not PersistenceManager.enabled then return false end
        if not PersistenceManager.user_data_file_path then return false end

        local data, status = readJSONFile(self.user_data_file_path)
        if not data then
            if status == "invalid" then
                self.user_save_blocked = true
                MissionLogger:error("Player data unreadable; player saving disabled to protect files.")
                trigger.action.outText("Crossfire: player saves unreadable; player saving disabled.", 30)
            end
            return false
        end
        local experience_data = {}
        for player_name, entry in pairs(data) do
            if type(entry) == "table" then
                if entry.experience_manager_data then experience_data[player_name] = entry.experience_manager_data end
            end
        end
        ExperienceManager:restoreUserData(experience_data)
        return true
    end

    function PersistenceManager:autoSave()
        if not Config or not Config.persistence or not Config.persistence.save_interval then return end

        MissionLogger:info("Auto-save enabled.")

        AS_TRACE.schedule("crossfire:14418",function()

            AS_TRACE.call("save mission",PersistenceManager.saveMissionToFile,PersistenceManager)
            AS_TRACE.call("save user data",PersistenceManager.saveUserDataToFile,PersistenceManager)

            return timer.getTime() + (Config.persistence.save_interval)
        end, {}, timer.getTime() + (Config.persistence.save_interval))
    end

end

