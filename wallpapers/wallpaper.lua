-- Pine Wallpapers: looping 3D scenes for a big monitor, like the back wall of a casino.
--
--   wallpaper                  play every scene, changing every 90 seconds
--   wallpaper city             play only one scene (by name or number)
--   wallpaper --every 30       change scenes every 30 seconds
--   wallpaper --monitor monitor_3   pick a monitor (default: the biggest colour one)
--   wallpaper --no-names       don't show the scene's name when it changes
--   wallpaper list             list the scenes
--
-- Tap the monitor for the next scene. On the computer: Right or Space for the next,
-- Left for the one before, 1 to 6 to jump to one, Q to stop.
local scenes=require('scenes')
local bigtext=require('bigtext')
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
 function api:load(scene)
  current=scene
  state=scene.build(colors)
  objects={}
  for i,o in ipairs(state.objects) do objects[i]=frame:newObject(o.model,o.x,o.y,o.z) end
 end
 function api:draw(t0)
  local ww,hh=t.getSize()
  if ww~=w or hh~=h then w,h=ww,hh; frame:setSize(1,1,w,h) end
  look(current.step(state,t0))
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
-- opts: target, pine, clock(), only (scene index to stay on), every, names
function M.run(opts)
 local t=opts.target
 local view=M.new(t,opts.pine)
 local clock=opts.clock or function() return os.epoch('utc')/1000 end
 local saved=M.savePalette(t)
 local index=opts.only or opts.start or 1
 local every=opts.every or M.every
 local started
 local function show(i)
  index=(i-1)%#scenes.list+1
  local s=scenes.list[index]
  M.setPalette(t,saved,s.palette)
  view:load(s)
  started=clock()
 end
 local ok,err=pcall(function()
  show(index)
  local timer=os.startTimer(0)
  while true do
   local e,a=os.pullEvent()
   if e=='timer' and a==timer then
    local now=clock()
    if not opts.only and every>0 and now-started>=every then show(index+1); now=clock() end
    view:draw(now-started)
    if opts.names~=false and now-started<M.nameTime then M.title(t,scenes.list[index].name,colors.white) end
    timer=os.startTimer(.05)
   elseif e=='monitor_touch' or e=='mouse_click' then show(index+1)
   elseif e=='key' then
    if a==keys.q then return
    elseif a==keys.right or a==keys.space then show(index+1)
    elseif a==keys.left then show(index-1)
    end
   elseif e=='char' and tonumber(a) and scenes.list[tonumber(a)] then show(tonumber(a))
   end
  end
 end)
 M.setPalette(t,saved,nil)
 t.setBackgroundColor(colors.black); t.clear()
 if not ok then error(err,0) end
end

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

local function main(args)
 local opts={}
 local monitorName
 local i=1
 while i<=#args do
  local a=args[i]
  if a=='--every' then i=i+1; opts.every=tonumber(args[i]) or M.every
  elseif a=='--monitor' then i=i+1; monitorName=args[i]
  elseif a=='--no-names' then opts.names=false
  elseif a=='list' or a=='help' or a=='--help' then
   for n,s in ipairs(scenes.list) do print(n..'. '..s.id..'  '..s.name) end
   print('Usage: wallpaper [name] [--every SECONDS] [--no-names]')
   return
  else
   local _,n=scenes.find(a)
   if not n then printError('No scene called '..a..'. Type: wallpaper list'); return end
   opts.only=n
  end
  i=i+1
 end
 local mon=findMonitor(monitorName)
 if not mon then printError('Pine Wallpapers needs an Advanced Monitor.'); return end
 opts.target=mon
 opts.pine=require('vendor.Pine3D')
 print('Wallpapers are on the monitor. Tap it for the next scene.')
 print('Keys: Right/Space next, Left back, 1-'..#scenes.list..' pick, Q stop.')
 local ok,err=pcall(M.run,opts)
 if not ok and err~='Terminated' then printError(err) end
end

if ... ~= 'wallpaper' and shell then main({...}) end
return M
