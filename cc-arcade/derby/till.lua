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
 -- The house's own iron, by box: s.house[box][itemId]. A pay-in drawer can also be the
 -- house storage, and X can turn that drawer into the pay-out one; what the house owns
 -- in it is never a player's to deposit. A storage never counted is all the house's.
 local function owned(name,entry,held)
  local h=(db:get().house or {})[name]; local k=h and h[entry.itemId]
  if k==nil then return name==cfg.storage and held or 0 end
  return math.min(k,held)
 end
 local function setOwned(s,name,itemId,n)
  s.house=s.house or {}; s.house[name]=s.house[name] or {}; s.house[name][itemId]=math.max(0,n)
 end
 local function storageBox() local st=wrap(cfg.storage); return st and not M.isBridge(st) and st or nil end
 -- After a cut-off move was settled by hand, everything in the storage is the house's.
 local function absorb(entry)
  local st=storageBox(); if not st or not entry then return end
  local s=db:get(); setOwned(s,cfg.storage,entry.itemId,chestCount(st,entry)); db:save(s)
 end
 -- What players put in a box: everything there that is not the house's.
 local function playerCount(name,entry)
  local held=chestCount(need(name,'intake'),entry)
  return held-owned(name,entry,held)
 end
 function api:intakeCount(entry) return playerCount(cfg.intake,entry) end
 -- Where a deposit of n can come from: the pay-in box, or else the pay-out box (what is
 -- in there was paid out to players, so it is theirs to put back). Never the storage.
 -- Returns the box name, or nil and what was seen: {intake=n, house=n (house iron in the
 -- pay-in box), wrong=item id in the
 -- pay-in box that is not this entry, elsewhere={{name=,count=,house=true|nil}}}.
 function api:findDeposit(entry,n)
  local have=api:intakeCount(entry)
  if have>=n then return cfg.intake end
  if cfg.payout~=cfg.intake and cfg.payout~=cfg.storage then
   if wrap(cfg.payout) and playerCount(cfg.payout,entry)>=n then return cfg.payout end
  end
  local seen={intake=have,elsewhere={}}
  seen.house=chestCount(need(cfg.intake,'intake'),entry)-have
  if have==0 and seen.house==0 then
   for _,item in pairs(need(cfg.intake,'intake').list()) do seen.wrong=item.name; break end
  end
  local names=peripheral and peripheral.getNames and peripheral.getNames() or {cfg.payout,cfg.storage}
  for _,name in ipairs(names) do
   local p=name~=cfg.intake and wrap(name)
   if p and not M.isBridge(p) and has(p,'list') and has(p,'getItemDetail') then
    local ok,k=pcall(chestCount,p,entry)
    if ok and k>0 then
     local house=name==cfg.storage and k or owned(name,entry,k)
     seen.elsewhere[#seen.elsewhere+1]={name=name,count=house<k and k-house or k,house=house==k or nil}
    end
   end
  end
  return nil,seen
 end
 -- Pay-in box (or the box findDeposit chose) -> storage. Returns the count the mod
 -- reports as moved.
 local function takeIn(entry,n,from)
  from=from or cfg.intake
  local st,intake=need(cfg.storage,'storage'),need(from,'intake')
  -- The pay-in drawer is the house storage: nothing moves, the house just takes it over.
  if cfg.storage==from then return math.min(n,playerCount(from,entry)) end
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
   w.started=true
   local box=storageBox(); local before=box and owned(cfg.storage,w.entry,chestCount(box,w.entry))
   db:save(s)
   local ok,moved=pcall(w.kind=='deposit' and takeIn or giveOut,w.entry,w.items,w.from)
   if not ok then return {ok=false,pending=true,error=CUT} end
   w.moved=math.max(0,math.min(w.items,math.floor(tonumber(moved) or 0)))
   -- Same save as the count, so a restart can't forget who owns the iron.
   if before then setOwned(s,cfg.storage,w.entry.itemId,before+(w.kind=='deposit' and w.moved or -w.moved)) end
   db:save(s)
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
   if r.ok and r.completed and s.transfer and r.id==s.transfer.id then absorb(s.transfer.entry); clear(r.id) end
   return r
  end
  local w=s.transfer
  if w then
   if w.moved~=nil or not w.started then return api:carry(w) end
   -- Cut off mid-move: done once the operator has reconciled it at the bank.
   local st=client:read({op='status',id=w.id})
   if st.ok and st.completed then absorb(w.entry); clear(w.id); return st end
   return {ok=false,pending=true,error=CUT}
  end
  return client:retry()
 end
 -- F: count the storage and tell the bank. Those items back the credits.
 -- keep: the count at every start. When players pay in to the storage drawer itself,
 -- iron they put there while the cashier was off stays theirs to deposit.
 function api:count(policy,keep)
  local stock={}
  if not policy then
   stock.diamond=api:storageCount({itemId='minecraft:diamond',identity={allowNoNbt=true,nbtHashes={},metadata={}}})
  else
   for id,e in pairs(policy.entries) do if e.unitsPerItem then
    local n=api:storageCount(e)
    stock[id]=keep and cfg.storage==cfg.intake and owned(cfg.storage,e,n) or n
   end end
  end
  local r=client:mutate({op='fund',stock=stock})
  -- Remembered even when the bank refuses (it is owed more than is there): an empty
  -- drawer has to be known as empty before a player's iron can count as theirs.
  if policy and storageBox() then
   local s=db:get()
   for id,n in pairs(stock) do setOwned(s,cfg.storage,policy.entries[id].itemId,n) end
   -- House iron carried out of another box by hand is no longer in it.
   for name,items in pairs(s.house) do
    local p=name~=cfg.storage and wrap(name)
    if p then for _,e in pairs(policy.entries) do if items[e.itemId] then items[e.itemId]=owned(name,e,chestCount(p,e)) end end end
   end
   db:save(s)
  end
  return r,stock
 end
 return api
end
return M
