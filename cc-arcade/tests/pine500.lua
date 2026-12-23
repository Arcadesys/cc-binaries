-- Pine 500: driving, walls, crashes, computer drivers, the network game between pretend
-- computers, controls, screens at three sizes and the real event loop.
-- Execute with: python3 cc-arcade/tools/test_contracts.py --suite tests/pine500.lua
local count=0
local function check(v,msg) count=count+1; if not v then error(msg or 'check failed',2) end end
local function eq(a,b,msg) count=count+1; if a~=b then error((msg or '')..': expected '..tostring(b)..', got '..tostring(a),2) end end
local screen=dofile('tools/screens/screen.lua')
local sim=dofile('tools/screens/sim.lua')
local function computer(w,h) local m=screen.new(w or 51,h or 19); local env=sim.computer(m); env.term.redirect(m); return env,m end
local env=computer()
colors=env.colors
local world=env.require('pine500.world'); local bot=env.require('pine500.bot'); local scene=env.require('derby.scene')
local GAS,BRAKE,LEFT,RIGHT,HELP=world.GAS,world.BRAKE,world.LEFT,world.RIGHT,world.HELP
local function saw(st,k,i) for _,e in ipairs(st.events) do if e.k==k and (not i or e.i==i or e.j==i) then return e end end end
local function go(st,inputs,n,till) for t=1,n do world.step(st,inputs); if till and till() then return t end end end
local function green(st) go(st,{},100,function() return st.phase=='race' end); eq(st.phase,'race','Green flag') end

-- The road: measuring a place gives back the place, on both courses.
for c=1,#world.courses do
 world.use(c)
 for k=0,60 do
  for _,off in ipairs({-scene.half,0,scene.half}) do
   local s=scene.length*k/61
   local x,z=world.place(s,off); local s2,off2=world.project(x,z,s+1)
   check(math.abs(s2-s)<.05 and math.abs(off2-off)<.05,'Place on course '..c..' at '..s)
  end
 end
end
-- Laguna Seca: eleven turns, a lap the shape of the real one, and the Corkscrew downhill.
do
 world.use(3); eq(world.courses[3].name,'LAGUNA SECA'); local h=scene.height
 check(math.abs(scene.length/3602-.36)<.01,'The real lap, to scale: '..scene.length)
 local top,at=0,0; for d=0,scene.length do if h(d)>top then top,at=h(d),d end; check(h(d)>=0 and math.abs(h(d+1)-h(d))<.25,'No cliffs at '..d) end
 check(top>17 and top<19,'The climb: '..top); check(at>890 and at<935 and h(at+80)<h(at)-8,'then the drop through the Corkscrew'); check(h(0)==0 and h(scene.length-1)<.1,'Level at the line')
 -- No two bits of road closer than their walls.
 for a=0,scene.length,6 do for b=a+60,math.min(a+scene.length-60,scene.length),6 do
  local x1,z1=scene.centre(a); local x2,z2=scene.centre(b); check((x1-x2)^2+(z1-z2)^2>14^2,'Room between '..a..' and '..b) end end
 -- The ground is under the road, never over it.
 for d=0,scene.length,9 do local x,z=scene.centre(d); check(scene.ground(x,z)<h(d)+1.2,'Ground at '..d..': '..scene.ground(x,z)..' '..h(d)) end
 world.use(1); eq(scene.height(100),0,'The other tracks are flat')
end
-- Alone on the road: nothing moves before the green, then gas goes and brake stops.
local st=world.new(1,1,5,1)
local x0=st.cars[1].x
go(st,{GAS},20); eq(st.cars[1].x,x0,'Held on the grid'); green(st)
go(st,{GAS+HELP},40); local fast=world.speed(st.cars[1]); check(fast>35 and fast<=world.TOP,'Up to speed: '..fast)
check(go(st,{BRAKE+HELP},20,function() return world.speed(st.cars[1])<1 end),'Brakes to a stop')
go(st,{BRAKE+HELP},20); check(world.speed(st.cars[1])<-3,'then backs up')
go(st,{GAS+HELP},20)
local off=st.cars[1].off; go(st,{GAS+HELP},12); go(st,{GAS+HELP+LEFT},4); check(st.cars[1].off<off-.3,'LEFT goes to the inside of a left-hand circuit')
off=st.cars[1].off; go(st,{GAS+HELP+RIGHT},14); check(st.cars[1].off>off,'RIGHT goes back out')
-- Straight at the concrete: a wreck, a wait, and a fresh car in the same place.
local function aim(p,angle,v) p.a=p.road+angle; p.vx,p.vz=math.cos(p.a)*v,-math.sin(p.a)*v; p.w=0 end
aim(st.cars[1],-1.2,46)
check(go(st,{0},20,function() return saw(st,'crash',1) end),'Hits the wall and crashes')
local p=st.cars[1]; eq(p.state,'wreck'); eq(p.crashes,1); eq(p.dmg,100); local where=p.dist
go(st,{GAS},10); eq(p.state,'wreck','Gas does nothing in a wreck')
check(go(st,{0},40,function() return saw(st,'back',1) end),'Towed'); eq(p.dmg,0,'Fresh car'); eq(p.state,'drive')
check(math.abs(p.dist-where)<40,'Where it crashed'); check(p.shield>0,'Protected for a moment')
-- A scrape costs damage but not the car.
go(st,{GAS+HELP},40); p.off=0; local x,z,a=world.place(p.s,4); p.x,p.z,p.a=x,z,a; aim(p,-.15,40)
check(go(st,{GAS},15,function() return saw(st,'wall',1) end),'Scrapes the wall'); check(p.dmg>0 and p.dmg<60 and p.state=='drive','Only damaged: '..p.dmg..' '..p.state..' '..saw(st,'wall',1).p)
-- Cars stay between the walls whatever anybody does.
local rnd={rnd=99}
for c=1,#world.courses do
 st=world.new(5,c,20); green(st); local lo,hi=world.limits()
 local held={}
 for t=1,1500 do
  for i=1,4 do if t%7==i then held[i]=math.floor(world.random(rnd)*32) end end
  world.step(st,held)
  for i,q in ipairs(st.cars) do check(q.off>lo-1.6 and q.off<hi+1.6 and q.x==q.x,'Car '..i..' inside the walls: '..q.off) end
 end
