-- Screenshots of the Pine3D games (computercraft_scripts/pine-*) through their real
-- App, renderer and input code on a pretend monitor.
-- Run from cc-arcade: lua5.4 tools/screens/pinegames.lua OUTDIR [WIDTH HEIGHT [GAME]]
-- Then: python3 tools/screens/png.py OUTDIR
local out=arg[1] or 'screens'
local W,H=51,19
if arg[1]~='--test' then W,H=tonumber(arg[2] or 51),tonumber(arg[3] or 19) end
local which=arg[4]
local screen=dofile('tools/screens/screen.lua')
local games='../computercraft_scripts/'
local bitlib=bit32 or assert(load([[local M={}; local function u(n) return math.floor(n)%4294967296 end
 function M.band(a,b) return u(a)&u(b) end
 function M.bor(a,b) return u(a)|u(b) end
 function M.bxor(a,b) return u(a)~u(b) end
 function M.bnot(a) return (~u(a))&0xffffffff end
 function M.btest(a,b) return M.band(a,b)~=0 end
 function M.rshift(a,b) if b>=32 then return 0 end return u(a)>>b end
 function M.lshift(a,b) if b>=32 then return 0 end return (u(a)<<b)&0xffffffff end
 function M.arshift(a,b) return math.floor(a/2^b) end
 return M]]))()
local noop=function() end
local silent=setmetatable({},{__index=function() return noop end})
local function computer(root,monitor)
 local env=setmetatable({bit32=bitlib,bit=bitlib},{__index=_G}); env._G=env
 env.keys=setmetatable({},{__index=function(t,k) rawset(t,k,k); return k end})
 env.colors={}
 for i,name in ipairs({'white','orange','magenta','lightBlue','yellow','lime','pink','gray','lightGray','cyan','purple','blue','brown','green','red','black'}) do env.colors[name]=math.tointeger(2^(i-1)) end
 env.colours=env.colors
 local HEX='0123456789abcdef'
 env.colors.toBlit=function(c) local i=0; while c>1 do c=c/2; i=i+1 end return HEX:sub(i+1,i+1) end
 local current=monitor
 env.term={current=function() return current end,redirect=function(t) local old=current; current=t; return old end,
  getSize=function() return current.getSize() end,native=function() return monitor end}
 setmetatable(env.term,{__index=function(_,k) return function(...) return current[k](...) end end})
 env.window={create=function(parent,x,y,w,h) return screen.window(parent,x,y,w,h) end}
 local clock=0
 env.os={pullEvent=function() return coroutine.yield() end,startTimer=function() return 1 end,cancelTimer=noop,
  epoch=function() return clock end,time=function() return 0 end,clock=function() return clock/1000 end,
  getComputerID=function() return 1 end,getComputerLabel=function() return nil end,queueEvent=noop,sleep=noop}
 env.os.pullEventRaw=env.os.pullEvent
 env.sleep=noop
 env.settings={load=noop,get=function(_,d) return d end,set=noop,save=noop}
 env.fs={exists=function() return false end,open=function() return nil end,makeDir=noop,combine=function(a,b) return a..'/'..b end,getDir=function() return '' end}
 env.peripheral={find=function() return nil end,wrap=function() return nil end,getNames=function() return {} end,isPresent=function() return false end}
 env.rednet={open=noop,close=noop,isOpen=function() return false end,broadcast=noop,send=noop,receive=noop,host=noop,lookup=function() return nil end}
 env.textutils={serialize=function() return '' end,unserialize=function() return nil end,serializeJSON=function() return '{}' end}
 env.speaker=nil
 local loaded={}
 function env.require(name)
  if name:match('sound$') then return {new=function() return silent end,play=noop,tick=noop} end
  if loaded[name]~=nil then return loaded[name] end
  local path=root..'/'..name:gsub('%.','/')..'.lua'
  local fn,err=loadfile(path,'t',env); assert(fn,err)
  local value=fn(name); loaded[name]=value==nil and true or value; return loaded[name]
 end
 env.advance=function(ms) clock=clock+ms end
 return env
end
local function save(monitor,name)
 local path=('%s/%s.json'):format(out,name)
 local f=assert(io.open(path,'w')); f:write(monitor.dump()); f:close(); print('wrote '..path)
end
-- --test GAMEDIR MODULE...: run a game's plain test modules on the same pretend computer.
if arg[1]=='--test' then
 local monitor=screen.new(W,H)
 local env=computer(games..arg[2],monitor)
 env.term.redirect(monitor)
 for i=3,#arg do assert(env.require(arg[i])==true,arg[i]); print('PASS '..arg[2]..' '..arg[i]) end
 return
