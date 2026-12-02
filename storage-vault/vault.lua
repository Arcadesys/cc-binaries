-- Storage Vault: a 3D show of your Refined Storage network on a monitor.
--
--   vault          read the RS Bridge next to this computer (or on a wired modem)
--   vault demo     pretend storage that changes, to try it without a network
--   vault --monitor monitor_3   pick a monitor (default: the biggest colour one)
--
-- Tap the monitor for the next camera shot. Press Q on the computer to stop.
-- Needs an Advanced Monitor and Advanced Peripherals' RS Bridge (an ME Bridge works
-- too). Only documented bridge methods are called: getItems or listItems, isOnline,
-- getUsedItemStorage and getTotalItemStorage (getMaxItemStorage on AP 0.8, as in ATM10).
local scene=require('scene')
local bigtext=require('bigtext')
local M={}
M.scanEvery=5
M.BRIDGES={'rs_bridge','rsBridge','me_bridge','meBridge'}

---------------------------------------------------------------- reading
local function call(p,name,...)
 if type(p[name])~='function' then return nil end
 local ok,a=pcall(p[name],...)
 if ok then return a end
end
local function number(v) if type(v)=='number' and v==v then return v end end
-- Why a bridge that answers says it is offline. On Advanced Peripherals 0.8
-- (ATM10) isOnline is only "the bridge's network has stored energy", so:
--   'link'  the network has no energy capacity at all: the bridge isn't
--           touching the Refined Storage cables (or the controller).
--   'power' there is a controller but it has no power.
function M.offlineWhy(bridge)
 local cap=number(call(bridge,'getEnergyCapacity'))
 if cap==0 then return 'link' end
 if cap and cap>0 then return 'power' end
 return nil