end
-- Car against car. Side by side they bump; nose to tail at speed they wreck.
local function pair(gap,v1,v2,side)
 local s=world.new(1,1,5,2); green(s)
 for i,c in ipairs(s.cars) do
  local x2,z2,a2=world.place(20+(i==2 and gap or 0),i==2 and side or 0)
  c.x,c.z,c.a,c.s,c.dist,c.road,c.off=x2,z2,a2,20+(i==2 and gap or 0),20,a2,i==2 and side or 0
  local v=i==1 and v1 or v2; c.vx,c.vz=math.cos(a2)*v,-math.sin(a2)*v
 end
 return s
end
st=pair(9,46,0,0); go(st,{GAS,0},8,function() return saw(st,'crash') end)
eq(st.cars[1].state,'wreck','Rear-ender wrecks the one behind'); eq(st.cars[2].state,'wreck','and the one in front')
st=pair(5,30,26,0); check(go(st,{GAS,0},15,function() return saw(st,'hit') end),'A nudge'); check(st.cars[1].state~='wreck' and st.cars[2].state~='wreck','A nudge wrecks nobody')
check(st.cars[2].dmg>0 or saw(st,'hit').p<2.5,'but costs damage')
-- Clipped on the back corner: that car spins, gathers itself up and drives on.
st=pair(3,44,30,1.2); check(go(st,{GAS+RIGHT,GAS},15,function() return saw(st,'spin') or saw(st,'crash') end),'A clipped corner spins somebody')
local spun=saw(st,'spin') or saw(st,'crash'); check(go(st,{GAS+HELP,GAS+HELP},80,function() return st.cars[spun.i].state=='drive' end),'and it recovers')
-- A shielded car passes through.
st=pair(6,40,0,0); st.cars[2].shield=20; go(st,{GAS,0},6); eq(st.cars[1].state,'drive','Fresh cars are not solid')
-- The yellow flag says which side.
st=pair(40,30,0,-3); st.cars[2].state='wreck'; local d,side,who=world.hazard(st,1); check(math.abs(d-40)<2 and side=='LEFT' and who==2,'Wreck ahead on the left')
-- Slipstream.
st=pair(7,45,45,0); world.step(st,{GAS,GAS}); check(st.cars[1].draft and not st.cars[2].draft,'Tucked in behind')
-- Laps cannot be had by going backwards or shuffling over the line.
st=world.new(1,1,5,1); green(st); p=st.cars[1]; aim(p,math.pi,20); go(st,{GAS},30); eq(p.lap,1); check(p.dist<0,'Backwards counts down')

-- Computer drivers finish on both courses, and the same seed is the same race.
local function race(seed,c)
 local s=world.new(seed,c,5); local b={}; for i=1,4 do b[i]=bot.new(seed*10+i) end
 local crashes=0
 while s.phase~='over' and s.tick<4000 do
  local m={}; for i=1,4 do m[i]=b[i]:input(s,i) end
  world.step(s,m); if saw(s,'crash') then crashes=crashes+1 end
 end
 return s,crashes
