-- Pine Arcade's way out of every game: a small X in the top-right corner of the game's
-- screen that no game can draw over, with Ctrl+T (held) as the keyboard fallback.
-- M.run(start, opts) runs start() (the game) under that guard:
--  * The game draws through stand-ins for the computer's screen and for every monitor it
--    wraps (peripheral.wrap / find hand it the stand-in). Each stand-in puts the X back
--    after any draw that could cover it, and re-picks the X's colours when the game
--    changes the palette, so it stays the lightest box with the darkest X.
--  * A tap or click on the X, or Ctrl+T, asks the game to stop: its next event wait raises
--    an error, so its own cleanup runs. A game that still keeps going is dropped.
--    Only the game's own coroutines see that error. Everything else on the computer that
--    waits for events (rednet.run beside the shell, multishell) shares os.pullEventRaw, and
--    an error there shuts the whole computer down.
--  * Afterwards the screen, palettes, monitor text scales and speakers are put back.
-- The game never receives the tap, click or terminate that asked it to leave.
-- With opts.idle (seconds), a game nobody touches is left too (attract mode uses this):
-- for the last M.WARN seconds a bar along the bottom counts down, and the tap that keeps
-- the game going is not passed to it.
local M={}
M.WARN=15
M.INPUT={key=true,char=true,mouse_click=true,mouse_drag=true,mouse_scroll=true,monitor_touch=true,paste=true,redstone=true}
M.EXIT='Pine Arcade: left the game'
M.TRIES=10
local HEX='0123456789abcdef'
local function blitColor(c)
 local i=0; while c>1 do c=c/2; i=i+1 end
 return HEX:sub(i+1,i+1)
end
-- The X: 3 x 1 cells, 5 x 3 on big screens.
function M.box(w,h)
 local bw,bh=3,1
 if w>=60 and h>=24 then bw,bh=5,3 end
 return {x1=w-bw+1,x2=w,y1=1,y2=bh}
end
-- Touches count one cell beyond the drawn box (left and below), so it is easy to hit.
function M.hit(w,h,x,y)
 local b=M.box(w,h)
 return x>=b.x1-1 and y<=b.y2+1
end
-- Lightest and darkest colours in the screen's current palette.
function M.contrast(t)
 local light,dark=colors.white,colors.black
 if not t.getPaletteColor then return light,dark end
 local hi,lo=-1,2
 for i=0,15 do
  local r,g,b=t.getPaletteColor(2^i)
  local l=.2126*r+.7152*g+.0722*b
  if l>hi then hi,light=l,2^i end
  if l<lo then lo,dark=l,2^i end
 end
 return light,dark
end
-- Draw the X, leaving the cursor and colours as they were.
function M.stamp(t,light,dark)
 if not light then light,dark=M.contrast(t) end
 local w,h=t.getSize()
 local b=M.box(w,h)
 local cx,cy=t.getCursorPos()
 local fg,bg=t.getTextColor(),t.getBackgroundColor()
 local bw=b.x2-b.x1+1
 local mid=math.floor((b.y1+b.y2)/2)
 local half=math.floor(bw/2)
 local f,k=blitColor(dark):rep(bw),blitColor(light):rep(bw)
 for y=b.y1,b.y2 do
  local s=y==mid and (' '):rep(half)..'X'..(' '):rep(bw-half-1) or (' '):rep(bw)
  t.setCursorPos(b.x1,y); t.blit(s,f,k)
 end
 t.setCursorPos(cx,cy); t.setTextColor(fg); t.setBackgroundColor(bg)
end
-- A stand-in for screen t that keeps the X on top.
function M.guarded(t)
 local p={}
 for k,v in pairs(t) do p[k]=v end
 local light,dark=M.contrast(t)
 local function stamp() M.stamp(t,light,dark) end
 local function always(fn)
  return function(...) local r=table.pack(fn(...)); stamp(); return table.unpack(r,1,r.n) end
 end
 local function nearTop(fn)
  return function(...)
   local _,y=t.getCursorPos()
   local r=table.pack(fn(...))
   if y<=3 then stamp() end
   return table.unpack(r,1,r.n)
  end
 end
 for _,k in ipairs({'write','blit','clearLine'}) do if t[k] then p[k]=nearTop(t[k]) end end
 for _,k in ipairs({'clear','scroll','setTextScale'}) do if t[k] then p[k]=always(t[k]) end end
 for _,k in ipairs({'setPaletteColor','setPaletteColour'}) do
  if t[k] then p[k]=function(...) t[k](...); light,dark=M.contrast(t); stamp() end end
 end
 stamp()
 local mt=getmetatable(t)
 if type(mt)=='table' then setmetatable(p,mt) end
 return p
end
local function savePalette(t)
 if not t.getPaletteColor then return function() end end
 local p={}
 for i=0,15 do p[i]={t.getPaletteColor(2^i)} end
 return function() for i=0,15 do t.setPaletteColor(2^i,table.unpack(p[i])) end end
end
local function isMonitor(name)
 if peripheral.hasType then return peripheral.hasType(name,'monitor') end
 return peripheral.getType(name)=='monitor'
