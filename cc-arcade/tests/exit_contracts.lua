-- Pine Arcade exit guard (pinearcade/exit.lua) with plain Lua doubles for the screen,
-- monitors, speakers and the event queue. Runs under tools/test_contracts.py:
--   python3 cc-arcade/tools/test_contracts.py --suite tests/exit_contracts.lua
-- Each game below is a "bad" game: it never reads input, swallows terminate, catches the
-- exit error, paints over the corner or changes the palette. The player must still leave.
local checks=0
local function check(v,msg) checks=checks+1; assert(v,msg) end

colors={white=1,orange=2,magenta=4,lightBlue=8,yellow=16,lime=32,pink=64,gray=128,lightGray=256,cyan=512,purple=1024,blue=2048,brown=4096,green=8192,red=16384,black=32768}
local HEX='0123456789abcdef'
local function fromBlit(ch) return 2^(HEX:find(ch,1,true)-1) end
local DEFAULT={}
for i=0,15 do local v=i==15 and 0 or 1-i/16; DEFAULT[i]={v,v,v} end -- white lightest, black darkest

local function screen(w,h,opts)
 opts=opts or {}
 local s={w=w,h=h,x=1,y=1,fg=colors.white,bg=colors.black,cells={},palette={},scale=opts.scale}
 for i=0,15 do s.palette[i]={table.unpack(DEFAULT[i])} end
 local t={}
 local function clearRow(y) s.cells[y]={}; for x=1,s.w do s.cells[y][x]={' ',s.fg,s.bg} end end
 local function clearAll() for y=1,s.h do clearRow(y) end end
 clearAll()
 local function put(x,y,ch,fg,bg) if y>=1 and y<=s.h and x>=1 and x<=s.w then s.cells[y][x]={ch,fg,bg} end end
 function t.getSize() return s.w,s.h end
 function t.getCursorPos() return s.x,s.y end
 function t.setCursorPos(x,y) s.x,s.y=x,y end
 function t.getTextColor() return s.fg end
 function t.setTextColor(c) s.fg=c end
 function t.getBackgroundColor() return s.bg end
 function t.setBackgroundColor(c) s.bg=c end
 function t.setCursorBlink(b) s.blink=b end
 function t.isColor() return true end
 function t.write(text) text=tostring(text); for i=1,#text do put(s.x+i-1,s.y,text:sub(i,i),s.fg,s.bg) end; s.x=s.x+#text end
 function t.blit(text,fg,bg) for i=1,#text do put(s.x+i-1,s.y,text:sub(i,i),fromBlit(fg:sub(i,i)),fromBlit(bg:sub(i,i))) end; s.x=s.x+#text end
 function t.clear() clearAll() end
 function t.clearLine() clearRow(s.y) end
 function t.scroll(n) for _=1,n do table.remove(s.cells,1); s.cells[s.h]={}; for x=1,s.w do s.cells[s.h][x]={' ',s.fg,s.bg} end end end
 function t.getPaletteColor(c) local i=math.floor(math.log(c,2)+.5); return table.unpack(s.palette[i]) end
 function t.setPaletteColor(c,r,g,b) local i=math.floor(math.log(c,2)+.5); s.palette[i]={r,g,b} end
 if opts.scale then
  function t.getTextScale() return s.scale end
  function t.setTextScale(v) s.scale=v; s.w,s.h=math.floor(opts.w1/v),math.floor(opts.h1/v); clearAll() end
 end
 return t,s
end
-- The X: the corner cell(s) show 'X' on the lightest colour of the current palette.
local function lum(s,c) local i=math.floor(math.log(c,2)+.5); local p=s.palette[i]; return .2126*p[1]+.7152*p[2]+.0722*p[3] end
local function xShown(s)
 local exit=require('pinearcade.exit')
 local b=exit.box(s.w,s.h)
 local mid=math.floor((b.y1+b.y2)/2)
 local found=false
 for y=b.y1,b.y2 do for x=b.x1,b.x2 do
  local c=s.cells[y][x]
  if c[1]=='X' then found=true; if lum(s,c[3])-lum(s,c[2])<.5 then return false end end
  if c[1]~='X' and lum(s,c[3])<.5 then return false end
 end end
 return found and s.cells[mid][b.x1+math.floor((b.x2-b.x1+1)/2)][1]=='X'
end

