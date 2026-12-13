-- Single client group fragment for CJTF Blue. Parking is assigned by DCS.
["plane"] = {group = {{
    groupId=1, name="Rayak AS-004 Flight", task="CAS", tasks={}, start_time=0,
    communication=true, frequency=124, modulation=0, radioSet=false,
    uncontrolled=false, hidden=false, lateActivation=false, visible=false,
    x=-130183.76, y=4225.82,
    route={points={{
        x=-130183.76, y=4225.82, alt=920, alt_type="BARO",
        action="From Parking Area", type="TakeOffParking", airdromeId=32,
        ETA=0, ETA_locked=true, speed=0, speed_locked=true,
        task={id="ComboTask",params={tasks={}}}
    }}},
    units={{
        unitId=1, name="Rayak AS-004", type="Su-25T", skill="Client",
        x=-130183.76, y=4225.82, alt=920, alt_type="BARO", speed=0,
        heading=0, psi=0, parking=13, onboard_num="004",
        callsign={1,1,1,name="Enfield11"},
        payload={pylons={},fuel=3790,flare=128,chaff=128,gun=0}
    }}
}}},
