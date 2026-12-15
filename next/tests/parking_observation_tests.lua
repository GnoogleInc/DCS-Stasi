-- Lua fixture. Run from the next directory with a Lua interpreter.
local M=dofile('native/parking_observation.lua')
local session=string.rep('a',32)
local function stand(id,kind,x,flag)
    return {Term_Index=id,Term_Type=kind,TO_AC=flag,vTerminalPos={x=x,y=2,z=-3}}
end
local a,b,c=stand(1,40,10),stand(2,72,20),stand(3,104,30)
local ignored=stand(4,104,40,true)
local function base(all,free)
    return {getParking=function(self,flag) if flag then return free else return all end end}
end
local checks=0
local function check(x) checks=checks+1;assert(x,'check '..checks) end
local lines=M.capture(base({c,b,a,ignored},{a,c,ignored}),session,1,131,100)
check(lines and #lines==2)
check(lines[1]:find('1:40:10:2:-3:1|2:72:20:2:-3:0|3:104:30:2:-3:1!',1,true)~=nil)
for _,line in ipairs(lines) do print('[STASI-06a30] '..line) end
check(not M.capture(base({a},{b}),session,2,131,100))
check(not M.capture(base({a,a},{}),session,2,131,100))
check(not M.capture(base({a},{stand(1,40,99)}),session,2,131,100))
check(not M.capture(base(nil,{}),session,2,131,100))
check(not M.capture(base({stand(1,40,0,'unknown')},{}),session,2,131,100))
check(not M.capture(base({stand(1,40,0/0)},{}),session,2,131,100))
check(not M.capture(base({},{}),'bad',2,131,100))
local empty=M.capture(base({},{}),session,2,131,100)
check(#empty==1 and empty[1]:match('end 0 00000001$'))
local many={};for i=1,512 do many[i]=stand(i,104,1000000) end
local full=M.capture(base(many,many),session,3,131,100)
check(full and #full>2 and #full<=49)
for _,line in ipairs(full) do print('[STASI-06a30] '..line) end
many[513]=stand(513,104,100)
check(not M.capture(base(many,{}),session,4,131,100))
print(checks..' Lua parking checks passed')
