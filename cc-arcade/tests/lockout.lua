-- Pine Arcade lockout (pinearcade/lockout.lua) with plain Lua doubles for the screen, the
-- Player Detector and the event queue. Runs under tools/test_contracts.py:
--   python3 cc-arcade/tools/test_contracts.py --suite tests/lockout.lua
local checks=0
local function check(v,msg) checks=checks+1; assert(v,msg) end
local function eq(a,b,msg) check(a==b,(msg or '')..' expected '..tostring(b)..', got '..tostring(a)) end

colors={white=1,black=32768}
local lockout=require('pinearcade.lockout')

-- A screen that remembers its text; a window that only reaches it while visible.
local function screen(w,h)
 local s={w=w,h=h,x=1,y=1,rows={}}
 local t={}
 local function blank() for y=1,s.h do s.rows[y]=(' '):rep(s.w) end end
 blank()
 function t.getSize() return s.w,s.h end
 function t.setCursorPos(x,y) s.x,s.y=x,y end
 function t.setTextColor() end
 function t.setBackgroundColor() end
 function t.setCursorBlink() end
 function t.clear() blank() end
 function t.write(text)
  local row=s.rows[s.y]
  if row then s.rows[s.y]=(row:sub(1,s.x-1)..text..row:sub(s.x+#text)):sub(1,s.w) end
  s.x=s.x+#text
 end
 function t.text() return table.concat(s.rows,'\n') end
 return t,s
end
local function window(parent,x,y,w,h,visible)
 local own,state=screen(w,h)
 local win={}
 for k,f in pairs(own) do win[k]=function(...) local r=table.pack(f(...)); if visible and k~='text' then parent.clear(); parent.setCursorPos(1,1); for i=1,state.h do parent.setCursorPos(1,i); parent.write(state.rows[i]) end end; return table.unpack(r,1,r.n) end end
 function win.setVisible(v) visible=v end
 function win.isVisible() return visible end
 function win.redraw() if visible then for i=1,state.h do parent.setCursorPos(1,i); parent.write(state.rows[i]) end end end
 function win.reposition() end
 return win
end

local function world(events,near)
 local native=screen(51,19)
 local current=native
 local timers=0
 local env={native=native,players={'examplename'},range=5}
 env.detector={getPlayersInRange=function(r) env.asked=r; return near() end}
 env.window=window
 env.current=function() return current end
 env.redirect=function(t) local old=current; current=t; return old end
 env.startTimer=function() timers=timers+1; return 'T'..timers end
 env.cancelTimer=function() end
 local i=0
 env.pull=function()
  i=i+1
  local ev=events[i]
  if not ev then error('ran out of events',0) end
  if ev=='tick' then return 'timer','T'..timers end
  return table.unpack(ev)
 end
 env.term=function() return current end
 return env
end

-- 1. Wrapping and the message itself.
eq(lockout.MESSAGE,'This is an AI-enhanced experience and has been disabled for your account.','Message')
local lines=lockout.wrap(lockout.MESSAGE,24)
for _,l in ipairs(lines) do check(#l<=24,'Wrapped line fits: '..l) end
eq(table.concat(lines,' '),lockout.MESSAGE,'Wrapping keeps every word')

-- 2. Names match whatever the case, as plain names or tables; other players do not count.
local det={getPlayersInRange=function() return {'Austen','ExampleName'} end}
eq(lockout.nearby(det,{'examplename'},5),'ExampleName','Case does not matter')
det.getPlayersInRange=function() return {{name='examplename'}} end
eq(lockout.nearby(det,{'examplename'},5),'examplename','Table entries')
det.getPlayersInRange=function() return {'Austen'} end
eq(lockout.nearby(det,{'examplename'},5),nil,'Someone else is not blocked')
det.getPlayersInRange=function() error('detector broke') end
eq(lockout.nearby(det,{'examplename'},5),nil,'A broken detector blocks nobody')

-- 3. The game runs, the blocked player walks up: message, no keys; walks away: game back.
local near=false
local got={}
local env=world({
 {'char','a'},                 -- 1 nobody there: reaches the game
 'tick',                       -- 2 examplename arrives
 {'char','b'},                 -- 3 swallowed
 {'mouse_click',1,5,5},        -- 4 swallowed
 {'terminate'},                -- 5 swallowed: Ctrl+T does not drop to the shell
 {'monitor_touch','top',3,3},  -- 6 a monitor still plays
 'tick',                       -- 7 examplename leaves
 {'char','q'},                 -- 8 reaches the game, which ends
},function() return near and {'examplename'} or {} end)
local steps=0
local result=lockout.run(function()
 local t=env.term()
 t.setCursorPos(1,1); t.write('GAME SCREEN')
 while true do
  local e,p=coroutine.yield()
  steps=steps+1
  got[#got+1]=e..':'..tostring(p)
  if steps==1 then near=true end
  if e=='monitor_touch' then near=false end
  if e=='char' and p=='q' then return 'done' end
 end
end,env)
eq(result,'done','Returns what the program returns')
eq(table.concat(got,','),'char:a,monitor_touch:top,char:q','Only allowed events reached the game')
eq(env.asked,5,'Asks the detector about 5 blocks')
eq(env.current(),env.native,'Screen handed back afterwards')
check(_G.pineArcadeLockout==nil,'Lockout flag cleared')

-- 4. While blocked the computer's screen shows the message and not the game.
near=true
local shown
env=world({ {'char','x'}, {'char','q'} },function() return near and {'examplename'} or {} end)
lockout.run(function()
 local t=env.term()
 t.setCursorPos(1,1); t.write('GAME SCREEN')
 while true do
  local _,p=coroutine.yield()
  check(p=='q','The key pressed while blocked never reached the game')
  return
 end
end,{native=env.native,players=env.players,range=5,detector=env.detector,window=env.window,current=env.current,redirect=env.redirect,startTimer=env.startTimer,cancelTimer=env.cancelTimer,pull=function()
 -- Both keys are swallowed while blocked; then a timer lets the player go.
 env.n=(env.n or 0)+1
 if env.n==1 then shown=env.native.text(); return 'char','x' end
 if env.n==2 then near=false; return 'timer','T1' end
 return 'char','q'
end})
check(shown:find('AI%-enhanced experience'),'Message on screen while blocked')
check(not shown:find('GAME SCREEN'),'Game hidden while blocked')

-- 5. No detector, or nobody on the list: the program just runs.
eq(lockout.run(function() return 7 end,{detector=false,players={'examplename'}}),7,'No detector: plain run')
eq(lockout.run(function() return 8 end,{detector=det,players={}}),8,'Empty list: plain run')

-- 6. A lockout already running (the menu) leaves a game it opens alone.
_G.pineArcadeLockout=true
eq(lockout.run(function() return 9 end,{detector=det,players={'examplename'}}),9,'Nested: plain run')
_G.pineArcadeLockout=nil

print('lockout: '..checks..' checks passed')
