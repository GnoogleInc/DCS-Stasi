--**SCENARIOS**--
---@class CoalSetup
---@field initial_dist_blue_to_frontline number
---@field auto_coalition_designation boolean
---@field dist_variance number

---@class CarrierSetup
---@field carrier_unit_name string
---@field tomahawk_launcher_unit_name string|nil
---@field enabled boolean

---@class LHASetup
---@field lha_unit_name string
---@field enabled boolean
---@field heli_avail number|nil
---@field local_supplies number|nil
---@field lha_source boolean|nil
---@field name string|nil
---@field side coalition.side|nil
---@field zone_type ZoneTypes|nil
---@field ammo_depot_intact boolean|nil
---@field zone { point: vec3 }|nil

---@class MapSetup
---@field width_factor number
---@field corridor_half_width number
---@field airbase_influence number
---@field red_distribution number

---@class AssignedZones
---@field blue string[]  Zone names starting under BLUE control
---@field red string[]   Zone names starting under RED control


---@class Resupply
---@field blue_point vec3
---@field red_point vec3

-- Prevents unknown zones from being passed as nil and skipping other zones
local function passUnknown(...)
    local zones = {}
    local count = select("#", ...)

    for index = 1, count do
        local zone = select(index, ...)
        if zone then
            zones[#zones + 1] = zone
        end
    end

    return zones
end

-- Theater-keyed zone pool. Add zones for each theater you support.
-- Zones with an explicit zone_type are pre-typed and the generator will not reassign them.
-- FARPs with dedicated helipad infrastructure in the ME should be pre-typed as ZoneTypes.FARP.
---@type table<string, ZoneHandler[]>
available_zones = {
    [Theatres.CAUCASUS] = passUnknown(
    ZoneHandler:new({name = "VAZIANI", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Caucasus.Vaziani}),
    ZoneHandler:new({name = "BESLAN", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Caucasus.Beslan}),
    ZoneHandler:new({name = "MOZDOK", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Caucasus.Mozdok}),
    ZoneHandler:new({name = "NALCHIK", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Caucasus.Nalchik}),
    ZoneHandler:new({name = "MINERALNYE-VODY", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Caucasus.Mineralnye_Vody}),
    ZoneHandler:new({name = "SOCHI", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Caucasus.Sochi_Adler}),
    ZoneHandler:new({name = "SUKHUMI", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Caucasus.Sukhumi_Babushara}),
    ZoneHandler:new({name = "SENAKI", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Caucasus.Senaki_Kolkhi}),
    ZoneHandler:new({name = "KUTAISI", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Caucasus.Kutaisi}),
    ZoneHandler:new({name = "BATUMI", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Caucasus.Batumi}),
    ZoneHandler:new({name = "ANAPA", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Caucasus.Anapa_Vityazevo}),
    ZoneHandler:new({name = "KRYMSK", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Caucasus.Krymsk}),
    ZoneHandler:new({name = "KOBULETI", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Caucasus.Kobuleti}),
    ZoneHandler:new({name = "MAYKOP", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Caucasus.Maykop_Khanskaya}),
    ZoneHandler:new({name = "KRASNODAR", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Caucasus.Krasnodar_Pashkovsky}),
    ZoneHandler:new({name = "NOVOROSSIYSK", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Caucasus.Novorossiysk}),
    ZoneHandler:new({name = "GELENDZHIK", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Caucasus.Gelendzhik}),
    ZoneHandler:new({name = "GUDAUTA", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Caucasus.Gudauta}),
    ZoneHandler:new({name = "ALPHA"}),
    ZoneHandler:new({name = "BRAVO"}),
    ZoneHandler:new({name = "CHARLIE"}),
    ZoneHandler:new({name = "DELTA"}),
    ZoneHandler:new({name = "FIELDS"}),
    ZoneHandler:new({name = "ECHO"}),
    ZoneHandler:new({name = "STRONGHOLD-CHARLIE"}),
    ZoneHandler:new({name = "FOXTROT"}),
    ZoneHandler:new({name = "GOLF"}),
    ZoneHandler:new({name = "HOTEL"}),
    ZoneHandler:new({name = "INDIA"}),
    ZoneHandler:new({name = "ONI"}),
    ZoneHandler:new({name = "OSCAR"}),
    ZoneHandler:new({name = "AIRFIELD"}),
    ZoneHandler:new({name = "FARM"}),
    ZoneHandler:new({name = "AHALSOPELI"}),
    ZoneHandler:new({name = "SEASIDE"}),
    ZoneHandler:new({name = "CHECKPOINT-NORTH"}),
    ZoneHandler:new({name = "CHECKPOINT-EAST"}),
    ZoneHandler:new({name = "CHECKPOINT-WEST"}),
    ZoneHandler:new({name = "XRAY"}),
    ZoneHandler:new({name = "MIKE"}),
    ZoneHandler:new({name = "ZULU"}),
    ZoneHandler:new({name = "LIMA"}),
    ZoneHandler:new({name = "OUTPOST"}),
    ZoneHandler:new({name = "VALLEY"}),
    ZoneHandler:new({name = "MOUNTAIN"}),
    ZoneHandler:new({name = "GRIGOLISHI"}),
    ZoneHandler:new({name = "NOVEMBER"}),
    ZoneHandler:new({name = "QUEBEC"}),
    ZoneHandler:new({name = "YANKEE"}),
    ZoneHandler:new({name = "UNIFORM"}),
    ZoneHandler:new({name = "ROMEO"}),
    ZoneHandler:new({name = "JULIETT"}),
    ZoneHandler:new({name = "PAPA"}),
    ZoneHandler:new({name = "VICTOR"}),
    ZoneHandler:new({name = "WHISKEY"}),
    ZoneHandler:new({name = "TANGO"}),
    ZoneHandler:new({name = "KILO"}),
    ZoneHandler:new({name = "HOUSES"}),
    ZoneHandler:new({name = "ASSOKOLAY"}),
    ZoneHandler:new({name = "LESOGORSKAYA"}),
    ZoneHandler:new({name = "ACE"}),
    ZoneHandler:new({name = "JOKER"}),
    ZoneHandler:new({name = "ABINSK"}),
    ZoneHandler:new({name = "JACK"}),
    ZoneHandler:new({name = "HEVSHA"}),
    ZoneHandler:new({name = "EDISA"}),
    ZoneHandler:new({name = "GVERKI"}),
    ZoneHandler:new({name = "SACHHERE"}),
    ZoneHandler:new({name = "HEART"}),
    ZoneHandler:new({name = "CLUB"}),
    ZoneHandler:new({name = "PORT"}),
    ZoneHandler:new({name = "BAY"}),
    ZoneHandler:new({name = "STRONGHOLD"}),
    ZoneHandler:new({name = "REFUGE"}),
    ZoneHandler:new({name = "OBSERVATORY"}),
    ZoneHandler:new({name = "COAST"}),
    ZoneHandler:new({name = "VARDANE"}),
    ZoneHandler:new({name = "LOO"}),
    ZoneHandler:new({name = "ESTO"}),
    ZoneHandler:new({name = "GAGRA"}),
    ZoneHandler:new({name = "SOCHI-CENTER"}),
    ZoneHandler:new({name = "GUBSKAYA"}),
    ZoneHandler:new({name = "TOWN"}),
    ZoneHandler:new({name = "PSEBAY"}),
    ZoneHandler:new({name = "DIAMOND"}),
    ZoneHandler:new({name = "SPADE"}),
    ZoneHandler:new({name = "QUEEN"}),
    ZoneHandler:new({name = "KING"}),
    ZoneHandler:new({name = "CHECKPOINT-SOUTH"}),
    ZoneHandler:new({name = "DEHVIRI"}),
    ZoneHandler:new({name = "ABANOETI"}),
    ZoneHandler:new({name = "LEDGEBE"}),
    ZoneHandler:new({name = "KOKI"}),
    ZoneHandler:new({name = "GALI"}),
    ZoneHandler:new({name = "LABRA"}),
    ZoneHandler:new({name = "ARADU"}),
    ZoneHandler:new({name = "TKVARCHELI"}),
    ZoneHandler:new({name = "HURZUK"}),
    ZoneHandler:new({name = "KARACHAEVSK"}),
    ZoneHandler:new({name = "CHECKPOINT-ALPHA"}),
    ZoneHandler:new({name = "CHECKPOINT-BRAVO"}),
    ZoneHandler:new({name = "CHECKPOINT-CHARLIE"}),
    ZoneHandler:new({name = "CHECKPOINT-DELTA"}),
    ZoneHandler:new({name = "CHECKPOINT-ECHO"}),
    ZoneHandler:new({name = "CHECKPOINT-FOXTROT"}),
    ZoneHandler:new({name = "CHECKPOINT-GOLF"}),
    ZoneHandler:new({name = "CHECKPOINT-HOTEL"}),
    ZoneHandler:new({name = "CHECKPOINT-INDIA"}),
    ZoneHandler:new({name = "CHECKPOINT-JULIETT"}),
    ZoneHandler:new({name = "CHECKPOINT-ROMEO"}),
    ZoneHandler:new({name = "CHECKPOINT-KILO"}),
    ZoneHandler:new({name = "CHECKPOINT-LIMA"}),
    ZoneHandler:new({name = "CHECKPOINT-MIKE"}),
    ZoneHandler:new({name = "CHECKPOINT-NOVEMBER"}),
    ZoneHandler:new({name = "CHECKPOINT-OSCAR"}),
    ZoneHandler:new({name = "CHECKPOINT-PAPA"}),
    ZoneHandler:new({name = "TRAINING-AIRFIELD"}),
    ZoneHandler:new({name = "CHECKPOINT-QUEBEC"}),
    ZoneHandler:new({name = "SADON"}),
    ZoneHandler:new({name = "BURON"}),
    ZoneHandler:new({name = "GLOLA"}),
    ZoneHandler:new({name = "KEVIN"}),
    ZoneHandler:new({name = "CHECKPOINT-SIERRA"}),
    ZoneHandler:new({name = "CHECKPOINT-ZULU"}),
    ZoneHandler:new({name = "CHECKPOINT-XRAY"}),
    ZoneHandler:new({name = "BYLYM"}),
    ZoneHandler:new({name = "TEBERDA"}),
    ZoneHandler:new({name = "CHECKPOINT-VICTOR"}),
    ZoneHandler:new({name = "CHECKPOINT-WHISKEY"}),
    ZoneHandler:new({name = "OUTPOST-ALPHA"}),
    ZoneHandler:new({name = "OUTPOST-BRAVO"}),
    ZoneHandler:new({name = "OUTPOST-CHARLIE"}),
    ZoneHandler:new({name = "CHECKPOINT-UNIFORM"}),
    ZoneHandler:new({name = "CHECKPOINT-TANGO"}),
    ZoneHandler:new({name = "CHECKPOINT-YANKEE"}),
    ZoneHandler:new({name = "OUTPOST-DELTA"}),
    ZoneHandler:new({name = "OUTPOST-ECHO"}),
    ZoneHandler:new({name = "OUTPOST-FOXTROT"}),
    ZoneHandler:new({name = "OUTPOST-GOLF"}),
    ZoneHandler:new({name = "OUTPOST-HOTEL"}),
    ZoneHandler:new({name = "OUTPOST-ZULU"}),
    ZoneHandler:new({name = "SUBURBS"}),
    ZoneHandler:new({name = "OUTPOST-INDIA"}),
    ZoneHandler:new({name = "OUTPOST-JULIETT"}),
    ZoneHandler:new({name = "OUTPOST-KILO"}),
    ZoneHandler:new({name = "OUTPOST-LIMA"}),
    ZoneHandler:new({name = "OUTPOST-MIKE"}),
    ZoneHandler:new({name = "ALAGIR"}),
    ZoneHandler:new({name = "OUTPOST-NOVEMBER"}),
    ZoneHandler:new({name = "OUTPOST-DECEMBER"}),
    ZoneHandler:new({name = "OUTPOST-SEPTEMBER"}),
    ZoneHandler:new({name = "OUTPOST-OSCAR"}),
    ZoneHandler:new({name = "STRONGHOLD-ALPHA"}),
    ZoneHandler:new({name = "STRONGHOLD-BRAVO"}),
    ZoneHandler:new({name = "NORTH-BAY"}),
    ZoneHandler:new({name = "SUPSEH"}),
    ZoneHandler:new({name = "NORTH-FIELDS"}),
    ZoneHandler:new({name = "LONDON"})
    ), -- [Theaters.CAUCASUS]
    [Theatres.SYRIA] = passUnknown(
        ZoneHandler:new({name = "KHALKHALAH", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Khalkhalah}),
        ZoneHandler:new({name = "JABAB"}),
        ZoneHandler:new({name = "ALPHA"}),
        ZoneHandler:new({name = "BURAQ"}),
        ZoneHandler:new({name = "CHARLIE"}),
        ZoneHandler:new({name = "DELTA"}),
        ZoneHandler:new({name = "SOUTHPOINT"}),
        ZoneHandler:new({name = "MARJ-RUHAYYIL", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Marj_Ruhayyil}),
        ZoneHandler:new({name = "BRAVO"}),
        ZoneHandler:new({name = "AL-DUMAYR", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Al_Dumayr}),
        ZoneHandler:new({name = "SAYQAL", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Sayqal}),
        ZoneHandler:new({name = "RAYAK", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Rayak}),
        ZoneHandler:new({name = "MEZZEH", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Mezzeh}),
        ZoneHandler:new({name = "ECHO"}),
        ZoneHandler:new({name = "FOXTROT"}),
        ZoneHandler:new({name = "GOLF"}),
        ZoneHandler:new({name = "RESORT"}),
        ZoneHandler:new({name = "HOTEL"}),
        ZoneHandler:new({name = "INDIA"}),
        ZoneHandler:new({name = "SAND"}),
        ZoneHandler:new({name = "EASTPOINT"}),
        ZoneHandler:new({name = "SHAYRAT", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Shayrat}),
        ZoneHandler:new({name = "AN NASIRIYAH", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.An_Nasiriyah}),
        ZoneHandler:new({name = "JULIETT"}),
        ZoneHandler:new({name = "GREEN"}),
        ZoneHandler:new({name = "KILO"}),
        ZoneHandler:new({name = "LIMA"}),
        ZoneHandler:new({name = "MIKE"}),
        ZoneHandler:new({name = "NOVEMBER"}),
        ZoneHandler:new({name = "OSCAR"}),
        ZoneHandler:new({name = "PAPA"}),
        ZoneHandler:new({name = "STREAM"}),
        ZoneHandler:new({name = "MAQNE"}),
        ZoneHandler:new({name = "QUEBEC"}),
        ZoneHandler:new({name = "HOMS"}),
        ZoneHandler:new({name = "ROMEO"}),
        ZoneHandler:new({name = "SEASIDE"}),
        ZoneHandler:new({name = "OUTPOST"}),
        ZoneHandler:new({name = "STRONGHOLD"}),
        ZoneHandler:new({name = "TIYAS", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Tiyas}),
        ZoneHandler:new({name = "PALMYRA", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Palmyra}),
        ZoneHandler:new({name = "THALAH", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Tha_lah}),
        ZoneHandler:new({name = "KING HUSSEIN", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.King_Hussein_Air_College}),
        ZoneHandler:new({name = "KING ABDULLAH II", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.King_Abdullah_II}),
        ZoneHandler:new({name = "MARKA", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Marka}),
        ZoneHandler:new({name = "NEVATIM", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Nevatim}),
        ZoneHandler:new({name = "HATZERIM", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Hatzerim}),
        ZoneHandler:new({name = "HATZOR", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Hatzor}),
        ZoneHandler:new({name = "PRINCE HASSAN", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Prince_Hassan}),
        ZoneHandler:new({name = "RUWAYSHID", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Ruwayshid}),
        ZoneHandler:new({name = "TEL NOF", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Tel_Nof}),
        ZoneHandler:new({name = "PALMACHIM", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Palmachim}),
        ZoneHandler:new({name = "HERZLIYA", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Herzliya}),
        ZoneHandler:new({name = "RAMAT DAVID", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Ramat_David}),
        ZoneHandler:new({name = "KIRYAT SHMONA", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Kiryat_Shmona}),
        ZoneHandler:new({name = "RENE MOUAWAD", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Rene_Mouawad}),
        ZoneHandler:new({name = "AL QUSAYR", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Al_Qusayr}),
        ZoneHandler:new({name = "HAMA", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Hama}),
        ZoneHandler:new({name = "BASSEL AL-ASSAD", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Bassel_Al_Assad}),
        ZoneHandler:new({name = "INCIRLIK", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Incirlik}),
        ZoneHandler:new({name = "KONYA", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Konya}),
        ZoneHandler:new({name = "GAZIPASA", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Gazipasa}),
        ZoneHandler:new({name = "LARNACA", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Larnaca}),
        ZoneHandler:new({name = "AKROTIRI", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Akrotiri}),
        ZoneHandler:new({name = "ERCAN", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Ercan}),
        ZoneHandler:new({name = "KAHRAMANMARAS", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Kahramanmaras}),
        ZoneHandler:new({name = "ADIYAMAN", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Adiyaman}),
        ZoneHandler:new({name = "SANLIURFA", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Sanliurfa}),
        ZoneHandler:new({name = "DIYARBAKIR", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Diyarbakir}),
        ZoneHandler:new({name = "HATAY", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Hatay}),
        ZoneHandler:new({name = "ALEPPO", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Aleppo}),
        ZoneHandler:new({name = "ABU AL-DUHUR", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Abu_al_Duhur}),
        ZoneHandler:new({name = "TABQA", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Tabqa}),
        ZoneHandler:new({name = "DEIR EZ-ZOR", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Deir_ez_Zor}),
        ZoneHandler:new({name = "A1"}),
        ZoneHandler:new({name = "A2"}),
        ZoneHandler:new({name = "A3"}),
        ZoneHandler:new({name = "A4"}),
        ZoneHandler:new({name = "A5"}),
        ZoneHandler:new({name = "A6"}),
        ZoneHandler:new({name = "A7"}),
        ZoneHandler:new({name = "A8"}),
        ZoneHandler:new({name = "A9"}),
        ZoneHandler:new({name = "A10"}),
        ZoneHandler:new({name = "AKSIFAT DAM"}),
        ZoneHandler:new({name = "A11"}),
        ZoneHandler:new({name = "A12"}),
        ZoneHandler:new({name = "A13"}),
        ZoneHandler:new({name = "A14"}),
        ZoneHandler:new({name = "A15"}),
        ZoneHandler:new({name = "B1"}),
        ZoneHandler:new({name = "B2"}),
        ZoneHandler:new({name = "B3"}),
        ZoneHandler:new({name = "B4"}),
        ZoneHandler:new({name = "B5"}),
        ZoneHandler:new({name = "B6"}),
        ZoneHandler:new({name = "MINAKH", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.Syria.Minakh}),
        ZoneHandler:new({name = "B7"}),
        ZoneHandler:new({name = "B8"}),
        ZoneHandler:new({name = "B9"}),
        ZoneHandler:new({name = "B10"}),
        ZoneHandler:new({name = "B11"}),
        ZoneHandler:new({name = "C1"}),
        ZoneHandler:new({name = "C2"}),
        ZoneHandler:new({name = "C3"}),
        ZoneHandler:new({name = "C4"}),
        ZoneHandler:new({name = "C5"}),
        ZoneHandler:new({name = "C6"}),
        ZoneHandler:new({name = "D1"}),
        ZoneHandler:new({name = "D2"}),
        ZoneHandler:new({name = "D3"}),
        ZoneHandler:new({name = "D4"}),
        ZoneHandler:new({name = "D5"}),
        ZoneHandler:new({name = "D6"}),
        ZoneHandler:new({name = "D7"}),
        ZoneHandler:new({name = "E1"}),
        ZoneHandler:new({name = "E2"}),
        ZoneHandler:new({name = "E3"}),
        ZoneHandler:new({name = "E4"}),
        ZoneHandler:new({name = "E5"}),
        ZoneHandler:new({name = "E6"}),
        ZoneHandler:new({name = "E7"}),
        ZoneHandler:new({name = "E8"}),
        ZoneHandler:new({name = "E9"}),
        ZoneHandler:new({name = "F1"}),
        ZoneHandler:new({name = "F2"}),
        ZoneHandler:new({name = "F3"}),
        ZoneHandler:new({name = "F4"}),
        ZoneHandler:new({name = "F5"}),
        ZoneHandler:new({name = "F6"}),
        ZoneHandler:new({name = "F7"}),
        ZoneHandler:new({name = "F8"}),
        ZoneHandler:new({name = "G1"}),
        ZoneHandler:new({name = "G2"}),
        ZoneHandler:new({name = "G3"}),
        ZoneHandler:new({name = "G4"}),
        ZoneHandler:new({name = "G5"}),
        ZoneHandler:new({name = "G6"}),
        ZoneHandler:new({name = "G7"}),
        ZoneHandler:new({name = "H1"}),
        ZoneHandler:new({name = "H2"}),
        ZoneHandler:new({name = "H3"}),
        ZoneHandler:new({name = "J1"}),
        ZoneHandler:new({name = "J2"}),
        ZoneHandler:new({name = "J3"}),
        ZoneHandler:new({name = "J4"}),
        ZoneHandler:new({name = "K1"}),
        ZoneHandler:new({name = "K2"}),
        ZoneHandler:new({name = "K3"}),
        ZoneHandler:new({name = "K4"}),
        ZoneHandler:new({name = "K5"}),
        ZoneHandler:new({name = "K6"}),
        ZoneHandler:new({name = "K7"}),
        ZoneHandler:new({name = "K8"}),
        ZoneHandler:new({name = "K9"}),
        ZoneHandler:new({name = "K10"}),
        ZoneHandler:new({name = "L1"}),
        ZoneHandler:new({name = "L2"}),
        ZoneHandler:new({name = "L3"}),
        ZoneHandler:new({name = "L4"}),
        ZoneHandler:new({name = "L5"}),
        ZoneHandler:new({name = "L6"}),
        ZoneHandler:new({name = "L7"}),
        ZoneHandler:new({name = "L8"}),
        ZoneHandler:new({name = "L9"}),
        ZoneHandler:new({name = "N1"}),
        ZoneHandler:new({name = "N2"}),
        ZoneHandler:new({name = "N3"}),
        ZoneHandler:new({name = "N4"}),
        ZoneHandler:new({name = "N5"}),
        ZoneHandler:new({name = "N6"}),
        ZoneHandler:new({name = "N7"}),
        ZoneHandler:new({name = "N8"}),
        ZoneHandler:new({name = "N9"}),
        ZoneHandler:new({name = "N10"}),
        ZoneHandler:new({name = "O1"}),
        ZoneHandler:new({name = "O2"}),
        ZoneHandler:new({name = "O3"}),
        ZoneHandler:new({name = "O4"}),
        ZoneHandler:new({name = "O5"}),
        ZoneHandler:new({name = "P1"}),
        ZoneHandler:new({name = "P2"}),
        ZoneHandler:new({name = "P3"}),
        ZoneHandler:new({name = "P4"}),
        ZoneHandler:new({name = "P5"}),
        ZoneHandler:new({name = "Q1"}),
        ZoneHandler:new({name = "Q2"}),
        ZoneHandler:new({name = "Q3"}),
        ZoneHandler:new({name = "Q4"}),
        ZoneHandler:new({name = "Q5"}),
        ZoneHandler:new({name = "Q6"}),
        ZoneHandler:new({name = "Q7"}),
        ZoneHandler:new({name = "Q8"}),
        ZoneHandler:new({name = "Q9"}),
        ZoneHandler:new({name = "Q10"}),
        ZoneHandler:new({name = "R1"}),
        ZoneHandler:new({name = "R2"}),
        ZoneHandler:new({name = "R3"}),
        ZoneHandler:new({name = "R4"}),
        ZoneHandler:new({name = "R5"}),
        ZoneHandler:new({name = "R6"})
    ), -- [Theaters.SYRIA]
    [Theatres.CWGERMANY] = passUnknown(
        ZoneHandler:new({name = "NORDHOLZ", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.GermanyCW.Nordholz}),
        ZoneHandler:new({name = "KIEL", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.GermanyCW.Kiel}),
        ZoneHandler:new({name = "LUBECK", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.GermanyCW.Lubeck}),
        ZoneHandler:new({name = "LAAGE", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.GermanyCW.Laage}),
        ZoneHandler:new({name = "PARCHIM", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.GermanyCW.Parchim}),
        ZoneHandler:new({name = "DAMGARTEN", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.GermanyCW.Damgarten}),
        ZoneHandler:new({name = "GARZ", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.GermanyCW.Garz}),
        ZoneHandler:new({name = "NEUBRANDENBURG", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.GermanyCW.Neubrandenburg}),
        ZoneHandler:new({name = "LARZ", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.GermanyCW.Larz}),
        -- ZoneHandler:new({name = "WITTSTOCK", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.GermanyCW.Wittstock}),
        ZoneHandler:new({name = "NEURUPPIN", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.GermanyCW.Neuruppin}),
        ZoneHandler:new({name = "TEMPLIN", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.GermanyCW.Templin}),
        ZoneHandler:new({name = "CHOJNA", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.GermanyCW.Chojna}),
        ZoneHandler:new({name = "FASSBERG", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.GermanyCW.Fassberg}),
        ZoneHandler:new({name = "WUNSTORF", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.GermanyCW.Wunstorf}),
        ZoneHandler:new({name = "GUTERSLOH", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.GermanyCW.Gutersloh}),
        ZoneHandler:new({name = "NORVENICH", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.GermanyCW.Norvenich}),
        ZoneHandler:new({name = "BITBURG", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.GermanyCW.Bitburg}),
        ZoneHandler:new({name = "WIESBADEN", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.GermanyCW.Wiesbaden}),
        ZoneHandler:new({name = "RAMSTEIN", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.GermanyCW.Ramstein}),
        ZoneHandler:new({name = "SPANGDAHLEM", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.GermanyCW.Spangdahlem}),
        ZoneHandler:new({name = "A1"}),
        ZoneHandler:new({name = "A2"}),
        ZoneHandler:new({name = "A3"}),
        ZoneHandler:new({name = "A4"}),
        ZoneHandler:new({name = "B1"}),
        ZoneHandler:new({name = "B2"}),
        ZoneHandler:new({name = "B3"}),
        ZoneHandler:new({name = "B4"}),
        ZoneHandler:new({name = "B5"}),
        ZoneHandler:new({name = "C1"}),
        ZoneHandler:new({name = "C2"}),
        ZoneHandler:new({name = "C3"}),
        ZoneHandler:new({name = "C4"}),
        ZoneHandler:new({name = "C5"}),
        ZoneHandler:new({name = "BRAUNSCHWEIG", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.GermanyCW.Braunschweig}),
        ZoneHandler:new({name = "MAHLWINKEL", zone_type = ZoneTypes.AIRBASE, airbase_name = Airbases.GermanyCW.Mahlwinkel}),
        ZoneHandler:new({name = "D1"}),
        ZoneHandler:new({name = "D2"}),
        ZoneHandler:new({name = "E1"}),
        ZoneHandler:new({name = "E2"}),
        ZoneHandler:new({name = "E3"}),
        ZoneHandler:new({name = "E4"}),
        ZoneHandler:new({name = "HELMSTEDT"}),
        ZoneHandler:new({name = "F2"}),
        ZoneHandler:new({name = "WOLFSBURG"}),
        ZoneHandler:new({name = "F4"}),
        ZoneHandler:new({name = "G1"}),
        ZoneHandler:new({name = "UMMERN"}),
        ZoneHandler:new({name = "HILDESCHEIM"}),
        ZoneHandler:new({name = "F3"}),
        ZoneHandler:new({name = "G2"}),
        ZoneHandler:new({name = "G3"}),
        ZoneHandler:new({name = "CELLE"}),

        ZoneHandler:new({name = "A-B"}),
        ZoneHandler:new({name = "J-S"}),
        ZoneHandler:new({name = "J-N"}),
        ZoneHandler:new({name = "L-S"}),
        ZoneHandler:new({name = "F-O"}),
        ZoneHandler:new({name = "F-Q"}),
        ZoneHandler:new({name = "S-W"}),
        ZoneHandler:new({name = "W-V"}),
        ZoneHandler:new({name = "C-U"}),
        ZoneHandler:new({name = "I-O"}),
        ZoneHandler:new({name = "E-Z"}),
        ZoneHandler:new({name = "A-O"}),
        ZoneHandler:new({name = "J-K"})


    ), -- [Theatres.CWGERMANY]
}


---@class GeneratedScenario
---@field theater string            Theatre enum value (e.g. Theaters.CAUCASUS)
---@field blue_airbase string       Zone name of the BLUE main airbase (must be in available_zones)
---@field red_airbase string        Zone name of the RED main airbase (must be in available_zones)
---@field map_setup MapSetup|nil    Procedural map setup; ignored entirely when assigned_zones is set
---@field assigned_zones AssignedZones|nil  Explicit zone layout override; bypasses map_setup
---@field resupply Resupply         Resupply aircraft spawn points
---@field name string               Human-readable scenario name
---@field description string

---@type GeneratedScenario[]
scenarios = {
    {
        theater      = Theatres.CAUCASUS,
        blue_airbase = "VAZIANI", -- trigger zone name
        red_airbase  = "SENAKI", -- trigger zone name
        map_setup = {
            width_factor = 1.5, -- ellipse corridor width factor (1.0 = line, 1.3 = natural corridor, 2.0 = wide)
            corridor_half_width = 0.38, -- fraction of the main airbase-to-airbase distance used as half-width
            airbase_influence = 40000, -- meters; zones near either home airbase are forced into that coalition
            red_distribution = 0.75, -- fraction of the airbase-to-airbase distance assigned to RED starting territory
        },
        resupply = {
            blue_point = { x = -00318568, y = 6096, z = 00991378 },
            red_point  = { x = -00290581, y = 6096, z = 00569411 },
        },
        name        = "Georgia Liberation",
        description = "Liberate Georgia from invading forces.",
    },
    {
        theater      = Theatres.CAUCASUS,
        blue_airbase = "SOCHI", -- trigger zone name
        red_airbase  = "MOZDOK", -- trigger zone name
        map_setup = {
            width_factor = 1.3,
            corridor_half_width = 0.20,
            airbase_influence = 20*1000,
            red_distribution = 0.75,
        },
        resupply = {
            blue_point = { x = -00254027, y = 6096, z = 00386114 }, -- X-00254027 Z+00386114
            red_point  = { x = -00176003, y = 6096, z = 00915961 }, --  X-00176003 Z+00915961

        },
        name        = "High Caucasus Conflict",
        description = "Capture key airbases in a mountainous Caucasus conflict.",
    },
    {
        theater      = Theatres.CAUCASUS,
        blue_airbase = "ANAPA", -- trigger zone name
        red_airbase  = "MAYKOP", -- trigger zone name
        map_setup = {
            width_factor = 1.3,
            corridor_half_width = 0.20,
            airbase_influence = 20*1000,
            red_distribution = 0.75,
        },
        resupply = {
            blue_point = { x = -00020025, y = 6096, z = 00120993 }, --Metric: X-00020025 Z+00120993

            red_point  = { x = 00012019, y = 6096, z = 00584430 }, --  Metric: X+00012019 Z+00584430


        },
        name        = "Eastbound",
        description = "High intensity conflict in the western Caucasus.",
    },
    {
        theater      = Theatres.CAUCASUS,
        blue_airbase = "VAZIANI", -- trigger zone name
        red_airbase  = "ANAPA", -- trigger zone name
        -- Hand-authored layout
        assigned_zones = {
            blue = {
                "SOCHI", "GUDAUTA", "SUKHUMI", "SENAKI", "KUTAISI", "KOBULETI", "BATUMI",
                "SOCHI-CENTER", "GAGRA", "SEASIDE",
                "GALI", "LABRA", "ARADU", "TKVARCHELI", "KOKI", "HEVSHA",
                "GRIGOLISHI", "AHALSOPELI", "DEHVIRI", "ABANOETI", "LEDGEBE",
                "FIELDS", "FARM", "AIRFIELD", "TRAINING-AIRFIELD",
                "SACHHERE", "EDISA", "GVERKI", "GLOLA", "KEVIN", "ONI",
                "STRONGHOLD-CHARLIE", "STRONGHOLD-ALPHA", "STRONGHOLD-BRAVO",
                "CHECKPOINT-SOUTH", "CHECKPOINT-QUEBEC",
                "OUTPOST-INDIA", "OUTPOST-SEPTEMBER", "OUTPOST-NOVEMBER", "OUTPOST-DECEMBER",
                "NOVEMBER", "UNIFORM", "YANKEE", "QUEBEC", "PAPA", "VICTOR",
                "HOTEL", "INDIA", "GOLF", "OSCAR", "DELTA", "CHARLIE",
                "VALLEY", "OUTPOST", "BRAVO","ALPHA", "FOXTROT","ROMEO", "JULIETT", "SUBURBS","CHECKPOINT-PAPA","OUTPOST-OSCAR",
            },
            red = {
                "NOVOROSSIYSK", "GELENDZHIK", "KRYMSK", "KRASNODAR", "MAYKOP", "COAST", "BAY", "PORT", "MOUNTAIN","CHECKPOINT-OSCAR",
                "MINERALNYE-VODY", "MOZDOK", "NALCHIK", "BESLAN",
                "SUPSEH", "NORTH-BAY", "NORTH-FIELDS", "LONDON",
                "ABINSK", "ASSOKOLAY", "LESOGORSKAYA", "GUBSKAYA", "PSEBAY", "TOWN",
                "HOUSES", "ESTO", "VARDANE", "LOO", "OBSERVATORY", "REFUGE",
                "KARACHAEVSK", "TEBERDA", "HURZUK", "BYLYM", "ALAGIR", "SADON", "BURON",
                "ACE", "JOKER", "JACK", "QUEEN", "KING", "HEART", "CLUB", "SPADE", "DIAMOND",
                 "ECHO", "XRAY", "MIKE", "ZULU", "LIMA",
                 "WHISKEY", "TANGO", "KILO", "STRONGHOLD",
                "CHECKPOINT-NORTH", "CHECKPOINT-EAST", "CHECKPOINT-WEST",
                "CHECKPOINT-ALPHA", "CHECKPOINT-BRAVO", "CHECKPOINT-CHARLIE",
                "CHECKPOINT-DELTA", "CHECKPOINT-ECHO", "CHECKPOINT-FOXTROT",
                "CHECKPOINT-GOLF", "CHECKPOINT-HOTEL", "CHECKPOINT-INDIA",
                "CHECKPOINT-JULIETT", "CHECKPOINT-ROMEO", "CHECKPOINT-KILO",
                "CHECKPOINT-LIMA", "CHECKPOINT-MIKE", "CHECKPOINT-NOVEMBER",
                  "CHECKPOINT-SIERRA",
                "CHECKPOINT-ZULU", "CHECKPOINT-XRAY", "CHECKPOINT-VICTOR",
                "CHECKPOINT-WHISKEY", "CHECKPOINT-UNIFORM", "CHECKPOINT-TANGO",
                "CHECKPOINT-YANKEE",
                "OUTPOST-ALPHA", "OUTPOST-BRAVO", "OUTPOST-CHARLIE", "OUTPOST-DELTA",
                "OUTPOST-ECHO", "OUTPOST-FOXTROT", "OUTPOST-GOLF", "OUTPOST-HOTEL",
                "OUTPOST-JULIETT", "OUTPOST-KILO", "OUTPOST-LIMA", "OUTPOST-MIKE",
                 "OUTPOST-ZULU",
            },
        },
        resupply = {
            blue_point = { x = -00391799, y = 6096, z = 01040738 }, --Metric: X-00391799 Z+01040738
            red_point  = { x = 00014496, y = 6096, z = 00119373 }, --  Metric: X+00014496 Z+00119373

        },
        name        = "Caucasus at War",
        description = "Full-scale war in the Caucasus.",
    },
    {
        theater      = Theatres.CAUCASUS,
        blue_airbase = "SENAKI", -- trigger zone name
        red_airbase  = "SOCHI", -- trigger zone name
        map_setup = {
            width_factor = 1.2,
            corridor_half_width = 0.20,
            airbase_influence = 20000,
            red_distribution = 0.80,
        },
        resupply = {
            blue_point = { x = -00282727,  y = 6096, z = 00813147 }, --Metric: X-00282727 Z+00813147
            red_point  = { x = -00097695, y = 6096, z = 00346531 }, --Metric: X-00097695 Z+00346531

        },
        name        = "Sochi Liberation",
        description = "Liberate Sochi and invading forces.",
    },
    {
        theater = Theatres.SYRIA,
        blue_airbase = "RAYAK",
        red_airbase = "KONYA",
        assigned_zones = {blue = {}, red = {
            "KHALKHALAH",
            "JABAB",
            "ALPHA",
            "BURAQ",
            "CHARLIE",
            "DELTA",
            "SOUTHPOINT",
            "MARJ-RUHAYYIL",
            "BRAVO",
            "AL-DUMAYR",
            "SAYQAL",
            "MEZZEH",
            "ECHO",
            "FOXTROT",
            "GOLF",
            "RESORT",
            "HOTEL",
            "INDIA",
            "SAND",
            "EASTPOINT",
            "SHAYRAT",
            "AN NASIRIYAH",
            "JULIETT",
            "GREEN",
            "KILO",
            "LIMA",
            "MIKE",
            "NOVEMBER",
            "OSCAR",
            "PAPA",
            "STREAM",
            "MAQNE",
            "QUEBEC",
            "HOMS",
            "ROMEO",
            "SEASIDE",
            "OUTPOST",
            "STRONGHOLD",
            "TIYAS",
            "PALMYRA",
            "THALAH",
            "KING HUSSEIN",
            "KING ABDULLAH II",
            "MARKA",
            "NEVATIM",
            "HATZERIM",
            "HATZOR",
            "PRINCE HASSAN",
            "RUWAYSHID",
            "TEL NOF",
            "PALMACHIM",
            "HERZLIYA",
            "RAMAT DAVID",
            "KIRYAT SHMONA",
            "RENE MOUAWAD",
            "AL QUSAYR",
            "HAMA",
            "BASSEL AL-ASSAD",
            "INCIRLIK",
            "GAZIPASA",
            "LARNACA",
            "AKROTIRI",
            "ERCAN",
            "KAHRAMANMARAS",
            "ADIYAMAN",
            "SANLIURFA",
            "DIYARBAKIR",
            "HATAY",
            "ALEPPO",
            "ABU AL-DUHUR",
            "TABQA",
            "DEIR EZ-ZOR",
            "A1",
            "A2",
            "A3",
            "A4",
            "A5",
            "A6",
            "A7",
            "A8",
            "A9",
            "A10",
            "AKSIFAT DAM",
            "A11",
            "A12",
            "A13",
            "A14",
            "A15",
            "B1",
            "B2",
            "B3",
            "B4",
            "B5",
            "B6",
            "MINAKH",
            "B7",
            "B8",
            "B9",
            "B10",
            "B11",
            "C1",
            "C2",
            "C3",
            "C4",
            "C5",
            "C6",
            "D1",
            "D2",
            "D3",
            "D4",
            "D5",
            "D6",
            "D7",
            "E1",
            "E2",
            "E3",
            "E4",
            "E5",
            "E6",
            "E7",
            "E8",
            "E9",
            "F1",
            "F2",
            "F3",
            "F4",
            "F5",
            "F6",
            "F7",
            "F8",
            "G1",
            "G2",
            "G3",
            "G4",
            "G5",
            "G6",
            "G7",
            "H1",
            "H2",
            "H3",
            "J1",
            "J2",
            "J3",
            "J4",
            "K1",
            "K2",
            "K3",
            "K4",
            "K5",
            "K6",
            "K7",
            "K8",
            "K9",
            "K10",
            "L1",
            "L2",
            "L3",
            "L4",
            "L5",
            "L6",
            "L7",
            "L8",
            "L9",
            "N1",
            "N2",
            "N3",
            "N4",
            "N5",
            "N6",
            "N7",
            "N8",
            "N9",
            "N10",
            "O1",
            "O2",
            "O3",
            "O4",
            "O5",
            "P1",
            "P2",
            "P3",
            "P4",
            "P5",
            "Q1",
            "Q2",
            "Q3",
            "Q4",
            "Q5",
            "Q6",
            "Q7",
            "Q8",
            "Q9",
            "Q10",
            "R1",
            "R2",
            "R3",
            "R4",
            "R5",
            "R6"
        }},
        resupply = {
            blue_point = { x = -441361, y = 6096, z = 152387 },
            red_point = { x = 208450, y = 6096, z = -366546 },
        },
        name = "Syria Full Theatre Lite - Blue Underdog",
        description = "All 201 sites, reduced simulation load, Rayak only, Blue 1 vs Red 200.",
    },
    {
        theater      = Theatres.CWGERMANY,
        blue_airbase = "WUNSTORF", -- trigger zone name
        red_airbase  = "MAHLWINKEL", -- trigger zone name
        map_setup = {
            width_factor = 1.8,
            corridor_half_width = 0.20,
            airbase_influence = 30000,
            red_distribution = 0.75,
        },
        resupply = {
            blue_point = { x = -00254895,  y = 6096, z = -00485961 }, --Metric: X-00254895 Z-00485961
            red_point  = { x = -00114761, y = 6096, z = -00831396 }, --Metric: X-00114761 Z-00831396

        },
        name        = "Mahlwinkel - WUNSTORF",
        description = "Conflict in central Germany.",
    },
    {
        theater      = Theatres.CWGERMANY,
        blue_airbase = "PARCHIM", -- trigger zone name
        red_airbase  = "NEUBRANDENBURG", -- trigger zone name
        map_setup = {
            width_factor = 1.8,
            corridor_half_width = 0.20,
            airbase_influence = 30000,
            red_distribution = 0.78,
        },
        resupply = {
            blue_point = { x = -00254895,  y = 6096, z = -00485961 }, --Metric: X-00254895 Z-00485961
            red_point  = { x = -00114761, y = 6096, z = -00831396 }, --Metric: X-00114761 Z-00831396

        },
        name        = "PARCHIM - NEUBRANDENBURG",
        description = "Classic conflict.",
    },
}


-- Zone pool, scenario, and home airbases are now populated by
-- TheatreCommander.generateTheatre() inside startMission().
---@type ZoneHandler[]
zones = {}

---@type GeneratedScenario|nil
scenario = nil

---@type ZoneHandler|nil
blue_airbase = nil

---@type ZoneHandler|nil
red_airbase = nil

-- Full Map Lite: optional low-volume DCS game missile operations.
-- No new economy; use Crossfire supplies. Native tasks are counted by shot events.
CFMissiles = {active={},history={},nextDue={},clock=0,serial=0,blockedShip=false}
do
    local M = CFMissiles
    local C = {intervalMin=45*60,intervalMax=90*60,retry=5*60,cost=450,
        fireTimeout=600,maxTracked=12,historyLimit=80}
    local function exists(obj)
        if not obj then return false end
        local ok,v=pcall(function() return obj:isExist() end)
        return ok and v
    end
    local function sideKey(s) return s==coalition.side.BLUE and 'blue' or 'red' end
    local zoneByName=ZoneHandler.getFromName
    local function record(op,status)
        op.status=status
        M.history[#M.history+1]={id=op.id,side=op.side,kind=op.kind,mode=op.mode,
            target=op.target,source=op.source,status=status,t=math.floor(M.clock)}
        while #M.history>C.historyLimit do table.remove(M.history,1) end
    end
    local function notice(side,msg)
        trigger.action.outTextForCoalition(side,msg,15)
    end
    local function targetPoint(z,side)
        if not z or z.side~=utils.getEnemyCoalition(side) then return nil end
        if AS_GROUND_STREAM and not AS_GROUND_STREAM.pinZone(z) then return nil end
        -- Only existing hostile mission objects; no player or civilian objects selected.
        for _,name in ipairs(z.linked_statics or {}) do
            local s=StaticObject.getByName(name)
            if exists(s) and s:getCoalition()==z.side then return mist.utils.makeVec2(s:getPoint()) end
        end
        for _,name in ipairs(z.linked_groups or {}) do
            local g=Group.getByName(name)
            if exists(g) then
                local u=g:getUnit(1)
                if exists(u) and u:getCoalition()==z.side and not u:getPlayerName() then
                    return mist.utils.makeVec2(u:getPoint())
                end
            end
        end
    end
    local function selectSource(side,target)
        local best, bestDistance
        for _,z in ipairs(zones or {}) do
            if z.side==side and (z.zone_type==ZoneTypes.AIRBASE or z.zone_type==ZoneTypes.LOGISTICS)
                and z.ammo_depot_intact and (z.local_supplies or 0)>=C.cost then
                local d=target and mist.utils.get2DDist(z.zone.point,target.zone.point) or 0
                if not best or d<bestDistance or (d==bestDistance and z.local_supplies>best.local_supplies) then best,bestDistance=z,d end
            end
        end
        return best
    end
    local function selectTarget(side,kind)
        local known=side==coalition.side.BLUE and stats.blue_discovered_zones or stats.red_discovered_zones
        local candidates={}
        for _,z in ipairs(zones or {}) do
            if z.side==utils.getEnemyCoalition(side) and utils.tableContains(known or {},z.name)
                and (z.zone_type==ZoneTypes.AIRBASE or z.zone_type==ZoneTypes.LOGISTICS or (kind=='ballistic' and z.zone_type==ZoneTypes.STRONGPOINT)) then
                candidates[#candidates+1]=z
            end
        end
        if #candidates>0 then return candidates[math.random(#candidates)] end
    end
    local function cleanup(op)
        if op.temporaryGroup then
            local g=Group.getByName(op.temporaryGroup)
            if exists(g) then pcall(function() AS_TRACE.method("crossfire:24490 destroy",g,"destroy") end) end
        end
    end
    local function finish(op,status)
        -- A task that DCS never confirms should not silently consume a player's supplies.
        if (status=='launcher_unavailable' or (status=='no_launch_confirmed' and op.temporaryGroup)) and not op.launched and op.charged then
            local source=zoneByName(op.source)
            if source and source.side==op.side and source.ammo_depot_intact then
                source.local_supplies=(source.local_supplies or 0)+op.charged
            end
        end
        record(op,status); cleanup(op); M.active[sideKey(op.side)]=nil
    end
    -- Separate one-unit groups keep automatic tasks off the carrier controller.
    local function spawnShip(side,source,id)
        local blue=side==coalition.side.BLUE
        local c=blue and country.id.CJTF_BLUE or country.id.CJTF_RED
        local name='CF_LITE_SHIP_'..id
        for _,offset in ipairs({0,5000,-5000,10000,-10000}) do
            local x,y=(blue and -65000 or 115000)+offset,-135000
            if land.getSurfaceType({x=x,y=y})==land.SurfaceType.WATER
                and source:isPointClearOfUnits({x=x,y=0,z=y},500) then
                local ok,g=pcall(coalition.addGroup,c,Group.Category.SHIP,{
                    name=name,visible=false,hidden=false,uncontrollable=false,x=x,y=y,
                    units={{name=name..'_1',type='TICONDEROG',x=x,y=y,heading=0,skill='High',speed=0}},
                    route={points={{x=x,y=y,alt=0,action='Turning Point',type='Turning Point',speed=0,
                        task={id='ComboTask',params={tasks={}}}}}}})
                if not ok or not exists(g) then return nil end
                local u=g:getUnit(1)
                if exists(u) then return u,name end
                pcall(function()g:destroy()end)
                return nil
            end
        end
    end
    local function spawnLauncher(side,source,id)
        -- Use the same DCS terrain/clearance helpers as Crossfire's garrisons.
        local p=UnitHandler.findClearPoint(source,8,50,100)
        if not p or not mist.isTerrainValid(p,{'LAND'}) then return nil end
        local q={x=p.x,y=land.getHeight(p),z=p.y}
        if not source:isPointClearOfUnits(q,50) then return nil end
        local name='CF_LITE_GAME_MISSILE_'..id
        local c=side==coalition.side.BLUE and country.id.CJTF_BLUE or country.id.CJTF_RED
        local ok,g=pcall(coalition.addGroup,c,Group.Category.GROUND,{
            name=name,task='Ground Nothing',visible=false,hidden=false,units={{name=name..'_1',type='Scud_B',x=p.x,y=p.y,heading=0,skill='High'}},
            route={points={{x=p.x,y=p.y,action='Off Road',type='Turning Point',speed=0}}}})
        if not ok or not exists(g) then return nil end
        local u=g:getUnit(1)
        if not exists(u) then pcall(function()g:destroy()end); return nil end
        return u,name
    end
    local function dispatch(op,u)
        local pt=targetPoint(zoneByName(op.target),op.side)
        if not pt or not exists(u) or u:getCoalition()~=op.side then return false end
        local g=u:getGroup()
        local ctrl=g and AS_TRACE.method("crossfire:24545 getController",g,"getController")
        if not ctrl then return false end
        local params={point=pt,radius=10,expendQty=1,expendQtyEnabled=true}
        if op.kind=='cruise' then params.weaponType=2097152 end
        op.group=g:getName()
        op.requestedAt=M.clock
        record(op,'task_queued')
        return AS_TRACE.method("crossfire:24552 pushTask",ctrl,"pushTask",{id='FireAtPoint',params=params})~=false
    end
    local function request(side,kind,target,source,manual,ship)
        local key=sideKey(side)
        if M.active[key] or (manual and M.clock<(M.manualDue or 0)) then return false end
        if not target or target.side~=utils.getEnemyCoalition(side) then return false end
        if not manual and not source then return false end
        if not manual and (source.side~=side or not source.ammo_depot_intact or (source.local_supplies or 0)<C.cost) then return false end
        local count=0
        for _,op in pairs(M.active) do count=count+math.max(1,#(op.weapons or {})) end
        if count>=C.maxTracked then return false end
        M.serial=M.serial+1
        local op={id=M.serial,side=side,kind=kind,target=target.name,source=source and source.name or 'Naval request',
            status='requested',mode='native',weapons={},requestedAt=M.clock}
        local u,groupName
        if not targetPoint(target,side) then return false end
        if manual then u=ship
        elseif kind=='cruise' then u,groupName=spawnShip(side,source,op.id)
        elseif kind=='ballistic' then u,groupName=spawnLauncher(side,source,op.id)
        else return false end
        op.temporaryGroup=groupName
        if not exists(u) or u:getCoalition()~=side then cleanup(op); return false end
        op.unit=u:getName()
        M.active[key]=op
        if manual then
            local ok,sent=pcall(dispatch,op,u)
            if not ok or not sent then finish(op,'launcher_unavailable'); return false end
        else
            -- Allow DCS to initialise the new controller before requesting a task.
            record(op,'launcher_preparing')
        end
        if not manual then source.local_supplies=source.local_supplies-C.cost; op.charged=C.cost end
        M.nextDue[key]=M.clock+math.random(C.intervalMin,C.intervalMax)
        if manual then M.manualDue=M.nextDue[key] end
        notice(side,'Crossfire: '..kind..' request accepted. Awaiting DCS launch.')
        return true
    end
    function M.requestNaval(target,unit,source)
        if not exists(unit) or M.blockedShip then return false end
        local side=unit:getCoalition()
        local cost=Config.supplies.tasking_costs.NAVAL_STRIKE
        if not source or source.side~=side or not source.ammo_depot_intact or (source.local_supplies or 0)<cost then return false end
        if not request(side,'cruise',target,source,true,unit) then return false end
        source.local_supplies=source.local_supplies-cost
        M.active[sideKey(side)].charged=cost
        return true
    end
    M.handler={}
    function M.handler:onEvent(e)
        if e.id~=world.event.S_EVENT_SHOT or not e.weapon or not e.initiator then return end
        local ok,name=pcall(function()return e.initiator:getName()end)
        if not ok then return end
        for _,op in pairs(M.active) do
            if op.group and (op.unit==name or (not op.temporaryGroup and
                exists(e.initiator) and e.initiator:getGroup() and e.initiator:getGroup():getName()==op.group)) then
                local descOk,desc=pcall(function()return e.weapon:getDesc()end)
                if descOk and desc and desc.category==Weapon.Category.MISSILE and
                    (op.kind~='cruise' or (Weapon.MissileCategory and desc.missileCategory==Weapon.MissileCategory.CRUISE)) then
                    op.weapons[#op.weapons+1]=e.weapon
                    if not op.launched then
                        op.launched=true
                        record(op,'launch_observed')
                        notice(op.side,'Crossfire: DCS '..op.kind..' launch confirmed.')
                        notice(utils.getEnemyCoalition(op.side),'Crossfire: hostile '..op.kind..' launch observed.')
                    end
                end
            end
        end
    end
    function M.tick(_,now)
        M.clock=M.clock+math.max(0,now-(M.lastTick or now)); M.lastTick=now
        for _,op in pairs(M.active) do
            if op.status=='launcher_preparing' then
                local ok,sent=pcall(dispatch,op,Unit.getByName(op.unit))
                if not ok or not sent then finish(op,'launcher_unavailable') end
            else
                local remaining={}
                for _,w in ipairs(op.weapons) do if exists(w) then remaining[#remaining+1]=w end end
                op.weapons=remaining
                if op.launched and #remaining==0 then
                    finish(op,'weapon_no_longer_tracked')
                elseif not op.launched then
                    local u=Unit.getByName(op.unit)
                    if not exists(u) then finish(op,'launcher_unavailable')
                    elseif M.clock-op.requestedAt>=C.fireTimeout then
                        -- Do not stack naval tasks if DCS never reports a launch. A late launch is possible.
                        if not op.temporaryGroup then M.blockedShip=true end
                        finish(op,'no_launch_confirmed')
                    end
                end
            end
        end
        for _,side in ipairs({coalition.side.BLUE,coalition.side.RED}) do
            local key=sideKey(side)
            if side == coalition.side.RED and not M.active[key] and M.clock>=(M.nextDue[key] or 0) then
                -- Alternate modes each successful automatic operation.
                local kind=(M.nextKind[key] or 'ballistic')
                local target=selectTarget(side,kind)
                local source=target and selectSource(side,target)
                if source and target and request(side,kind,target,source,false) then
                    M.nextKind[key]=kind=='ballistic' and 'cruise' or 'ballistic'
                else M.nextDue[key]=M.clock+C.retry; M.nextKind[key]=kind=='ballistic' and 'cruise' or 'ballistic' end
            end
        end
        return now+15
    end
    function M.snapshot()
        local a={}
        for _,op in pairs(M.active) do a[#a+1]={id=op.id,side=op.side,kind=op.kind,mode=op.mode,target=op.target,source=op.source,status=op.status,tracked=#op.weapons} end
        return {clock=M.clock,serial=M.serial,manualDue=M.manualDue,nextDue=M.nextDue,nextKind=M.nextKind,history=M.history,active=a}
    end
    function M.init(saved)
        M.nextKind={blue='ballistic',red='cruise'}
        if type(saved)=='table' then
            M.clock=tonumber(saved.clock) or 0; M.serial=tonumber(saved.serial) or 0; M.manualDue=tonumber(saved.manualDue) or 0
            if type(saved.history)=='table' then M.history=saved.history end
            if type(saved.nextDue)=='table' then M.nextDue=saved.nextDue end
            if type(saved.nextKind)=='table' then M.nextKind=saved.nextKind end
            for _,op in pairs(saved.active or {}) do record(op,'interrupted_by_restart') end
        end
        for _,key in ipairs({'blue','red'}) do M.nextDue[key]=math.max(M.clock+60,tonumber(M.nextDue[key]) or (M.clock+math.random(C.intervalMin,C.intervalMax))) end
        M.lastTick=timer.getTime()
        AS_TRACE.event("crossfire:24674",M.handler)
        AS_TRACE.schedule("crossfire:24675",function(arg,now)
            local ok,nextTime=pcall(M.tick,arg,now)
            if not ok then MissionLogger:error('Missile game system: '..tostring(nextTime)); return now+60 end
            return nextTime
        end,{},M.lastTick+15)
    end
end


