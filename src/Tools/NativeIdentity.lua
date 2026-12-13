-- AS_NATIVE_IDENTITY_BEGIN
AS_NATIVE_IDENTITY = {}
function AS_NATIVE_IDENTITY.resolve(registry,name,id)
    if not name or id==nil then return nil end
    local obj=registry.getByName(name)
    if not obj or not obj:isExist() or obj:getID()~=id then return nil end
    return obj
end
-- AS_NATIVE_IDENTITY_END
