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
 env.os={pullEvent=function() return coroutine.yield() end,startTimer=function() return 1 end,epoch=function() return 0 end,time=function() return 0 end,clock=os.clock,date=os.date}
 env.os.pullEventRaw=env.os.pullEvent
 env.settings={load=noop,get=function(_,d) return d end,set=noop,save=noop}
 env.peripheral={getName=function() return 'top' end,find=function() end,wrap=function() end}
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
 local s={name='ROBIN',balance=100,account='robin',mascot='fox'}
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
 options.target=monitor; options.wallet=options.free and env.require('casino.wallet').exhibition(options.free) or wallet(); options.clock=function() return now end
 options.sound={play=noop,tick=noop}
 options.button=function() end
 -- PAD=1: the computer's own 51 x 19 screen is the controller (casino/buttons.lua).
 local pad
 if os.getenv('PAD') then
  local b=env.require('casino.buttons'); pad=screen.new(51,19); b.pad=pad; b.popup=game=='pinejack'
 end
 local co=coroutine.create(function() return env.require(module).run(options) end)
 local function send(...) local ok,err=coroutine.resume(co,...); assert(ok,err) end
 local function tick(seconds) for _=1,math.floor(seconds*20+.5) do now=now+.05; send('timer',1) end end
 send(); tick(1)
 for _,shot in ipairs(shots) do
  for _,step in ipairs(shot.steps or {}) do
   if type(step)=='number' then tick(step)
   elseif type(step)=='table' then send('monitor_touch','top',step[1],step[2]); tick(.1)
   elseif #step==1 then send('char',step); tick(.1)
   else send('key',env.keys[step]); tick(.1) end
  end
  tick(.1)
  local path=('%s/%s-%s.json'):format(out,game,shot.name)
  local f=assert(io.open(path,'w')); f:write(monitor.dump()); f:close()
  print('wrote '..path)
  if pad then
   path=('%s/%s-%s-pad.json'):format(out,game,shot.name)
   f=assert(io.open(path,'w')); f:write(pad.dump()); f:close()
  end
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
if want('pineroulette') then
 -- Chips on ODD, 11-15 and 0, then a spin that lands on 13 (ODD, 11-15).
 shoot('pineroulette','pineroulette.game',{random=function(lo,hi) if lo==0 and hi==15 then return 13 end return lo end},{
  {name='1-empty',steps={}},
  {name='2-bets',steps={'o','o','c','g','one','e'}},
  {name='3-spinning',steps={'s',1.5}},
  {name='4-landing',steps={3}},
  {name='5-result',steps={2}},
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
  {name='5-tap-tile',steps={{19,14}}},
 })
end
if want('pinebox-free') then
 -- The Arcade: free play for 1 to 4. The whole four-player game is slow to draw, so it
 -- plays only when asked for by name (tests/touch_buttons.lua draws every game).
 local shots={
  {name='1-players',steps={}},
  {name='2-roll',steps={'four',1}},
  {name='3-take',steps={'two',6}},
  {name='4-turn-four',steps={'two',1,'two',6,'two',1,'two',9,'two',6,'two',1,'two',9,'two',6,'two',1,'two',9}},
  {name='5-winner',steps={'two',6,'two',1,'two',6,'two',1,'two',7}},
  {name='6-again',steps={5}},
 }
 if not which then shots={shots[1],shots[2]} end
 shoot('pinebox-free','pinebox.game',{free='PINE SHUT THE BOX',random=dice({4,5,1,1,1,1, 1,1,1,1, 1,1,1,1, 6,6,1,1,1,1})},shots)
end
if want('pinewords') then
 -- Day one's word is STONE: one guess in, one being typed.
 shoot('pinewords','pinewords.app',{now=function() return 1791504000000 end,args={'--monitor','top'}},{
  {name='1-guessing',steps={'c','r','a','n','e','enter',3,'s','t'}},
 })
end
if want('race') then
 -- The race wall: a practice race played tick by tick through the real renderer.
 local monitor=screen.new(W,H)
 local env=computer(monitor)
 env.os.epoch=function() return 0 end
 local sim=env.require('derby.sim'); local odds=env.require('derby.odds')
 local view=env.require('derby.render').new(monitor)
 local race=sim.new(tonumber(os.getenv('RACE_SEED') or 31))
 local now=0
 local function frame(phase,seconds)
  local contact=sim.contact(race)
  view:draw({phase=phase,id='race-12',states=contact.states,clips=contact.clips,crashes=contact.crashes,positions=sim.positions(race),lanes=sim.lanesOf(race),order=race.order,tick=race.tick,seconds=seconds,payouts=odds.payouts,places=odds.places},now,false)
 end
 local function save(name)
  local path=('%s/race-%s.json'):format(out,name)
  local f=assert(io.open(path,'w')); f:write(monitor.dump()); f:close(); print('wrote '..path)
 end
 frame('OPEN',42); save('1-betting')
 local shots={[40]='2-start',[150]='3-racing',[230]='4-racing',[320]='5-racing'}
 while #race.order<sim.count do
  sim.step(race); now=now+.1
  frame('RUNNING',0)
  if shots[race.tick] then save(shots[race.tick]) end
  -- And the first crash and the first spin, as they happen and a moment later.
  for _,e in ipairs(race.events) do
   if e.tick==race.tick and (e.kind=='crash' or e.kind=='spin') and not shots[e.kind] then
    shots[e.kind]=true; shots[race.tick+4]='7-'..e.kind..'-a'; shots[race.tick+16]='7-'..e.kind..'-b'
   end
  end
 end
 for _=1,10 do now=now+.1; frame('RESULT',0) end
 save('6-result')
