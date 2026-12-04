-- Signed house messages (pine-casino-v2): pairing, signatures, replays, players.
-- Execute with: python3 cc-arcade/tools/test_contracts.py --suite tests/signed_house.lua
-- Runs the production client, server, service, ledger and pairing on virtual computers.
local Hub=require('tests.support.hub')
local count=0
local function check(v,msg) count=count+1; assert(v,msg) end
local function eq(a,b,msg) check(a==b,(msg or '')..': expected '..tostring(b)..', got '..tostring(a)) end

-- A bank set up today has the old unsigned protocol off (config.setup).
local h=Hub.new(); h.acceptV1=false; h:restartHost()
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

local function signedClient(node) return node.client.config end

local cashier=h:client(2); local station=h:client(3)

-- 1. A wrong or missing modem name never stops a computer: any wired modem will do.
do
 local opened={}
 local node=h:computer(9)
 node.env.peripheral={getNames=function() return {'left','back','top'} end,wrap=function(name)
  if name=='left' then return {isWireless=function() return true end,transmit=function() end} end
  if name=='back' then return {isWireless=function() return false end,transmit=function() end} end
  if name=='top' then return {list=function() return {} end} end
 end}
 node.env.rednet.open=function(name) opened[#opened+1]=name end
 local c={role='station',modem='race-1'}
 node.require('derby.config').network(c)
 eq(c.modem,'back','Wired modem found by itself'); eq(#opened,1,'Only the wired modem opened'); eq(opened[1],'back','Opened the wired one')
 node.env.peripheral={getNames=function() return {} end,wrap=function() end}
 local ok,err=pcall(node.require('derby.config').network,{role='station'})
 check(not ok and tostring(err):find('No wired modem'),'No modem at all: a plain message, not a crash')
end

-- 2. No pairing step: the first request finds the bank and joins by itself.
local r=h:call(station,'read',{op='lookup',account='house-1'})
check(r.ok and r.balance==100,'First request works without pairing')
local sc=signedClient(station)
check(type(sc.stationKey)=='string' and #sc.stationKey==32,'Station made its key')
eq(hostConfig().keys['3'],sc.stationKey,'Bank saved the same key')
eq(hostConfig().clients['3'],'station','Bank lists the role')

-- A computer with no saved bank ID finds the bank by its advertised name.
local roamer=h:computer(4); roamer.client=roamer.require('derby.client').new({modem='wired',role='station'})
r=h:call(roamer,'read',{op='lookup',account='house-1'})
check(r.ok,'Found the bank by name'); eq(roamer.client.config.host,1,'Saved the bank it found')

-- 3. Signed play for a signed-in player.
h.trace={}
local r=h:call(station,'read',{op='lookup',account='house-1'})
check(r.ok and r.balance==100,'Signed lookup works')
r=h:call(station,'mutate',{op='reserve',account='house-1',game='slots',round='s1',stake=5,maximum=20})
check(r.ok,'Signed reserve works'); eq(balance(),95,'Stake taken')
local reserveMessage=sent(3,'pine-casino-v2')[#sent(3,'pine-casino-v2')]
r=h:call(station,'mutate',{op='settle',account='house-1',round='s1',amount=12})
check(r.ok,'Signed settle works'); eq(balance(),107,'Payout landed')
eq(#sent(3,'pine-derby-house-v1'),0,'A paired station never uses the old protocol')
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
h.packets={{from=3,to=1,message={token='x',request={op='lookup',account='house-1'}},protocol='pine-derby-house-v1'}}
h:pump()
local last=h.trace[#h.trace]
check(last.from==1 and last.message.result.ok==false and last.message.result.join,'Old protocol refused for a joined ID')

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

-- 8. A new player signs up at a station: their word is their name and account.
r=h:call(station,'mutate',{op='register',word='crane',mascot='fox'})
check(r.ok and r.account=='crane' and r.name=='CRANE','Station signs up a new player')
eq(h:state().accounts.crane.mascot,'fox','Mascot kept with the player')
r=h:call(station,'mutate',{op='register',word='CRANE',mascot='cat'})
check(not r.ok and r.error:find('TAKEN'),'A word is taken once')
r=h:call(station,'mutate',{op='register',word='cranes'})
check(not r.ok,'Only five letter words')
r=h:call(station,'mutate',{op='mascot',account='crane',mascot='otter'})
check(r.ok,'Player changes mascot'); eq(h:state().accounts.crane.mascot,'otter','New mascot saved')
r=h:call(station,'read',{op='players'})
check(r.ok and #r.players==1 and r.players[1].name=='CRANE' and r.players[1].mascot=='otter','WHO ARE YOU? lists signed-up players only')

-- 9. The cashier joins by itself and signs players up too.
r=h:call(cashier,'mutate',{op='register',word='amber',mascot='deer'})
check(r.ok,'Cashier signs up a player')
r=h:call(cashier,'read',{op='players'})
eq(r.players[1].name,'AMBER','Players come A to Z'); eq(r.players[2].name,'CRANE','Then the next')

-- 10. The bank forgot its keys (reset): the station is told, joins again, carries on.
local hc=hostConfig(); hc.keys={}; hc.clients={}; hc.acceptV1=false
h.host.env.fs.delete('/house-config.json')
h.host.co=coroutine.create(function() h.host.require('derby.server').run(hc) end); coroutine.resume(h.host.co)
local oldKey=signedClient(station).stationKey
r=h:call(station,'read',{op='lookup',account='crane'})
check(r.ok,'Station joined again after the bank reset')
check(signedClient(station).stationKey~=oldKey,'With a new key')

-- Events that arrive while a request waits for the bank are handed on, not lost: the
-- race wall's voice clip downloads land here (the announcer was silent in the casino).
do
 local seen={}
 station.client.onEvent=function(e,a) seen[#seen+1]=e..':'..tostring(a) end
 h:start(station,'read',{op='lookup',account='house-1'})
 assert(coroutine.resume(station.co,'http_success','http://x/race/go.dfpwm',{}))
 assert(coroutine.resume(station.co,'speaker_audio_empty','left'))
 h:pump()
 check(station.finished and station.result.ok,'The request still completes')
 eq(seen[1],'http_success:http://x/race/go.dfpwm','Clip download handed on')
 eq(seen[2],'speaker_audio_empty:left','Speaker event handed on')
 station.client.onEvent=nil
end

print('PASS signed house messages ('..count..' checks)')
