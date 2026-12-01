-- Attract mode on a pretend computer: every game's demo (attract/demos/<game>.lua) runs
-- through attract/harness.lua for a while on a pretend monitor, driven by a pretend clock,
-- and the screen is saved at a few moments. Fails if a demo crashes, makes a sound,
-- writes a file, or the TOUCH TO PLAY band goes missing.
-- Run from cc-arcade: lua5.4 tools/screens/attract.lua OUTDIR [WIDTH HEIGHT [GAME]]
-- Then: python3 tools/screens/png.py OUTDIR
local out=arg[1] or 'screens'
local W,H=tonumber(arg[2] or 51),tonumber(arg[3] or 19)
local only=arg[4]
local screen=dofile('tools/screens/screen.lua')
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
local problems={}
local function fail(text) problems[#problems+1]=text; print('FAIL '..text) end
-- One pretend computer: a monitor called 'top', a speaker called 'left', a pretend clock
-- with real timers, and files read from this repository.
local function computer(monitor)
 local env=setmetatable({bit32=bitlib,bit=bitlib},{__index=_G}); env._G=env
 env.keys=setmetatable({},{__index=function(t,k) rawset(t,k,k); return k end})
 env.keys.getName=function(k) return type(k)=='string' and k or nil end
 env.colors={}
 for i,name in ipairs({'white','orange','magenta','lightBlue','yellow','lime','pink','gray','lightGray','cyan','purple','blue','brown','green','red','black'}) do env.colors[name]=math.tointeger(2^(i-1)) end
 env.colours=env.colors
 local HEX='0123456789abcdef'
 env.colors.toBlit=function(c) local i=0; while c>1 do c=c/2; i=i+1 end return HEX:sub(i+1,i+1) end
 local current=monitor
 env.term={current=function() return current end,redirect=function(t) local old=current; current=t; return old end,
  native=function() return monitor end}
 setmetatable(env.term,{__index=function(_,k) return function(...) return current[k](...) end end})
 env.window={create=function(parent,x,y,w,h) return screen.window(parent,x,y,w,h) end}
 local sim={now=0,timers={},next=1,sounds=0,writes=0}
 env.sim=sim
 env.os={pullEvent=function(f) return coroutine.yield(f) end,
  startTimer=function(s) local id=sim.next; sim.next=id+1; sim.timers[id]=sim.now+math.max(s or 0,.001); return id end,
  cancelTimer=function(id) sim.timers[id]=nil end,
  epoch=function() return 1791504000000+math.floor(sim.now*1000) end,time=function() return 0 end,
  clock=function() return sim.now end,getComputerID=function() return 1 end,getComputerLabel=function() return nil end,
  queueEvent=noop,date=os.date}
 env.os.pullEventRaw=function(f) return coroutine.yield(f) end
 env.sleep=noop
 env.settings={load=noop,get=function(_,d) return d end,set=noop,save=noop}
 local speaker={playNote=function() sim.sounds=sim.sounds+1; return true end,playSound=function() sim.sounds=sim.sounds+1; return true end,
  playAudio=function() sim.sounds=sim.sounds+1; return true end,stop=noop}
 local devices={top=monitor,left=speaker}
 local kinds={top='monitor',left='speaker'}
 env.peripheral={
  getNames=function() return {'top','left'} end,
  isPresent=function(n) return devices[n]~=nil end,
  getType=function(n) return kinds[n] end,
  hasType=function(n,k) return kinds[n]==k end,
  wrap=function(n) return devices[n] end,
  getName=function(p) for n,d in pairs(devices) do if d==p then return n end end error('not a peripheral') end,
  find=function(kind,filter)
   local found={}
   for n,d in pairs(devices) do if kinds[n]==kind and (not filter or filter(n,d)) then found[#found+1]=d end end
   return table.unpack(found)
  end,
 }
 local writer={write=function() sim.writes=sim.writes+1 end,writeLine=function() sim.writes=sim.writes+1 end,flush=noop,close=noop}
 env.fs={
  exists=function(p) return io.open(p:gsub('^/',''),'r')~=nil end,
  open=function(p,mode)
   if mode and (mode:find('w') or mode:find('a')) then return writer end
   local f=io.open(p:gsub('^/',''),'r'); if not f then return nil end
   local text=f:read('a'); f:close()
   return {readAll=function() return text end,close=noop}
  end,
  delete=function() sim.writes=sim.writes+1 end,move=function() sim.writes=sim.writes+1 end,
  copy=function() sim.writes=sim.writes+1 end,makeDir=noop,
  combine=function(a,b,...) local p=(a~='' and a..'/' or '')..b; if ... then return env.fs.combine(p,...) end return p end,
  getDir=function(p) return p:match('^(.*)/[^/]*$') or '' end,isDir=function() return false end,list=function() return {} end,
 }
 env.rednet={open=noop,close=noop,isOpen=function() return false end,broadcast=noop,send=noop,receive=noop,host=noop,unhost=noop,lookup=function() return nil end}
 env.textutils={serialize=function() return '' end,unserialize=function() return nil end,serializeJSON=function() return '{}' end,unserializeJSON=function() return nil end}
 env.http=nil
 -- require for cc-arcade (root '.') and for a furball game's folder.
 local function loader(root,fallback,where)
  local loaded={}
  where=where or env
  return function(name)
   if loaded[name]~=nil then return loaded[name] end
   local path=root..'/'..name:gsub('%.','/')..'.lua'
   local fn=loadfile(path,'t',where)
   if not fn and fallback then return fallback(name) end
   assert(fn,'no module '..name..' at '..path)
   local value=fn(name); loaded[name]=value==nil and true or value; return loaded[name]
  end
 end
 env.require=loader('.')
 env.gameRequire=function(folder)
  local child=setmetatable({},{__index=env})
  child.require=loader('../computercraft_scripts/'..folder,env.require,child)
  return child.require
 end
 return env
end
local FOLDER={pineball='pine-ball',pinelinks='pine-links',pinelanes='pine-lanes',pinedungeon='pine-dungeon',pineface='pine-face'}
local GAMES={'pineball','pinelinks','pinelanes','pinedungeon','pineface','pineslots','pinejack','pinebox','wordle','race'}
local function save(monitor,name)
 local path=('%s/%s.json'):format(out,name)
 local f=assert(io.open(path,'w')); f:write(monitor.dump()); f:close(); print('wrote '..path)
end
-- Run one demo for seconds, saving the screen at each time in shots.
local function demo(game,seconds,shots,touchAt)
 local monitor=screen.new(W,H)
 local env=computer(monitor)
 local sim=env.sim
 local harness=env.require('attract.harness')
 local spec=env.require('attract.demos.'..game)
 local ctx={title=game}
 if FOLDER[game] then ctx.require=env.gameRequire(FOLDER[game]) end
 local result,why
 local co=coroutine.create(function()
  result,why=harness.demo(spec,{target=monitor,seconds=seconds,monitorName='top',clock=function() return sim.now end,
   pull=function() return coroutine.yield() end,ctx=ctx})
 end)
 local function send(...) local ok,err=coroutine.resume(co,...); if not ok then error(err,0) end end
 send()
 local shot=1
 while coroutine.status(co)~='dead' do
  if touchAt and sim.now>=touchAt then touchAt=nil; send('monitor_touch','top',5,5)
  else
   local id,at
   for k,v in pairs(sim.timers) do if not at or v<at then id,at=k,v end end
   if not id then fail(game..': nothing left to wait for'); break end
   while shots[shot] and shots[shot]<=at do
    sim.now=shots[shot]; save(monitor,game..'-'..shot)
    if H<30 and not monitor.getLine(H):find('TOUCH TO PLAY',1,true) then fail(game..': no TOUCH TO PLAY band at '..shots[shot]..'s') end
    shot=shot+1
   end
   sim.timers[id]=nil; sim.now=at
   send('timer',id)
  end
 end
 return result,why,sim,monitor
end
for _,game in ipairs(GAMES) do
 if not only or only==game then
  local ok,result,why,sim,monitor=pcall(demo,game,40,{6,18,32})
  if not ok then fail(game..' crashed the harness: '..tostring(result))
  else
   if why then fail(game..' demo stopped: '..tostring(why)) end
   if result~='done' then fail(game..' ended with '..tostring(result)) end
   if sim.sounds>0 then fail(game..' made '..sim.sounds..' sounds') end
   if sim.writes>0 then fail(game..' wrote files '..sim.writes..' times') end
   print(('PASS %s (%s)'):format(game,tostring(result)))
  end
 end
end
-- A touch ends a demo at once.
if not only or only=='touch' then
 local ok,result=pcall(demo,'pinejack',40,{},3)
 if not ok or result~='play' then fail('a touch did not end the demo: '..tostring(result)) else print('PASS touch ends the demo') end
end
-- The title card.
if not only or only=='title' then
 local monitor=screen.new(W,H)
 local env=computer(monitor)
 env.require('casino.palette').apply(monitor)
 for _,game in ipairs(GAMES) do
  local app=env.require('attract.app')
  local item=app.games[game]; item.name=game
  local card=env.require('attract.title').new(monitor,item)
  card:draw(1.3)
  save(monitor,'title-'..game)
 end
end
if #problems>0 then print(#problems..' problem(s)'); os.exit(1) end
print('All attract demos passed')
