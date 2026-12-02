-- A pretend ComputerCraft computer for the screen tools: a monitor called 'top', a speaker
-- called 'left' that counts sounds, a pretend clock with real timers, file writes counted
-- (never made), and files read from this repository. Run from cc-arcade.
local screen=dofile('tools/screens/screen.lua')
local M={}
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
-- One pretend computer: a monitor called 'top', a speaker called 'left', a pretend clock
-- with real timers, and files read from this repository.
function M.computer(monitor)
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
-- Run spec's demo on a fresh W x H computer. Calls each(now, monitor) whenever the clock
-- passes a time in shots (in order). Returns result, why, sim, monitor.
function M.demo(game,W,H,seconds,shots,each,touchAt)
 local monitor=screen.new(W,H)
 local env=M.computer(monitor)
 local sim=env.sim
 local harness=env.require('attract.harness')
 local spec=env.require('attract.demos.'..game)
 local ctx={title=game}
 if M.FOLDER[game] then ctx.require=env.gameRequire(M.FOLDER[game]) end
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
   if not id then error(game..': nothing left to wait for',0) end
   while shots[shot] and shots[shot]<=at do
    sim.now=shots[shot]; each(shots[shot],monitor,shot)
    shot=shot+1
   end
   sim.timers[id]=nil; sim.now=at
   send('timer',id)
  end
 end
 return result,why,sim,monitor
end
M.FOLDER={pineball='pine-ball',pinelinks='pine-links',pinelanes='pine-lanes',pinedungeon='pine-dungeon',pineface='pine-face'}
M.GAMES={'pineball','pinelinks','pinelanes','pinedungeon','pineface','pineslots','pinejack','pinebox','pineroulette','wordle','race'}
return M
