-- Storage Vault checks, run with plain Lua from the storage-vault folder:
--   lua5.4 tests/run.lua [SHOTS_DIR]
-- With SHOTS_DIR it also writes screen dumps there; turn them into pictures with
--   python3 ../cc-arcade/tools/screens/png.py SHOTS_DIR
-- Uses a pretend monitor (cc-arcade/tools/screens/screen.lua) and pretend bridge, not
-- a real Refined Storage network.
package.path='./?.lua;'..package.path
local out=arg[1]
local count=0
local function check(v,msg) count=count+1; assert(v,msg) end
local function eq(a,b,msg) check(a==b,(msg or '')..': expected '..tostring(b)..', got '..tostring(a)) end
colors={}
for i,name in ipairs({'white','orange','magenta','lightBlue','yellow','lime','pink','gray','lightGray','cyan','purple','blue','brown','green','red','black'}) do colors[name]=math.tointeger(2^(i-1)) end
keys=setmetatable({},{__index=function(t,k) rawset(t,k,k); return k end})
local screen=dofile('../cc-arcade/tools/screens/screen.lua')
local scene=require('scene')
local vault=require('vault')

-- Words and numbers.
eq(scene.amount(1234),'1,234','Thousands get a comma'); eq(scene.amount(412870),'412,870','Hundreds of thousands')
eq(scene.amount(1250000),'1.2M','Millions are short'); eq(scene.amount(-40),'-40','Negative change')
eq(scene.pretty({name='minecraft:cobbled_deepslate'}),'COBBLED DEEPSLATE','Name from the item ID')
eq(scene.pretty({name='x',label='Iron Ingot'}),'IRON INGOT','Display name wins')
eq(scene.crates(1),1,'1 item is one crate'); eq(scene.crates(10),2,'10 items is two crates'); eq(scene.crates(999999),6,'A million is six crates'); eq(scene.crates(0),0,'None is no crate')
eq(scene.colorName('minecraft:iron_ingot'),'white','Iron glows white'); eq(scene.colorName('minecraft:oak_log'),'orange','Dull colours become neon'); eq(scene.colorName('minecraft:diamond'),'cyan','Diamonds are cyan'); eq(scene.colorName('minecraft:redstone'),'red','Redstone is red, not stone grey')
eq(scene.colorName('mod:thing'),scene.colorName('mod:thing'),'Unknown items keep one colour')

-- Disks fill in order and say when they're full.
eq(scene.diskFill(1,.5),1,'First disk full at half'); eq(scene.diskFill(5,.5),0,'Fifth disk empty at half'); check(math.abs(scene.diskFill(3,.3)-.4)<1e-9,'Third disk partly full')
eq(scene.ledColor(0),'gray','Empty disk light'); eq(scene.ledColor(.5),'lime','Half disk light'); eq(scene.ledColor(1),'red','Full disk light')
eq(scene.ledColor(nil),'lightBlue','Unknown fill light')

-- Reading a bridge: both count spellings, merged duplicates, and fill.
local fake={isOnline=function() return true end,
 getItems=function() return {{name='a:x',count=5},{name='a:y',amount=50},{name='a:x',count=3}} end,
 getUsedItemStorage=function() return 25 end,getTotalItemStorage=function() return 100 end}
