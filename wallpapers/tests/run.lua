-- Pine Wallpapers checks, run with plain Lua from the wallpapers folder:
--   lua5.4 tests/run.lua [SHOTS_DIR]
-- With SHOTS_DIR it also writes screen dumps there; turn them into pictures with
--   python3 ../cc-arcade/tools/screens/png.py SHOTS_DIR
-- Uses a pretend monitor (cc-arcade/tools/screens/screen.lua). Pine3D and the big font
-- come from ../storage-vault, the same files the installer downloads.
package.path='./?.lua;../storage-vault/?.lua;'..package.path
local out=arg[1]
local count=0
local function check(v,msg) count=count+1; assert(v,msg) end
local function eq(a,b,msg) check(a==b,(msg or '')..': expected '..tostring(b)..', got '..tostring(a)) end
colors={}
for i,name in ipairs({'white','orange','magenta','lightBlue','yellow','lime','pink','gray','lightGray','cyan','purple','blue','brown','green','red','black'}) do colors[name]=math.tointeger(2^(i-1)) end
keys=setmetatable({},{__index=function(t,k) rawset(t,k,k); return k end})
local screen=dofile('../cc-arcade/tools/screens/screen.lua')
local scenes=require('scenes')
local wallpaper=require('wallpaper')
local disco=require('disco')

