-- Screenshots and a run-through of the cashier (derby/cashier.lua + derby/till.lua) with
-- a drawer on each side: DEPOSIT with no iron says where to put it, then takes it.
-- Run from cc-arcade: lua5.4 tools/screens/cashier.lua OUTDIR [WIDTH HEIGHT]
-- Then: python3 tools/screens/png.py OUTDIR
local out=arg[1] or 'screens'
local W,H=tonumber(arg[2] or 51),tonumber(arg[3] or 19)
local screen=dofile('tools/screens/screen.lua')
local monitor=screen.new(W,H)
local env=dofile('tools/screens/sim.lua').computer(monitor)
local boxes={left={},right={}}
local function box(name)
 local items=boxes[name]
 return {list=function() return items end,getItemDetail=function(s) return items[s] end,
  pushItems=function(to,s,n) boxes[to][1]={name=items[s].name,count=n+(boxes[to][1] and boxes[to][1].count or 0)}
   items[s].count=items[s].count-n; if items[s].count==0 then items[s]=nil end; return n end}
end
env.peripheral={getNames=function() return {'left','right'} end,wrap=function(n) return boxes[n] and box(n) end,find=function() end}
-- One player, one bank kept in memory.
local player={account='ddddd',name='DDDDD',mascot='fox'}
env.require('derby.players').current=function() return player end
env.require('derby.players').touch=function() end
env.require('derby.config').write=function() end
local saved={}
env.require('derby.store').open=function() return {get=function() return saved end,save=function(_,s) saved=s end} end
env.require('derby.store').copy=function(v) return v end
local policy=env.require('derby.currency').iron()
local balance,deal=4,nil
local client={config={},localState=function() return {} end}
function client:read(q)
 if q.op=='currency' then return {ok=true,apiVersion=2,policy=policy} end
 return {ok=true,balance=balance}
end
function client:mutate(q)
 if q.op=='exchange' then deal={id='t1',kind=q.direction,items=q.requestedItems,entry=policy.entries[q.entryId]}; return {ok=true,transfer=deal} end
 if q.op=='complete' then balance=balance+q.moved; return {ok=true,confirmedItems=q.moved,balance=balance} end
 return {ok=false,error='Storage holds less than the credits owed. Add items, then count again.'}
end
local app=coroutine.create(function() env.require('derby.cashier').run(client,monitor) end)
local function send(...) local ok,err=coroutine.resume(app,...); assert(ok,err); assert(coroutine.status(app)~='dead','cashier stopped') end
local function save(name)
 local f=assert(io.open(('%s/%dx%d-%s.json'):format(out,W,H,name),'w')); f:write(monitor.dump()); f:close(); print('wrote '..name)
end
send(); save('1-start')
send('key',env.keys.enter)
for _=1,3 do send('key',env.keys.right) end -- amount 64
save('2-ready')
send('key',env.keys.d); save('3-no-iron')
send('key',env.keys.enter); save('4-back')
boxes.left[1]={name='minecraft:raw_iron',count=9}; boxes.right[1]={name='minecraft:iron_ingot',count=40}
send('key',env.keys.d); save('5-wrong-item'); send('key',env.keys.enter)
boxes.left[1]=nil; boxes.right[1].count=64
send('key',env.keys.d); save('6-confirm')
send('key',env.keys.enter)
assert(balance==68,'64 iron from the pay-out drawer became 64 credits')
assert(boxes.left[1].count==64 and not boxes.right[1],'and moved to the pay-in drawer')
save('7-done')
-- Those 64 are the house's now: no second deposit, and none after X swaps the drawers.
send('key',env.keys.d); save('8-house-iron'); send('key',env.keys.enter)
send('key',env.keys.x); send('key',env.keys.x); send('key',env.keys.enter)
send('key',env.keys.d); send('key',env.keys.enter); send('key',env.keys.enter)
assert(balance==68,'House iron earned credits')
boxes.right[1]={name='minecraft:iron_ingot',count=64} -- the new pay-in drawer was empty
send('key',env.keys.d); send('key',env.keys.enter)
assert(balance==132,'Fresh iron in the swapped drawer still pays: '..balance)
print('PASS cashier screens')
