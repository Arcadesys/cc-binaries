-- Pine Arcade's menu on a pretend computer, through its real event loop with a pretend
-- clock: the grid turns its pages by itself and stays silent, a touch on a tile opens that
-- game's attract mode (its real demo), a second touch starts the game, quiet sends it back,
-- the STARTUP tile opens the carousel, and the X leaves. Saves screens along the way.
-- Run from cc-arcade: lua5.4 tools/screens/arcade.lua OUTDIR [W H]
-- Then: python3 tools/screens/png.py OUTDIR
local out=arg[1] or 'screens'
local W,H=tonumber(arg[2] or 51),tonumber(arg[3] or 19)
local screen=dofile('tools/screens/screen.lua')
local sim=dofile('tools/screens/sim.lua')
local problems={}
local passed=0
local function check(v,text) if v then passed=passed+1 else problems[#problems+1]=text; print('FAIL '..text) end end
local monitor=screen.new(W,H)
local env=sim.computer(monitor)
local s=env.sim
-- What get.lua would have saved: every game, then the menu, which is what boots.
local games=env.require('attract.app').games
local state={programs={'pinearcade'},catalog={pinearcade={kind='launcher',title='Pine Arcade',entry='pinearcade.lua'}},boot='pinearcade'}
for _,name in ipairs(sim.GAMES) do
 local g=games[name]
 state.programs[#state.programs+1]=name
 state.catalog[name]={kind='game',title=g.title,entry=g.entry,description=g.description,monitor=g.monitor}
end
local realOpen,realExists=env.fs.open,env.fs.exists
env.fs.exists=function(p) if p:match('%.get%.json$') then return true end return realExists(p) end
env.fs.open=function(p,mode)
 if p:match('%.get%.json$') and (mode or 'r')=='r' then return {readAll=function() return 'STATE' end,close=function() end} end
 return realOpen(p,mode)
end
env.textutils.unserializeJSON=function(text) if text=='STATE' then return state end end
local launched,heard={},0
local sound={play=function() heard=heard+1 end,tick=function() end}
local buttons={left='LEFT',right='RIGHT',up='CENTER',enter='CENTER'}
local app=env.require('pinearcade.app')
local opts={dir='',target=monitor,args={'--monitor','top'},clock=function() return s.now end,
 pull=function() return coroutine.yield() end,sound=sound,
 button=function(e,k) if e=='key' then return buttons[k] end end,
 launch=function(item) launched[#launched+1]=item.name; return true end,
 setBoot=function() return true end,pause=function() end,
 demoCtx=function(item) if sim.FOLDER[item.name] then return {require=env.gameRequire(sim.FOLDER[item.name])} end end}
local finished,err=false,nil
local co=coroutine.create(function() local ok,e=pcall(app.run,opts); finished=true; err=not ok and e or nil end)
local function send(...) local ok,e=coroutine.resume(co,...); if not ok then error(e,0) end end
-- Run the pretend clock forward by seconds, firing timers in order.
local function run(seconds)
 local stop=s.now+seconds
 while not finished do
  local id,at
  for k,v in pairs(s.timers) do if not at or v<at then id,at=k,v end end
  if not id or at>stop then break end
  s.timers[id]=nil; s.now=at
  send('timer',id)
 end
 s.now=math.max(s.now,stop)
end
local function shot(name)
 local path=('%s/%s.json'):format(out,name)
 local f=assert(io.open(path,'w')); f:write(monitor.dump()); f:close(); print('wrote '..path)
end
local function screenHas(text)
 for y=1,H do if monitor.getLine(y):find(text,1,true) then return true end end
 return false
end
local function touch(x,y) send('monitor_touch','top',x,y) end
local grid=env.require('pinearcade.grid')
local L=grid.layout(W,H)
local function tileCentre(i) local r=L.tiles[i]; return r.x+math.floor(r.w/2),r.y+math.floor(r.h/2) end
send(); run(3)
shot('1-grid')
check(screenHas('PAGE 1 OF'),'the grid opens on page 1')
local bigBand=grid.bandRows(W,H)>=3 -- big letters, which this can't read back
check(bigBand or screenHas('TOUCH A GAME'),'the band asks for a touch')
check(screenHas('PINE LINKS'),'the first game has a tile')
run(3)
check(screenHas('PAGE 2 OF'),'the page turns by itself after 5 seconds')
shot('2-page-2')
check(heard==0,'silent until someone touches it (heard '..heard..')')
check(s.sounds==0,'no speaker used until someone touches it')
-- The left arrow turns back to page 1.
touch(2,math.floor(H/2)); run(.5)
check(screenHas('PAGE 1 OF'),'the left arrow turns the page back')
check(heard>0,'a touch is heard')
-- A tile opens that game's attract mode: title card, then its demo.
local x,y=tileCentre(1)
touch(x,y); run(2)
shot('3-attract-title')
check(not screenHas('PAGE '),'a tile opens its attract mode')
check(bigBand or screenHas('TOUCH TO PLAY'),'attract mode asks for a touch')
local before=heard
run(8)
shot('4-attract-demo')
check(heard==before and s.sounds==0,'attract mode is silent')
-- On a screen too small for its demo, the title card was all of it: open it again.
if screenHas('PAGE ') then touch(x,y); run(2) end
touch(5,5); run(1)
check(launched[1]=='pinelinks','a second touch plays the game ('..tostring(launched[1])..')')
run(2)
check(screenHas('PAGE 1 OF'),'back to the grid after the game')
shot('5-back')
-- Left alone, a game's attract mode goes back to the grid after one round.
x,y=tileCentre(2)
touch(x,y); run(45)
check(screenHas('PAGE '),'an untouched attract mode goes back to the grid')
check(#launched==1,'and plays nothing')
-- The STARTUP tile, on the last page, opens the carousel; quiet brings the grid back.
local pages=math.ceil((#sim.GAMES+1)/L.perPage)
for _=1,pages do if screenHas('PAGE '..pages..' OF') then break end touch(W-1,math.floor(H/2)); run(.3) end
check(screenHas('PAGE '..pages..' OF'),'the right arrow reaches the last page')
shot('6-last-page')
local last=#sim.GAMES%L.perPage+1
x,y=tileCentre(last)
touch(x,y); run(1)
shot('7-carousel')
check(H<env.require('pinearcade.render').minH or screenHas('STARTS AT BOOT'),'STARTUP opens the carousel')
run(65)
check(screenHas('PAGE '),'the carousel goes back to the grid when left alone')
-- Keys move a highlight and open what it is on.
send('key','right'); run(.5)
check(screenHas('> '),'a key shows the highlight')
-- The X leaves.
touch(W,1); run(.5)
check(finished,'the X leaves the menu')
check(err==nil,'no error: '..tostring(err))
print(('%d checks passed'):format(passed))
if #problems>0 then print(#problems..' problem(s)'); os.exit(1) end
print('Pine Arcade menu passed')
