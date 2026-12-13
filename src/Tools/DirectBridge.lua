-- Direct bridge for standalone 031i.
do
 local A=Anti
 local root,session,nonce,lastBeat,beatAt,active=nil,nil,nil,nil,-100,false
 local slot,seq,nextFrame=0,0,0
 local read=AS_SHARED.read
 local function write(path,data)
  local ok,err=AS_SHARED.write(path,data);assert(ok,err)
 end
 local function start()
  root=lfs.writedir():gsub('[\\/]+$','')..'/AntistasiCommander031i/'
  for _,p in ipairs({root:sub(1,-2),root..'Orders'}) do
   if lfs.attributes(p,'mode')~='directory' then lfs.mkdir(p) end
   assert(lfs.attributes(p,'mode')=='directory','Missing directory '..p)
  end
  local t={}; for i=1,8 do t[i]=string.format('%04x',math.random(0,65535)) end
  local id=table.concat(t); if id==read(root..'session.txt',64) then id=id:sub(1,28)..string.format('%04x',(tonumber(id:sub(29),16)+1)%65536) end
  AS_TRACE.call('bridge write session',write,root..'session.txt',id);session=id;A.directSession=id;AS_TRACE.mark("MARK","bridge session",id)
  env.info('[AS31I] Direct bridge started '..root)
 end
 local function frame(now)
  local raw=AS_TRACE.call("bridge projection",A.commanderLive,session); assert(raw:sub(1,1)=='{' and raw:sub(-1)=='}','Bad projection')
  local catalog=''
  if A.ready then
   local ok,v=AS_TRACE.pcall("bridge market",A.commanderMarketJSON)
   if ok and type(v)=='string' and #v<8388608 and v:sub(1,1)=='{' then catalog=',"catalog":'..v end
  end
  raw=raw:sub(1,-2)..',"direct":31,"server":"'..(nonce or '')..'","active":'..tostring(active)..catalog..'}'
  seq=seq+1;AS_TRACE.call('bridge write frame slot='..slot..' serial='..seq,write,root..'state'..slot..'.frame',raw..'\nAS31|'..session..'|'..seq..'|'..#raw..'\n');slot=1-slot;nextFrame=now+2
 end
 local function tick(_,now)
  if MISSION_ENDED then return end
  assert(io and lfs,'Filesystem modules missing; launch Commander before DCS')
  if not session then start() end
  local beat=AS_TRACE.call('bridge read heartbeat',read,root..'online',128);local n=beat and beat:match('^([a-f0-9]+):%d+$')
  if not n or #n~=32 then active=false;nonce=nil;lastBeat=nil
  elseif n~=nonce then nonce=n;lastBeat=beat;beatAt=now;active=false
  elseif beat~=lastBeat then lastBeat=beat;beatAt=now;active=true end
  if now-beatAt>10 then active=false end
  A.directBridgeActive=active
  if now>=nextFrame then AS_TRACE.call("bridge frame",frame,now) end
  if active and A.ready and not A.startFailed then
   local count=0
   for name in lfs.dir(root..'Orders') do
    local id=name:match('^([a-f0-9]+)%.json$')
    if id and #id==32 and not A.state.orders[id] then
     local raw=read(root..'Orders/'..name,32768)
     if raw then
      local campaign=raw:match('"campaign"%s*:%s*"([a-f0-9]+)"');local server=raw:match('"server"%s*:%s*"([a-f0-9]+)"');local wire=raw:match('"wire"%s*:%s*"([a-zA-Z0-9=;]+)"')
      if campaign==session and server==nonce and wire and #wire<=16000 then
       local result=AS_TRACE.call("bridge order "..id,A.commanderOrder,session,id,wire)
       if result=='invalid' then A.state.orders[id]={id=id,sku='Invalid request',quantity=0,status='rejected',reason='Invalid wire',source='web'} end
       count=count+1;if count>=8 then break end
      end
     end
    end
   end
   if count>0 then AS_TRACE.call('bridge post-order frame',frame,now) end
  end
  return now+0.5
 end
 AS_TRACE.schedule("crossfire:27759",function(_,now) local ok,v=AS_TRACE.pcall("bridge tick",tick,nil,now);if not ok then env.warning('[AS31I] Bridge error '..tostring(v));return now+2 end;return v end,{},timer.getTime()+0.1)
end
