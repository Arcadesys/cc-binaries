local store=require('derby.store')
local ledger=require('derby.ledger')
local house=require('derby.house')
local currency=require('derby.currency')
local card=require('derby.card')
local sign=require('derby.sign')
local records=require('derby.records')
local M={}
-- The house bank keeps numbers only: balances, rounds, records and how many items
-- back the credits. It has no chests. For a cash in or out it answers with a
-- transfer (what to take or give); the cashier moves the items with its own storage
-- connection and reports the count with op 'complete'.
-- Requests that spend or reveal an account's credits must carry its card's key and disk ID.
-- Settle, refund, increase and roundStatus act on a round the requesting computer already
-- owns, so they keep working after a card is pulled mid-round.
local CARD_CHECKED={history=true,lookup=true,reserve=true,bet=true,exchange=true,deposit=true,withdraw=true,snapshot=true,bindCard=true}
function M.new(storage,config,wrap)
 local s=storage:get()
 assert(s.version==1 or s.version==2,'Unsupported saved ledger version; restore compatible runtime/state offline')
 -- Reconstruct exact floating-point state instead of trusting JSON-rounded positions.
 -- An update that changes the race (three horses to four cars) refunds the race that
 -- was in progress instead of refusing to start, and the new odds apply from then on.
 local retired=house.retire(s,require('derby.odds'))
 if s.race and s.race.sim and not retired then
  local sim=require('derby.sim')
  local restored=sim.new(s.race.seed)
  for _=1,s.race.sim.tick do sim.step(restored) end
  s.race.sim=restored
 end
 if s.version==2 then
  currency.validate(s.currency)
  assert(s.bank==currency.value(s.currency,s.stock),'Saved currency stock/value mismatch')
  assert(ledger.available(s)>=0,'Saved currency ledger is unbacked')
 end
 local api={}
 -- The old diamond-only ledger (version 1) moves plain diamonds.
 local DIAMOND={itemId='minecraft:diamond',depositEnabled=true,redeemEnabled=true,unitsPerItem=1,identity={allowNoNbt=true,nbtHashes={},metadata={}}}
 -- What the cashier must do for a pending transfer: take items in or give them out.
 local function transferFor(id)
  local p=s.pending[id]
  return {ok=true,transfer={id=id,kind=(p.kind=='deposit' and 'deposit' or 'redeem'),items=p.requestedItems or p.amount,
   entryId=p.entryId,entry=store.copy(p.entry or DIAMOND),account=p.account}}
 end
 local function whole(n,max) return type(n)=='number' and n==n and n>=0 and n%1==0 and n<=(max or 1000000000) end
 -- Finished games leave state.journal; their lines go to today's record file once
 -- the save holding their totals is safe. A full disk loses lines, never balances.
 local function commit(nextState)
  local now=os.epoch('utc')
  local lines=records.drain(nextState,now)
  storage:save(nextState); s=nextState
  records.write(lines,now)
 end

 local function denied(message) return {ok=false,error=message} end
 local hashes={} -- key -> hash, so a busy host hashes each card once per run
 local function hashOf(key)
  if not hashes[key] then hashes[key]=card.hash(key) end
  return hashes[key]
 end
 -- Returns nil when the card may act on the account, or the reason it may not.
 local function cardProblem(q,role,ctx)
  local a=type(q.account)=='string' and s.accounts[q.account]
  if not a then return nil end -- the ledger reports unknown accounts itself
  if not a.cardHash then
   -- The cashier may read an old card and secure it. Everywhere else an old card is
   -- refused unless the operator has set legacyCards in the host configuration.
   if role=='cashier' and (q.op=='lookup' or q.op=='bindCard') then return nil end
   if config.legacyCards==true then return nil end
   return 'Old card: visit the cashier once to secure it'
  end
  local c=q.card
  local bad='Card not recognised. Use the card the cashier issued.'
  if type(c)~='table' or c.disk~=a.diskID then return bad end
  if ctx and ctx.seq then
   -- Signed protocol: a proof made from the card's fingerprint and this message's seq.
   if not sign.same(c.proof,sign.cardProof(a.cardHash,ctx.station,ctx.seq,q.account)) then return bad end
  elseif type(c.key)~='string' or #c.key>128 or hashOf(c.key)~=a.cardHash then return bad end
 end
 function api:state() return store.copy(s) end
 -- ctx is set for signed (pine-casino-v2) messages: {seq=, station=}.
 function api:request(q,role,owner,ctx)
  if type(q)~='table' or type(q.op)~='string' then return denied('Invalid request') end
  if CARD_CHECKED[q.op] then
   local problem=cardProblem(q,role,ctx)
   if problem and q.op=='snapshot' then q=store.copy(q); q.account=nil
   elseif problem then return denied(problem) end
  end
  -- The key never reaches the ledger, its transaction log or idempotency fingerprints.
  if q.card~=nil then q=store.copy(q); q.card=nil end
  if q.op=='currency' then return {ok=true,apiVersion=s.version,policy=s.version==2 and store.copy(s.currency) or nil} end
  if q.op=='snapshot' then return house.snapshot(s,q.account) end
  if q.op=='lookup' or q.op=='status' or q.op=='roundStatus' then return ledger.apply(s,q) end
  if q.op=='history' then return records.history(s,q.account) end
  if role=='display' then return denied('Display is read only') end
  if type(q.id)~='string' or not q.id:match('^'..tostring(owner)..':') then return denied('Wrong transaction owner') end
  if q.op=='create' or q.op=='deposit' or q.op=='withdraw' or q.op=='exchange' or q.op=='bindCard' or q.op=='complete' or q.op=='fund' then
   if role~='cashier' then return denied('Cashier operation') end
  elseif q.op~='bet' and q.op~='reserve' and q.op~='increase' and q.op~='settle' and q.op~='refund' then return denied('Operation not available remotely') end
  if q.op=='complete' then
   -- The cashier moved the items: q.transfer is the cash in/out it was told to do and
   -- q.moved how many items really moved. Only the cashier that asked may finish it.
   local id=q.transfer
   if type(id)~='string' or not id:match('^'..tostring(owner)..':') then return denied('Wrong transfer owner') end
   local p=s.pending[id]
   if not p then
    local done=s.transactions[id]
    if done and done.result and done.result.completed then return done.result end
    return denied('No such transfer waiting')
   end
   if not whole(q.moved,p.requestedItems or p.amount) then return denied('Moved count must be 0 to '..tostring(p.requestedItems or p.amount)) end
   local n=store.copy(s)
   local ok,receipt=pcall(ledger.complete,n,id,q.moved)
   if not ok then return denied(tostring(receipt)) end
   commit(n); return receipt
  elseif q.op=='fund' then
   -- The cashier counted its storage: those items back the credits from now on.
   if next(s.pending) then return denied('Finish the waiting transfer first') end
   if type(q.stock)~='table' then return denied('Stock counts required') end
   if s.version==1 then
    -- The old diamond ledger: its bank is the diamond count.
    if not whole(q.stock.diamond or 0) then return denied('Invalid stock count') end
    local n=store.copy(s); local r=ledger.apply(n,{op='fund',id=q.id,amount=q.stock.diamond or 0})
    if not r.ok then return denied('Storage holds less than the credits owed. Add items, then count again.') end
    commit(n); return {ok=true,bank=n.bank,stock={diamond=n.bank}}
   end
   local counted={}
   for id,e in pairs(s.currency.entries) do
    if e.unitsPerItem then
     local v=q.stock[id] or 0
     if not whole(v) then return denied('Invalid stock count') end
     counted[id]=v
    end
   end
   local n=store.copy(s); n.stock=counted; n.bank=currency.value(s.currency,counted)
   if n.bank>1000000000 then return denied('Bank value exceeds supported credit limit') end
   if ledger.available(n)<0 then return denied('Storage holds less than the credits owed. Add items, then count again.') end
   commit(n); return {ok=true,bank=n.bank,stock=store.copy(counted)}
  end
  if q.op=='exchange' and s.version~=2 then return denied('Migrate host currency before using API 2') end
  local nextState=store.copy(s)
  local request=store.copy(q); request.owner=tostring(owner)
  local result=request.op=='bet' and house.bet(nextState,request) or ledger.apply(nextState,request)
  if not result.ok then return result end
  -- Raising a stake counts as activity: the stuck-round clock starts again.
  if request.op=='increase' and nextState.rounds[request.round] then nextState.rounds[request.round].openedAt=os.epoch('utc') end
  commit(nextState)
  -- A cash in or out, new or repeated, waits for the cashier to move the items.
  if result.pending and s.pending[q.id] then return transferFor(q.id) end
  return result
 end
 local ticks=0
 function api:tick(seed)
  local n=store.copy(s); house.tick(n,seed)
  ticks=ticks+1
  -- Every 10 seconds: stamp times, forget old closed rounds, and hand back the stake
  -- of an arcade round nobody has finished for 10 minutes. Old record days go hourly.
  local kept=false
  if ticks%100==1 then
   local now=os.epoch('utc')
   -- A bank from before records: lifetime totals from the rounds it still has.
   records.migrate(n)
   for _,id in ipairs(records.housekeep(n,now)) do
    local r=n.rounds[id]
    ledger.apply(n,{op='refund',id='auto-refund:'..id,round=id,account=r.account,owner=r.owner,detail='auto: no reply for 10 min'})
   end
   if ticks%36000==1 then pcall(records.pruneFiles,now) end
   kept=true
  end
  -- Save every second and every phase boundary. Replayed sub-second steps use the saved RNG.
  local boundary=not s.race or (n.race and n.race.phase~=s.race.phase)
  if boundary or kept or (n.race and n.race.elapsed%10==0) then commit(n) else s=n end
 end
 function api:operator(op,id,amount)
  local n=store.copy(s)
  if op=='currency' then
   if not s.paused or next(s.pending) then return denied('Pause host and reconcile pending transfers first') end
   local policy=config.currency or currency.default()
   local ok,value=pcall(function()
    currency.validate(policy)
    -- The bank has no chests: it keeps the stock it already recorded. Press F at the
    -- cashier afterwards to count its storage again.
    local stock={}
    for key,e in pairs(policy.entries) do
     if e.unitsPerItem then
      stock[key]=s.version==2 and s.stock[key] or 0
      -- The old ledger's bank was a count of plain diamonds.
      if s.version==1 and e.itemId=='minecraft:diamond' then stock[key]=s.bank end
     end
    end
    return ledger.changeCurrency(s,policy,stock)
   end)
   if not ok then return denied(tostring(value)) end
   storage:changeCurrency(value); s=value; return {ok=true}
  elseif op=='pause' then n.paused=not n.paused
  elseif op=='cancel' then local r=house.cancel(n); if not r.ok then return r end
  elseif op=='fund' then
   return denied('The bank has no chests. Press F at the cashier to count its storage.')
  elseif op=='reconcile' then
   -- A cashier was cut off mid-move: the operator looked in the chests and typed the count.
   local p=n.pending[id]; if not p then return denied('No such pending transfer') end
   if not whole(amount,p.requestedItems or p.amount) then return denied('Invalid moved item count') end
   local ok,err=pcall(ledger.complete,n,id,amount); if not ok then return denied(tostring(err)) end
  elseif op=='refund' then
   local r=n.rounds[id]
   if not r or r.status~='open' or r.game=='derby' then return denied('No interrupted arcade round with this ID') end
   local result=ledger.apply(n,{op='refund',id='operator-refund:'..id,round=id,account=r.account,owner=r.owner})
   if not result.ok then return result end
  else return denied('Unknown operator action') end
  commit(n); return {ok=true}
 end
 return api
end
return M

