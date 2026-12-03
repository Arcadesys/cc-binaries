-- The practice table: the whole race house on this one computer, with pretend
-- players, so the betting kiosk and its "WHO ARE YOU?" screen can be tried in
-- CraftOS-PC with no bank or cashier. NEW PLAYER works too (kept in memory only). It talks like derby/client.lua (read, mutate, retry), so the kiosk and the
-- race wall can't tell it apart from the real house. Nothing here is saved and none of
-- it is real money: each pretend player starts with 100 credits and is topped back up
-- between races.
--
--   race practice    the kiosk on this screen, and the race on an attached monitor
local house=require('derby.house')
local ledger=require('derby.ledger')
local M={}
M.STARTING=100
M.BETTING=300 -- tenths: thirty seconds to bet once the first ticket is in
M.players={
 {account='alpha',name='ALPHA',mascot='fox'},
 {account='bravo',name='BRAVO',mascot='bear'},
 {account='delta',name='DELTA',mascot='wolf'},
}

-- options: clock() -> milliseconds, odds, players, seed.
function M.new(options)
 options=options or {}
 local clock=options.clock or function() return os.epoch('utc') end
 local s=house.new(options.odds or require('derby.odds'))
 s.betting=options.betting or M.BETTING
 s.bank=10000000 -- the pretend house can always cover a ticket
 local players=options.players or M.players
 for _,p in ipairs(players) do s.accounts[p.account]={name=p.name,balance=M.STARTING,player=true,mascot=p.mascot} end
 local seed=options.seed or (clock()%100000)
 local last=clock()
 house.tick(s,seed) -- the first race opens straight away
 local counter=0
 local api={state=s,players=players}
 -- Pretend players never run dry: below the largest stake, between races, back to 100.
 local function topUp()
  local race=s.race
  for id,a in pairs(s.accounts) do
   if a.balance<20 and not (race and race.tickets[id] and race.phase~='RESULT') then a.balance=M.STARTING end
  end
 end
 -- Run the house clock up to now, ten ticks a second (at most a minute at once).
 local function advance()
  local now=clock()
  local n=math.floor((now-last)/100)
  if n<=0 then return end
  last=last+n*100
  for _=1,math.min(n,600) do seed=seed+1; house.tick(s,seed) end
  topUp()
 end
 api.advance=advance
 function api:read(q)
  advance()
  if type(q)~='table' then return {ok=false,error='Invalid request'} end
  if q.op=='snapshot' then return house.snapshot(s,q.account) end
  if q.op=='lookup' or q.op=='players' then return ledger.apply(s,q) end
  return {ok=false,error='Practice table: no '..tostring(q.op)}
 end
 function api:mutate(q)
  advance()
  counter=counter+1; q.id='practice:'..counter
  if q.op=='bet' then
   if not s.race then house.tick(s,seed) end
   return house.bet(s,q)
  end
  if q.op=='register' or q.op=='mascot' then
   local r=ledger.apply(s,q)
   if r.ok and q.op=='register' then s.accounts[r.account].balance=M.STARTING end
   return r
  end
  return {ok=false,error='Practice table: no '..tostring(q.op)}
 end
 function api:retry() return {ok=true} end
 function api:localState() return {rounds={}} end
 return api
end

-- Who is at the practice kiosk: kept in memory, never in /casino-player.json, so
-- practice never signs anyone in for real. Returns the kiosk options.
function M.seat(table_)
 local current
 local dir=require('derby.players').directory(table_)
 function dir.signIn(p) current=p end
 return {directory=dir,card=function() return current end,practice=true}
end

-- Kiosk on t (the terminal), race on wall (a monitor) if there is one.
function M.run(t,wall)
 local table_=M.new()
 local opts=M.seat(table_)
 opts.ignoreMonitor=wall~=nil
 local station=require('derby.station')
 local kiosk=function() station.run(table_,t,opts) end
 if not wall then return kiosk() end
 local display=function() require('derby.app').display(table_,wall,false,false,{keepKeys=true}) end
 parallel.waitForAny(kiosk,display)
end
return M
