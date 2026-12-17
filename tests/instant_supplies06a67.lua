local f=assert(io.open("rebuild/lua/foundation.lua"));local src=f:read("*a");f:close()
local head=assert(src:match("(function StasiDebug.submit.-)%-%- Legacy diagnostic fixtures"))
StasiDebug={};debugSession=string.rep("a",32);debugSeen={};outcomes={};local reports=0
function debugAck(id,state)outcomes[id]=state end
function log(x)assert(x:find("state=complete",1,true));reports=reports+1 end
assert(load(head.."\nreturn 'invalid'\nend"))()
local id=string.rep("b",32)
assert(StasiDebug.submit(debugSession,id,"supplies","Supplies-100",1,"")=="queued")
assert(outcomes[id]=="complete" and reports==1)
assert(StasiDebug.submit(debugSession,id,"supplies","Supplies-100",1,"")=="duplicate")
assert(reports==1)
assert(StasiDebug.submit(debugSession,string.rep("c",32),"supplies","Supplies-10001",1,"")=="invalid")
print("Instant native receipt bypasses flight queue and rejects duplicate")
