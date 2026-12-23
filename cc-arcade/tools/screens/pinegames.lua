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
game('pine-links','links',{seed=2,sound=silent},function(env,app,r,shot)
 shot('1-title')
 app:action('start'); shot('2-aim')
 app:action('aim_cup'); app:action('power@0.300'); shot('3-power')
 app:action('power@0.940'); app:action('swing'); for _=1,20 do app:tick(.1) end; shot('4-flying')
 app:action('skip'); shot('5-putt')
 app:action('swing'); app:tick(.1); app:action('skip'); shot('6-score')
 app:action('restart'); app:action('pause'); shot('7-menu'); app:action('help'); shot('8-help')
end)
game('pine-lanes','lanes',{seed=2,sound=silent},function(env,app,r,shot)
 shot('1-setup')
 app:action('start'); shot('2-mascot')
 app:action('mascot_confirm'); shot('3-aim')
 local function bowl() app:action('roll'); app:action('skip'); while app.phase=='SIMULATE' do app:tick(.1) end end
 app:action('select_aim'); app:action('set@0.700')
 app:action('roll'); while app.phase=='SIMULATE' do app:tick(.1) end; for _=1,12 do app:tick(.1) end; shot('4-rolling')
 app:action('skip'); shot('5-result')
 app:action('continue'); shot('6-second-ball')
 app:action('pause'); shot('7-menu'); app:action('help'); shot('8-help'); app:action('start')
 -- Two players bowl the match out.
 app=env.require('lib.app').new({seed=2,sound=silent})
 app:action('players_2'); app:action('start'); app:action('mascot_confirm'); app:action('mascot_confirm')
 local n=0
 while app.phase~='FINAL' do
  n=n+1; if n==9 then app:action('score'); shot('9-scores',app); app:action('score') end
  app:action('select_aim'); app:action(('set@%.3f'):format(.45+n%4*.05)); bowl(); app:action('continue')
 end
 shot('10-final',app)
end)
game('pine-face','face',{solo=true,seed=2,sound=silent,now=function() return 0 end},function(env,app,r,shot)
 shot('1-lobby')
 app:command('start'); for i=1,10 do app:update(i*100) end; shot('2-play')
 -- Looking down a corridor at the rapid-fire pickup in the middle of the maze.
 local st=app.session.state;local me=st.players[1];local pk=st.pickup
 for i=2,4 do st.players[i].x=-50 end
 -- Stand in the longest open run that ends at the pickup, facing it.
 local W=env.require('lib.world')
 local best
 for _,d in ipairs({{0,1,270},{0,-1,90},{1,0,180},{-1,0,0}}) do
  local n=0;while n<4 and W.tile(st,pk.x+d[1]*(n+1),pk.z+d[2]*(n+1))~='#' do n=n+1 end
  if not best or n>best.n then best={n=n,d=d} end
 end
 local back=math.min(best.n,3)-.4;local dx,dz=best.d[1],best.d[2]
 me.x,me.z,me.yaw=pk.x+dx*back,pk.z+dz*back,best.d[3]
 shot('3-pickup')
 -- Rapid fire: three orange shots in the air and the timer on the status line.
 me.rapid=62;st.pickup.ready=false
 st.bullets={}
 -- Staggered sideways so the near shot does not hide the others.
 for k,o in ipairs({{1.1,-.22},{1.9,.2},{2.7,-.08}}) do st.bullets[k]={x=me.x-dx*o[1]-dz*o[2],z=me.z-dz*o[1]+dx*o[2],owner=1} end
 local foe=st.players[3];foe.alive=true;foe.x,foe.z,foe.yaw=pk.x-dx*1.6,pk.z-dz*1.6,(best.d[3]+180)%360
 shot('4-rapid')
 -- The deathmatch arenas: stand in a doorway looking into each one's big room.
 local views={{1,5,9,0,{{8.6,9.2},{13,9},{11,7}}},{2,8,9.5,0,{{12.5,8},{16,11},{14,6.5}}},{3,7,8,0,{{11,8},{9.5,10},{16,8}}},{1,6,12,180,{}}}
 for k,v in ipairs(views) do
  local fresh=W.new(2,v[1]);app.session.state=fresh
  local me2=fresh.players[1];me2.x,me2.z,me2.yaw=v[2],v[3],v[4];me2.hp=2
  for i=2,4 do local p=fresh.players[i];local at=v[5][i-1]
   if at then p.x,p.z,p.yaw,p.shield=at[1],at[2],180,0 else p.x=-50 end end
  shot(('%d-%s'):format(4+k,k==4 and 'health' or W.arenas[v[1]].name:lower():gsub(' ','-')))
 end
end)
-- Pine Arcade's menu through its renderer, with the buttons pinearcade/app.lua shows.
if not which or which=='arcade' then
 local monitor=screen.new(W,H)
 local env=computer('.',monitor)
 local render=env.require('pinearcade.render')
 env.require('casino.palette').apply(monitor)
 local items={{name='pinelanes',title='Pine Lanes',description='Ten-frame bowling for one to four players'},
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