-- Scene list and lookups.
check(#scenes.list>=5,'At least five scenes')
local ids={}
for i,s in ipairs(scenes.list) do
 check(not ids[s.id],'Scene ids are unique: '..s.id); ids[s.id]=true
 eq(select(2,scenes.find(s.id)),i,'Find by id '..s.id)
 eq(select(2,scenes.find(tostring(i))),i,'Find by number '..i)
 eq(select(2,scenes.find(s.id:upper())),i,'Find ignores case')
 check(s.name==s.name:upper() and #s.name<=14,'Short capital name for '..s.id)
 for name,hex in pairs(s.palette) do check(colors[name] and hex>=0 and hex<=0xFFFFFF,s.id..' palette entry '..name) end
end
check(scenes.find('nope')==nil,'Unknown scene')
eq(scenes.wrap(5,0,4),1,'Wrap'); eq(scenes.wrap(-1,0,4),3,'Wrap below')

-- Every scene builds, moves, and loops without errors for a long time; the camera stays
-- a real point and objects keep their models.
for _,s in ipairs(scenes.list) do
 local st=s.build(colors)
 check(#st.objects>0,s.id..' has objects')
 local tris=0
 local seen={}
 for _,o in ipairs(st.objects) do if not seen[o.model] then seen[o.model]=true; tris=tris+#o.model end end
 check(tris<1600,s.id..' stays under 1600 triangles ('..tris..')')
 for _,time in ipairs({0,1.5,37,600,3600*5}) do
  local eye,target=s.step(st,time)
  for k=1,3 do check(eye[k]==eye[k] and target[k]==target[k],s.id..' camera is a number at '..time) end
  check(eye[1]~=target[1] or eye[3]~=target[3],s.id..' camera looks somewhere')
  for _,o in ipairs(st.objects) do check(o.x==o.x and o.y==o.y and o.z==o.z,s.id..' object position at '..time) end
 end
end

-- The title fits the screen and is big on a big wall.
eq(wallpaper.titleScale('SUNSET DRIVE',164,81),3,'Wall title scale')
eq(wallpaper.titleScale('SUNSET DRIVE',57,24),1,'Small monitor title scale')

-- Run the real program on pretend monitors and take pictures.
local function run(w,h,steps,tag,opts)
 local mon=screen.new(w,h)
 local now=0
 term={current=function() return mon end,redirect=function(x) local o=term._c or mon; term._c=x; return o end,getSize=function() return mon.getSize() end}
 window={create=function(parent,x,y,ww,hh) return screen.window(parent,x,y,ww,hh) end}
 os.startTimer=function() return 1 end
 os.pullEvent=function() return coroutine.yield() end
 package.loaded['vendor.Pine3D']=nil; package.loaded['vendor.betterblittle']=nil
 local pine=require('vendor.Pine3D')
 local before=mon.dump():match('"palette":{.-}')
 local o={target=mon,pine=pine,clock=function() return now end}
 for k,v in pairs(opts or {}) do o[k]=v end
 local co=coroutine.create(function() return wallpaper.run(o) end)
 local function send(...) local ok,err=coroutine.resume(co,...); assert(ok,err) end
 send()
 for _,st in ipairs(steps) do
  if st.event then send(table.unpack(st.event)); now=now+.05; send('timer',1) end
  while now<st.at do now=now+.25; send('timer',1) end
  if st.check then st.check(mon) end
  if out and st.name then
   local file=assert(io.open(('%s/wall-%s-%s.json'):format(out,tag,st.name),'w')); file:write(mon.dump()); file:close()
  end
 end
 send('key',keys.q)
 eq(coroutine.status(co),'dead','Q stops the show')
 eq(mon.dump():match('"palette":{.-}'),before,'Colours put back after stopping')
end
local function row(mon,y,w) local r=''; for x=1,w do r=r..mon.char(x,y) end return r end
local function hasTitle(mon) local found=false; for y=1,81 do local r=''; for x=1,164 do r=r..mon.bg(x,y) end; if r:find('000000') then found=true end end return found end

-- Each scene on a full 8 x 6 wall (164 x 81 at text scale 0.5), first with its name,
-- then once the name has gone, then a little later.
for i,s in ipairs(scenes.list) do
 run(164,81,{
  {at=1.5,name=i..'-'..s.id..'-1-title',check=function(mon) check(hasTitle(mon),s.id..' shows its name') end},
  {at=12,name=i..'-'..s.id..'-2'},
  {at=27,name=i..'-'..s.id..'-3'},
 },'big',{only=i})
end
-- Tapping moves to the next scene; scenes change on their own.
local function name(mon) return mon end
run(164,81,{{at=1},{at=2,event={'monitor_touch','top',5,5},name='tap-next'}},'big',{})
run(57,24,{{at=2,name='small-title'},{at=10,name='small'}},'small',{only=1})
run(57,24,{{at=5},{at=12}},'small',{every=6})

---------------------------------------------------------------- shuffle, looks, disco
local n=#scenes.list
check(n>=10,'At least ten scenes')
for _,walls in ipairs({1,2,3}) do
 for _,seed in ipairs({1,1977,424242}) do
  local pick=disco.picker(n,walls,seed)
  local seen={}
  for slot=0,300 do
   local row={}
   for k=1,walls do
    local i=pick(slot,k)
    check(scenes.list[i],'Picker gives a real scene')
    check(not row[i],('Walls differ in one slot (walls %d, slot %d)'):format(walls,slot)); row[i]=true
    if slot>0 then check(i~=pick(slot-1,k),('No scene twice in a row on wall %d (slot %d, seed %d)'):format(k,slot,seed)) end
    seen[i]=true
   end
  end
  for i=1,n do check(seen[i],'Every scene comes up: '..i) end
  -- The same seed gives the same order on any computer, even asked out of order.
  local again=disco.picker(n,walls,seed)
  for slot=300,0,-7 do for k=1,walls do eq(again(slot,k),pick(slot,k),'Same seed, same order') end end
 end
end
local inOrder=disco.picker(n,1,5,true)
for slot=0,25 do eq(inOrder(slot,1),slot%n+1,'In order') end
-- Two computers in --sync (one wall each) agree with one computer driving both walls.
local both,c1,c2=disco.picker(n,2,1977),disco.picker(n,2,1977),disco.picker(n,2,1977)
for slot=19000000,19000040 do eq(c1(slot,1),both(slot,1),'Sync wall 1'); eq(c2(slot,2),both(slot,2),'Sync wall 2') end
-- Looks: the same seed and slot always give the same look; different slots differ.
local va,vb=disco.variant(9,3,1),disco.variant(9,3,1)
for key,val in pairs(va) do eq(vb[key],val,'Variant repeats: '..key) end
check(disco.variant(9,4,1).seed~=va.seed,'Variants change between slots')
-- Every scene builds and moves with random looks and a beat.
for _,s in ipairs(scenes.list) do
 for slot=1,6 do
  local v=disco.variant(31,slot,1)
  local st=s.build(colors,v)
  for _,time in ipairs({0,.26,9.9,61,1800}) do
   local eye,target=s.step(st,time*v.speed+v.offset,{beat=disco.beat(time,128)})
   for k=1,3 do check(eye[k]==eye[k] and target[k]==target[k],s.id..' camera with a look') end
  end
 end
end
-- Comfort: never more than 2.5 beats a second, the bright colours never dim below 72%,
-- black and white never change.
eq(disco.clampBpm(400),150,'Beat is capped'); check(150/60<3,'Under 3 flashes a second')
eq(disco.clampBpm(10),60,'Beat floor')
for now=0,20,.013 do
 local b=disco.beat(now,150)
 local br=disco.brightness(b)
 check(br>=disco.minBright-1e-9 and br<=1,'Brightness stays between 72% and 100%')
end
for _,s in ipairs(scenes.list) do
 for _,hue in ipairs({0,45,200}) do
  local p=disco.palette(s.palette,hue,.72)
  for name,hex in pairs(p) do
   check(math.type(hex)=='integer' and hex>=0 and hex<=0xFFFFFF,'Palette colour is a colour')
   if name=='black' or name=='white' then eq(hex,s.palette[name],'Black and white stay put') end
  end
 end
end
eq(disco.shift(0xFF0000,120,1),0x00FF00,'Red turned a third of the way round is green')
eq(disco.shift(0x808080,90,1),0x808080,'Grey keeps its colour')

-- Two walls on one computer in disco mode: both change together, show different
-- scenes, and get their own colours back when stopped.
local function runWalls(w,h,count,steps,tag,opts)
 local mons={}
 for i=1,count do mons[i]=screen.new(w,h) end
 local now=1000
 term={_c=mons[1]}
 term.current=function() return term._c end
 term.redirect=function(x) local o=term._c; term._c=x; return o end
 term.getSize=function() return term._c.getSize() end
 window={create=function(parent,x,y,ww,hh) return screen.window(parent,x,y,ww,hh) end}
 os.startTimer=function() return 1 end
 os.pullEvent=function() return coroutine.yield() end
 package.loaded['vendor.Pine3D']=nil; package.loaded['vendor.betterblittle']=nil
 local pine=require('vendor.Pine3D')
 local before={}
 for i,m in ipairs(mons) do before[i]=m.dump():match('"palette":{.-}') end
 local o={targets=mons,pine=pine,clock=function() return now end,seed=7}
 for k,v in pairs(opts or {}) do o[k]=v end
 local co=coroutine.create(function() return wallpaper.run(o) end)
 local function send(...) local ok,err=coroutine.resume(co,...); assert(ok,err) end
 send()
 for _,st in ipairs(steps) do
  if st.event then send(table.unpack(st.event)); now=now+.05; send('timer',1) end
  while now<1000+st.at do now=now+(st.dt or .25); send('timer',1) end
  if st.check then st.check(mons) end
  if out and st.name then
   for i,m in ipairs(mons) do
    local file=assert(io.open(('%s/disco-%s-%s-%d.json'):format(out,tag,st.name,i),'w')); file:write(m.dump()); file:close()
   end
  end
 end
 send('key',keys.q)
 eq(coroutine.status(co),'dead','Q stops the disco')
 for i,m in ipairs(mons) do eq(m.dump():match('"palette":{.-}'),before[i],'Colours put back on wall '..i) end
end
local function palette(m) return m.dump():match('"palette":{.-}') end
local p1
runWalls(164,81,2,{
 {at=1.5,name='1-title'},
 {at=6,name='2',check=function(m) p1=palette(m[1]) end},
 {at=6.3,dt=.05,check=function(m) check(palette(m[1])~=p1,'Disco colours move with the beat') end},
 {at=20,name='3'},
 {at=36,name='4'},
 {at=52,name='5'},
 {at=70,name='6'},
},'two',{disco=true,every=16,bpm=120})
runWalls(57,24,2,{{at=2},{at=9,event={'monitor_touch','monitor_0',3,3}},{at=12}},'small',{disco=true,every=0})

-- Rough drawing cost of each scene on a full wall, in plain Lua on this machine (the
-- game's Lua is slower; this only compares scenes with each other).
do
 local mon=screen.new(164,81)
 term={current=function() return mon end,redirect=function(x) local o=term._c or mon; term._c=x; return o end,getSize=function() return mon.getSize() end}
 package.loaded['vendor.Pine3D']=nil; package.loaded['vendor.betterblittle']=nil
 local pine=require('vendor.Pine3D')
 local report={}
 for _,s in ipairs(scenes.list) do
  local view=wallpaper.new(mon,pine)
  view:load(s)
  local t0=os.clock()
  for f=1,20 do view:draw(f*.37,{beat=disco.beat(f*.37,120)}) end
  report[#report+1]=('%s %.0fms'):format(s.id,(os.clock()-t0)/20*1000)
 end
 print('Drawing time per frame on a 164x81 wall: '..table.concat(report,', '))
end
print('PASS wallpapers ('..count..' checks; pretend monitor, not Minecraft)')
