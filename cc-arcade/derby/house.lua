local ledger=require('derby.ledger')
local sim=require('derby.sim')
local M={}
-- Betting between races: the house waits for the first bet, then gives everyone this
-- long (tenths of a second, two minutes) to place theirs before the race starts.
M.betting=1200
-- A house can set its own window (s.betting, tenths): the practice table uses a short one.
local function window(s) return s.betting or M.betting end
function M.new(odds)
 local s=ledger.new(); s.raceNumber=0; s.paused=false; s.odds=odds
 return s
end
function M.nextRace(s,seed)
 s.raceNumber=s.raceNumber+1
 s.race={id='race-'..s.raceNumber,phase='OPEN',elapsed=0,seed=seed,tickets={},payouts=s.odds.payouts,places=s.odds.places,oddsVersion=s.odds.version}
end
function M.bet(s,q)
 -- A malformed registered-client request must not stop the host when building
 -- the round ID below. Reject missing/non-string/unknown accounts before use.
 if type(q.account)~='string' or not s.accounts[q.account] then return {ok=false,error='Unknown account'} end
 s.ticketReceipts=s.ticketReceipts or {}
 local receipt=s.ticketReceipts[q.id]
 if receipt then
  if receipt.account==q.account and receipt.race==q.race and receipt.horse==q.horse and receipt.stake==q.stake then return {ok=true,ticket=receipt.ticket} end
  return {ok=false,error='Transaction reused with different ticket'}
 end
 local race=s.race
 if not race or race.id~=q.race or race.phase~='OPEN' or s.paused then return {ok=false,error='Betting is closed'} end
 local old=race.tickets[q.account]
 if old then
  if old.transaction==q.id and old.horse==q.horse and old.stake==q.stake then return {ok=true,ticket=old} end
  return {ok=false,error='One confirmed ticket per account per race'}
 end
 if type(q.horse)~='number' or q.horse%1~=0 or q.horse<1 or q.horse>sim.count then return {ok=false,error='Choose a car'} end
 if q.stake~=5 and q.stake~=10 and q.stake~=20 then return {ok=false,error='Choose 5, 10 or 20 credits'} end
 local payout=race.payouts[q.horse][tostring(q.stake)]
 local round=race.id..':'..q.account
 local r=ledger.apply(s,{op='reserve',id=q.id,round=round,account=q.account,stake=q.stake,maximum=math.max(q.stake,payout),game='derby',owner='host'})
 if not r.ok then return r end
 -- Money back for 2nd and 3rd (4th gets nothing), fixed when the ticket is sold.
 local back=race.places and race.places[tostring(q.stake)]
 local ticket={horse=q.horse,stake=q.stake,returns=payout,second=back and back[1] or nil,third=back and back[2] or nil,round=round,transaction=q.id}
 race.tickets[q.account]=ticket
 s.ticketReceipts[q.id]={account=q.account,race=q.race,horse=q.horse,stake=q.stake,ticket=ticket}
 return {ok=true,ticket=ticket,balance=r.balance}
end
-- What a ticket pays for its car's finishing place.
function M.won(t,order)
 if order[1]==t.horse then return t.returns end
 if order[2]==t.horse then return t.second or 0 end
 if order[3]==t.horse then return t.third or 0 end
 return 0
end
local function settle(s,cancel)
 local race=s.race
 for account,t in pairs(race.tickets) do
  local r=ledger.apply(s,{op=cancel and 'refund' or 'settle',id=race.id..':result:'..account,round=t.round,account=account,
   amount=not cancel and M.won(t,race.sim.order) or 0,owner='host'})
  assert(r.ok,r.error)
  t.paid=r.paid
 end
 race.phase=cancel and 'CANCELLED' or 'RESULT'; race.elapsed=0
 if not cancel then s.podium=M.podium(s,race) end
