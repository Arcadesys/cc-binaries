-- Screenshots of the casino games' real renderers on a pretend monitor.
-- Run from cc-arcade: lua5.4 tools/screens/shoot.lua OUTDIR [WIDTH HEIGHT]
-- Then: python3 tools/screens/png.py OUTDIR  (turns each .json dump into a .png)
-- The games run unchanged with a pretend 100-credit card; sound is switched off.
local out=arg[1] or 'screens'
local W,H=tonumber(arg[2] or 51),tonumber(arg[3] or 19)
local root='.'
local screen=dofile(root..'/tools/screens/screen.lua')
local bitlib=bit32 or assert(load([[local M={}; local function u(n) return math.floor(n)%4294967296 end
 function M.band(a,b) return u(a)&u(b) end
 function M.bor(a,b) return u(a)|u(b) end
 function M.bxor(a,b) return u(a)~u(b) end
 function M.bnot(a) return (~u(a))&0xffffffff end
 function M.btest(a,b) return M.band(a,b)~=0 end
 function M.rshift(a,b) if b>=32 then return 0 end return u(a)>>b end
 function M.lshift(a,b) if b>=32 then return 0 end return (u(a)<<b)&0xffffffff end
 return M]]))()
local noop=function() end
-- A fresh copy of every module for each game, as on a real computer.
local function computer(monitor)
 local env=setmetatable({bit32=bitlib},{__index=_G}); env._G=env
 env.keys=setmetatable({},{__index=function(t,k) rawset(t,k,k); return k end})
 env.colors={}
 for i,name in ipairs({'white','orange','magenta','lightBlue','yellow','lime','pink','gray','lightGray','cyan','purple','blue','brown','green','red','black'}) do env.colors[name]=math.tointeger(2^(i-1)) end
 env.colours=env.colors
 local current=monitor
 env.term={current=function() return current end,redirect=function(t) local old=current; current=t; return old end,
  getSize=function() return current.getSize() end}
 env.window={create=function(parent,x,y,w,h) return screen.window(parent,x,y,w,h) end}
 env.os={pullEvent=function() return coroutine.yield() end,startTimer=function() return 1 end,epoch=function() return 0 end,time=function() return 0 end,clock=os.clock}
 env.os.pullEventRaw=env.os.pullEvent
 env.settings={load=noop,get=function(_,d) return d end,set=noop,save=noop}
 env.fs={exists=function() return false end}
 local loaded,stubs={},{['casino.sound']=function() return {play=noop,tick=noop} end}
 function env.require(name)
  if stubs[name]~=nil then return stubs[name] end
  if loaded[name]~=nil then return loaded[name] end
  local fn,err=loadfile(root..'/'..name:gsub('%.','/')..'.lua','t',env); assert(fn,err)
  local value=fn(name); loaded[name]=value==nil and true or value; return loaded[name]
 end
 return env
end
-- A pretend card holding 100 credits that always reaches the house.
local function wallet()
 local s={name='Test Card',balance=100,account='test-card'}
 local w={mode='test',title='TEST MODE'}
 local n=0
 function w:session() return s end
 function w:refresh() return false end
 function w:begin(stake) if s.balance<stake then return nil,'Not enough credits' end s.balance=s.balance-stake; n=n+1; return {round='r'..n,stake=stake} end
 function w:increase(r,stake) s.balance=s.balance-stake; return true end
 function w:settle(r,amount) s.balance=s.balance+amount; return true end
 function w:refund(r) s.balance=s.balance+(r.stake or 0); return true end
 function w:retry() return true end
 function w:cashout() return s.balance end
 return w
end
-- Run a game; shots is a list of {name, steps...} where a step is a key name, a
-- number of seconds to let pass, or {touch=x,y}.
local function shoot(game,module,options,shots,w,h)
 local monitor=screen.new(w or W,h or H)
 local env=computer(monitor)
 local now=0
 options.target=monitor; options.wallet=wallet(); options.clock=function() return now end
 options.sound={play=noop,tick=noop}
 options.button=function() end
 local co=coroutine.create(function() return env.require(module).run(options) end)
 local function send(...) local ok,err=coroutine.resume(co,...); assert(ok,err) end
 local function tick(seconds) for _=1,math.floor(seconds*20+.5) do now=now+.05; send('timer',1) end end
 send(); tick(1)
 for _,shot in ipairs(shots) do
  for _,step in ipairs(shot.steps or {}) do
   if type(step)=='number' then tick(step)
   elseif type(step)=='table' then send('monitor_touch','top',step[1],step[2]); tick(.1)
   else send('key',env.keys[step]); tick(.1) end
  end
  tick(.1)
  local path=('%s/%s-%s.json'):format(out,game,shot.name)
  local f=assert(io.open(path,'w')); f:write(monitor.dump()); f:close()
  print('wrote '..path)
 end
end
local function stacked(list)
 return function()
  local shoe={cards={},next=1}
  for _,c in ipairs(list) do local r,s=c:match('^(%w+):(%a)$'); shoe.cards[#shoe.cards+1]={rank=r,suit=s} end
  while #shoe.cards<312 do shoe.cards[#shoe.cards+1]={rank='2',suit='C'} end
  return shoe
 end
end
local function dice(values)
 local seed=7
 return function(lo,hi)
  if lo==1 and hi==6 and #values>0 then return table.remove(values,1) end
  seed=(seed*1103515245+12345)%2147483648; return lo+seed%(hi-lo+1)
 end
end
local which=arg[4]
local function want(name) return not which or which==name end
if want('pinejack') then
 -- A pair of eights against a dealer six: HIT, STAND, DOUBLE and SPLIT all show.
 shoot('pinejack','pinejack.game',{newShoe=stacked({'8:H','6:D','8:S','10:C','3:H','K:S','10:D','9:C'})},{
  {name='1-bet',steps={}},
  {name='2-decide',steps={'two',4}},
  {name='3-split',steps={'four',4}},
  {name='4-result',steps={'three',3,'two',6}},
 })
end
if want('pineslots') then
 shoot('pineslots','pineslots.machine',{random=function(lo) return lo end,controls={poll=function() return {} end,key=function(_,k) return ({space='arm',one='bet',two='max',three='arm',four='cash'})[k] end}},{
  {name='1-ready',steps={}},
  {name='2-maxbet',steps={'two',.3}},
  {name='3-win',steps={'three',3.5}},
 })
end
if want('pinebox') then
 shoot('pinebox','pinebox.game',{random=dice({4,5,3,3})},{
  {name='1-bet',steps={}},
  {name='2-players',steps={'two',.5}},
  {name='3-roll',steps={'left',.3,'two',.5,'two',1}},
  {name='4-take',steps={'two',6}},
 })
end