end
local total=0
for c=1,3 do for seed=1,4 do
 local s,n=race(seed,c); total=total+n
 eq(s.phase,'over','Race ends'); check(#s.order>=3,'Most finish: '..#s.order); local q=race(seed,c)
 if seed==1 then eq(table.concat(s.order,' ')..s.tick,table.concat(q.order,' ')..q.tick,'Same seed, same race') end
end end
check(total>0,'There are crashes'); print('bot races: '..total..' crashes in 12 races')

-- EASY: somebody who hardly steers, or steers late, always gets home on every course with no
-- crash, no spin and no damage, and near the front. HARD is as it was.
do
 local function clumsy(kind)
  local late={}
  return function(st)
   local p=st.cars[1]
   if kind=='hands off' then return 0 end
   if kind=='mashing' then return st.tick%14<7 and LEFT or RIGHT end
   late[#late+1]=p.off>1.8 and LEFT or p.off<-1.8 and RIGHT or 0
   return #late>8 and table.remove(late,1) or 0 -- most of a second behind
  end
 end
 for _,kind in ipairs({'hands off','mashing','late'}) do local podium=0
  for c=1,3 do for seed=1,2 do
   local s=world.new(seed,c,5,4,true); s.humans={true,false,false,false}; local drive=clumsy(kind); local b={}; for i=2,4 do b[i]=bot.new(seed*10+i) end
   while s.phase~='over' and s.tick<4000 do
    local m={drive(s)}; for i=2,4 do m[i]=b[i]:input(s,i,s.humans) end
    world.step(s,m); check(s.cars[1].state=='drive' and s.cars[1].dmg==0,kind..' never crashes on EASY')
    check(world.speed(s.cars[1])<world.TOP*.8,'Slower than HARD')
   end
   check(s.cars[1].fin,kind..' finishes course '..c); if s.cars[1].fin<=3 then podium=podium+1 end
  end end
  check(podium>=4,kind..' is in the race: top three in '..podium..' of 6')
 end
 local s=world.new(1,2,5,4,true); s.humans={true,false,true,false}; green(s); world.step(s,{0,0,0,0})
 local q=world.fromSnapshot(world.snapshot(s)); check(q.easy and q.cars[1].easy and not q.cars[2].easy and q.cars[3].easy,'A screen that joined knows who has it easy')
 check(not world.fromSnapshot(world.snapshot(world.new(1,1,5))).easy,'and when nobody has')
 go(s,{BRAKE},30); check(world.speed(s.cars[1])<1,'BRAKE still stops the car')
 -- The bend warning says the way the road goes, with time to spare.
 for c=1,3 do world.use(c); local said=0
  for d=0,scene.length,4 do
   local x,z,a=world.place(d,0); local car={x=x,z=z,a=a,s=d,vx=math.cos(a)*30,vz=-math.sin(a)*30}
   local way=world.bend(car); if way then said=said+1; local seen
    for e=12,75,3 do local _,_,_,k=scene.centre(d+e); if (way=='LEFT' and k or -k)>.01 then seen=true end end
    check(seen,'There is a bend to the '..way..' after '..d)
   end
  end
  check(said>10,'Bends are called on course '..c)
 end
end

-- Snapshots rebuild the race, and the guess between ticks lands near the next tick.
st=world.new(3,2,5); local bots={}; for i=1,4 do bots[i]=bot.new(i) end
local far,n=0,0
for _=1,500 do
 local m={}; for i=1,4 do m[i]=bots[i]:input(st,i) end
 local before=world.fromSnapshot(world.snapshot(st)); eq(before.tick,st.tick)
 for i,q in ipairs(st.cars) do local w=before.cars[i]; check(math.abs(w.x-q.x)<.01 and w.state==q.state and w.lap==q.lap and w.fin==q.fin,'Snapshot car '..i) end
 for i,q in ipairs(before.cars) do q.m=m[i] end
 local guess=world.glide(before,1,m[1],.1)
 world.step(st,m)
 if st.phase=='race' then for i,q in ipairs(st.cars) do if q.state=='drive' then far=far+math.sqrt((guess[i].x-q.x)^2+(guess[i].z-q.z)^2); n=n+1 end end end
end
check(far/n<.6,'Guesses are close: '..far/n)

-- The sounds: driven through the real app and the real sound file with a speaker that
-- writes down what it is given. Each thing the car does is heard, and only then.
do
 local e=computer(); local clock=0; local notes={}
 e.os.epoch=function() return clock end
 local speaker={playNote=function(i,v,p)
  check(p>=0 and p<=24 and p%1==0 and v>0 and v<=3,'A note the speaker can play: '..i..' '..p); notes[#notes+1]={i,p}; return true
 end,playSound=function() return true end}
 local app=e.require('pine500.app').new({solo=true,hard=true,seed=2,now=function() return clock end,sound=e.require('pine500.sound').new(speaker)})
 local w,scene=e.require('pine500.world'),e.require('derby.scene')
 app:command('start'); local st=app.session.state
 for i=2,w.SEATS do st.cars[i].pace=.01 end
 local mask=0; app.mask=function() return mask end
 local function run(ticks,each)
  notes={}; local n={}
  for _=1,ticks do
   if each then each(st.cars[1]) end
   local before=#notes; clock=clock+100; app:update(); app.sound:tick()
   check(#notes-before<=8,'No more notes at once than a speaker takes')
   n[app.tyre or 'none']=(n[app.tyre or 'none'] or 0)+1
  end
  local by={}; for _,q in ipairs(notes) do by[q[1]]=(by[q[1]] or 0)+1 end
  return by,n
 end
 while st.phase=='grid' do run(1) end
 run(10)
 mask=w.GAS+w.HELP
 local by,n=run(15); check(by.bit>=14 and not by.flute and not n.brake,'On a straight: the engine and nothing else')
 local first,last=notes[1][2],notes[#notes][2]; check(last>first+3,'The engine climbs with speed: '..first..' to '..last)
 mask=w.BRAKE+w.HELP
 by,n=run(5); check((n.brake or 0)>=3 and by.flute and by.hat,'Braking is heard')
 run(30); by,n=run(5); check(not n.brake and not by.flute,'Standing on the brakes is not')
 mask=w.HELP
 by,n=run(6,function(c) c.state='spin'; c.t=0; c.vx,c.vz=20,0; c.w=6 end); check(n.skid==6 and by.flute>=5,'A spin squeals')
 local c=st.cars[1]; c.state='drive'; c.w=0; c.dmg=0
 -- A bend taken as fast as the tyres hold squeals; the same bend taken gently does not.
 local best,k=0,0
 for s=0,scene.length,2 do local _,_,_,q=scene.centre(s); if math.abs(q)>k then best,k=s,math.abs(q) end end
 local function bend(speed,off)
  local x,z,a=w.place(best-4,off or 0)
  c.x,c.z,c.a,c.road,c.s,c.off,c.st,c.w,c.state=x,z,a,a,(best-4)%scene.length,off or 0,0,0,'drive'
  c.vx,c.vz=math.cos(a)*speed,-math.sin(a)*speed
  app.felt=nil
  return run(5)
 end
 mask=w.HELP
 local limit=math.sqrt(w.GRIP/k)
 by,n=bend(limit*1.02); check((n.skid or 0)>=2 and by.flute,'A bend at the limit squeals')
 by,n=bend(limit*.6); check(not n.skid and not by.flute,'A bend taken gently does not')
 by,n=bend(12,-(scene.half+w.KERB+1)); check((n.grass or 0)>=2 and by.basedrum,'Grass rumbles')
end

-- What the words say is what the picture shows: a lime car we call LEFT is drawn on the
-- left, one on the right on the right, and the LEFT key swings the view the same way.
do
 local e,m=computer(51,19); local clock=0
 local quiet={play=function() end,engine=function() end,tyres=function() end,tick=function() end}
 local app=e.require('pine500.app').new({solo=true,hard=true,seed=2,now=function() return clock end,sound=quiet})
 local r=e.require('pine500.render').new(m); local W=e.require('pine500.world'); app:command('start')
 local s=app.session.state; s.phase='race'; s.tick=200
 local function put(i,at,o,state) local c=s.cars[i]; local x2,z2,a2=W.place(at,o)
  c.x,c.z,c.a,c.road,c.s,c.off,c.state,c.shield,c.vx,c.vz=x2,z2,a2,a2,at,o,state or 'drive',0,0,0 end
 local function lime() local l,q=0,0
  for y=6,15 do for x=1,51 do for _,k in ipairs({m.bg(x,y),m.fgAt(x,y)}) do if k=='5' then if x<26 then l=l+1 else q=q+1 end end end end end
  return l,q end
 for i=2,4 do put(i,200+i*20,0) end
 put(1,20,0)
 put(3,32,-3,'wreck'); app.session.stateAt=clock; r:draw(app:view()); local l,q=lime(); local _,where=W.hazard(s,1)
 eq(where,'LEFT'); check(l>q,'LEFT is drawn on the left: '..l..' '..q)
 put(3,32,3,'wreck'); r:draw(app:view()); l,q=lime(); _,where=W.hazard(s,1)
 eq(where,'RIGHT'); check(q>l,'RIGHT is drawn on the right: '..l..' '..q)
 put(3,20,-3); eq(select(1,W.beside(s.cars,1)),true,'Beside on the left'); put(3,20,3); eq(select(2,W.beside(s.cars,1)),true,'Beside on the right')
 -- Turning left makes a car dead ahead drift to the right of the picture.
 for _=1,4 do s.cars[1].vx=math.cos(s.cars[1].a)*8; s.cars[1].vz=-math.sin(s.cars[1].a)*8; W.move(nil,s.cars[1],1,W.LEFT,.1) end
 put(3,34,0); r=e.require('pine500.render').new(m); r:draw(app:view()); l,q=lime(); check(q>l,'LEFT turns left: '..l..' '..q)
end

-- The network: pretend computers on one modem, a message arriving at the next pump.
local function network()
 local net={time=0,queue={},pcs={}}
 function net.pc(id,options)
  local e=computer(); local App=e.require('pine500.app')
  e.os.getComputerLabel=function() return 'PC'..id end
  local rn={isOpen=function() return true end,open=function() end,
   send=function(to,msg) net.queue[#net.queue+1]={to=to,from=id,msg=msg} end,
   broadcast=function(msg) net.queue[#net.queue+1]={from=id,msg=msg} end}
  local pc={id=id,env=e,events={}}
  local o={hard=true,rednet=rn,id=id,seed=id,find=function(kind,fn) fn('modem') end,now=function() return net.time end,
   sound={play=function(_,c) pc.events[c]=(pc.events[c] or 0)+1 end,engine=function() end,tyres=function() end,tick=function() end}}
  for k,v in pairs(options or {}) do o[k]=v end
  pc.app=App.new(o); net.pcs[id]=pc
  return pc
 end
 local function copy(v) if type(v)~='table' then return v end local c={}; for k,q in pairs(v) do c[k]=copy(q) end return c end
 function net.run(ms)
  for _=1,ms/50 do
   net.time=net.time+50
   local q=net.queue; net.queue={}
   for _,m in ipairs(q) do for id,pc in pairs(net.pcs) do
    if id~=m.from and (not m.to or m.to==id) then pc.app:handle({'rednet_message',m.from,copy(m.msg),'pine-500-v2'}) end
   end end
   for _,pc in pairs(net.pcs) do pc.app:update() end
  end
 end
 function net.off(id,clean) if clean then net.pcs[id].app.session:close() end net.pcs[id]=nil end
 return net
end
local function drives(pc,m) pc.app.mask=function() return m end end
local net=network()
local host=net.pc(1); net.run(2000); eq(host.app.session.role,'host','First one hosts')
local ps={}; for id=2,4 do ps[id]=net.pc(id) end
net.run(1000)
for id=2,4 do local s=ps[id].app.session; eq(s.role,'client'); eq(s.phase,'lobby','PC'..id..' in the lobby'); check(s.mySeat and s.mySeat>1,'has a car') end
local fifth=net.pc(7); net.run(1000); eq(fifth.app.session.phase,'waiting','Four cars, so the fifth waits')
check(not ps[2].app:command('start') and host.app.session.phase=='lobby','Only the host starts')
host.app:command('course'); host.app:command('laps'); net.run(300)
eq(ps[4].app.session.course,2,'Everyone sees the track'); eq(ps[4].app.session:view().laps,10,'and the laps')
host.app:command('start'); net.run(300)
for id=2,4 do eq(ps[id].app.session.phase,'play','PC'..id..' racing') end
drives(host,GAS+HELP); for id=2,4 do drives(ps[id],id==3 and 0 or GAS+HELP) end
net.run(7000)
local hs=host.app.session.state
eq(hs.phase,'race')
for id=2,4 do
 local s=ps[id].app.session; local mine=hs.cars[s.mySeat]
 if id==3 then check(world.fast(mine)<30,'No gas, no go') else check(mine.dist>5,'PC'..id..' drives its own car') end
 check(math.abs(s.state.tick-hs.tick)<=2,'PC'..id..' is up to date')
 check(ps[id].events.green==1,'PC'..id..' heard the start once')
 local v=ps[id].app:view(); check(v.cars and #v.cars==4,'Draws four cars')
end
-- Two players' cars meet on the host, and both computers hear it.
local a1,b1=ps[2].app.session.mySeat,ps[4].app.session.mySeat
for k,i in ipairs({a1,b1}) do local c=hs.cars[i]; local s=200+k*6; local x2,z2,a2=world.place(s,0)
 c.x,c.z,c.a,c.s,c.road,c.shield,c.state,c.dmg=x2,z2,a2,s%scene.length,a2,0,'drive',0; c.vx,c.vz=math.cos(a2)*(k==1 and 46 or 0),-math.sin(a2)*(k==1 and 46 or 0) end
drives(ps[4],0); net.run(600)
check(ps[2].events.crash and ps[4].events.crash,'Both players in the crash hear it'); check(not ps[3].events.crash and ps[3].events.crash_far,'The rest hear it far off')
-- Someone drops: a bot drives on, the waiting player gets a car, and nobody stops.
net.off(3); net.run(8000)
eq(fifth.app.session.phase,'play','The fifth player gets the free car'); check(host.app.session.phase=='play','Race goes on')
-- The host switches off: one of the rest takes over and the others join it.
net.off(1,true); net.run(6000)
local hosts=0; for _,pc in pairs(net.pcs) do if pc.app.session.role=='host' then hosts=hosts+1 else check(pc.app.session.mySeat,'Back in a car') end end
eq(hosts,1,'One new host')
-- Two that open at the same moment end up in one game.
net=network(); local one,two=net.pc(11),net.pc(12); net.run(6000)
check((one.app.session.role=='host')~=(two.app.session.role=='host'),'One game, not two')
-- Bad messages do no harm.
one.app:handle({'rednet_message',12,{t='in',mask='x'},'pine-500-v2'}); one.app:handle({'rednet_message',12,{t='in',mask=1e9},'pine-500-v2'})
one.app:handle({'rednet_message',12,'hello','pine-500-v2'}); one.app:handle({'rednet_message',12,{t='in'},'other'}); net.run(500)

-- A spectator screen follows the race and takes no car, whenever it is switched on.
net=network(); local tvpc=net.pc(21,{watch=true}); net.run(5000)
eq(tvpc.app.session.role,'client','A screen never hosts'); eq(tvpc.app.session.phase,'finding','It waits for a race')
local h=net.pc(22); net.run(2500); local guest=net.pc(23); net.run(1000)
eq(h.app.session.role,'host'); eq(tvpc.app.session.phase,'lobby','The screen found the lobby'); check(not tvpc.app.session.mySeat,'and has no car')
eq(guest.app.session.mySeat,2,'The screen took nobody\'s car')
for _,c in ipairs({'start','course','laps','help','menu','retry'}) do check(not tvpc.app:command(c),c..' does nothing on a screen') end
h.app:command('start'); drives(h,GAS+HELP); drives(guest,GAS+HELP); net.run(6000)
eq(tvpc.app.session.phase,'play'); check(math.abs(tvpc.app.session.state.tick-h.app.session.state.tick)<=2,'The screen is up to date')
eq(tvpc.events.green,1,'It plays the start'); check(tvpc.app:view().watch and #tvpc.app:view().cars==4)
local late=net.pc(24,{watch=true}); net.run(1500); eq(late.app.session.phase,'play','A second screen joins in the middle')
local function watchers() local n=0; for _ in pairs(h.app.session.watchers) do n=n+1 end return n end
eq(watchers(),2); net.off(24,true); net.run(200); eq(watchers(),1,'Switched off cleanly'); net.off(21); net.run(4000); eq(watchers(),0,'Unplugged is noticed'); check(h.app.session.phase=='play')
tvpc=net.pc(21,{watch=true}); net.run(1500); net.off(22,true); net.run(5000)
eq(guest.app.session.role,'host','The other player takes over, never the screen'); eq(tvpc.app.session.hostId,23,'and the screen follows'); eq(tvpc.app.session.phase,'lobby')
-- With no modem it keeps looking for one.
local plugged=false
local lone=net.pc(25,{watch=true,find=function(_,fn) if plugged then fn('modem') end end}); net.run(3000); eq(lone.app.session.phase,'lost'); plugged=true; net.run(4000); eq(lone.app.session.phase,'lobby','Finds a modem added later')

-- The director: every kind of shot turns up, the car it names is in the picture, a person
-- gets more time than a bot, and wrecks and the finish are shown.
do
 local tv=env.require('pine500.tv'); local shots,time,behind,frames={},{},0,0
 for c=1,3 do for seed=1,2 do
  local s=world.new(seed*7+c,c,5); local b={}; for i=1,4 do b[i]=bot.new(seed*20+i) end; local d=tv.new(); local shown
  while s.phase~='over' and s.tick<4000 do
   local m={}; for i=1,4 do m[i]=b[i]:input(s,i) end
   world.step(s,m); local shot=d:update(s,s.cars,'BBRB',s.tick/10,0)
   shots[shot.name]=(shots[shot.name] or 0)+1; time[shot.car]=(time[shot.car] or 0)+1
   if not shot.overhead then
    local p=s.cars[shot.car]; local e,g=shot.eye,shot.target
    local ax,az,bx,bz=g[1]-e[1],g[3]-e[3],p.x-e[1],p.z-e[3]
    for _,n in ipairs({e[1],e[2],e[3],g[1],g[2],g[3],shot.fov}) do check(n==n and math.abs(n)<1e4,'Camera is somewhere') end
    frames=frames+1; if ax*bx+az*bz<=0 then behind=behind+1 end
   end
   if saw(s,'finish') and saw(s,'finish').place==1 then shown=shot.name; eq(s.cars[shot.car].fin,1,'Shows the winner') end
  end
  eq(shown,'finish','At the line for the finish')
 end end
 for _,name in ipairs({'grid','chase','trackside','incar','heli','headon','overhead','battle','spin','crash','finish'}) do check((shots[name] or 0)>20,name..' is used: '..tostring(shots[name])) end
 for name,n in pairs(shots) do check(name=='chase' or n<shots.chase*.6,'The chase camera is home: '..name..' '..n..', chase '..shots.chase) end
 check(shots.chase/(frames+shots.overhead)>.35,'And has the picture a good part of the race: '..shots.chase..'/'..frames)
 -- What happens takes the picture at once, and the chase camera has it back afterwards.
 local s=world.new(5,1,5); s.phase='race'; s.tick=100; local d=tv.new(); local now=0
 for i,p in ipairs(s.cars) do p.dist,p.s=400-i*60,400-i*60; p.x,p.z,p.road=world.place(p.s,0); p.a=p.road; p.place=i end
 local function look(seconds) local shot; for _=1,seconds*10 do now=now+.1; s.tick=s.tick+1; shot=d:update(s,s.cars,'BBBB',now,0) end return shot.name,shot.car,shot.other end
 eq(look(3),'chase','Starts behind a car')
 local x,z,y=s.cars[3].x,s.cars[3].z,s.cars[3]; y.x,y.z=s.cars[2].x+4,s.cars[2].z
 local name,a,b=look(.1); eq(name..a..b,'battle23','Two cars close together take the picture')
 y.x,y.z=x,z; eq(look(.1),'chase','They part: back behind a car')
 y.state='spin'; name,a=look(.1); eq(name..a,'spin3','A spin takes it')
 y.state,y.crashes='wreck',1; name,a=look(.1); eq(name..a,'crash3','And the crash it ends in')
 y.state='drive'; eq(look(4.2),'chase','Then back')
 check(behind==0,'The camera never faces away from its car: '..behind..'/'..frames)
 for i=1,4 do if i~=3 then check(time[3]>(time[i] or 0),'The person is on screen most') end end
end

-- Controls: keys hold, a tap steers for a moment, GAS stays on until BRAKE.
env=computer(); local keys=env.keys; local input=env.require('pine500.input').new()
local buttons={{id='gas',x=1,y=1,w=5,h=1},{id='brake',x=6,y=1,w=5,h=1},{id='left',x=11,y=1,w=5,h=1}}
input:event({'key',keys.w,false},buttons); input:event({'key',keys.a,false},buttons); eq(input:mask(),GAS+LEFT,'W and A')
input:event({'key_up',keys.a},buttons); eq(input:mask(),GAS,'A let go'); input:event({'key_up',keys.w},buttons); eq(input:mask(),0)
input:event({'monitor_touch','top',1,1},buttons,'top'); eq(input:mask(),GAS,'Tap GAS'); for _=1,50 do input:decay() end; eq(input:mask(),GAS,'Stays on')
input:event({'monitor_touch','top',11,1},buttons,'top'); eq(input:mask(),GAS+LEFT); for _=1,4 do input:decay() end; eq(input:mask(),GAS,'Steering lets go')
input:event({'monitor_touch','top',6,1},buttons,'top'); eq(input:mask(),BRAKE,'BRAKE takes the gas off'); for _=1,9 do input:decay() end; eq(input:mask(),0)
input:event({'mouse_click',1,11,1},buttons); for _=1,20 do input:decay() end; eq(input:mask(),LEFT,'Mouse holds the button'); input:event({'mouse_up',1,11,1},buttons); eq(input:mask(),0)
eq(input:event({'key',keys.v,false},buttons),'camera'); eq(input:event({'key',keys.backspace,false},buttons),'quit')

-- Screens at three sizes: buttons on screen, not overlapping, and words where they matter.
local ui=env.require('pine500.ui')
for _,size in ipairs({{39,19},{51,19},{100,40}}) do
 local e,m=computer(size[1],size[2]); local clock=0
 local app=e.require('pine500.app').new({solo=true,hard=true,seed=2,now=function() return clock end,sound={play=function() end,engine=function() end,tyres=function() end,tick=function() end}})
 local r=e.require('pine500.render').new(m)
 local function text() local t={}; for y=1,size[2] do t[y]=m.getLine(y) end return table.concat(t,'\n') end
 local function look(what)
  r:draw(app:view())
  local used={}
  for _,b in ipairs(r.buttons) do if not b.zone then
   check(b.x>=1 and b.x+b.w-1<=size[1] and b.y+b.h-1<=size[2] and #b.label<=b.w,what..' '..b.label..' fits at '..size[1])
   for x3=b.x,b.x+b.w-1 do check(not used[x3],'No overlap'); used[x3]=true end
  end end
 end
 look('lobby'); app:command('course'); look('lobby 2'); app:command('start'); drives({app=app},GAS+HELP)
 for t=1,90 do clock=clock+100; app:update(); if t%10==0 then app.camera=t/10%3+1; look('race') end end
 check(text():find('DAMAGE',1,true),'Damage in words')
 app.session.state.cars[1].state,app.session.state.cars[1].t='wreck',3; look('crash'); check(text():find('NEW CAR IN',1,true),'Says when you are back')
 app:command('help'); look('help'); if size[1]==100 then check(not text():find('steer',1,true),'Help is in big letters') end app:command('menu'); look('menu'); app:command('resume')
 app.session.state.phase='over'; app.session.phase='over'; look('results')
end
local e2,m2=computer(20,10); e2.require('pine500.render').new(m2):draw({phase='lobby',role='host'}); check(m2.getLine(3):find('Needs 39',1,true),'Too small says so')

-- EASY on the screen: the lobby says so, E changes it, and the bend is called in big words.
for _,size in ipairs({{39,19},{51,19},{100,40}}) do
 local e,m=computer(size[1],size[2]); local clock=0; local heard={}
 local app=e.require('pine500.app').new({solo=true,seed=2,now=function() return clock end,sound={play=function(_,c) heard[c]=true end,engine=function() end,tyres=function() end,tick=function() end}})
 local r=e.require('pine500.render').new(m)
 local function text() local t={}; for y=1,size[2] do t[y]=m.getLine(y) end return table.concat(t,'\n') end
 r:draw(app:view()); check(app:view().easy,'EASY is how it starts'); if size[1]<80 then check(text():find('EASY',1,true),'and the lobby says so') end
 for _,b in ipairs(r.buttons) do check(#b.label<=b.w,b.label..' fits at '..size[1]) end
 check(app:command('level') and not app:view().easy,'E for HARD'); app:command('level'); check(app:view().easy,'and back')
 app:command('start'); local st=app.session.state; app.mask=function() return 0 end
 for _=1,110 do clock=clock+100; app:update() end
 check(st.cars[1].easy and world.fast(st.cars[1])>20,'It drives off by itself'); r:draw(app:view()); check(not text():find('DAMAGE',1,true),'No damage to show')
 for _=1,300 do clock=clock+100; app:update() end; check(heard.left,'A bend is heard coming')
end

-- The spectator screen at three sizes, from an empty lobby to the results.
for _,size in ipairs({{39,19},{100,40},{164,81}}) do
 local e,m=computer(size[1],size[2]); local r=e.require('pine500.render').new(m); local W=e.require('pine500.world')
 local function text() local t={}; for y=1,size[2] do t[y]=m.getLine(y) end return table.concat(t,'\n') end
 local v={watch=true,phase='finding',course=1,laps=5,online=true,names={},kinds='',time=0}
 r:draw(v); eq(#r.buttons,0,'Nothing to press'); if size[1]<80 then check(text():find('SPECTATOR',1,true),'Says what it is') end
 v.phase,v.names,v.kinds='lobby',{'AUSTEN','BOT','BOT','BOT'},'HBBB'; r:draw(v)
 local s=W.new(3,2,5); v.state,v.phase=s,'play'
 for t=1,120 do W.step(s,{GAS+HELP,GAS+HELP,GAS+HELP}); v.time=t/10; if t%6==0 then r:draw(v); check(v.tv.car and #r.buttons==1 and r.buttons[1].id=='camera','A touch changes the camera') end end
 if size[1]<80 then check(text():find('AUSTEN',1,true),'Names in the standings') end
 local was=v.tv.name; v.skip=1; r:draw(v); check(v.tv.name~=was or v.tv.car,'Skips')
 v.phase='over'; s.phase='over'; r:draw(v)
end

-- The whole program through its event loop: start, drive, pause menu, quit.
local e3,m3=computer(); local s3=e3.sim
local done
local co=coroutine.create(function() e3.require('pine500.app').run({solo=true}); done=true end)
local function send(...) local ok,err=coroutine.resume(co,...); assert(ok,err) end
local function ticks(k) for _=1,k do local id,at; for i,v in pairs(s3.timers) do if not at or v<at then id,at=i,v end end; s3.timers[id]=nil; s3.now=at; send('timer',id) end end
send(); ticks(5); send('key',e3.keys.enter,false); send('key',e3.keys.w,false); ticks(160)
check(not m3.getLine(1):find('PINE',1,true) and s3.sounds>0,'Racing, with sound')
send('monitor_touch','top',49,18); ticks(3); send('key',e3.keys.backspace,false); check(done,'Backspace leaves')
-- And as a spectator screen, which sets the monitor's finest text and puts it back.
local e4,m4=computer(); done=false; local scale=1; m4.setTextScale=function(v) scale=v end; m4.getTextScale=function() return scale end
e4.peripheral.find=function(kind,fn) if kind=='monitor' and fn then fn('top',m4) end end
co=coroutine.create(function() e4.require('pine500.app').run({watch=true}); done=true end); s3=e4.sim
send(); ticks(20); eq(scale,.5,'Finest text'); send('monitor_touch','top',5,5); send('key',e4.keys.enter,false); ticks(5); check(not done,'Still showing')
e4.peripheral.getType=function() return 'monitor' end; e4.peripheral.wrap=function() return m4 end
send('peripheral_detach','top'); ticks(3); scale=1; send('peripheral','top'); ticks(3); eq(scale,.5,'Put back up, it carries on')
send('key',e4.keys.backspace,false); check(done,'Backspace leaves'); eq(scale,1,'Text size put back')
print('PASS pine 500 ('..count..' checks)')
