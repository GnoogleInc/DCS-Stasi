    function WarehouseManager:handleIncomingSupplies(side,stock_types)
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
                            table.insert(level_1_bases, warehouse)
                        elseif zone.level == 2 then
                            table.insert(level_2_bases, warehouse)
                        elseif zone.level == 3 then
                            table.insert(level_3_bases, warehouse)
                        elseif zone.level == 4 then
                            table.insert(level_4_bases, warehouse)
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

        -- Add to tier 1 bases
        if mult_l1 > 0 then
            for _, warehouse in ipairs(level_1_bases) do
                for id, base_amount in pairs(items_to_add) do
                    local final_amount = math.ceil(base_amount * mult_l1 * user_scale)
                    if final_amount > 0 then
                        AS_TRACE.method("crossfire:21649 addItem",warehouse,"addItem",id, final_amount)
                    end
                end
                for id, base_amount in pairs(aircraft_to_add) do
                    local final_amount = math.ceil(base_amount * mult_l1 * user_scale)
                    if final_amount > 0 then
                        Anti.redAircraft(side,warehouse,id,final_amount)
                    end
                end
            end
        end

        -- Add to tier 2 bases
        if mult_l2 > 0 then
            for _, warehouse in ipairs(level_2_bases) do
                for id, base_amount in pairs(items_to_add) do
                    local final_amount = math.ceil(base_amount * mult_l2 * user_scale)
                    if final_amount > 0 then
                        AS_TRACE.method("crossfire:21667 addItem",warehouse,"addItem",id, final_amount)
                    end
                end
                for id, base_amount in pairs(aircraft_to_add) do
                    local final_amount = math.ceil(base_amount * mult_l2 * user_scale)
                    if final_amount > 0 then
                        Anti.redAircraft(side,warehouse,id,final_amount)
                    end
                end
            end
        end

        -- Add to tier 3 bases
        if mult_l3 > 0 then
            for _, warehouse in ipairs(level_3_bases) do
                for id, base_amount in pairs(items_to_add) do
                    local final_amount = math.ceil(base_amount * mult_l3 * user_scale)
                    if final_amount > 0 then
                        AS_TRACE.method("crossfire:21685 addItem",warehouse,"addItem",id, final_amount)
                    end
                end
                for id, base_amount in pairs(aircraft_to_add) do
                    local final_amount = math.ceil(base_amount * mult_l3 * user_scale)
                    if final_amount > 0 then
                        Anti.redAircraft(side,warehouse,id,final_amount)
                    end
                end
            end
        end

        -- Add to tier 4 bases
        if mult_l4 > 0 then
            for _, warehouse in ipairs(level_4_bases) do
                for id, base_amount in pairs(items_to_add) do
                    local final_amount = math.ceil(base_amount * mult_l4 * user_scale)
                    if final_amount > 0 then
                        AS_TRACE.method("crossfire:21703 addItem",warehouse,"addItem",id, final_amount)
                    end
                end
                for id, base_amount in pairs(aircraft_to_add) do
                    local final_amount = math.ceil(base_amount * mult_l4 * user_scale)
                    if final_amount > 0 then
                        Anti.redAircraft(side,warehouse,id,final_amount)
                    end
                end
            end
        end

        trigger.action.outTextForCoalition(side, "Arriving supplies distributed to airbases.", 10)

        MissionLogger:info("HandleIncomingSupplies: Supply distribution complete for " .. (utils.coalitionToString(side) or "Unknown Side"))
    end