-- Globals the guard uses.
local home,homeS=screen(51,19)
local current=home
term={current=function() return current end,redirect=function(t) local old=current; current=t; return old end}
local mon,monS=screen(36,12,{scale=1,w1=36,h1=12})
local stopped=0
local speaker={stop=function() stopped=stopped+1 end}
local devices={top=mon,right=speaker}
local types={top='monitor',right='speaker'}
peripheral={
 getNames=function() return {'top','right'} end,
 getType=function(n) return types[n] end,
 hasType=function(n,k) return types[n]==k end,
 wrap=function(n) return devices[n] end,
 find=function(k,f) local out={}; for _,n in ipairs({'top','right'}) do if types[n]==k and (not f or f(n,devices[n])) then out[#out+1]=devices[n] end end; return table.unpack(out) end,
}
local origWrap,origFind=peripheral.wrap,peripheral.find
local yield=coroutine.yield
os.pullEventRaw=function(f) return yield(f) end
local origPull=os.pullEventRaw
-- As in CC's bios: pullEvent goes through the global pullEventRaw.
os.pullEvent=function(f) local ev=table.pack(os.pullEventRaw(f)); if ev[1]=='terminate' then error('Terminated',0) end; return table.unpack(ev,1,ev.n) end
local exit=require('pinearcade.exit')

-- Run a game under the guard; returns send(...) and a status reader.
local function start(game,opts)
 local out
 local co=coroutine.create(function() out=table.pack(exit.run(game,opts)) end)
 local function send(...) local ok,err=coroutine.resume(co,...); assert(ok,err) end
 send()
 return send,function() return coroutine.status(co)=='dead' and out end
end
local function restored()
 return os.pullEventRaw==origPull and peripheral.wrap==origWrap and peripheral.find==origFind and term.current()==home
end

-- 1. A stuck game: waits forever for an event that never comes and never reads input.
do
 local send,done=start(function() term.current().write('stuck'); while true do os.pullEventRaw('never_happens') end end)
 check(xShown(homeS),'X drawn on the computer screen while the game runs')
 send('key',28); send('char','q'); send('mouse_click',1,5,5)
 check(not done(),'Stuck game keeps running through ordinary input')
 local w=homeS.w
 send('mouse_click',1,w-1,1)
 local out=done()
 check(out and out[1]=='left','Clicking the X leaves a stuck game')
 check(restored(),'pullEventRaw, peripheral and the terminal are put back')
 check(homeS.cells[1][1][1]==' ' and homeS.cells[1][w][1]==' ','Screen cleared after leaving')
 check(stopped==1,'Speakers stopped after leaving')
end

-- 2. A game that swallows terminate and catches every error, forever.
do
 local tries=0
 local send,done=start(function() while true do tries=tries+1; pcall(os.pullEventRaw) end end)
 send('terminate')
 local out=done()
 check(out and out[1]=='left','Ctrl+T leaves a game that ignores terminate and catches errors')
 check(tries<=exit.TRIES+2,'A game that will not stop is dropped, not looped forever')
 check(restored(),'Patches removed after dropping a game')
end

-- 3. A game that paints over the corner and redefines the palette; its cleanup must run.
do
 local cleaned=false
 local seen={}
 local send,done=start(function()
  local t=term.current()
  local ok,err=pcall(function()
   t.setBackgroundColor(colors.red); t.clear()
   t.setCursorPos(1,1); t.write(('#'):rep(60))
   t.setPaletteColor(colors.white,0,0,0) -- white becomes black
   t.setPaletteColor(colors.yellow,1,1,1)
   t.setCursorPos(40,1); t.blit(('#'):rep(12),('e'):rep(12),('e'):rep(12))
   while true do local e=os.pullEvent(); seen[#seen+1]=e end
  end)
  cleaned=true
  error(err,0)
 end)
 check(xShown(homeS),'X survives full-screen clears, overwrites and palette changes')
 local x,y=homeS.x,homeS.y
 check(x==52 and y==1,'Cursor left where the game put it')
 send('key',30); send('mouse_click',1,10,10)
 check(seen[1]=='key' and seen[2]=='mouse_click','Ordinary input reaches the game')
 send('mouse_click',1,homeS.w,1)
 local out=done()
 check(out and out[1]=='left','X leaves the game')
 check(cleaned,'The game\'s own cleanup ran on the way out')
 check(#seen==2,'The click on the X never reached the game')
 check(homeS.palette[0][1]==1 and homeS.palette[4][1]~=1,'Palette restored after leaving')
end

-- 4. A game on a monitor, found through peripheral.find with a filter, that changes the
-- text scale. The computer screen explains how to leave.
do
 local gotProxy
 local send,done=start(function()
  peripheral.find('monitor',function(name,m) if name=='top' then gotProxy=m end end)
  local m=peripheral.wrap('top')
  m.setTextScale(.5); m.setBackgroundColor(colors.blue); m.clear()
  while true do os.pullEventRaw('monitor_touch') end
 end,{monitor=true,title='Pine Ball'})
 check(gotProxy and gotProxy~=mon,'peripheral.find hands the game the guarded monitor')
 check(xShown(monS) and monS.w==72,'X on the monitor at its new text scale')
 local guide=''
 for y=1,homeS.h do for x=1,homeS.w do guide=guide..homeS.cells[y][x][1] end end
 check(guide:find('TAP THE X',1,true) and guide:find('PINE BALL',1,true) and guide:find('CTRL+T',1,true),'Computer screen explains how to leave')
 check(xShown(homeS),'Computer screen carries an X too')
 send('monitor_touch','top',10,10)
 check(not done(),'Touches elsewhere go to the game')
 send('monitor_touch','top',monS.w,1)
 local out=done()
 check(out and out[1]=='left','Tapping the monitor X leaves')
 check(monS.scale==1 and monS.w==36,'Monitor text scale restored')
 check(restored(),'Patches removed after a monitor game')
end

-- 5. A game that ends on its own returns its results untouched.
do
 local send,done=start(function() local e,k=os.pullEvent('key'); return true,'score '..k end)
 send('key',42)
 local out=done()
 check(out and out[1]==true and out[2]=='score 42','Normal results pass through')
 check(restored(),'Patches removed after a normal finish')
end

-- 6. The X is the same on a big monitor: 5 x 3, still in the corner, easy to hit.
do
 local b=exit.box(100,40)
 check(b.x2-b.x1==4 and b.y2==3,'Big screens get a 5 x 3 X')
 check(exit.hit(100,40,95,4) and not exit.hit(100,40,94,1),'Touches just around the X count')
end
-- 7. Other coroutines on the computer share os.pullEventRaw: rednet.run runs beside the
-- shell in the BIOS's parallel.waitForAny. Leaving a game must not raise the exit error in
-- them, or the whole computer shuts down. The game also runs one level down, the way the
-- shell runs programs inside cc.internal.exception's try loop.
do
 local function nested(fn)
  return function()
   local inner=coroutine.create(fn)
   local r=table.pack(coroutine.resume(inner))
   while coroutine.status(inner)~='dead' do
    local ev=table.pack(os.pullEventRaw(r[2]))
    if r[2]==nil or ev[1]==r[2] or ev[1]=='terminate' then r=table.pack(coroutine.resume(inner,table.unpack(ev,1,ev.n))) end
   end
   if not r[1] then error(r[2],0) end
   return table.unpack(r,2,r.n)
  end
 end
 local heard,bgErr=0,nil
 -- Every coroutine is resumed with every event, like parallel.waitForAny.
 local function runAll(how)
  local background=coroutine.create(function() while true do os.pullEventRaw(); heard=heard+1 end end)
  local out
  local arcade=coroutine.create(function() out=table.pack(exit.run(nested(function() while true do os.pullEventRaw() end end))) end)
  local function both(...)
   for _,c in ipairs({background,arcade}) do
    if coroutine.status(c)=='suspended' then
     local ok,err=coroutine.resume(c,...)
     if not ok then if c==background then bgErr=err else error(err,0) end end
    end
   end
  end
  both()
  both('key',30)
  if how=='x' then both('mouse_click',1,homeS.w,1) else both('terminate') end
  both('timer',1); both('key',31)
  return out,background
 end
 for _,how in ipairs({'x','terminate'}) do
  heard,bgErr=0,nil
  local out,background=runAll(how)
  check(out and out[1]=='left','Leaving by '..how..' works with a nested game')
  check(bgErr==nil and coroutine.status(background)=='suspended','Leaving by '..how..' leaves other coroutines (rednet.run) running: '..tostring(bgErr))
  check(heard>=4,'Other coroutines keep getting events after leaving by '..how)
  check(restored(),'Patches removed after leaving by '..how)
 end
end
-- 8. Attract mode's idle timeout: nobody touches the game for opts.idle seconds, so it is
-- left; for the last exit.WARN seconds a countdown bar shows, and the tap that answers it
-- keeps the game going without reaching the game.
do
 local now,timers=0,0
 os.startTimer=function() timers=timers+1; return 1000+timers end
 local seen={}
 local send,done=start(function()
  while true do local e=os.pullEventRaw(); seen[#seen+1]=e end
 end,{idle=60,clock=function() return now end})
 local function second() now=now+1; send('timer',1000+timers) end
 for _=1,40 do second() end
 check(not done(),'A game is not left before the idle time')
 local bottom=function() local t='' for x=1,homeS.w do t=t..homeS.cells[homeS.h][x][1] end return t end
 check(not bottom():find('STILL PLAYING',1,true),'No countdown while there is plenty of time')
 for _=1,6 do second() end
 check(bottom():find('STILL PLAYING',1,true),'The countdown shows in the last seconds')
 local before=#seen
 send('mouse_click',1,10,10)
 check(#seen==before,'The tap that answers the countdown does not reach the game')
 send('key',30)
 check(seen[#seen]=='key','Later input reaches the game again')
 for _=1,59 do second() end
 check(not done(),'Input starts the idle time again')
 for _=1,3 do if not done() then second() end end
 local out=done()
 check(out and out[1]=='idle','A game nobody touches is left, and says so')
 check(restored(),'Patches removed after an idle game')
 os.startTimer=nil
end
print(('PASS exit guard (%d checks)'):format(checks))
