-- House card keys: forged and copied cards are refused; secured cards keep working.
-- Execute with: python3 cc-arcade/tools/test_contracts.py --suite tests/card_security.lua
-- Runs the production client, server, service and ledger on virtual computers. The
-- floppy drives are fakes; real disks still need checking in Minecraft.
local Hub=require('tests.support.hub')
local sha256=dofile('derby/sha256.lua')
local count=0
local function check(v,msg) count=count+1; assert(v,msg) end
local function eq(a,b,msg) check(a==b,(msg or '')..': expected '..tostring(b)..', got '..tostring(a)) end

-- Known SHA-256 answers, so a broken hash can't pass by agreeing with itself.
eq(sha256.hex('abc'),'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad','sha256 abc')
eq(sha256.hex(''),'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855','sha256 empty')
eq(sha256.hex(string.rep('a',1000)),'41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3','sha256 two blocks')

local h=Hub.new(); h.strictCards=true; h:restartHost()
-- Give a virtual computer one floppy drive. drive(node,nil) empties it.
local function drive(node,diskID,data)
 node.env.peripheral.getNames=function() return diskID and {'drive_0'} or {} end
 node.env.peripheral.getType=function(name) return name=='drive_0' and 'drive' or nil end
 node.env.disk={getMountPath=function() return diskID and '/disk' or nil end,getID=function() return diskID end}
 if diskID then
  node.env.fs.makeDir('/disk')
  local f=assert(node.env.fs.open('/disk/house-card.json','w'))
  f.write(node.env.textutils.serializeJSON(data)); f.close()
 end
end
local cashier=h:client(2); local station=h:client(3)
local function balance() return h:state().accounts['house-1'].balance end

-- An old card (from before keys) is refused at games but readable at the cashier.
drive(station,7,{account='house-1'})
local r=h:call(station,'read',{op='lookup',account='house-1'})
check(not r.ok and r.error:find('cashier'),'Old card refused at a game')
r=h:call(station,'mutate',{op='reserve',account='house-1',game='slots',round='r0',stake=5,maximum=20})
check(not r.ok,'Old card cannot bet'); eq(balance(),100,'Old card refusal spends nothing')
drive(cashier,7,{account='house-1'})
r=h:call(cashier,'read',{op='lookup',account='house-1'})
check(r.ok and r.secured==false,'Cashier reads an old card and sees it is not secured')

-- The cashier secures it: key on the disk, hash and disk ID at the host.
local KEY='0123456789abcdef0123456789abcdef'
local HASH=cashier.require('derby.card').hash(KEY)
eq(HASH,sha256.hex('pine-house-card:'..KEY),'Card hash is SHA-256 of the prefixed key')
r=h:call(station,'mutate',{op='bindCard',account='house-1',cardHash=HASH,diskID=7})
check(not r.ok and h:state().accounts['house-1'].cardHash==nil,'Only the cashier secures cards')
drive(cashier,7,{account='house-1',key=KEY})
r=h:call(cashier,'mutate',{op='bindCard',account='house-1',cardHash=HASH,diskID=7})
check(r.ok and r.secured,'Cashier secures the card')
eq(h:state().accounts['house-1'].cardHash,HASH,'Host stores the hash'); eq(h:state().accounts['house-1'].diskID,7,'Host stores the disk ID')
r=h:call(cashier,'mutate',{op='bindCard',account='house-1',cardHash=HASH,diskID=7})
eq(r.error,'Card is already secured','A secured card cannot be rebound')

-- The real card works at a game.
drive(station,7,{account='house-1',key=KEY})
r=h:call(station,'read',{op='lookup',account='house-1'})
check(r.ok and r.secured==true and r.balance==100,'Secured card works at a game')

-- Forgeries are refused.
local function refused(diskID,data,why)
 drive(station,diskID,data)
 local q=h:call(station,'read',{op='lookup',account='house-1'})
 check(not q.ok and q.error:find('not recognised'),why..' lookup refused')
 q=h:call(station,'mutate',{op='reserve',account='house-1',game='slots',round='f'..count,stake=5,maximum=20})
 check(not q.ok,why..' bet refused'); eq(balance(),100,why..' spends nothing')
end
refused(7,{account='house-1'},'Hand-written card without a key')
refused(8,{account='house-1',key=KEY},'Exact copy on a different floppy')
refused(7,{account='house-1',key='ffffffffffffffffffffffffffffffff'},'Wrong key on the right disk')
refused(7,{account='house-1',key=string.rep('a',200)},'Oversized key')

-- A round opened with the real card settles after the card is pulled.
drive(station,7,{account='house-1',key=KEY})
r=h:call(station,'mutate',{op='reserve',account='house-1',game='slots',round='real',stake=5,maximum=20})
check(r.ok,'Real card can bet'); eq(balance(),95,'Stake taken')
drive(station,nil)
r=h:call(station,'mutate',{op='settle',account='house-1',round='real',amount=12})
check(r.ok,'Settles with the card pulled'); eq(balance(),107,'Winnings paid to the card owner')
r=h:call(station,'read',{op='lookup',account='house-1'})
check(r.ok and r.balance==107,'Balance still shows after the card is pulled (memory only)')
-- A forged card in the drive beats that memory.
drive(station,7,{account='house-1'})
r=h:call(station,'read',{op='lookup',account='house-1'})
check(not r.ok,'A forged card is refused even where the real card was just used')

-- New cards are issued secured. Bad hashes or disk IDs are refused.
local NEW_KEY='fedcba9876543210fedcba9876543210'
drive(cashier,9,{key=NEW_KEY})
r=h:call(cashier,'mutate',{op='create',name='Guest',cardHash=cashier.require('derby.card').hash(NEW_KEY),diskID=9})
check(r.ok,'Cashier issues a secured card'); local fresh=r.account
eq(h:state().accounts[fresh].diskID,9,'New card bound to its disk')
r=h:call(cashier,'mutate',{op='create',name='Guest',cardHash='nothex',diskID=9})
eq(r.error,'Invalid card key or disk ID','Malformed hash refused')
r=h:call(cashier,'mutate',{op='create',name='Guest',cardHash=HASH,diskID=-1})
eq(r.error,'Invalid card key or disk ID','Bad disk ID refused')
drive(station,9,{account=fresh,key=NEW_KEY})
r=h:call(station,'read',{op='lookup',account=fresh})
check(r.ok and r.secured==true and r.balance==0,'New card works at a game')

-- The race snapshot still answers a forged card, just without that account's ticket.
drive(station,7,{account='house-1'})
r=h:call(station,'read',{op='snapshot',account='house-1'})
check(r.ok and r.ticket==nil,'Snapshot drops the account for a forged card')

-- Secrets never land on any computer's disk except the card itself.
for _,node in pairs(h.nodes) do
 for path,content in pairs(node.files) do
  if not path:find('^/disk') then
   check(not content:find(KEY,1,true) and not content:find(NEW_KEY,1,true),'No card key stored in '..path..' on computer '..node.id)
  end
 end
end

-- With legacyCards set in the host configuration, old cards keep working at games.
local loose=Hub.new(); local s=loose:client(3); drive(s,7,{account='house-1'})
r=loose:call(s,'read',{op='lookup',account='house-1'})
check(r.ok and r.secured==false,'legacyCards lets old cards play')
print('PASS card security ('..count..' checks; fake drives, not real Minecraft disks)')