end
-- The computer's own screen while the game is on a monitor.
local function guide(t,title)
 local w,h=t.getSize()
 t.setBackgroundColor(colors.black); t.clear()
 local function line(y,text,fg,bg)
  if y<1 or y>h then return end
  t.setCursorPos(1,y); t.setBackgroundColor(bg or colors.black); t.setTextColor(fg or colors.white)
  local pad=math.max(0,math.floor((w-#text)/2))
  t.write(((' '):rep(pad)..text..(' '):rep(w)):sub(1,w))
 end
 local y=math.max(2,math.floor(h/2)-3)
 line(y,'PLAYING '..(title or 'A GAME'):upper())
 line(y+1,'ON THE MONITOR')
 line(y+3,'',colors.black,colors.yellow)
 line(y+4,'TO LEAVE: TAP THE X',colors.black,colors.yellow)
 line(y+5,'',colors.black,colors.yellow)
 line(y+7,'THE X IS IN THE TOP RIGHT CORNER')
 line(y+8,'OR HOLD CTRL+T')
end
-- The idle countdown bar on screen t.
function M.warn(t,seconds)
 local light,dark=M.contrast(t)
 local w,h=t.getSize()
 local text=('STILL PLAYING? TAP THE SCREEN  %d'):format(math.max(0,math.ceil(seconds)))
 if #text>w then text=('TAP TO KEEP PLAYING %d'):format(math.max(0,math.ceil(seconds))):sub(1,w) end
 local pad=math.floor((w-#text)/2)
 t.setCursorPos(1,h); t.setBackgroundColor(light); t.setTextColor(dark)
 t.write(((' '):rep(pad)..text..(' '):rep(w)):sub(1,w))
end
-- opts: title, monitor (true when the game is expected on a monitor: the computer's
-- screen then explains how to leave), idle (seconds without input before the game is
-- left), clock() (seconds). Returns 'left' when the player left, 'idle' when nobody played
-- for opts.idle seconds, otherwise what start() returned.
function M.run(start,opts)
 opts=opts or {}
 local home=term.current()
 local screens={}
 local monitors={}
 local function watch(real,name)
  local s={real=real,name=name,palette=savePalette(real)}
  if real.getTextScale then local ok,v=pcall(real.getTextScale); if ok then s.scale=v end end
  if name==nil and opts.monitor then guide(real,opts.title) end
  s.proxy=M.guarded(real)
  screens[#screens+1]=s
  return s
 end
 local terminal=watch(home)
 local pull,wrap,find=os.pullEventRaw,peripheral.wrap,peripheral.find
 local leaving=false
 local idled=false
 -- True only while the game (or a coroutine it started) is running.
 local inGame=false
 local function restore()
  os.pullEventRaw,peripheral.wrap,peripheral.find=pull,wrap,find
 end
 os.pullEventRaw=function(filter)
  local ev=table.pack(coroutine.yield(filter))
  if leaving and inGame then error(M.EXIT,0) end
  return table.unpack(ev,1,ev.n)
 end
 peripheral.wrap=function(name)
  local real=wrap(name)
  if not real or not isMonitor(name) then return real end
  monitors[name]=monitors[name] or watch(real,name)
  return monitors[name].proxy
 end
 peripheral.find=function(kind,filter)
  if kind~='monitor' then return find(kind,filter) end
  local found={}
  for _,name in ipairs(peripheral.getNames()) do
   if isMonitor(name) then
    local m=peripheral.wrap(name)
    if m and (not filter or filter(name,m)) then found[#found+1]=m end
   end
  end
  return table.unpack(found)
 end
 local function wantsOut(ev)
  local e=ev[1]
  if e=='terminate' then return true end
  if e=='mouse_click' then local w,h=home.getSize(); return M.hit(w,h,ev[3],ev[4]) end
  if e=='monitor_touch' and monitors[ev[2]] then
   local w,h=monitors[ev[2]].real.getSize(); return M.hit(w,h,ev[3],ev[4])
  end
  return false
 end
 local co=coroutine.create(start)
 local filter,result
 local function resume(...)
  inGame=true
  local r=table.pack(coroutine.resume(co,...))
  inGame=false
  if coroutine.status(co)=='dead' then result=r else filter=r[2] end
 end
 term.redirect(terminal.proxy)
 local ok,err=pcall(function()
  resume()
  local clock=opts.clock or function() return os.epoch('utc')/1000 end
  local lastInput=opts.idle and clock()
  local beat=opts.idle and os.startTimer(1)
  local warned=false
  local function warn()
   if not opts.idle then return end
   local left=opts.idle-(clock()-lastInput)
   if left<=M.WARN then
    warned=true
    for _,s in ipairs(screens) do if s.name~=nil or not opts.monitor then pcall(M.warn,s.real,left) end end
   end
  end
  while coroutine.status(co)~='dead' and not leaving do
   local ev=table.pack(pull())
   if wantsOut(ev) then leaving=true
   elseif beat and ev[1]=='timer' and ev[2]==beat then
    if clock()-lastInput>=opts.idle then leaving=true; idled=true
    else beat=os.startTimer(1); warn() end
   else
    local swallow=false
    if opts.idle and M.INPUT[ev[1]] then
     -- The tap that answers the countdown only keeps the game going.
     swallow=warned and ev[1]~='redstone'
     lastInput=clock(); warned=false
    end
    if not swallow and (filter==nil or filter==ev[1]) then resume(table.unpack(ev,1,ev.n)); warn() end
   end
  end
  -- Each resume raises M.EXIT inside the game; a game that catches it gets a few more
  -- chances to unwind, then is dropped.
  for _=1,M.TRIES do
   if coroutine.status(co)=='dead' then break end
   resume('pinearcade_leave')
  end
 end)
 restore()
 term.redirect(home)
 for _,s in ipairs(screens) do
  local t=s.real
  pcall(s.palette)
  if s.scale then pcall(t.setTextScale,s.scale) end
  t.setBackgroundColor(colors.black); t.setTextColor(colors.white); t.clear(); t.setCursorPos(1,1)
  if t.setCursorBlink then t.setCursorBlink(false) end
 end
 for _,sp in ipairs({find('speaker')}) do if sp.stop then pcall(sp.stop) end end
 if not ok then error(err,0) end
 if idled then return 'idle' end
 if leaving then return 'left' end
 if result and result[1] then return table.unpack(result,2,result.n) end
 return false
end
return M
