-- Pine Wallpapers: looping 3D scenes for a big monitor, like the back wall of a casino.
--
--   wallpaper                  play every scene in a random order, changing every 90 s
--   wallpaper disco            disco mode on every colour monitor: colours turn and pulse
--                              to a beat, all the walls change scene together
--   wallpaper city             play only one scene (by name or number)
--   wallpaper --every 30       change scenes every 30 seconds
--   wallpaper --in-order       play the scenes in order instead of shuffled
--   wallpaper --plain          keep each scene's own colours and layout (no random looks)
--   wallpaper --monitor monitor_3,monitor_4   pick the monitors (default: the biggest
--                              colour one, or every colour one in disco mode)
--   wallpaper --chunky         bigger pixels (text scale 1): about 4 times less drawing
--   wallpaper --bpm 128        disco beat speed (60 to 150 a minute)
--   wallpaper --sync           pick scenes from the clock, so two computers stay in step
--   wallpaper --wall 2         with --sync: this computer's first monitor is wall 2
--   wallpaper --no-names       don't show the scene's name when it changes
--   wallpaper list             list the scenes
--
-- Tap a monitor for the next scene. On the computer: Right or Space for the next,
-- Left for the one before, 1 to 9 (0 for 10) to jump to one, Q to stop.
local scenes=require('scenes')
local bigtext=require('bigtext')
local disco=require('disco')
local M={}
M.every=90
M.nameTime=4

---------------------------------------------------------------- big title
-- The scene's name in big block letters: each pixel of the 3 x 5 font becomes a block
-- of screen cells, as big as fits (up to a quarter of the screen tall).
function M.titleScale(text,w,h)
 local cols=#text*4-1
 local s=math.floor((w-4)/cols)
 s=math.min(s,math.floor(h/4/5))
 return math.max(1,s)
