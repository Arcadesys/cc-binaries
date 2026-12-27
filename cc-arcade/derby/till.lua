-- The cashier's till. The house bank only keeps numbers: for a cash in or out it says
-- what to take or give, the till moves the items with the cashier's own storage
-- connection, then tells the bank how many really moved.
--
-- storage: an RS Bridge or ME Bridge (Advanced Peripherals), a chest or a drawer.
-- intake:  the chest players put items in.   payout: the chest players take items from.
--
-- A transfer is written down before any item moves and again once the count is known,
-- so a restart never moves items twice. A move cut off half way is left for the
-- operator: look in the chests, then press R at the house bank and type the count.
local store=require('derby.store')
local inventory=require('derby.inventory')
local currency=require('derby.currency')
local M={}
local SIDES={up=true,down=true,north=true,south=true,east=true,west=true,top=true,bottom=true,left=true,right=true,front=true,back=true}
local function has(p,m) return type(p)=='table' and type(p[m])=='function' end
function M.isBridge(p) return has(p,'exportItem') or has(p,'exportItemToPeripheral') or has(p,'importItem') end
-- Calls the first bridge method that exists. Advanced Peripherals 0.8 takes a side or a
-- peripheral name in exportItem/importItem; 0.7 had *ToPeripheral/*FromPeripheral.
local function bridgeMove(p,names,filter,target)
 for _,m in ipairs(names) do
  if has(p,m) then
   local ok,moved=pcall(p[m],filter,target)
   if ok and type(moved)=='number' then return moved end
   if ok and type(moved)=='table' then return tonumber(moved.count or moved.amount) or 0 end
   if not ok then error(moved,0) end
  end
 end
 return 0
end
-- Items in a plain chest that match a currency entry.
local function chestCount(inv,entry)
 local n=0
 for slot,item in pairs(inv.list()) do
  if item.name==entry.itemId then
   local d=inv.getItemDetail(slot)
   if d and currency.match(entry,d) then n=n+d.count end
  end
 end
 return n
end
function M.new(client,cfg,wrap,path)
 wrap=wrap or peripheral.wrap
 local db=store.open(path or '/house-cashier/till',{})
 local api={}
 local function need(name,what)
  assert(type(name)=='string' and name~='','Cashier '..what..' not set: run house setup cashier again')
  return assert(wrap(name),'Cashier '..what..' not found: '..name)
 end
 -- How many of entry the house storage holds.
 function api:storageCount(entry)
  local st=need(cfg.storage,'storage')
  if M.isBridge(st) then
   -- A bridge looks items up by name only: plain items (like iron) are what it can check.
   local ok,item=pcall(st.getItem,{name=entry.itemId})
   if not ok or type(item)~='table' then return 0 end
   return tonumber(item.amount or item.count) or 0
  end
  return chestCount(st,entry)
 end
 function api:intakeCount(entry) return chestCount(need(cfg.intake,'intake'),entry) end
 -- Where a deposit of n can come from: the pay-in box, or else the pay-out box (what is
 -- in there was paid out to players, so it is theirs to put back). Never the storage.
 -- Returns the box name, or nil and what was seen: {intake=n, wrong=item id in the
 -- pay-in box that is not this entry, elsewhere={{name=,count=,house=true|nil}}}.
 function api:findDeposit(entry,n)
  local have=api:intakeCount(entry)
  if have>=n then return cfg.intake end
  if cfg.payout~=cfg.intake and cfg.payout~=cfg.storage then
   local p=wrap(cfg.payout)
   if p and chestCount(p,entry)>=n then return cfg.payout end
  end
  local seen={intake=have,elsewhere={}}
  if have==0 then
   for _,item in pairs(need(cfg.intake,'intake').list()) do seen.wrong=item.name; break end
  end
  local names=peripheral and peripheral.getNames and peripheral.getNames() or {cfg.payout,cfg.storage}
  for _,name in ipairs(names) do
   local p=name~=cfg.intake and wrap(name)
   if p and not M.isBridge(p) and has(p,'list') and has(p,'getItemDetail') then
    local ok,k=pcall(chestCount,p,entry)
    if ok and k>0 then seen.elsewhere[#seen.elsewhere+1]={name=name,count=k,house=name==cfg.storage or nil} end
   end
  end
  return nil,seen
 end
 -- Pay-in box (or the box findDeposit chose) -> storage. Returns the count the mod
 -- reports as moved.
 local function takeIn(entry,n,from)
  from=from or cfg.intake
  local st,intake=need(cfg.storage,'storage'),need(from,'intake')
  if cfg.storage==from then return n end -- the pay-in drawer is the house storage
  if M.isBridge(st) then
   local names=SIDES[from] and {'importItem','importItemFromPeripheral'} or {'importItemFromPeripheral','importItem'}
   return bridgeMove(st,names,{name=entry.itemId,count=n},from)
  end
  return inventory.move(intake,cfg.storage,n,entry)
 end
 -- Storage -> payout.
 local function giveOut(entry,n)
  local st=need(cfg.storage,'storage'); need(cfg.payout,'payout')
  if M.isBridge(st) then
   local names=SIDES[cfg.payout] and {'exportItem','exportItemToPeripheral'} or {'exportItemToPeripheral','exportItem'}
   return bridgeMove(st,names,{name=entry.itemId,count=n},cfg.payout)
  end
  return inventory.move(st,cfg.payout,n,entry)
 end
 function api:waiting() return store.copy(db:get().transfer) end
 local function clear(id)
  local s=db:get(); if s.transfer and (id==nil or s.transfer.id==id) then s.transfer=nil; db:save(s) end
 end
 local CUT='Last transfer was cut off. Check the chests, then at the house bank press R and type how many moved.'
 -- Moves the items for transfer t (from the bank) once, then reports the count.
 -- from: the box a deposit comes out of (default: the pay-in box).
 function api:carry(t,from)
  local s=db:get()
  if s.transfer and s.transfer.id~=t.id then return {ok=false,pending=true,error='Another transfer is waiting: press R'} end
  if not s.transfer then
   s.transfer={id=t.id,kind=t.kind,items=t.items,entry=t.entry,from=t.kind=='deposit' and from or nil}; db:save(s)
  end
  local w=s.transfer
  if w.moved==nil then
   if w.started then return {ok=false,pending=true,error=CUT} end
   -- Everything must be reachable before anything moves; then the move is uncertain.
   local ready,why=pcall(function()
    need(cfg.storage,'storage'); need(w.kind=='deposit' and (w.from or cfg.intake) or cfg.payout,w.kind=='deposit' and 'intake' or 'payout')
   end)
   if not ready then
    -- Nothing moved: tell the bank so the credits come straight back.
    w.moved=0; db:save(s)
    local r=client:mutate({op='complete',transfer=w.id,moved=0})
    if r.ok then clear(w.id) end
    return {ok=false,error=tostring(why)}
   end
   w.started=true; db:save(s)
   local ok,moved=pcall(w.kind=='deposit' and takeIn or giveOut,w.entry,w.items,w.from)
   if not ok then return {ok=false,pending=true,error=CUT} end
   w.moved=math.max(0,math.min(w.items,math.floor(tonumber(moved) or 0))); db:save(s)
  end
  local r=client:mutate({op='complete',transfer=w.id,moved=w.moved})
  if r.ok then clear(w.id) end
  return r
 end
 -- A whole cash in or out: ask the bank, move the items, report the count.
 function api:cash(q,from)
  if db:get().transfer then return {ok=false,pending=true,error='Last transfer not finished: press R'} end
  local r=client:mutate(q)
  if r.ok and r.transfer then return api:carry(r.transfer,from) end
  return r
 end
 -- R: finish whatever is waiting, in order.
 function api:retry()
  local s=db:get()
  if client:localState().pending then
   local r=client:retry()
   if r.ok and r.transfer then return api:carry(r.transfer) end
   if r.ok and r.completed and s.transfer and r.id==s.transfer.id then clear(r.id) end
   return r
  end
  local w=s.transfer
  if w then
   if w.moved~=nil or not w.started then return api:carry(w) end
   -- Cut off mid-move: done once the operator has reconciled it at the bank.
   local st=client:read({op='status',id=w.id})
   if st.ok and st.completed then clear(w.id); return st end
   return {ok=false,pending=true,error=CUT}
  end
  return client:retry()
 end
 -- F: count the storage and tell the bank. Those items back the credits.
 function api:count(policy)
  local stock={}
  if not policy then
   stock.diamond=api:storageCount({itemId='minecraft:diamond',identity={allowNoNbt=true,nbtHashes={},metadata={}}})
  else
   for id,e in pairs(policy.entries) do if e.unitsPerItem then stock[id]=api:storageCount(e) end end
  end
  return client:mutate({op='fund',stock=stock}),stock
 end
 return api
end
return M
