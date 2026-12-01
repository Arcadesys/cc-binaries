-- Signed house messages (pine-casino-v2): pairing, signatures, replays, card proof.
-- Execute with: python3 cc-arcade/tools/test_contracts.py --suite tests/signed_house.lua
-- Runs the production client, server, service, ledger and pairing on virtual computers.
local Hub=require('tests.support.hub')
local count=0
local function check(v,msg) count=count+1; assert(v,msg) end
local function eq(a,b,msg) check(a==b,(msg or '')..': expected '..tostring(b)..', got '..tostring(a)) end

local h=Hub.new(); h.strictCards=true; h:restartHost()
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
local function hostConfig()
 local f=h.host.env.fs.open('/house-config.json','r'); if not f then return {} end
 local c=h.host.env.textutils.unserializeJSON(f.readAll()); f.close(); return c
end
local function balance() return h:state().accounts['house-1'].balance end
local function sent(id,protocol)
 local out={}
 for _,p in ipairs(h.trace) do if p.from==id and (not protocol or p.protocol==protocol) then out[#out+1]=p end end
 return out
end
local function wire(id) local t={}; for _,p in ipairs(sent(id)) do t[#t+1]=h.host.env.textutils.serializeJSON(p.message) end; return table.concat(t,'\n') end

-- Pair a computer: it shows a code, the operator types it at the host (K).
local function pair(node,role,code,typed)
 local sign=node.require('derby.sign'); sign.newCode=function() return code end
 h:task(node,function() return node.require('derby.pair').run({role=role,modem='wired',host=1}) end)
 h:pump()
 h.typed={typed or code}; h:operator('k'); h:pump()
 return node
end
local function signedClient(node)
 local f=assert(node.env.fs.open('/house-config.json','r'))
 local c=node.env.textutils.unserializeJSON(f.readAll()); f.close()
 node.client=node.require('derby.client').new(c)
 return c
end

-- 1. Secure the fixture card the old way (cashier still unpaired, old protocol on).
local KEY='0123456789abcdef0123456789abcdef'
local cashier=h:client(2); local station=h:client(3)
local HASH=cashier.require('derby.card').hash(KEY)
drive(cashier,7,{account='house-1',key=KEY})
local r=h:call(cashier,'mutate',{op='bindCard',account='house-1',cardHash=HASH,diskID=7})
check(r.ok,'Card secured over the old protocol')

-- 2. Pairing: the wrong code does nothing, the right code pairs.
pair(station,'station','482913','111111')
check(not station.finished,'Wrong code: station still waiting')
check(not (hostConfig().keys or {})['3'],'Wrong code: no key saved at the host')
h.typed={'482913'}; h:operator('k'); h:pump()
check(station.finished and station.result==true,'Right code: station paired')
local sc=signedClient(station)
check(#sc.stationKey==32,'Station saved its key')
eq(hostConfig().keys['3'],sc.stationKey,'Host saved the same key')
eq(hostConfig().clients['3'],'station','Host lists the role')
check(not wire(3):find(sc.stationKey,1,true),'The station key never crossed the cable in the clear')

-- 3. Signed play with card proof.
drive(station,7,{account='house-1',key=KEY})
h.trace={}
r=h:call(station,'read',{op='lookup',account='house-1'})
check(r.ok and r.balance==100,'Signed lookup works')
r=h:call(station,'mutate',{op='reserve',account='house-1',game='slots',round='s1',stake=5,maximum=20})
check(r.ok,'Signed reserve works'); eq(balance(),95,'Stake taken')
local reserveMessage=sent(3,'pine-casino-v2')[#sent(3,'pine-casino-v2')]
r=h:call(station,'mutate',{op='settle',account='house-1',round='s1',amount=12})
check(r.ok,'Signed settle works'); eq(balance(),107,'Payout landed')
eq(#sent(3,'pine-derby-house-v1'),0,'A paired station never uses the old protocol')
check(not wire(3):find(KEY,1,true),'Card key never crossed the cable')
check(not wire(3):find(HASH,1,true),'Card fingerprint never crossed the cable')
for _,p in ipairs(sent(1,'pine-casino-v2')) do check(type(p.message.sig)=='string','Money replies are signed') end

-- 4. A copied message sent again is dropped (no reply, nothing spent).
local before=#h.trace
h.packets={{from=3,to=1,message=reserveMessage.message,protocol='pine-casino-v2'}}; h:pump()
eq(#h.trace,before,'Replayed message gets no reply'); eq(balance(),107,'Replay spends nothing')

-- 5. A changed message with the old signature is dropped.
local forged=h.host.require('derby.store').copy(reserveMessage.message)
forged.seq=forged.seq+5000; forged.body=forged.body:gsub('"s1"','"s9"')
h.packets={{from=3,to=1,message=forged,protocol='pine-casino-v2'}}; h:pump()
eq(#h.trace,before,'Tampered message gets no reply'); check(not h:state().rounds.s9,'Tampered message opens nothing')

-- 6. Another computer claiming to be station 3 with the old protocol is refused.
h.packets={{from=3,to=1,message={token='x',request={op='lookup',account='house-1',card={key=KEY,disk=7}}},protocol='pine-derby-house-v1'}}
h:pump()
local last=h.trace[#h.trace]
check(last.from==1 and last.message.result.ok==false and last.message.result.error:find('paired'),'Old protocol refused for a paired ID')

-- 7. A reply changed on the way is ignored, so the station treats the house as offline.
h.hook=function(packet)
 if packet.from==1 and packet.protocol=='pine-casino-v2' then
  packet.message.body=packet.message.body:gsub('107','999'); return {packet}
 end
end
r=h:call(station,'read',{op='lookup',account='house-1'})
check(not r.ok and r.offline,'Forged reply ignored'); h.hook=nil
r=h:call(station,'read',{op='lookup',account='house-1'})
check(r.ok and r.balance==107,'Real reply still accepted')

-- 8. A paired cashier issues a new card: the fingerprint is hidden on the cable.
pair(cashier,'cashier','777000')
check(cashier.finished and cashier.result==true,'Cashier paired')
signedClient(cashier)
local KEY2='fedcba9876543210fedcba9876543210'
local HASH2=cashier.require('derby.card').hash(KEY2)
h.trace={}
r=h:call(cashier,'mutate',{op='create',name='Second',cardHash=HASH2,diskID=8})
check(r.ok,'Signed create works')
eq(h:state().accounts[r.account].cardHash,HASH2,'Host stored the real fingerprint')
check(not wire(2):find(HASH2,1,true),'New card fingerprint never crossed the cable')

-- 9. A wrong card proof is refused.
drive(station,7,{account='house-1',key='ffffffffffffffffffffffffffffffff'})
r=h:call(station,'read',{op='lookup',account='house-1'})
check(not r.ok and r.error:find('not recognised'),'Wrong key refused over signed protocol')
drive(station,8,{account='house-1',key=KEY})
r=h:call(station,'read',{op='lookup',account='house-1'})
check(not r.ok,'Right key on the wrong floppy refused')

-- 10. The old protocol can be turned off only once every computer is paired.
h:operator('o'); check(hostConfig().acceptV1~=false,'O refused while 2 of 4 are paired')
pair(h:client(4),'station','100200'); pair(h:client(5),'display','300400')
h:operator('o'); eq(hostConfig().acceptV1,false,'Old protocol off once all are paired')

print('PASS signed house messages ('..count..' checks)')
