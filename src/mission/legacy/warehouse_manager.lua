--**WAREHOUSE MANAGER**--
---@class WarehouseManager
WarehouseManager = {}
do
    -- Helpers to validate warehouse item support
    function WarehouseManager:isSupportedWeapon(item_name)
        if not item_name then return false end
        return utils.tableContains(Stocks.Equipment, item_name)
    end

    function WarehouseManager:isSupportedAircraft(item_name)
        if not item_name then return false end
        return utils.tableContains(Stocks.Aircraft, item_name)
    end

    --- Resolves the aircraft type name (warehouse key) for a given side+task
    --- by reading the first unit of the in-mission template group via native DCS API.
    ---@param side coalition.side
    ---@param ai_task_type AITaskTypes
    ---@return string|nil
    function WarehouseManager:getAircraftTypeForTask(side, ai_task_type)
        local side_assets = (side == coalition.side.BLUE)
            and GroupData.COMMON_ASSETS.BLUE
            or  GroupData.COMMON_ASSETS.RED
        if not side_assets then return nil end

        -- AITaskTypes values are uppercase (e.g. "CAS") COMMON_ASSETS keys are lowercase (e.g. "cas")
        local template_task_type = side_assets[string.lower(ai_task_type)]
        if not template_task_type then return nil end

        -- Resolve to the per-era template (e.g. "BLUE WW2 CAS") when present so
        -- the stock check reads the SAME aircraft type that TaskManager spawns.
        local template_name = EraSystem.resolveTaskTemplateName(template_task_type)

        if not template_name then return nil end
        local group = Group.getByName(template_name)
        if not group then return nil end

        local units = group:getUnits()
        if not units or not units[1] then return nil end

        return units[1]:getTypeName()
    end
    WarehouseManager.AIPayloads = {
        [coalition.side.BLUE] = {
            [Eras.MODERN] = {
                [AITaskTypes.CAS] = {
                    [Stocks.Equipment.LAU_88] = 2 *2, -- accounts for both aircrafts
                    [Stocks.Equipment.AGM_65D] = 4 *2,
                    [Stocks.Equipment.AAQ_28_LITENING] = 1 *2,
                    [Stocks.Equipment.AIM_9M] = 1 *2,
                    [Stocks.Equipment.HYDRA_70_M282_MPP_APKWS] = 14 *2
                },
                [AITaskTypes.CAP] = {
                    [Stocks.Equipment.AIM_120C] = 4 *2,
                    [Stocks.Equipment.AIM_9M] = 4 *2
                },
                [AITaskTypes.STRIKE] = {
                    [Stocks.Equipment.AIM_120B] = 2 *2,
                    [Stocks.Equipment.AIM_9X] = 2 *2,
                    [Stocks.Equipment.GBU_31_V_3B] = 2 *2,
                    [Stocks.Equipment.AAQ_28_LITENING] = 1 *2,
                },
                [AITaskTypes.SEAD] = {
                    [Stocks.Equipment.AIM_9X] = 2 *2,
                    [Stocks.Equipment.AGM_88_HARM] = 2 *2,
                    [Stocks.Equipment.HTS_POD] = 1 *2,
                    [Stocks.Equipment.AIM_120B] = 2 *2,
                    [Stocks.Equipment.ALQ_184] = 1 *2,
                },
                [AITaskTypes.RECON] = {
                    [Stocks.Equipment.AAQ_28_LITENING] = 1,
                    [Stocks.Equipment.AIM_120C] = 2,
                    [Stocks.Equipment.AIM_9X] = 2,
                },
                [AITaskTypes.AWACS] = {},
                [AITaskTypes.JTAC] = {},
            },
            [Eras.LATECOLDWAR] = {
                [AITaskTypes.CAP] = {
                    [Stocks.Equipment.AIM_9L] = 4 *2,
                    [Stocks.Equipment.AIM_7F] = 4 *2,
                },
                [AITaskTypes.CAS] = {
                    [Stocks.Equipment.AGM_65D] = 4 *2,
                    [Stocks.Equipment.MK_82] = 4 *2,
                },
                [AITaskTypes.STRIKE] = {
                    [Stocks.Equipment.AIM_9L] = 2 *2,
                    [Stocks.Equipment.GBU_16] = 2 *2,
                },
                [AITaskTypes.SEAD] = {
                    [Stocks.Equipment.MK_83] = 3 *2,
                    [Stocks.Equipment.AGM_65G] = 2 *2,
                    [Stocks.Equipment.HB_ALE_40_15_90] = 1 *2,
                },
                [AITaskTypes.RECON] = {},
                [AITaskTypes.AWACS] = {},
            },
            [Eras.WW2] = {
                [AITaskTypes.CAS] = {
                    [Stocks.Equipment.AN_M57] = 1 *2,
                    [Stocks.Equipment.HVAR]  = 10 *2,
                },
                [AITaskTypes.CAP] = {},
                [AITaskTypes.STRIKE] = {
                    [Stocks.Equipment.AN_M65] = 2 *2,
                },
                [AITaskTypes.RECON] = {},
            },
            [Eras.EARLYCOLDWAR] = {
                [AITaskTypes.CAS] = {
                    [Stocks.Equipment.AGM_12A] = 2 *2,
                    [Stocks.Equipment.MK_82] = 6 *2,
                },
                [AITaskTypes.CAP] = {
                    [Stocks.Equipment.AIM_9B] = 2 *2
                },
                [AITaskTypes.STRIKE] = {
                    [Stocks.Equipment.MK_83] = 4 *2

                },
                [AITaskTypes.RECON] = {},
            }
        },
        [coalition.side.RED] = {
            [Eras.MODERN] = {
                [AITaskTypes.CAS] = {
                    [Stocks.Equipment.R73_AA_11_ARCHER] = 2 *2,
                    [Stocks.Equipment.S_8O0FP2_MPP] = 2*20 *2,
                    [Stocks.Equipment.VIKHR_M] = 2*8 *2,
                    [Stocks.Equipment.KH_29T] = 2 *2,
                },
                [AITaskTypes.SEAD] = {
                    [Stocks.Equipment.KH25ML] = 2 *2,
                    [Stocks.Equipment.KH58U] = 2 *2,
                    [Stocks.Equipment.L081_FANTASMAGORIA] = 1 *2,
                },
                [AITaskTypes.CAP] = {
                    [Stocks.Equipment.R73_AA_11_ARCHER] = 2 *2,
                    [Stocks.Equipment.R27ER] = 2 *2,
                    [Stocks.Equipment.R27ET] = 2 *2,
                    [Stocks.Equipment.L005_SORBSIYA_ECM_POD_LEFT] = 1 *2,
                    [Stocks.Equipment.L005_SORBSIYA_ECM_POD_RIGHT] = 1 *2,

                },
                [AITaskTypes.STRIKE] = {
                    [Stocks.Equipment.KAB_1500LG] = 2 *2,
                    [Stocks.Equipment.R_60M] = 1 *2,
                },
                [AITaskTypes.RECON] = {},

                [AITaskTypes.AWACS] = {},
            },
            [Eras.EARLYCOLDWAR] = {
                [AITaskTypes.CAS] = {
                    [Stocks.Equipment.OFAB_250_270] = 2 *2,
                    [Stocks.Equipment.S_5M] = 16 *2,
                },
                [AITaskTypes.CAP] = {
                    [Stocks.Equipment.R_3S] = 2 *2,
                },
                [AITaskTypes.STRIKE] = {
                    [Stocks.Equipment.OFAB_250_270] = 2 *2
                },
                [AITaskTypes.RECON] = {},
            },
            [Eras.LATECOLDWAR] = {
                [AITaskTypes.CAS] = {
                    [Stocks.Equipment.FAB_250_M62] = 2 *2,
                    [Stocks.Equipment.S25L] = 2 *2,
                    [Stocks.Equipment.S_5M] = 32*2 *2,
                },
                [AITaskTypes.CAP] = {
                    [Stocks.Equipment.R_40R] = 2 *2,
                    [Stocks.Equipment.R_40T] = 2 *2,
                },
                [AITaskTypes.STRIKE] = {
                    [Stocks.Equipment.BETAB_500] = 4 *2,
                    [Stocks.Equipment.R73_AA_11_ARCHER] = 2 *2
                },
                [AITaskTypes.RECON] = {},
                [AITaskTypes.AWACS] = {},
                [AITaskTypes.SEAD] = {
                    [Stocks.Equipment.KH58U] = 2 *2,
                    [Stocks.Equipment.R_60M] = 2 *2,
                }
            },
            [Eras.WW2] = {
                [AITaskTypes.CAP] = {},
                [AITaskTypes.RECON] = {},
                [AITaskTypes.CAS] = {
                    [Stocks.Equipment.R4M] = 26 *2
                },
                [AITaskTypes.STRIKE] = {
                    [Stocks.Equipment.SC_500_J] = 1 *2
                }
            }
        },
    }

    -- The set of weapon (non-aircraft) stock types
    WarehouseManager.EquipmentNonAircraftStockTypes = {
        StockTypes.AIR_AIR_LONG_RANGE,
        StockTypes.AIR_AIR_SHORT_RANGE,
        StockTypes.AIR_GROUND_GUIDED_MISSILES,
        StockTypes.AIR_GROUND_GUIDED_BOMBS,
        StockTypes.AIR_GROUND_BOMBS,
        StockTypes.AIR_GROUND_ROCKETS,
        StockTypes.ECM,
        StockTypes.TGP,
        StockTypes.MISC,
        StockTypes.FARP_MISSILES,
        StockTypes.FARP_AG_ROCKETS,
        StockTypes.FARP_MISC,
        StockTypes.FARP_GUNS,
        StockTypes.FUEL_TANKS
    }

    WarehouseManager.StockTypeContents = {
        [StockTypes.INITIAL] = {
            StockTypes.AIR_AIR_LONG_RANGE, StockTypes.AIR_AIR_SHORT_RANGE,
            StockTypes.AIR_GROUND_GUIDED_MISSILES, StockTypes.AIR_GROUND_GUIDED_BOMBS,
            StockTypes.AIR_GROUND_BOMBS, StockTypes.AIR_GROUND_ROCKETS,
            StockTypes.ECM, StockTypes.TGP, StockTypes.MISC,
            StockTypes.AG_AIRCRAFT, StockTypes.AA_AIRCRAFT, StockTypes.MULTIROLE_AIRCRAFT,
            StockTypes.RECON_AIRCRAFT, StockTypes.CARGO_AIRCRAFT, StockTypes.LOGISTICS_HELICOPTER
        },
        [StockTypes.CARRIER_INITAL] = {
            StockTypes.AIR_AIR_LONG_RANGE, StockTypes.AIR_AIR_SHORT_RANGE,
            StockTypes.AIR_GROUND_GUIDED_MISSILES, StockTypes.AIR_GROUND_GUIDED_BOMBS,
            StockTypes.AIR_GROUND_BOMBS, StockTypes.AIR_GROUND_ROCKETS, StockTypes.TGP,
            StockTypes.AG_AIRCRAFT, StockTypes.AA_AIRCRAFT, StockTypes.MULTIROLE_AIRCRAFT,
        },
        [StockTypes.LOGISTICS_CAPTURE] = {
            StockTypes.AIR_AIR_LONG_RANGE, StockTypes.AIR_AIR_SHORT_RANGE,
            StockTypes.AIR_GROUND_GUIDED_MISSILES, StockTypes.AIR_GROUND_GUIDED_BOMBS,
            StockTypes.AIR_GROUND_BOMBS, StockTypes.AIR_GROUND_ROCKETS,
            StockTypes.ECM, StockTypes.TGP, StockTypes.MISC,
            StockTypes.AG_AIRCRAFT, StockTypes.AA_AIRCRAFT, StockTypes.MULTIROLE_AIRCRAFT,
            StockTypes.RECON_AIRCRAFT, StockTypes.CARGO_AIRCRAFT,
            StockTypes.ATTACK_HELICOPTER, StockTypes.LOGISTICS_HELICOPTER,
        },
        [StockTypes.FARP] = {
            StockTypes.FARP_AG_ROCKETS, StockTypes.FARP_MISC, StockTypes.FARP_MISSILES, StockTypes.FARP_GUNS,
            StockTypes.ATTACK_HELICOPTER, StockTypes.LOGISTICS_HELICOPTER,
        },
    }

    WarehouseManager.AircraftStockTypes = {
        StockTypes.AG_AIRCRAFT,
        StockTypes.AA_AIRCRAFT,
        StockTypes.MULTIROLE_AIRCRAFT,
        StockTypes.RECON_AIRCRAFT,
        StockTypes.CARGO_AIRCRAFT,
        StockTypes.ATTACK_HELICOPTER,
        StockTypes.LOGISTICS_HELICOPTER,
    }

    -- Round half-up to an integer (Lua 5.1 has no integer division/round).
    local function roundInt(x)
        return math.floor(x + 0.5)
    end

    ---@param stock_type StockTypes
    ---@return StockTypes[] list of weapon stock type enum values
    local function weaponStockTypesFor(stock_type)
        local composite = WarehouseManager.StockTypeContents[stock_type]
        if composite then return composite end
        if utils.tableContains(WarehouseManager.EquipmentNonAircraftStockTypes, stock_type) then
            return { stock_type }
        end
        return {}
    end


    local UNTRACKABLE_WEAPON_PREFIXES = {}
    ---@param clsid string weapon clsid
    ---@return boolean trackable whether the DCS warehouse API can hold/count it
    local function isWarehouseTrackable(clsid)
        if utils.tableContains(UNTRACKABLE_WEAPON_PREFIXES, clsid) then
            return false
        end
        return true
    end
    WarehouseManager.isWarehouseTrackable = isWarehouseTrackable

    function WarehouseManager:addLiquids(airbase_name)
                    -- add liquids
            local airbase = Airbase.getByName(airbase_name)
            if not airbase then return end
            local warehouse = airbase:getWarehouse()
            if not warehouse then return end

            local side = airbase:getCoalition()

            local scale = WarehouseManager:getStockScale()
            if side == coalition.side.RED and Config.red_stock_multiplier then
                scale = scale * Config.red_stock_multiplier
            elseif side == coalition.side.BLUE and Config.blue_stock_multiplier then
                scale = scale * Config.blue_stock_multiplier
            end
            --[[
            0    : jetfuel
            1    : Aviation gasoline
            2    : MW50
            3    : Diesel
            ]]
            warehouse:addLiquid(0, 50000 * scale) -- jetfuel
            warehouse:addLiquid(1, 20000 * scale) -- avgas  
            warehouse:addLiquid(2, 5000 * scale)  -- MW50
            warehouse:addLiquid(3, 10000 * scale) -- diesel
    end


    ---@param dcs_type string
    ---@return StockTypes role
    function WarehouseManager:classifyAircraftRole(dcs_type)
        return AS_STATIC_DATA.roles[dcs_type] or StockTypes.MULTIROLE_AIRCRAFT
    end

    ---@param stock_type StockTypes
    ---@param side coalition.side
    ---@return table<string, integer>
    function WarehouseManager:generateStockLegacy(stock_type, side)
        local stock = {}

        local contained_stock_types = weaponStockTypesFor(stock_type) -- INITIAL -> {AIR_AIR_LONG_RANGE, AIR_GROUND_BOMBS, ...}
        if #contained_stock_types == 0 then return stock end

        -- Set of weapon stock types this package accepts (fast membership test).
        local contained_stock_types_lookup = {}
        for _, st in ipairs(contained_stock_types) do contained_stock_types_lookup[st] = true end

        local default = Stocks.EquipmentDataDefault

        for clsid, equipment_data in pairs(Stocks.EquipmentData) do

            local equipment_stock_types = {}
            local st = equipment_data.stock_type
            if st then
                if type(st) == "table" then
                    for _, v in ipairs(st) do table.insert(equipment_stock_types, v) end
                else
                    table.insert(equipment_stock_types, st)
                end
            end
            if equipment_data.stock_types then equipment_stock_types = equipment_data.stock_types end


            local stock_type_matched
            for _, data_stock_type in ipairs(equipment_stock_types) do

                if contained_stock_types_lookup[data_stock_type] then
                    stock_type_matched = data_stock_type
                    break
                end
            end


            if stock_type_matched and isWarehouseTrackable(clsid) and EraSystem.isWeaponEnabled(clsid, side) then
                local base_qty
                if type(equipment_data.base_qty) == "number" then
                    base_qty = equipment_data.base_qty or 0
                elseif type(equipment_data.base_qty) == "table" then
                    base_qty = equipment_data.base_qty[stock_type_matched] or 0
                end
                if not base_qty then base_qty = default.base_qty or 6 end


                local variance = default.variance or Stocks.STOCK_VARIANCE or 0.15

                -- variance in [1-variance, 1+variance]
                local jitter = 1 + ((math.random() * 2 * variance) - variance)

                local amount = base_qty * jitter
                amount = roundInt(amount)
                if amount < 1 then amount = 1 end
                stock[clsid] = amount
            end
        end

        return stock
    end


    function WarehouseManager:generateStock(stock_type, side)
        local rows = AS_STATIC_DATA.stock[stock_type]
        if not rows then return self:generateStockLegacy(stock_type, side) end
        local stock = {}
        local default = Stocks.EquipmentDataDefault
        local variance = default.variance or Stocks.STOCK_VARIANCE or 0.15
        local enabled = EraSystem.getEnabledWeapons(side)
        for _, row in ipairs(rows) do
            if enabled[row[1]] then
                local jitter = 1 + ((math.random() * 2 * variance) - variance)
                stock[row[1]] = math.max(1, roundInt(row[2] * jitter))
            end
        end
        return stock
    end

    ---@param stock_type StockTypes
    ---@param side coalition.side
    ---@return table<string, integer>
    function WarehouseManager:generateAircraftStock(stock_type, side)
        local stock = {}
        if not utils.tableContains(WarehouseManager.AircraftStockTypes, stock_type) then
            return stock
        end

        -- A small per-role default quantity (how many airframes a base of that
        -- role-type holds). Kept modest, matching the old hardcoded 2..8 range.
        local role_qty = {
            [StockTypes.AG_AIRCRAFT]          = {min=16, max=18},
            [StockTypes.AA_AIRCRAFT]          = {min=16, max=18},
            [StockTypes.MULTIROLE_AIRCRAFT]   = {min=18, max=20},
            [StockTypes.RECON_AIRCRAFT]       = {min=4, max=6},
            [StockTypes.CARGO_AIRCRAFT]       = {min=10, max=14},
            [StockTypes.ATTACK_HELICOPTER]    = {min=8, max=10},
            [StockTypes.LOGISTICS_HELICOPTER] = {min=10, max=12},
        }
        local qty = role_qty[stock_type] or {min=2, max=4}

        for aircraft_type in pairs(EraSystem.getEnabledAircraft(side)) do
            if WarehouseManager:classifyAircraftRole(aircraft_type) == stock_type then
                stock[aircraft_type] = math.random(qty.min,qty.max)
            end
        end
        return stock
    end

    ---@param users_estimate number|nil
    ---@return number scale
    function WarehouseManager:getStockScale(users_estimate)
        -- Warehouse "disabled" means effectively infinite stock, regardless of
        -- auto scaling.
        if not Config.enable_warehouse then
            return 10000
        end


        if Config.auto_scaling.enable == false then
            return 1
        end

        local min_users      = Config.auto_scaling.min_users or 1
        local max_users      = Config.auto_scaling.max_users or math.huge
        local users_per_unit = Config.auto_scaling.users_per_unit or 1
        if users_per_unit < 1 then users_per_unit = 1 end

        local users = users_estimate
        if not users then
            local players = coalition.getPlayers(coalition.side.BLUE)
            users = (players and #players) or 0
        end

        if users < min_users then users = min_users end
        if users > max_users then users = max_users end

        local scale = users / users_per_unit
        if scale < 1 then scale = 1 end
        return scale
    end

    ---@param airbase_name string
    function WarehouseManager:clearWarehouse(airbase_name,keepMenu)
        local airbase = Airbase.getByName(airbase_name)
        if not airbase then return end

        local warehouse = airbase:getWarehouse()
        if not warehouse then return end

        local inventory = AS_TRACE.method("crossfire:21440 getInventory",warehouse,"getInventory")
        if inventory then
            for category_name, category_items in pairs(inventory) do
                for item_name, count in pairs(category_items) do
                    if count~=0 and (not keepMenu or category_name~='aircraft') then AS_TRACE.method("crossfire:21444 setItem",warehouse,"setItem",item_name, 0) end -- preserve dynamic menu
                end
            end
            MissionLogger:info("Warehouse cleared for: " .. airbase_name)
        end
    end

    -- Native checkpoint already contains most stock. Do not rewrite known equal counts.
    function WarehouseManager:restoreNativeStock(warehouse,saved_inventory)
        local ok, current = AS_TRACE.pcall("native restore inventory comparison",warehouse.getInventory,warehouse)
        if not ok or type(current)~="table" then current={} end
        local skipped,written=0,0
        for category,items in pairs(saved_inventory) do
            if type(items)=="table" and category~="liquids" then
                local existing=type(current[category])=="table" and current[category] or {}
                for id,count in pairs(items) do
                    if type(count)=="number" and existing[id]==count then
                        skipped=skipped+1
                    else
                        AS_TRACE.method("crossfire:14332 setItem",warehouse,"setItem",id,count)
                        written=written+1
                    end
                end
            end
        end
        AS_TRACE.mark("MARK","native warehouse restore", "written="..written.." skipped="..skipped)
        return written,skipped
    end

    -- Expand any composite stock types in the list to their individual sub-types.
    local function expandStockTypes(stock_types)
        local expanded = {}
        for _, st in ipairs(stock_types) do
            local composite = WarehouseManager.StockTypeContents[st]
            if composite then
                for _, sub_st in ipairs(composite) do
                    table.insert(expanded, sub_st)
                end
            else
                table.insert(expanded, st)
            end
        end
        return expanded
    end

    --- Warning: ensure the side is correctly set before execution
    ---@param airbase_name string
    ---@param side coalition.side
    ---@param stock_types StockTypes[]
    function WarehouseManager:attributeAirbaseStock(airbase_name,side,stock_types)
        if side == coalition.side.BLUE then return {} end

        local airbase = Airbase.getByName(airbase_name)
        if not airbase then MissionLogger:warn("No airbase") return false end

        local warehouse = airbase:getWarehouse()
        if not warehouse then MissionLogger:warn("No warehouse") return false end

        if not Anti.redBatch(side) then return {} end
        local user_scale = WarehouseManager:getStockScale()
        if side == coalition.side.RED and Config.red_stock_multiplier then
            user_scale = user_scale * Config.red_stock_multiplier
        elseif side == coalition.side.BLUE and Config.blue_stock_multiplier then
            user_scale = user_scale * Config.blue_stock_multiplier    
        end

        local added_stuff_tbl = {}
        for i,stock_type in ipairs(expandStockTypes(stock_types)) do
            if utils.tableContains(WarehouseManager.AircraftStockTypes, stock_type) then
                local stock = WarehouseManager:generateAircraftStock(stock_type, side)
                for id,amount in pairs(stock) do
                    local scaled_amount = math.max(1, math.floor(amount * user_scale))
                    local n=Anti.redAircraft(side,warehouse,id,scaled_amount)
                    if n>0 then table.insert(added_stuff_tbl, {id,n}) end
                end
            else
                local stock = WarehouseManager:generateStock(stock_type, side)

                for id,amount in pairs(stock) do
                    local scaled_amount = math.max(1, math.floor(amount * user_scale))
                    AS_TRACE.method("crossfire:21502 addItem",warehouse,"addItem",id, scaled_amount)
                    table.insert(added_stuff_tbl, {id, scaled_amount})
                end
            end
        end

        return added_stuff_tbl
    end

    ---@param side coalition.side
    ---@param stock_types StockTypes[]
    function WarehouseManager:handleIncomingSupplies(side,stock_types, startupStage)
        if side == coalition.side.BLUE then return end

        stock_types = expandStockTypes(stock_types)

        --[[
            tier = level
            15% of supplies go to airbases level 1, divided equally
            25% of supplies go to airbases level 2, divided equally
            30% of supplies go to airbases level 3, divided equally
            30% of supplies go to airbases level 4, divided equally
            
            If no bases of one level exist, the other levels share proportionally.
        ]]

        local level_1_bases = {}
        local level_2_bases = {}
        local level_3_bases = {}
        local level_4_bases = {}

        -- 1. Find all eligible airbases and their warehouses
        for _, zone in ipairs(zones) do
            if zone.side == side and zone.zone_type == ZoneTypes.AIRBASE and zone.airbase_name then
                local airbase = Airbase.getByName(zone.airbase_name)
                if airbase then
                    local warehouse = airbase:getWarehouse()
                    if warehouse then
                        if zone.level == 1 then
                            table.insert(level_1_bases, zone.airbase_name)
                        elseif zone.level == 2 then
                            table.insert(level_2_bases, zone.airbase_name)
                        elseif zone.level == 3 then
                            table.insert(level_3_bases, zone.airbase_name)
                        elseif zone.level == 4 then
                            table.insert(level_4_bases, zone.airbase_name)
                        end
                    end
                end
            end
        end

        local count_l1 = #level_1_bases
        local count_l2 = #level_2_bases
        local count_l3 = #level_3_bases
        local count_l4 = #level_4_bases

        local mult_l1 = 0
        local mult_l2 = 0
        local mult_l3 = 0
        local mult_l4 = 0

        -- Get distribution percentages from config
        local share_l1 = Config.warehouse_supply_distribution.tier_1 or 0.15
        local share_l2 = Config.warehouse_supply_distribution.tier_2 or 0.25
        local share_l3 = Config.warehouse_supply_distribution.tier_3 or 0.30
        local share_l4 = Config.warehouse_supply_distribution.tier_4 or 0.30

        -- 2. Calculate supply multipliers based on distribution logic
        -- Calculate total available share and redistribute if any level has no bases
        local total_bases = count_l1 + count_l2 + count_l3 + count_l4

        if total_bases == 0 then
            MissionLogger:info("WarehouseManager:handleIncomingSupplies: No airbases found for " .. (utils.coalitionToString(side) or "Unknown Side"))
            return
        end

        -- Redistribute shares proportionally if any level is missing
        local available_share = 1.0
        local levels_with_bases = {}

        if count_l1 > 0 then table.insert(levels_with_bases, {count = count_l1, share = share_l1, level = 1}) else available_share = available_share - share_l1 end
        if count_l2 > 0 then table.insert(levels_with_bases, {count = count_l2, share = share_l2, level = 2}) else available_share = available_share - share_l2 end
        if count_l3 > 0 then table.insert(levels_with_bases, {count = count_l3, share = share_l3, level = 3}) else available_share = available_share - share_l3 end
        if count_l4 > 0 then table.insert(levels_with_bases, {count = count_l4, share = share_l4, level = 4}) else available_share = available_share - share_l4 end

        -- Calculate base share sum for redistribution
        local base_share_sum = 0
        for _, level_info in ipairs(levels_with_bases) do
            base_share_sum = base_share_sum + level_info.share
        end

        -- Distribute supplies
        for _, level_info in ipairs(levels_with_bases) do
            local adjusted_share = (level_info.share / base_share_sum) * (1.0)
            local multiplier = adjusted_share / level_info.count

            if level_info.level == 1 then
                mult_l1 = multiplier
            elseif level_info.level == 2 then
                mult_l2 = multiplier
            elseif level_info.level == 3 then
                mult_l3 = multiplier
            elseif level_info.level == 4 then
                mult_l4 = multiplier
            end
        end

        MissionLogger:info("HandleIncomingSupplies: Distributing to T1: " .. count_l1 .. " bases, T2: " .. count_l2 .. " bases, T3: " .. count_l3 .. " bases, T4: " .. count_l4 .. " bases.")

        if not Anti.redBatch(side) then return end
        -- 3. Get the full list of items to add (pre-multiplication). Generated
        --    ONCE here per supply event so the per-tier amounts below are
        --    derived from a single deterministic snapshot.
        local items_to_add = {}
        local aircraft_to_add = {}
        for _, stock_type in ipairs(stock_types) do
            if utils.tableContains(WarehouseManager.AircraftStockTypes, stock_type) then
                -- Aircraft are handled separately, user multiplier not applied.
                local stock = WarehouseManager:generateAircraftStock(stock_type, side)
                for id, amount in pairs(stock) do
                    aircraft_to_add[id] = (aircraft_to_add[id] or 0) + amount
                end
            else
                local stock = WarehouseManager:generateStock(stock_type, side)
                for id, amount in pairs(stock) do
                    -- Use a table to merge items if they appear in multiple stock_types
                    items_to_add[id] = (items_to_add[id] or 0) + amount
                end
            end
        end

        -- 4. Distribute items to warehouses with calculated amounts

        local user_scale = WarehouseManager:getStockScale()
        if side == coalition.side.RED and Config.red_stock_multiplier then
            user_scale = user_scale * Config.red_stock_multiplier
        elseif side == coalition.side.BLUE and Config.blue_stock_multiplier then
            user_scale = user_scale * Config.blue_stock_multiplier
        end

        -- One ordered distribution path; fresh startup yields after at most 64
        -- item operations. No native warehouse handle is retained across a yield.
        local attempts,slice=0,0
        local function resolve(base)
            local airbase=Airbase.getByName(base)
            return airbase and airbase:getWarehouse()
        end
        for _,tier in ipairs({
            {level_1_bases,mult_l1,"crossfire:21649 addItem"},
            {level_2_bases,mult_l2,"crossfire:21667 addItem"},
            {level_3_bases,mult_l3,"crossfire:21685 addItem"},
            {level_4_bases,mult_l4,"crossfire:21703 addItem"}
        }) do
            local bases,mult,label=tier[1],tier[2],tier[3]
            if mult>0 then
                for _,base in ipairs(bases) do
                    local warehouse=resolve(base)
                    local function beforeWrite()
                        if startupStage and slice>=64 then
                            warehouse=nil
                            startupStage("Preparing warehouses | "..attempts.." item operations | "..base)
                            slice=0
                            warehouse=resolve(base)
                        end
                        if not warehouse then error("Warehouse disappeared during distribution: "..base) end
                        attempts=attempts+1
                        slice=slice+1
                    end
                    if warehouse then
                        for id,base_amount in pairs(items_to_add) do
                            local final_amount=math.ceil(base_amount*mult*user_scale)
                            if final_amount>0 then
                                beforeWrite()
                                AS_TRACE.method(label,warehouse,"addItem",id,final_amount)
                            end
                        end
                        for id,base_amount in pairs(aircraft_to_add) do
                            local final_amount=math.ceil(base_amount*mult*user_scale)
                            if final_amount>0 then
                                beforeWrite()
                                Anti.redAircraft(side,warehouse,id,final_amount)
                            end
                        end
                    elseif startupStage then
                        error("Missing startup warehouse: "..base)
                    end
                end
            end
        end
        AS_TRACE.mark("MARK","warehouse distribution", "item operations="..attempts.." staged="..tostring(startupStage~=nil))

        trigger.action.outTextForCoalition(side, "Arriving supplies distributed to airbases.", 10)

        MissionLogger:info("HandleIncomingSupplies: Supply distribution complete for " .. (utils.coalitionToString(side) or "Unknown Side"))
    end

    ---@param airbase_coalition coalition.side
    ---@param ai_task_type AITaskTypes
    ---@return table|nil payload  { [weapon_clsid] = amount } or nil if none declared
    function WarehouseManager:getAIPayload(airbase_coalition, ai_task_type)
        local side_payloads = WarehouseManager.AIPayloads[airbase_coalition]
        if not side_payloads then return nil end

        local active_era = EraSystem and EraSystem.getActiveEra and EraSystem.getActiveEra()
        if active_era then
            local era_payloads = side_payloads[active_era]
            if era_payloads and era_payloads[ai_task_type] then
                return era_payloads[ai_task_type]
            end
        end

        return nil
    end

    ---@param airbase Airbase
    ---@param ai_task_type AITaskTypes
    ---@return boolean, string|nil
    function WarehouseManager:checkIfAIPayloadInStock(airbase, ai_task_type)
        if Config.enable_ai_payload_checks == false then
            MissionLogger:info("[PAYLOAD CHECK] AI payload checks disabled in config")
            return true
        end
        if not airbase or not airbase.getCoalition then 
            MissionLogger:info("[PAYLOAD CHECK] Airbase or coalition check failed")
            return false 
        end
        local airbase_coalition = airbase:getCoalition()

        -- Check if payload definition exists for this coalition and task type
        if not WarehouseManager.AIPayloads[airbase_coalition] then
            MissionLogger:info("[PAYLOAD CHECK] No payload definitions for coalition "..airbase_coalition)
            return false
        end

        -- Resolve the active-era payload (falls back to the base task payload).
        local payload = WarehouseManager:getAIPayload(airbase_coalition, ai_task_type)
        if not payload then
            MissionLogger:info("[PAYLOAD CHECK] No payload definition for "..ai_task_type.." (coalition "..airbase_coalition..") - treating as NO PAYLOAD REQUIRED")
            return true  -- If no payload is defined, treat as "no requirements" = OK
        end

        local warehouse = airbase:getWarehouse()
        if not warehouse then
            MissionLogger:info("[PAYLOAD CHECK] No warehouse for airbase")
            return false
        end

        -- Check if the payload table is empty (no requirements)
        local has_requirements = false
        for _ in pairs(payload) do
            has_requirements = true
            break
        end

        if not has_requirements then
            MissionLogger:info("[PAYLOAD CHECK] Empty payload table for "..ai_task_type.." - treating as NO PAYLOAD REQUIRED")
            return true  -- Empty payload table = no requirements
        end

        -- Check each weapon requirement
        for wpn_id,amount in pairs(payload) do
            if isWarehouseTrackable(wpn_id) then
                local current_count = warehouse:getItemCount(wpn_id)
                if current_count < amount then
                    MissionLogger:info("[PAYLOAD CHECK] "..ai_task_type.." payload INSUFFICIENT: need "..amount.." of "..wpn_id..", have "..current_count.. " at "..airbase:getName())
                    return false
                end
            else
                MissionLogger:info("[PAYLOAD CHECK] "..ai_task_type.." skipping untrackable weapon "..wpn_id.." (not warehouse-manageable)")
            end
        end

        MissionLogger:info("[PAYLOAD CHECK] "..ai_task_type.." payload OK at "..airbase:getName())
        return true

    end

    function WarehouseManager:getAircraftReserveThreshold()
        return Config.tasking.warehouse_aircraft_reserve or 0
    end

    -- Resolve the unit type name of the era-appropriate capture helicopter template
    -- (the late-activated group placed in the ME) for the given side.
    ---@param side coalition.side
    ---@return string|nil
    function WarehouseManager:getCaptureHeloType(side)
        local side_assets = (side == coalition.side.BLUE)
            and GroupData.COMMON_ASSETS.BLUE
            or  GroupData.COMMON_ASSETS.RED
        if not side_assets then return nil end

        local template_name = EraSystem.resolveTaskTemplateName(side_assets.capture_helicopter)
        if not template_name then return nil end

        local group = Group.getByName(template_name)
        if not group then return nil end

        local units = group:getUnits()
        if not units or not units[1] then return nil end

        return units[1]:getTypeName()
    end

    -- True if the airbase has at least one capture helicopter of the ME template type in stock.
    ---@param airbase_name string
    ---@param side coalition.side
    ---@return boolean
    function WarehouseManager:hasCaptureHeloInStock(airbase_name, side)
        local airbase = Airbase.getByName(airbase_name)
        if not airbase then return false end
        local warehouse = airbase:getWarehouse()
        if not warehouse then return false end

        local heli_type = self:getCaptureHeloType(side)
        if not heli_type then return false end

        return warehouse:getItemCount(heli_type) > 0
    end

    -- Decrement one capture helicopter from the airbase warehouse. Returns true on success.
    ---@param airbase_name string
    ---@param side coalition.side
    ---@return boolean
    function WarehouseManager:consumeCaptureHelo(airbase_name, side)
        local airbase = Airbase.getByName(airbase_name)
        if not airbase then return false end
        local warehouse = airbase:getWarehouse()
        if not warehouse then return false end

        local heli_type = self:getCaptureHeloType(side)
        if not heli_type then return false end

        local count = warehouse:getItemCount(heli_type)
        if count <= 0 then return false end

        AS_TRACE.method("crossfire:21859 setItem",warehouse,"setItem",heli_type, count - 1)
        return true
    end

    ---@param airbase_name string
    ---@param ai_task_type AITaskTypes
    ---@return boolean
    function WarehouseManager:checkAircraftInStock(airbase_name,ai_task_type)

        local airbase = Airbase.getByName(airbase_name)
        if not airbase then return false end

        local warehouse = airbase:getWarehouse()
        if not warehouse then return false end

        if not airbase:getCoalition() then return false end

        local gr_name = TaskManager.findGroupName(ai_task_type, airbase:getCoalition())
        if not gr_name then return false end

        local gr = Group.getByName(gr_name)
        if not gr then return false end
        local unit_name = gr:getUnit(1):getTypeName()

        if warehouse:getItemCount(unit_name) > 1 then --self:getAircraftReserveThreshold() then
            return true
        end
        return false
    end
end

