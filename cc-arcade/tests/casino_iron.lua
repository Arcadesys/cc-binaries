-- Phase 2: iron at the cashier, one credit per arcade game, and bet limits.
-- Execute with: python3 cc-arcade/tools/test_contracts.py --suite tests/casino_iron.lua
-- Fake inventories, drives and Rednet only; real chests and disks still need a check in game.
local Hub=require('tests.support.hub')
local count=0
local function check(v,msg) count=count+1; assert(v,msg) end
local function eq(a,b,msg) check(a==b,(msg or '')..': expected '..tostring(b)..', got '..tostring(a)) end

-- 1. A fresh bank on the iron policy takes iron and pays it back, 1 ingot = 1 credit.
do
 local platform=require('tests.support.platform').new()
 local saved={fs=fs,textutils=textutils,epoch=os.epoch}
 fs=platform.fs; textutils=platform.textutils; os.epoch=function() return 1 end
 local store=require('derby.store'); local ledger=require('derby.ledger')
 local service=require('derby.service'); local currency=require('derby.currency')
 local house=require('derby.house')
 local policy=currency.iron(); currency.validate(policy)
 check(policy.entries.iron.depositEnabled and policy.entries.iron.redeemEnabled and policy.entries.iron.unitsPerItem==1,'Iron in and out at 1 credit')
 check(not policy.entries.diamond.depositEnabled and not policy.entries.diamond.redeemEnabled,'Diamonds switched off')
 eq(currency.label('minecraft:iron_ingot'),'IRON INGOT','Screen label for iron')
 local inventories={}
 local function inv(name,items)
  local a={items=items or {}}; inventories[name]=a
  function a.list() return store.copy(a.items) end
  function a.getItemDetail(slot) return store.copy(a.items[slot]) end
  function a.pushItems(dest,slot,limit)
   local target=inventories[dest]; local item=a.items[slot]; local n=math.min(limit,item.count)
   local key=1; while target.items[key] do key=key+1 end
   target.items[key]=store.copy(item); target.items[key].count=n
   item.count=item.count-n; if item.count==0 then a.items[slot]=nil end
   return n
  end
 end
 inv('intake',{[1]={name='minecraft:iron_ingot',count=40},[2]={name='minecraft:diamond',count=3}}); inv('output')