end
function M.title(t,text,fg)
 local w,h=t.getSize()
 text=text:upper()
 local s=M.titleScale(text,w,h)
 local cols=(#text*4-1)*s
 if cols>w then bigtext.draw(t,1,h-2,text,fg,colors.black); return end
 local x0=math.floor((w-cols)/2)+1
 local y0=h-5*s-math.max(1,s)
 -- A black band behind the letters keeps them readable over any scene.
 t.setBackgroundColor(colors.black)
 for y=y0-s,y0+5*s+math.floor(s/2) do
  if y>=1 and y<=h then t.setCursorPos(math.max(1,x0-2*s),y); t.write(string.rep(' ',math.min(w,cols+4*s))) end
 end
 t.setBackgroundColor(fg)
 for i=1,#text do
  local g=bigtext.glyphs[text:sub(i,i)]
  if g then
   for py=1,5 do for px=1,3 do
    if g[py]:sub(px,px)=='#' then
     local x=x0+((i-1)*4+px-1)*s
     for dy=0,s-1 do t.setCursorPos(x,y0+(py-1)*s+dy); t.write(string.rep(' ',s)) end
    end
   end end
  end
 end
end

---------------------------------------------------------------- palette
local NAMES={'white','orange','magenta','lightBlue','yellow','lime','pink','gray','lightGray','cyan','purple','blue','brown','green','red','black'}
function M.savePalette(t)
 local saved={}
 if not t.getPaletteColor then return saved end
 for _,n in ipairs(NAMES) do saved[n]={t.getPaletteColor(colors[n])} end
 return saved
end
function M.setPalette(t,saved,overrides)
 if not t.setPaletteColor then return end
 for _,n in ipairs(NAMES) do
  local hex=overrides and overrides[n]
  if hex then t.setPaletteColor(colors[n],hex)
  elseif saved[n] then t.setPaletteColor(colors[n],table.unpack(saved[n])) end
 end
end

---------------------------------------------------------------- view
function M.new(t,pine)
 local api={}
 local w,h=t.getSize()
 local old=term.redirect(t)
 local frame=pine.newFrame(1,1,w,h)
 term.redirect(old)
 frame:setBackgroundColor(colors.black); frame:setFoV(70)
 local state,objects,current
 local function look(eye,target)
  local dx,dz=target[1]-eye[1],target[3]-eye[3]
  frame:setCamera({x=eye[1],y=eye[2],z=eye[3],rotX=-90,rotY=math.deg(math.atan2(dz,dx)),
   rotZ=math.deg(math.atan2(target[2]-eye[2],math.sqrt(dx*dx+dz*dz)))})
 end
 function api:load(scene,variant)
  current=scene
  state=scene.build(colors,variant)
  objects={}
  for i,o in ipairs(state.objects) do objects[i]=frame:newObject(o.model,o.x,o.y,o.z) end
 end
 function api:draw(t0,fx)
  local ww,hh=t.getSize()
  if ww~=w or hh~=h then w,h=ww,hh; frame:setSize(1,1,w,h) end
  look(current.step(state,t0,fx))
  local list={}
  for i,o in ipairs(state.objects) do
   if not o.hidden then
    local p=objects[i]; p:setPos(o.x,o.y,o.z); p:setRot(o.rx,o.ry,o.rz)
    list[#list+1]=p
   end
  end
  local previous=term.redirect(t)
  frame:drawObjects(list); frame:drawBuffer()
  term.redirect(previous)
 end
 return api
end

---------------------------------------------------------------- program
-- opts:
--   target or targets   one monitor, or a list of them (each is one wall)
--   pine, clock()       Pine3D, and a clock in seconds (default: real time)
--   only                scene number to stay on
--   every               seconds between changes (0 = never)
--   names               false: never show the scene name
--   inOrder             play in order instead of shuffled
--   plain               keep each scene's own colours and layout
--   disco, bpm          turn and pulse the colours to a beat
--   sync, wall          pick scenes from the clock; number of this computer's first wall
--   seed                fixes the shuffle (tests)
function M.run(opts)
 local clock=opts.clock or function() return os.epoch('utc')/1000 end
 local every=opts.every or M.every
 local bpm=disco.clampBpm(opts.bpm)
 local sync=opts.sync and every>0
 local walls={}
 for i,t in ipairs(opts.targets or {opts.target}) do
  walls[i]={t=t,view=M.new(t,opts.pine),saved=M.savePalette(t),k=(opts.wall or 1)+i-1}
 end
 local seed=opts.seed or (sync and 1977 or math.floor(clock()*1000)%2147483647)
 local pick=disco.picker(#scenes.list,sync and 3 or #walls,seed,opts.inOrder)
 local slot,started,base,skip=0,clock(),nil,0
 local turn=0
 local chosen
 local function show(newSlot,at)
  slot=newSlot; started=at or clock()
  for _,wl in ipairs(walls) do
   wl.index=chosen or opts.only or pick(slot,wl.k)
   wl.scene=scenes.list[wl.index]
   wl.variant=not opts.plain and disco.variant(seed,slot,wl.k) or nil
   wl.palette=wl.variant and disco.palette(wl.scene.palette,wl.variant.hue,1) or wl.scene.palette
   M.setPalette(wl.t,wl.saved,wl.palette)
   wl.view:load(wl.scene,wl.variant)
   wl.fresh=true
  end
 end
 local function advance(d)
  chosen=nil
  if sync then skip=skip+d end
  show(slot+d)
 end
 local ok,err=pcall(function()
  if sync then
   local now=clock(); base=math.floor(now/every); show(base,base*every)
  else show(0) end
  local timer=os.startTimer(0)
  while true do
   local e,a=os.pullEvent()
   if e=='timer' and a==timer then
    local now=clock()
    if not opts.only and every>0 then
     if sync then
      local b=math.floor(now/every)
      if b~=base then base=b; chosen=nil; show(b+skip,b*every) end
     elseif now-started>=every then chosen=nil; show(slot+1,now) end
    end
    now=clock()
    local fx={beat=disco.beat(now,bpm)}
    local hue=opts.disco and disco.discoHue(fx.beat,now)
    local bright=opts.disco and disco.brightness(fx.beat)
    -- Colours change on every wall every tick (cheap), but only one wall is redrawn per
    -- tick (the slow part), taking turns. So with two walls the beat still pulses
    -- smoothly while each picture moves at half speed.
    turn=turn%#walls+1
    for i,wl in ipairs(walls) do
     if opts.disco then M.setPalette(wl.t,wl.saved,disco.palette(wl.palette,hue,bright)) end
     if i==turn or wl.fresh then
      wl.fresh=nil
      local v=wl.variant
      local st=now-started
      wl.view:draw(v and st*v.speed+v.offset or st,fx)
      if opts.names~=false and st<M.nameTime then M.title(wl.t,wl.scene.name,colors.white) end
     end
    end
    timer=os.startTimer(.05)
   elseif e=='monitor_touch' or e=='mouse_click' then advance(1)
   elseif e=='key' then
    if a==keys.q then return
    elseif a==keys.right or a==keys.space then advance(1)
    elseif a==keys.left then advance(-1)
    end
   elseif e=='char' and tonumber(a) then
    local n=tonumber(a); if n==0 then n=10 end
    if scenes.list[n] then chosen=n; show(slot,clock()) end
   end
  end
 end)
 for _,wl in ipairs(walls) do
  M.setPalette(wl.t,wl.saved,nil)
  wl.t.setBackgroundColor(colors.black); wl.t.clear()
 end
 if not ok then error(err,0) end
end

-- Colour monitors, biggest first. names: "a,b" picks them. all: every colour monitor
-- (up to 4), otherwise just the biggest.
function M.findMonitors(names,all,scale)
 local list={}
 local function use(n)
  local m=peripheral.wrap(n)
  if m and m.isColor and m.isColor() then m.setTextScale(scale); local w,h=m.getSize(); list[#list+1]={m=m,n=n,area=w*h} end
 end
 if names then for n in names:gmatch('[^,%s]+') do use(n) end
 else
  for _,n in ipairs(peripheral.getNames()) do if peripheral.hasType(n,'monitor') then use(n) end end
  table.sort(list,function(a,b) if a.area~=b.area then return a.area>b.area end return a.n<b.n end)
  while #list>(all and 4 or 1) do table.remove(list) end
 end
 local out={}
 for i,x in ipairs(list) do out[i]=x.m end
 return out
end

local function main(args)
 local opts={}
 local monitorNames,scale
 local i=1
 while i<=#args do
  local a=args[i]
  if a=='--every' then i=i+1; opts.every=tonumber(args[i]) or M.every
  elseif a=='--monitor' or a=='--monitors' then i=i+1; monitorNames=args[i]
  elseif a=='--no-names' then opts.names=false
  elseif a=='--in-order' then opts.inOrder=true
  elseif a=='--plain' then opts.plain=true
  elseif a=='--chunky' then scale=1
  elseif a=='--sync' then opts.sync=true
  elseif a=='--wall' then i=i+1; opts.wall=math.max(1,math.floor(tonumber(args[i]) or 1))
  elseif a=='--bpm' then i=i+1; opts.bpm=tonumber(args[i])
  elseif a=='disco' or a=='--disco' then opts.disco=true
  elseif a=='list' or a=='help' or a=='--help' then
   for n,s in ipairs(scenes.list) do print(n..'. '..s.id..'  '..s.name) end
   print('Usage: wallpaper [disco] [name] [--every SECONDS] [--chunky] [--sync] [--no-names]')
   return
  else
   local _,n=scenes.find(a)
   if not n then printError('No scene called '..a..'. Type: wallpaper list'); return end
   opts.only=n
  end
  i=i+1
 end
 local mons=M.findMonitors(monitorNames,opts.disco,scale or .5)
 if #mons==0 then printError('Pine Wallpapers needs an Advanced Monitor.'); return end
 opts.targets=mons
 opts.pine=require('vendor.Pine3D')
 print(('Wallpapers are on %d monitor%s%s.'):format(#mons,#mons>1 and 's' or '',opts.disco and ', disco mode' or ''))
 print('Tap a monitor for the next scene.')
 print('Keys: Right/Space next, Left back, 1-9 and 0 pick, Q stop.')
 local ok,err=pcall(M.run,opts)
 if not ok and err~='Terminated' then printError(err) end
end

if ... ~= 'wallpaper' and shell then main({...}) end
return M