local s=vault.read(fake)
eq(#s.items,2,'Duplicates merged'); eq(s.items[1].name,'a:y','Biggest first'); eq(s.items[2].count,8,'Duplicate counts added')
eq(s.total,58,'Total items'); eq(s.fill,.25,'Fill from used and total')
eq(vault.read({getItems=function() return {} end,getUsedItemStorage=function() return 30 end,getMaxItemStorage=function() return 120 end}).fill,.25,'ATM10 bridge: fill from getMaxItemStorage')
local before=vault.read(fake); before.items[2].count=2
vault.compare(s,before)
eq(s.items[2].change,6,'Change since last reading')
local off=vault.read({isOnline=function() return false end,listItems=function() return {} end})
eq(off.online,false,'Offline controller'); check(off.fill==nil,'No fill without storage numbers')
check(select(1,scene.caption({kind='wide'},off))=='STORAGE OFFLINE','Offline is spelled out')
-- ATM10 (AP 0.8): isOnline is "the network has energy". Say why, and trust items over it.
local unlinked=vault.read({isOnline=function() return false end,getItems=function() return {} end,getEnergyCapacity=function() return 0 end})
eq(unlinked.online,false,'Unlinked bridge is offline'); eq(unlinked.why,'link','No energy capacity means not touching the cables')
check(select(1,scene.caption({kind='wide'},unlinked))=='BRIDGE NOT LINKED','Unlinked bridge is spelled out')
local unpowered=vault.read({isOnline=function() return false end,getItems=function() return {} end,getEnergyCapacity=function() return 1000 end})
eq(unpowered.why,'power','Capacity but no energy means no power')
check(select(1,scene.caption({kind='wide'},unpowered))=='STORAGE HAS NO POWER','No power is spelled out')
local sees=vault.read({isOnline=function() return false end,getItems=function() return {{name='a:x',count=5}} end})
eq(sees.online,true,'A bridge that lists items is online whatever isOnline says')
-- Finding the bridge by type on any side or modem; the working one wins.
local devs={
 rs_bridge_0={types={'rs_bridge'},p={isOnline=function() return false end,getItems=function() return {} end,getEnergyCapacity=function() return 0 end}},
 rsBridge_1={types={'rsBridge'},p={isOnline=function() return true end,getItems=function() return {{name='a:x',count=9}} end}},
 left={types={'advancedperipherals:rs_bridge_v2'},p={getItems=function() return {} end}},
 monitor_0={types={'monitor'},p={}},
}
local fakeP={getNames=function() local n={} for k in pairs(devs) do n[#n+1]=k end table.sort(n) return n end,
 getType=function(n) return table.unpack(devs[n].types) end,wrap=function(n) return devs[n] and devs[n].p end}
eq(vault.findBridge(fakeP),devs.rsBridge_1.p,'The bridge that sees items wins over an unlinked one')
check(vault.isBridge({'advancedperipherals:rs_bridge_v2'},true),'Any "bridge" type that lists items counts')
check(not vault.isBridge({'monitor'},true),'A monitor is not a bridge')
local broken=vault.read({getItems=function() error('boom') end})
eq(#broken.items,0,'A failing bridge reads as empty instead of crashing')

-- Flying cubes go into the drive for gains and out for losses.
local spots={{x=5,z=0,height=3},{x=4,z=2,height=1}}
local f=scene.flights(spots,{{name='a',change=100},{name='b',change=-5}},0,5)
check(#f>=2,'Cubes fly for each change')
check(f[1].to[2]>f[1].from[2]-3 and f[1].to[1]<f[1].from[1],'Gains fly toward the drive')
check(f[#f].from[1]<f[#f].to[1],'Losses fly out of the drive')
check(scene.flightPos(f[1],f[1].t0+.5)~=nil and scene.flightPos(f[1],f[1].t0+5)==nil,'Cubes land and vanish')

-- The director's running order puts the biggest changes first.
local order=scene.shots({items={{name='a',count=9,change=0},{name='b',count=5,change=-40},{name='c',count=2,change=7}}})
eq(order[1].kind,'wide','Opens wide'); eq(order[2].kind,'drive','Then the drive'); eq(order[3].name,'b','Then the biggest change'); eq(order[4].name,'c','Then the next')

-- Run the real program on pretend monitors and take pictures.
local seed=11
local function random(lo,hi) seed=(seed*1103515245+12345)%2147483648; return lo+seed%(hi-lo+1) end
local function run(w,h,shots,tag)
 local mon=screen.new(w,h)
 local now=0
 term={current=function() return mon end,redirect=function(x) local o=term._c or mon; term._c=x; return o end,getSize=function() return mon.getSize() end}
 window={create=function(parent,x,y,ww,hh) return screen.window(parent,x,y,ww,hh) end}
 os.startTimer=function() return 1 end
 os.pullEvent=function() return coroutine.yield() end
 package.loaded['vendor.Pine3D']=nil; package.loaded['vendor.betterblittle']=nil
 local pine=require('vendor.Pine3D')
 local co=coroutine.create(function() return vault.run({target=mon,source=vault.demo(random),pine=pine,clock=function() return now end,demo=true}) end)
 local function send(...) local ok,err=coroutine.resume(co,...); assert(ok,err) end
 send()
 for _,shot in ipairs(shots) do
  while now<shot.at do now=now+.1; send('timer',1) end
  if shot.touch then send('monitor_touch','top',3,3); now=now+.1; send('timer',1) end
  -- The title, captions and hint always show.
  local function row(y) local r=''; for x=1,w do r=r..mon.char(x,y) end return r end
  check(row(1):find('STORAGE VAULT'),'Title on '..w..'x'..h)
  check(row(h):find('SHOT'),'Hint row on '..w..'x'..h)
  if out then
   local file=assert(io.open(('%s/vault-%s-%s.json'):format(out,tag,shot.name),'w')); file:write(mon.dump()); file:close()
  end
 end
 send('key',keys.q)
 eq(coroutine.status(co),'dead','Q stops the show')
end
run(57,24,{{name='1-wide',at=2.5},{name='2-drive',at=8.5},{name='3-item',at=14.2},{name='4-item',at=20.4},{name='5-wide-later',at=33}},'small')
run(100,52,{{name='1-wide',at=2.5},{name='2-drive',at=8.5},{name='3-item',at=14.2},{name='4-item',at=20.4}},'big')
print('PASS storage vault ('..count..' checks; pretend monitor and bridge, not real Refined Storage)')