end
if want('kiosk') then
 -- The touch betting kiosk under the wall, with a pretend house and a 100-credit card.
 local monitor=screen.new(W,H)
 local env=computer(monitor)
 env.os.epoch=function() return 0 end
 local sim=env.require('derby.sim'); local odds=env.require('derby.odds')
 local race=sim.new(31)
 local snap={ok=true,id='race-12',phase='OPEN',paused=false,seconds=42,payouts=odds.payouts,places=odds.places,positions={0,0,0,0},lanes={0,1,2,3},order={},tick=0}
 local balance=100
 local client={}
 function client:read(q)
  if q.op=='lookup' then return {ok=true,account=q.account,name='TEST',balance=balance} end
  local r={}; for k,v in pairs(snap) do r[k]=v end; return r
 end
 function client:mutate(q)
  local pays=odds.payouts[q.horse][tostring(q.stake)]
  local back=odds.places[tostring(q.stake)]
  snap.ticket={horse=q.horse,stake=q.stake,returns=pays,second=back[1],third=back[2],round='race-12:test',transaction='1'}; balance=balance-q.stake
  return {ok=true,ticket=snap.ticket,balance=balance}
 end
 local k=env.require('derby.station').new(client,monitor,{card=function() return {account='test-card'} end})
 local function save(name)
  k:draw()
  local path=('%s/kiosk-%s.json'):format(out,name)
  local f=assert(io.open(path,'w')); f:write(monitor.dump()); f:close(); print('wrote '..path)
 end
 local station=env.require('derby.station')
 k:refresh(); save('1-pick')
 local tiles=station.tiles(W,H); k:touch(5,tiles[2].y1+1); save('2-stake')
 k:key(env.keys.three); save('3-review')
 k:key(env.keys.two); k.status=''; save('4-ticket')
 snap.phase='RUNNING'; while race.tick<230 do sim.step(race) end
 snap.positions=sim.positions(race); snap.seconds=0; k:refresh(); save('5-racing')
 while #race.order<4 do sim.step(race) end
 snap.phase='RESULT'; snap.positions=sim.positions(race); snap.order=race.order; k:refresh(); save('6-result')
end
-- The kiosk on the practice table: pretend players, the player's mascot and name up top.
if want('kiosk-cards') then
 local monitor=screen.new(W,H)
 local env=computer(monitor)
 local clock=0
 env.os.epoch=function() return clock end
 local practice=env.require('derby.practice')
 local tbl=practice.new({clock=function() return clock end,seed=11})
 local seat=practice.seat(tbl)
 local k=env.require('derby.station').new(tbl,monitor,seat)
 local function save(name)
  k:draw()
  local path=('%s/cards-%s.json'):format(out,name)
  local f=assert(io.open(path,'w')); f:write(monitor.dump()); f:close(); print('wrote '..path)
 end
 k:refresh(); save('0-nobody')
 seat.directory.signIn(practice.players[1])
 k:refresh(); save('1-player1-pick')
 k:pick(2); save('2-player1-stake')
 k:choose(3); save('3-player1-review')
 k:choose(2); k.status=''; save('4-player1-ticket')
 seat.directory.signIn(practice.players[2]); k:refresh(); save('5-player2-pick')
 for _=1,400 do if tbl.state.race.phase=='RESULT' then break end; clock=clock+5000; tbl.advance() end
 seat.directory.signIn(practice.players[1]); k:refresh(); save('6-player1-result')
end
-- The podium on the race wall after the finish: placings and who bet on whom.
if want('podium') then
 local monitor=screen.new(W,H)
 local env=computer(monitor)
 env.os.epoch=function() return 0 end
 local sim=env.require('derby.sim')
 local view=env.require('derby.render').new(monitor)
 local race=sim.run(31)
 local podium={id='race-12',order=race.order,bets={
  {name='AUSTEN',horse=race.order[1],stake=20,paid=env.require('derby.odds').payouts[race.order[1]]['20']},{name='GUEST 2',horse=race.order[2],stake=10,paid=5},
  {name='GUEST 3',horse=race.order[4],stake=5,paid=0}}}
 local v={phase='RESULT',id='race-12',positions={1,1,1,1},lanes=sim.lanesOf(race),order=race.order,tick=race.tick,podium=podium}
 view:draw(v,0,false); view:draw(v,10,false)
 local path=('%s/podium.json'):format(out)
 local f=assert(io.open(path,'w')); f:write(monitor.dump()); f:close(); print('wrote '..path)
end