end
-- The podium: how the last race finished and who bet on whom, by the name on each
-- player's account, with what each got back (paid) against their stake. Biggest
-- winners first; at most M.podiumSize players so the snapshot stays small.
M.podiumSize=12
function M.podium(s,race)
 local bets={}
 for account,t in pairs(race.tickets) do
  local a=s.accounts[account]
  bets[#bets+1]={name=a and a.name or 'PLAYER',horse=t.horse,stake=t.stake,paid=t.paid or 0}
 end
 table.sort(bets,function(x,y)
  local nx,ny=x.paid-x.stake,y.paid-y.stake
  if nx~=ny then return nx>ny end
  return tostring(x.name)<tostring(y.name)
 end)
 local more=math.max(0,#bets-M.podiumSize)
 for i=#bets,M.podiumSize+1,-1 do bets[i]=nil end
 local order={}; for k,i in ipairs(race.sim and race.sim.order or {}) do order[k]=i end
 return {id=race.id,order=order,bets=bets,more=more>0 and more or nil}
end
-- How long the result (and the podium) stays up before the next race opens, in tenths.
M.resultTime=300
function M.cancel(s)
 if not s.race or (s.race.phase~='OPEN' and s.race.phase~='LOCKED') then return {ok=false,error='Only unstarted races can be cancelled'} end
 if next(s.pending) then return {ok=false,error='Reconcile cashier first'} end
 settle(s,true); return {ok=true}
end
function M.tick(s,seed)
 if s.paused or next(s.pending) then return end
 if not s.race then M.nextRace(s,seed); return end
 local r=s.race
 -- No clock while betting is open and nobody has bet yet: the countdown starts with
 -- the first ticket.
 if r.phase=='OPEN' and not next(r.tickets) then r.elapsed=0; return end
 r.elapsed=r.elapsed+1 -- tenths, advanced by the host only
 if r.phase=='OPEN' and r.elapsed>=window(s) then r.phase='LOCKED'; r.elapsed=0; r.sim=sim.new(r.seed)
 elseif r.phase=='LOCKED' and r.elapsed>=50 then r.phase='RUNNING'; r.elapsed=0
 elseif r.phase=='RUNNING' then sim.step(r.sim); if #r.sim.order==sim.count then settle(s,false) end
 elseif (r.phase=='RESULT' or r.phase=='CANCELLED') and r.elapsed>=(r.phase=='RESULT' and M.resultTime or 150) then M.nextRace(s,seed) end
end
-- Every car at the start line, each in its own lane.
function M.zeros() local t={}; for i=1,sim.count do t[i]=0 end return t end
function M.grid() local t={}; for i=1,sim.count do t[i]=i-1 end return t end
-- After an update that changes the race (three horses to four cars): use the new odds
-- from the next race on, and refund an unfinished race that used the old race or odds,
-- since it can't be replayed or paid fairly. Returns true if it refunded a race.
function M.retire(s,odds)
 if odds and (not s.odds or s.odds.version~=odds.version) then s.odds=odds end
 local race=s.race
 if not race then return false end
 local stale=(race.sim and race.sim.version~=sim.version) or (s.odds and race.oddsVersion~=s.odds.version)
 if not stale then return false end
 -- A finished race is already paid: go straight to the next one.
 if race.phase=='RESULT' or race.phase=='CANCELLED' then M.nextRace(s,(race.seed or 0)+1); return true end
 for account,t in pairs(race.tickets or {}) do
  local r=ledger.apply(s,{op='refund',id=race.id..':result:'..account,round=t.round,account=account,owner='host'})
  assert(r.ok,r.error); t.paid=r.paid
 end
 race.sim=nil; race.phase='CANCELLED'; race.elapsed=0
 race.payouts=s.odds and s.odds.payouts or race.payouts; race.places=s.odds and s.odds.places or race.places; race.oddsVersion=s.odds and s.odds.version or race.oddsVersion
 return true
end
function M.snapshot(s,account)
 local r=s.race
 if not r then return {ok=true,paused=s.paused} end
 local seconds=r.phase=='OPEN' and math.ceil((window(s)-r.elapsed)/10) or r.phase=='LOCKED' and math.ceil((50-r.elapsed)/10) or 0
 local contact=r.sim and sim.contact(r.sim) or {}
 local waiting=(r.phase=='OPEN' and not next(r.tickets)) or nil
 return {ok=true,id=r.id,phase=r.phase,waiting=waiting,paused=s.paused or next(s.pending)~=nil,seconds=seconds,payouts=r.payouts,places=r.places,
  positions=r.sim and sim.positions(r.sim) or M.zeros(),lanes=r.sim and sim.lanesOf(r.sim) or M.grid(),tick=r.sim and r.sim.tick or 0,
  states=contact.states,clips=contact.clips,crashes=contact.crashes,
  order=r.sim and r.sim.order or {},ticket=account and r.tickets[account] or nil,oddsVersion=r.oddsVersion,podium=s.podium}
end
return M
