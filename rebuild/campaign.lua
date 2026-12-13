-- Pure state. The adapter owns DCS references. Request IDs survive snapshot replay.
local Campaign = {}

local function integer(n)
    return type(n) == "number" and n >= 0 and n < 2^53 and n == math.floor(n)
end

local function text(v)
    return type(v) == "string" and #v > 0 and #v <= 128
end

function Campaign.new(config)
    assert(text(config.hq) and integer(config.cash), "bad opening balance or HQ")
    local state = {schema=1, hq=config.hq, cash=config.cash, fleet={}, requests={}, revision=0}
    local types = {}
    for model, count in pairs(config.fleet) do
        assert(text(model) and integer(count) and count <= 1000, "invalid fleet")
        types[#types+1] = model
    end
    table.sort(types)
    local serial = 0
    for _, model in ipairs(types) do
        for i = 1, config.fleet[model] do
            serial = serial + 1
            local id = string.format("AS-%03d",serial)
            state.fleet[id] = {model=model, base=config.hq}
        end
    end
    return state
end

-- Only host-confirmed events may enter this reducer. No web or slot binding yet.
function Campaign.apply(s, event)
    if type(event) ~= "table" or not text(event.id) or not text(event.airframe)
        or not text(event.pilot) or not integer(event.expected)
        or (event.kind ~= "checkout" and event.kind ~= "return") then
        return nil, "invalid event"
    end
    local prior = s.requests[event.id]
    if prior then
        for _, key in ipairs({"pilot","airframe","kind","expected"}) do
            if prior[key] ~= event[key] then return nil, "request conflict" end
        end
        return prior.revision, "replay"
    end
    if event.expected ~= s.revision then return nil, "stale revision" end
    local frame = s.fleet[event.airframe]
    if not frame then return nil, "unknown airframe" end
    if event.kind == "checkout" then
        if frame.pilot then return nil, "already in use" end
        for _, other in pairs(s.fleet) do
            if other.pilot == event.pilot then return nil, "pilot already flying" end
        end
        frame.pilot = event.pilot
    else
        if frame.pilot ~= event.pilot then return nil, "wrong pilot" end
        frame.pilot = nil
    end
    s.revision = s.revision + 1
    s.requests[event.id] = {revision=s.revision, pilot=event.pilot, airframe=event.airframe,
        expected=event.expected, kind=event.kind}
    return s.revision, "accepted"
end

function Campaign.summary(s)
    local total, free = 0, 0
    for _, frame in pairs(s.fleet) do
        total = total + 1
        if not frame.pilot then free = free + 1 end
    end
    return string.format("HQ %s | $%d | fleet %d/%d available | revision %d",
        s.hq, s.cash, free, total, s.revision)
end