-- What server.run does for a brand-new bank with a configured currency.
 local fresh=house.new(require('derby.odds')); fresh.paused=true
 local db=store.open('/bank',fresh)
 db:changeCurrency(ledger.changeCurrency(db:get(),policy,{}))
 local initial=db:get()
 eq(initial.version,2,'Fresh bank starts on currency version 2'); eq(initial.bank,0,'Fresh bank is empty')
 initial.paused=false
 initial.accounts['house-1']={name='Iron Guest',balance=0}; initial.nextAccount=1
 db:save(initial)
 local host=service.new(db,{})
 -- The cashier's side: a till over fake chests, talking straight to the bank.
 local n=0
 local client={localState=function() return {} end,
  mutate=function(_,q) n=n+1; q.id='2:t'..n; return host:request(q,'cashier',2) end,
  read=function(_,q) return host:request(q,'cashier',2) end}
 inv('storage')
 local till=require('derby.till').new(client,{storage='storage',intake='intake',payout='output'},function(name) return inventories[name] end,'/till')
 local function exchange(direction,entry,items,id)
  return host:request({op='exchange',apiVersion=2,id='2:'..id,account='house-1',direction=direction,entryId=entry,
   requestedItems=items,policyId=policy.policyId,policyRevision=policy.revision},'cashier',2)
 end
 local r=exchange('deposit','iron',32,1)
 check(r.ok and r.transfer,'Bank answers with what to take: '..tostring(r.error))
 eq(r.transfer.kind,'deposit','Take items in'); eq(r.transfer.items,32,'32 of them'); eq(r.transfer.entry.itemId,'minecraft:iron_ingot','Iron')
 eq(next(inventories.storage.items),nil,'The bank moved nothing itself')
 r=till:carry(r.transfer)
 check(r.ok,'Till reports the move: '..tostring(r.error)); eq(r.balance,32,'32 iron = 32 credits')
 eq(host:state().stock.iron,32,'Bank records the iron backing the credits')
 eq(till:storageCount(policy.entries.iron),32,'Iron sits in the cashier storage')
 r=exchange('deposit','diamond',1,2); check(not r.ok,'Diamond deposit refused')
 r=till:cash({op='exchange',apiVersion=2,account='house-1',direction='redeem',entryId='iron',requestedItems=10,policyId=policy.policyId,policyRevision=policy.revision})
 check(r.ok,'Credits turn back into iron'); eq(r.balance,22,'Balance after cashing out 10')
 eq(host:state().stock.iron,22,'Bank keeps the iron count backing the credits')
 local paid=0; for _,item in pairs(inventories.output.items) do if item.name=='minecraft:iron_ingot' then paid=paid+item.count end end
 eq(paid,10,'10 iron in the output chest')
 -- Side drawers with no other storage: the pay-in drawer keeps the house iron.
 -- The till remembers 3 of the 8 ingots there as the house's; 5 are a player's.
 store.open('/till2',{}):save({house={intake={['minecraft:iron_ingot']=3}}})
 local shared=require('derby.till').new(client,{storage='intake',intake='intake',payout='output'},function(name) return inventories[name] end,'/till2')
 r=shared:carry(exchange('deposit','iron',5,3).transfer)
 check(r.ok,'Pay-in drawer as storage: deposit works: '..tostring(r.error)); eq(r.balance,27,'5 more credits')
 r=shared:cash({op='exchange',apiVersion=2,account='house-1',direction='redeem',entryId='iron',requestedItems=5,policyId=policy.policyId,policyRevision=policy.revision})
 check(r.ok,'Pays out from the pay-in drawer: '..tostring(r.error)); eq(r.balance,22,'Back to 22')
 paid=0; for _,item in pairs(inventories.output.items) do if item.name=='minecraft:iron_ingot' then paid=paid+item.count end end
 eq(paid,15,'5 more iron in the pay-out drawer')
 -- Finding the iron for a deposit: the pay-in box first, then the pay-out box.
 do
  local iron=policy.entries.iron
  local function ingots(k) return {{name='minecraft:iron_ingot',count=k}} end
  inv('L'); inv('R'); inv('H')
  local wrapped=function(name) return inventories[name] end
  local drawers=require('derby.till').new(client,{storage='L',intake='L',payout='R'},wrapped,'/till3')
  local from,seen=drawers:findDeposit(iron,5)
  check(not from and seen.intake==0 and #seen.elsewhere==0,'No iron anywhere')
  inventories.R.items=ingots(5)
  from=drawers:findDeposit(iron,5); eq(from,'R','Iron in the pay-out drawer is found')
  local cash=drawers:cash({op='exchange',apiVersion=2,account='house-1',direction='deposit',entryId='iron',requestedItems=5,policyId=policy.policyId,policyRevision=policy.revision},from)
  check(cash.ok,'Deposit from the pay-out drawer: '..tostring(cash.error)); eq(cash.balance,27,'5 credits for it')
  eq(next(inventories.R.items),nil,'It left the pay-out drawer'); eq(inventories.L.items[1].count,5,'and is in the pay-in drawer')
  cash=drawers:cash({op='exchange',apiVersion=2,account='house-1',direction='redeem',entryId='iron',requestedItems=5,policyId=policy.policyId,policyRevision=policy.revision})
  check(cash.ok and cash.balance==22 and next(inventories.R.items)~=nil,'And back out again')
  -- The free-credits hole: house iron in the pay-in drawer is not a deposit.
  local function send(direction,items,box) return drawers:cash({op='exchange',apiVersion=2,account='house-1',direction=direction,entryId='iron',requestedItems=items,policyId=policy.policyId,policyRevision=policy.revision},box) end
  inventories.L.items=ingots(100); inventories.R.items={}
  check(drawers:count(policy).ok,'F: the 100 in the drawer are the house\'s')
  from,seen=drawers:findDeposit(iron,5)
  check(not from and seen.intake==0 and seen.house==100,'House iron cannot be deposited')
  eq(send('deposit',5,'L').balance,22,'Even a forced deposit earns nothing')
  inventories.L.items[1].count=110
  drawers=require('derby.till').new(client,{storage='L',intake='L',payout='R'},wrapped,'/till3')
  local _,stock=drawers:count(policy,true); eq(stock.iron,100,'A restart keeps 10 added ingots the player\'s')
  eq(drawers:findDeposit(iron,10),'L','The 10 can be deposited'); eq(send('deposit',10,'L').balance,32,'10 credits')
  check(not drawers:findDeposit(iron,1),'Only once')
  eq(send('redeem',10).balance,22,'Cash them out'); check(not drawers:findDeposit(iron,20),'100 left are still the house\'s')
  -- X makes the house's drawer the pay-out one: its iron is still the house's.
  inventories.R.items={}
  local swapped=require('derby.till').new(client,{storage='R',intake='R',payout='L'},wrapped,'/till3')
  from,seen=swapped:findDeposit(iron,5)
  check(not from and seen.elsewhere[1].name=='L' and seen.elsewhere[1].house,'After X the house iron is still protected')
  drawers:count(policy)
  -- A drawer that held iron at setup is the house storage: never taken as a deposit.
  local split=require('derby.till').new(client,{storage='H',intake='R',payout='R'},wrapped,'/till4')
  inventories.L.items={}; inventories.H.items=ingots(64); inventories.R.items={{name='minecraft:raw_iron',count=9}}
  from,seen=split:findDeposit(iron,5)
  check(not from,'House iron is not a deposit'); eq(seen.wrong,'minecraft:raw_iron','Says what the box holds instead')
  check(seen.elsewhere[1].name=='H' and seen.elsewhere[1].count==64 and seen.elsewhere[1].house,'Says where iron was seen')
 end
 -- F at the cashier: count the storage; the bank takes that as its backing.
 inventories.storage.items[9]={name='minecraft:iron_ingot',count=50}
 r=till:count(policy); check(r.ok,'Count accepted'); eq(host:state().stock.iron,72,'Counted 72 iron'); eq(host:state().bank,72,'Backing follows the count')
 inventories.storage.items={}
 r=till:count(policy); check(not r.ok,'A count below what players are owed is refused')
 -- Storage can be a drawer (Functional Storage / Storage Drawers): one slot holding
 -- hundreds, which may hand over only a few per call.
 local drawer={items={[1]={name='minecraft:iron_ingot',count=447}}}; inventories.drawer=drawer
 function drawer.list() return store.copy(drawer.items) end
 function drawer.getItemDetail(slot) return store.copy(drawer.items[slot]) end
 function drawer.pushItems(dest,slot,limit)
  local item=drawer.items[slot]; local n=math.min(limit,item.count,8)
  local target=inventories[dest]; local key=1; while target.items[key] do key=key+1 end
  target.items[key]={name=item.name,count=n}; item.count=item.count-n
  return n
 end
 -- Items pushed in land in the drawer's one slot.
 local plainPush=inventories.intake.pushItems
 inventories.intake.pushItems=function(dest,slot,limit)
  if dest~='drawer' then return plainPush(dest,slot,limit) end
  local item=inventories.intake.items[slot]; local n=math.min(limit,item.count)
  drawer.items[1].count=drawer.items[1].count+n
  item.count=item.count-n; if item.count==0 then inventories.intake.items[slot]=nil end
  return n
 end
 local dtill=require('derby.till').new(client,{storage='drawer',intake='intake',payout='output'},function(name) return inventories[name] end,'/till-drawer')
 eq(dtill:storageCount(policy.entries.iron),447,'Drawer count read: 447 iron')
 r=dtill:count(policy); check(r.ok,'Drawer count backs the credits: '..tostring(r.error)); eq(host:state().stock.iron,447,'Bank backing = 447')
 inventories.output.items={}
 r=dtill:cash({op='exchange',apiVersion=2,account='house-1',direction='redeem',entryId='iron',requestedItems=20,policyId=policy.policyId,policyRevision=policy.revision})
 check(r.ok,'Cash out from a drawer: '..tostring(r.error)); eq(r.balance,2,'Balance after cashing out 20')
 paid=0; for _,item in pairs(inventories.output.items) do paid=paid+item.count end
 eq(paid,20,'All 20 reach the payout chest, 8 at a time')
 eq(drawer.items[1].count,427,'Drawer gave exactly 20')
 inventories.intake.items={[1]={name='minecraft:iron_ingot',count=10}}
 r=dtill:cash({op='exchange',apiVersion=2,account='house-1',direction='deposit',entryId='iron',requestedItems=10,policyId=policy.policyId,policyRevision=policy.revision})
 check(r.ok,'Cash in to a drawer: '..tostring(r.error)); eq(r.balance,12,'Balance after cashing in 10')
 eq(drawer.items[1].count,437,'Drawer took the 10')
 fs,textutils,os.epoch=saved.fs,saved.textutils,saved.epoch
end

-- 2. Pay to play: one credit per game, kept by the house.
local h=Hub.new()
local node=h:computer(3)
node.require('derby.config').write({role='station',modem='wired',host=1})
-- A player signs in (taps their name on WHO ARE YOU?).
local function card(account,balance)
 node.signIn(account)
 if balance then
  local s=h:state(); s.accounts[account]=s.accounts[account] or {name='Fixture',balance=0}; s.accounts[account].balance=balance
  h.host.require('derby.store').open('/house-bank/state',{}):save(s); h:restartHost()
 end
end
local queued={}
node.env.os.queueEvent=function(...) queued[#queued+1]=table.pack(...) end
local coin=node.require('casino.coin')
-- signIn=false: with nobody signed in, say so instead of showing WHO ARE YOU?.
local pay=coin.new('pinelanes',{signIn=false})
local function call(fn)
 h:task(node,fn); h:pump()
 if not node.finished then h:timeout(node); h:pump() end
 assert(node.finished,'Payment did not finish'); return node.result
end
card('house-1')
local before=h:state(); local bankBefore=before.bank
local ok,message
call(function() ok,message=pay() end)
check(ok,'Signed-in player pays for a game'); check(message:find('BALANCE 99'),'Player sees the new balance: '..tostring(message))
local after=h:state()
eq(after.accounts['house-1'].balance,99,'One credit taken')
eq(after.bank,bankBefore,'Bank holds the same iron; the credit now belongs to the house')
local settled=0; for _,round in pairs(after.rounds) do if round.game=='pinelanes' and round.status=='settled' and round.paid==0 then settled=settled+1 end end
eq(settled,1,'Payment is a settled round that paid nothing back')
call(function() ok,message=pay() end)
check(ok,'A second game can be paid for'); eq(h:state().accounts['house-1'].balance,98,'Second credit taken')
card('house-2',0)
call(function() ok,message=pay() end)
check(not ok and message:find('NOT ENOUGH'),'Empty account is refused: '..tostring(message))
node.require('derby.players').signOut()
call(function() ok,message=pay() end)
check(not ok and message:find('SIGN IN TO PLAY'),'Nobody signed in is refused: '..tostring(message))
-- No house configuration: free play.
local free=h:computer(6)
local freePay=free.require('casino.coin').new('pinelanes')
local okFree,why=freePay()
check(okFree and why=='FREE PLAY','A computer that is not a house station plays free')

-- 3. Waiting on the house must not eat the game's own timers and messages.
do
 local events={{'timer',41},{'key',28},{'rednet_message',9,{},'pine-derby-house-v1'},{'rednet_message',4,{},'pine-face'},{'monitor_touch','top',3,4}}
 local env=node.env.os -- the coin module runs on the virtual computer
 local rawPull,rawQueue=env.pullEvent,env.queueEvent
 local put={}
 env.pullEvent=function() return table.unpack(table.remove(events,1)) end
 env.queueEvent=function(...) put[#put+1]={...} end
 local result=coin.keepEvents(function() for _=1,5 do env.pullEvent() end return 'done' end)
 env.pullEvent,env.queueEvent=rawPull,rawQueue
 eq(result,'done','keepEvents returns the payment result')
 eq(#put,2,'Two events put back')
 check(put[1][1]=='timer' and put[1][2]==41,'Game timer put back')
 check(put[2][1]=='rednet_message' and put[2][4]=='pine-face','Game network message put back')
end

-- 4. Bet limits trim each gambling game's steps.
do
 local limits=require('casino.limits')
 local jack={2,4,10,20,50}
 local function same(a,b) if #a~=#b then return false end for i=1,#a do if a[i]~=b[i] then return false end end return true end
 check(same(limits.filter(jack,{minBet=1,maxBet=64}),jack),'Default limits keep every step')
 check(same(limits.filter(jack,{minBet=4,maxBet=20}),{4,10,20}),'Limits trim both ends')
 check(same(limits.filter(jack,{minBet=60,maxBet=64}),{50}),'Nothing inside the limits: closest step')
 local d=limits.read(); eq(d.minBet,1,'Default minimum'); eq(d.maxBet,64,'Default maximum')
end
-- 5. The cashier finds its storage by itself.
do
 local config=require('derby.config')
 local function box(items) return {list=function() return items or {} end,pushItems=function() return 0 end} end
 local bridge={exportItem=function() end,importItem=function() end,getItem=function() end}
 local function find(map)
  local names={}; for n in pairs(map) do names[#names+1]=n end
  local c={}; local ok,why=config.findCashier(c,names,function(n) return map[n] end)
  return ok and c or nil,why
 end
 local c=find({rs_bridge_0=bridge,['mekanism:bin_1']=box()})
 check(c and c.storage=='rs_bridge_0','RS Bridge is the storage')
 check(c and c.intake=='mekanism:bin_1' and c.payout=='mekanism:bin_1','One bin: players put in and take out there')
 c=find({rs_bridge_0=bridge,['mekanism:bin_1']=box(),['lootr:lootr_chest_0']=box()})
 check(c and c.intake=='mekanism:bin_1' and c.payout=='lootr:lootr_chest_0','Bin takes iron in, the chest pays out')
 c=find({['minecraft:chest_0']=box({{name='minecraft:iron_ingot',count=64}}),['minecraft:chest_1']=box(),['minecraft:chest_2']=box()})
 check(c and c.storage=='minecraft:chest_0' and c.intake=='minecraft:chest_1' and c.payout=='minecraft:chest_2','No bridge: the chest with iron is storage')
 local none,why=find({rs_bridge_0=bridge,left=box()})
 check(not none and why:find('wired modem'),'A box only touching the computer needs a modem: '..tostring(why))
 none,why=find({rs_bridge_0=bridge,a=box(),b=box(),c=box()})
 check(not none and why:find('Too many'),'Too many chests: ask instead')
 none,why=find({rs_bridge_0=bridge,rs_bridge_1=bridge,a=box()})
 check(not none,'Two bridges: ask instead')
end
-- 6. Austen's cashier: a drawer on each side of the computer, no bridge, no modems.
do
 local config=require('derby.config')
 local function box() return {list=function() return {} end,pushItems=function() return 0 end} end
 local map={left=box(),right=box()}
 local c={}; check(config.findCashier(c,{'right','left'},function(n) return map[n] end),'Side drawers found')
 check(c.intake=='left' and c.payout=='right' and c.storage=='left','Left drawer pays in and keeps the house iron; right pays out')
 eq(config.where(c.intake),'YOUR RIGHT','Shown from where the player stands')
 config.swapCashier(c)
 check(c.intake=='right' and c.payout=='left' and c.storage=='right','X swaps them; the house iron goes with pay-in')
end
print('PASS casino iron and pay to play ('..count..' checks; fake chests and drives, not real Minecraft)')
