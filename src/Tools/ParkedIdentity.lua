local function parkedIdentity(id)
    local serial=math.max(1,tonumber(string.match(id or '', '%d+$')) or 1)
    local names={'Enfield','Springfield','Uzi','Colt','Dodge','Ford','Chevy','Pontiac'}
    local call=math.floor((serial-1)/9)%#names+1
    local flight=(serial-1)%9+1
    return { [1]=call,[2]=flight,[3]=1,name=names[call]..flight..'1' }, string.format('%03d',(serial-1)%999+1)
end
