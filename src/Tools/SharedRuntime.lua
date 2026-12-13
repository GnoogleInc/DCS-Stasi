-- AS_SHARED_BEGIN
-- Common primitives. Do not retain native handles or conflate a lookup failure with a dead object.
AS_SHARED = {}
function AS_SHARED.exists(o) return o and o:isExist() end
function AS_SHARED.distanceSquared(a,b) return (a.x-b.x)^2+(a.z-b.z)^2 end
function AS_SHARED.hasAmmoDepot(z) return z and z.ammo_depot_intact==true or false end
-- DCS file methods may return no value on success. Verify writes against disk.
function AS_SHARED.read(path,limit)
    local f,err=io.open(path,'rb'); if not f then return nil,err end
    local ok,v=pcall(f.read,f,limit and (limit+1) or '*a')
    local closed,r,why=pcall(f.close,f)
    if ok and closed and not (not r and why) and type(v)=='string' and (not limit or #v<=limit) then return v end
    return nil,'read failed or too large'
end
function AS_SHARED.write(path,data)
    local f,err=io.open(path,'wb'); if not f then return false,err end
    local ok,v,e=pcall(f.write,f,data); local closed,r,why=pcall(f.close,f)
    if not ok or not closed or (not v and e) or (not r and why) then return false,tostring(e or why or v or r) end
    if AS_SHARED.read(path,#data)~=data then return false,'File readback mismatch: '..path end
    return true
end
-- AS_SHARED_END