end
-- script(env, app, render, shot): drives the game; shot(name) saves the screen.
local function game(dir,name,options,script)
 if which and which~=name then return end
 local monitor=screen.new(W,H)
 local env=computer(games..dir,monitor)
 env.term.redirect(monitor)
 local App=env.require('lib.app')
 local render=env.require('lib.render')
 local app=App.new(options or {})
 local r=render.new(monitor)
 local function shot(n,other) r:draw((other or app):view()); save(monitor,name..'-'..n) end
 script(env,app,r,shot)
end
game('pine-ball','ball',{seed=2,sound=silent},function(env,app,r,shot)
 shot('1-setup')
 app:action('start'); for _=1,40 do app:advance(50) end; shot('2-batting')
 local duel=env.require('lib.app').new({seed=2,mode='duel',sound=silent})
 duel:action('start'); duel:action('swing'); shot('3-duel-pitch',duel)
end)
game('pine-links','links',{seed=2,sound=silent},function(env,app,r,shot)
 shot('1-title')
 app:action('start'); app:tick(50); shot('2-aim')
end)
game('pine-lanes','lanes',{seed=2,sound=silent},function(env,app,r,shot)
 shot('1-setup')
 app:action('start'); shot('2-mascot')
 app:action('mascot_confirm'); shot('3-aim')
end)
game('pine-dungeon','dungeon',{seed=2,sound=silent},function(env,app,r,shot)
 local world=env.require('lib.world')
 shot('1-play')
 app:action('menu'); shot('2-menu')
 app:action('help'); shot('3-help'); app:action('resume')
 local s=app.state
 local function warp(floor,x,z,facing)
  while s.floor<floor do s.exit={x=s.player.x,z=s.player.z}; s.player.x=s.player.x-1; s.player.facing='east'; world.act(s,'forward') end
  s.player.x,s.player.z,s.player.facing=x,z,facing
 end
 warp(2,7,4,'east'); s.message='The ladder is locked. Find the key (=).'; shot('4-door')
 warp(3,2,2,'east'); s.monsters[1].x=99; shot('5-spikes')
 s.turn=s.turn+1; shot('6-spikes-safe')
 s.player.x,s.player.z,s.player.facing=8,7,'north'; s.monsters[1].x,s.monsters[1].z,s.monsters[1].fuse=8,5,true
 s.message='Creeper HISSES! Hit it or back away!'; shot('7-creeper')
 app.map=true; shot('8-map'); app.map=false
 warp(4,4,5,'east'); s.player.hp=3; shot('9-warden')
 s.phase='won'; s.chests=2; s.player.gold=45; s.kills=9; s.message='Escaped with 45 emeralds!'; shot('10-won')
end)
game('pine-face','face',{solo=true,seed=2,sound=silent,now=function() return 0 end},function(env,app,r,shot)
 shot('1-lobby')
 app:command('start'); for i=1,10 do app:update(i*100) end; shot('2-play')
end)
-- Pine Arcade's menu through its renderer, with the buttons pinearcade/app.lua shows.
if not which or which=='arcade' then
 local monitor=screen.new(W,H)
 local env=computer('.',monitor)
 local render=env.require('pinearcade.render')
 env.require('casino.palette').apply(monitor)
 local items={{name='pineball',title='Pine Ball',description='Arcade baseball at Rogers Bark field'},
  {name='pinejack',title='Pine Jack',description='Blackjack against the house'},
  {name='pinebox',title='Pine Shut the Box',description='Roll two dice and shut the tiles'},
  {name='boot',title='Startup',description='Choose what this computer runs when it turns on'}}
 local r=render.new(monitor,items)
 r:draw({angle=2*2*math.pi/4,selected=3,spin=.6,boot='pinearcade',title='PINE SHUT THE BOX',subtitle=items[3].description,
  status='STARTS AT BOOT: THIS MENU',counter='3/4',tabs=true,
  options={{label='PLAY PINE SHUT THE BOX',press='PLAY',tone='go',weight=3},{label='STARTUP',press='CENTER'}}})
 save(monitor,'arcade-1-browse')
 r:draw({angle=2*2*math.pi/4,selected=3,spin=.6,zoom=1,boot='pinearcade',title='PINE SHUT THE BOX',subtitle=items[3].description,
  status='STARTS AT BOOT: THIS MENU',counter='3/4',
  options={{label='BACK',press='LEFT'},{label='PLAY',press='CENTER',tone='go',weight=2},{label='START AT BOOT',press='RIGHT',tone='boot'}}})
 save(monitor,'arcade-2-card')
end