end
-- One reading of the bridge: items (biggest first), total, fill, online.
function M.read(bridge)
 local s={items={},total=0,online=true}
 local saysOffline=call(bridge,'isOnline')==false
 local items=call(bridge,'getItems',{})
 if type(items)~='table' then items=call(bridge,'getItems') end
 if type(items)~='table' then items=call(bridge,'listItems') end
 local by={}
 for _,it in ipairs(type(items)=='table' and items or {}) do
  local count=number(it.count) or number(it.amount) or 0
  local id=tostring(it.name or '?')
  if by[id] then by[id].count=by[id].count+count
  else by[id]={name=id,label=it.displayName,count=count}; s.items[#s.items+1]=by[id] end
  s.total=s.total+count
 end
 table.sort(s.items,function(a,b) if a.count~=b.count then return a.count>b.count end return a.name<b.name end)
 -- A bridge that lists items can see the storage, whatever isOnline says.
 if saysOffline and #s.items==0 then s.online=false; s.why=M.offlineWhy(bridge) end
 -- Advanced Peripherals 0.8 (ATM10) calls the total getMaxItemStorage.
 local used=number(call(bridge,'getUsedItemStorage'))
 local cap=number(call(bridge,'getTotalItemStorage')) or number(call(bridge,'getMaxItemStorage'))
 if used and cap and cap>0 then s.fill=math.max(0,math.min(1,used/cap)) end
 return s
end
-- Mark each item with how much it changed since the last reading.
function M.compare(s,previous)
 local before={}
 for _,it in ipairs(previous and previous.items or {}) do before[it.name]=it.count end
 for _,it in ipairs(s.items) do it.change=previous and (it.count-(before[it.name] or 0)) or 0 end
 return s
end
-- Pretend storage for `vault demo` and for screenshots.
function M.demo(random)
 random=random or math.random
 local items={
  {name='minecraft:cobblestone',label='Cobblestone',count=412870},{name='minecraft:iron_ingot',label='Iron Ingot',count=18342},
  {name='minecraft:diamond',label='Diamond',count=964},{name='minecraft:oak_log',label='Oak Log',count=7311},
  {name='minecraft:redstone',label='Redstone Dust',count=55120},{name='mekanism:ingot_refined_obsidian',label='Refined Obsidian Ingot',count=212},
  {name='minecraft:gold_ingot',label='Gold Ingot',count=3020},{name='minecraft:emerald',label='Emerald',count=48},
  {name='minecraft:coal',label='Coal',count=24116},{name='minecraft:lapis_lazuli',label='Lapis Lazuli',count=6650},
 }
 local api={}
 function api.isOnline() return true end
 function api.getItems()
  -- A few items go up or down each scan, like a working base.
  for _=1,3 do
   local it=items[random(1,#items)]
   it.count=math.max(1,it.count+random(-math.floor(it.count/8),math.floor(it.count/5)+40))
  end
  local copy={}; for i,it in ipairs(items) do copy[i]={name=it.name,displayName=it.label,count=it.count} end
  return copy
 end
 function api.getUsedItemStorage() local n=0; for _,it in ipairs(items) do n=n+it.count end return n end
 function api.getTotalItemStorage() return 1048576 end
 return api
end

---------------------------------------------------------------- drawing
-- Characters the big font lacks become spaces.
local function clean(text)
 return (tostring(text):upper():gsub('.',function(ch) return bigtext.glyphs[ch] and ch or ' ' end))
end
local function bar(t,y,text,fg,bg)
 local w=t.getSize()
 t.setCursorPos(1,y); t.setTextColor(fg); t.setBackgroundColor(bg)
 t.write((text..string.rep(' ',w)):sub(1,w))
end
-- A caption line: big letters when they fit, else plain text on the upper row.
local function caption(t,y,text,fg)
 local w=t.getSize()
 bar(t,y,'',fg,colors.black); bar(t,y+1,'',fg,colors.black)
 text=clean(text)
 local width=bigtext.width(text)
 if width and width<=w-2 then bigtext.draw(t,math.floor((w-width)/2)+1,y,text,fg,colors.black)
 else
  local short=text:sub(1,w-2)
  t.setCursorPos(math.floor((w-#short)/2)+1,y); t.setTextColor(fg); t.setBackgroundColor(colors.black); t.write(short)
 end
end
-- Rows: title, the 3D view, two big caption lines, a hint line.
function M.layout(w,h) return {sceneTop=2,sceneH=math.max(3,h-6),cap1=h-4,cap2=h-2,hint=h} end

function M.new(t,pine)
 local api={}
 local w,h=t.getSize()
 local L=M.layout(w,h)
 local old=term.redirect(t)
 local frame=pine.newFrame(1,L.sceneTop,w,L.sceneH)
 term.redirect(old)
 frame:setBackgroundColor(colors.black); frame:setFoV(60)
 local built,objects,cubes={},{},{}
 local floor,drive,light
 local function look(eye,target)
  local dx,dz=target[1]-eye[1],target[3]-eye[3]
  frame:setCamera({x=eye[1],y=eye[2],z=eye[3],rotX=-90,rotY=math.deg(math.atan2(dz,dx)),
   rotZ=math.deg(math.atan2(target[2]-eye[2],math.sqrt(dx*dx+dz*dz)))})
 end
 -- New models for a reading.
 function api:load(s)
  built=scene.build(s,colors)
  floor=frame:newObject(built.floor,0,0,0)
  drive=frame:newObject(built.drive,0,0,0)
  objects={}
  for k,tw in ipairs(built.towers) do objects[k]=frame:newObject(tw.model,tw.x,0,tw.z) end
 end
 function api:spots() return built.spots or {} end
 function api:draw(v)
  local ww,hh=t.getSize()
  if ww~=w or hh~=h then w,h=ww,hh; L=M.layout(w,h); frame:setSize(1,L.sceneTop,w,L.sceneH) end
  look(scene.camera(v.shot,v.t,built.spots or {}))
  local list={floor,drive}
  for _,o in ipairs(objects) do list[#list+1]=o end
  if v.shot.kind=='item' then
   local spot=scene.find(built.spots,v.shot.name)
   if spot then light=light or frame:newObject(built.spotlight,0,0,0); light:setModel(built.spotlight); light:setPos(spot.x,0,spot.z); list[#list+1]=light end
  end
  local n=0
  for _,f in ipairs(v.flights or {}) do
   local p=scene.flightPos(f,v.now)
   if p then
    n=n+1
    local c=colors[f.color] or colors.white
    if not cubes[n] then cubes[n]=frame:newObject(built.cube,0,0,0) end
    -- One small cube model per colour, made on first use.
    built.cubes=built.cubes or {}
    if not built.cubes[c] then local m={}; scene.box(m,-.18,-.18,-.18,.36,.36,.36,c,colors.white); scene.glow(m,1,colors.white); built.cubes[c]=m end
    cubes[n]:setModel(built.cubes[c]); cubes[n]:setPos(p[1],p[2],p[3])
    list[#list+1]=cubes[n]
   end
  end
  local previous=term.redirect(t)
  frame:drawObjects(list); frame:drawBuffer()
  term.redirect(previous)
  local right=v.fill and ('%d%% FULL '):format(math.floor(v.fill*100+.5)) or ''
  -- Terminal-green title on black, like a 90s hacker's screen.
  bar(t,1,' > STORAGE VAULT'..(v.demo and ' (DEMO)' or ''),colors.lime,colors.black)
  t.setCursorPos(math.max(1,w-#right+1),1); t.setTextColor(colors.white); t.setBackgroundColor(colors.black); t.write(right)
  bar(t,L.cap1-1,'',colors.white,colors.black)
  local a,b=scene.caption(v.shot,v.state)
  caption(t,L.cap1,a,colors.white)
  caption(t,L.cap2,b,colors.yellow)
  -- Programs that show the vault as one of their pages can put their own hint here.
  bar(t,L.hint,v.hint or (' SHOT %d OF %d   TAP FOR THE NEXT ONE'):format(v.shotIndex,v.shotCount),colors.white,colors.gray)
 end
 return api
end

---------------------------------------------------------------- program
local function findMonitor(name)
 if name then return peripheral.wrap(name) end
 local best,area
 for _,n in ipairs(peripheral.getNames()) do
  if peripheral.hasType(n,'monitor') then
   local m=peripheral.wrap(n)
   if m.isColor() then m.setTextScale(.5); local w,h=m.getSize(); if not area or w*h>area then best,area=m,w*h end end
  end
 end
 return best
end
-- Is this peripheral an RS (or ME) Bridge? Advanced Peripherals has spelled
-- the type rs_bridge and rsBridge; anything named "...bridge" that can list
-- items counts too.
function M.isBridge(types,canList)
 for _,t in ipairs(types) do
  if type(t)=='string' then
   for _,k in ipairs(M.BRIDGES) do if t==k then return true end end
   if canList and t:lower():find('bridge',1,true) then return true end
  end
 end
 return false
end
-- Every bridge on any side or wired modem; the one that sees the most items
-- wins, so a stray unconnected bridge can't hide a working one.
function M.findBridge(P)
 P=P or peripheral
 local best,bestScore
 for _,n in ipairs(P.getNames()) do
  local types={P.getType(n)}
  local b=P.wrap(n)
  if b and M.isBridge(types,type(b.getItems)=='function' or type(b.listItems)=='function') then
   local r=M.read(b)
   local score=(r.online and 1e15 or 0)+r.total
   if not bestScore or score>bestScore then best,bestScore=b,score end
  end
 end
 return best
end
local findBridge=M.findBridge

-- opts: target, source (bridge-like), pine, clock(), demo
function M.run(opts)
 local t=opts.target
 local view=M.new(t,opts.pine)
 local clock=opts.clock or function() return os.epoch('utc')/1000 end
 local state=M.compare(M.read(opts.source),nil)
 view:load(state)
 local shots=scene.shots(state); local shot,started=1,clock()
 local flights={}
 local nextScan=clock()+M.scanEvery
 local timer=os.startTimer(0)
 while true do
  local e,a=os.pullEvent()
  if e=='timer' and a==timer then
   local now=clock()
   if now>=nextScan then
    nextScan=now+M.scanEvery
    state=M.compare(M.read(opts.source),state)
    view:load(state)
    for _,f in ipairs(scene.flights(view:spots(),state.items,now,M.scanEvery)) do flights[#flights+1]=f end
    -- Drop cubes that have landed.
    for i=#flights,1,-1 do if now>flights[i].t0+flights[i].dur then table.remove(flights,i) end end
   end
   if now-started>=scene.shotTime then
    shot=shot+1
    if shot>#shots then shots=scene.shots(state); shot=1 end
    started=now
   end
   view:draw({shot=shots[shot],t=now-started,now=now,state=state,fill=state.fill,flights=flights,
    shotIndex=shot,shotCount=#shots,demo=opts.demo})
   timer=os.startTimer(.1)
  elseif e=='monitor_touch' or e=='mouse_click' then
   shot=shot%#shots+1; started=clock()
  elseif e=='key' and (a==keys.q) then return
  end
 end
end

local function main(args)
 local demo,monitorName=false,nil
 local i=1
 while i<=#args do
  if args[i]=='demo' then demo=true elseif args[i]=='--monitor' then i=i+1; monitorName=args[i] end
  i=i+1
 end
 local mon=findMonitor(monitorName)
 if not mon then printError('Storage Vault needs an Advanced Monitor.'); return end
 local source=demo and M.demo() or findBridge()
 if not source then
  printError('No RS Bridge found. Put one next to this computer or on a wired modem.')
  print('To try it without one, run: vault demo')
  return
 end
 local pine=require('vendor.Pine3D')
 print('Storage Vault is on the monitor. Tap it for the next shot. Press Q to stop.')
 local ok,err=pcall(M.run,{target=mon,source=source,pine=pine,demo=demo})
 mon.setBackgroundColor(colors.black); mon.clear()
 if not ok and err~='Terminated' then printError(err) end
end

if ... ~= 'vault' and shell then main({...}) end
return M
