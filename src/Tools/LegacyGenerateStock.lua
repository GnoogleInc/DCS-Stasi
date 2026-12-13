    function WarehouseManager:generateStock(stock_type, side)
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


