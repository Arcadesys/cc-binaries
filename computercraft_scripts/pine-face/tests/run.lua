local world=require("lib.world")
local bot=require("lib.bot")
local function check(value,message) assert(value,message) end
local W=world
-- Arena: every open tile and spawn is reachable from seat 1.
local s=world.new(1)
check(#s.spawns>=8 and s.seatSpawn[4],"four seat spawns and extra respawns")
local start=s.spawns[s.seatSpawn[1]]
local open=0
for z=1,s.height do for x=1,s.width do
  if world.tile(s,x,z)~="#" then
    open=open+1
    check(bot.route(s,start.x,start.z,x,z) or (x==start.x and z==start.z),"tile "..x..","..z.." reachable")
  end
end end
check(world.tile(s,0,0)=="#" and world.tile(s,99,3)=="#","outside is wall")
-- Every arena: square edges, four seat starts in different places, spare respawns,
-- every floor tile reachable, and seat starts spread out for 2-4 players.
check(#world.arenas>=4,"several arenas")
for n,a in ipairs(world.arenas) do
  local st=world.new(1,n)
  check(st.arena==n and st.width==#a.rows[1],a.name.." loads")
  check(#st.spawns>=8 and st.seatSpawn[1] and st.seatSpawn[4],a.name.." has seat starts and respawns")
  local from=st.spawns[st.seatSpawn[1]]
  for z=1,st.height do for x=1,st.width do
    if z==1 or x==1 or z==st.height or x==st.width then check(world.tile(st,x,z)=="#",a.name.." walled edge") end
    if world.tile(st,x,z)~="#" then
      check(bot.route(st,from.x,from.z,x,z) or (x==from.x and z==from.z),a.name.." tile "..x..","..z.." reachable")
    end
  end end
  for i=1,4 do for j=i+1,4 do
    local a1,b1=st.spawns[st.seatSpawn[i]],st.spawns[st.seatSpawn[j]]
    check((a1.x-b1.x)^2+(a1.z-b1.z)^2>=36,a.name.." seats "..i.." and "..j.." start apart")
  end end
end
check(world.new(1,99).arena==1,"unknown arena falls back to the first")
-- Fresh players: distinct spawns, full health, unshielded.
for i,p in ipairs(s.players) do
  check(p.hp==W.HP and p.alive and p.score==0,"seat "..i.." ready")
  for j=i+1,#s.players do check(p.x~=s.players[j].x or p.z~=s.players[j].z,"distinct spawns") end
end
-- A bare 7x5 room for mechanics.
local function room(rows)
  local r=world.new(3)
  r.tiles={};r.height=#rows;r.width=#rows[1]
  for z,row in ipairs(rows) do r.tiles[z]={};for x=1,#row do r.tiles[z][x]=row:sub(x,x)=="#" and "#" or "." end end
  r.spawns={{x=2,z=2},{x=6,z=4}};r.pickup=nil;r.health={};r.looks=nil
  return r
end
local box={"#######","#.....#","#.....#","#.....#","#######"}
local r=room(box)
local p=r.players[1];p.x,p.z,p.yaw=2,3,0
for i=2,4 do r.players[i].alive=false;r.players[i].respawn=9999;r.players[i].x=-50 end
for _=1,30 do world.step(r,{W.FWD}) end
check(p.x<6.2 and p.x>5.9 and p.z==3,"walking east stops at the wall: "..p.x)
p.yaw=45
for _=1,30 do world.step(r,{W.FWD}) end
check(p.x<6.2 and p.z<4.2 and p.z>3.9,"diagonal into a corner slides then stops: "..p.x..","..p.z)
p.x,p.z,p.yaw=3,3,0
world.step(r,{W.RIGHT});check(p.yaw==15,"right turn adds yaw")
world.step(r,{W.LEFT});check(p.yaw==0,"left turn")
world.step(r,{W.LEFT});check(p.yaw==345,"yaw wraps")
-- Sidestep: right-angled to facing, and a diagonal is no faster than straight ahead.
p.x,p.z,p.yaw=3,3,0
world.step(r,{W.SRIGHT});check(math.abs(p.x-3)<1e-9 and math.abs(p.z-3-W.SPEED)<1e-9,"sidestep right moves south when facing east")
world.step(r,{W.SLEFT});check(math.abs(p.z-3)<1e-9,"sidestep left moves back")
world.step(r,{W.FWD+W.SRIGHT})
check(math.abs(math.sqrt((p.x-3)^2+(p.z-3)^2)-W.SPEED)<1e-9,"diagonal is no faster")
p.x,p.z,p.yaw=3,3,0
-- Bullets: one at a time, stopped by walls, hit and tag.
r=room(box);for i=3,4 do r.players[i].alive=false;r.players[i].respawn=9999;r.players[i].x=-50 end
local a,b=r.players[1],r.players[2]
a.x,a.z,a.yaw=2,3,0;b.x,b.z,b.yaw=6,3,180;a.shield,b.shield=0,0
world.step(r,{W.FIRE})
check(W.shots(r,1)==1 and r.events[1].kind=="fire","fire spawns a bullet")
world.step(r,{W.FIRE});check(r.tick==2 and W.shots(r,1)==1,"one bullet in flight at a time")
local hits=0
for _=1,10 do world.step(r,{});for _,e in ipairs(r.events) do if e.kind=="hit" then hits=hits+1 end end end
check(hits==1 and b.hp==W.HP-1 and W.shots(r,1)==0,"bullet hits the rival once")
local tagged
for shot=2,W.HP do
  for _=1,W.COOLDOWN do world.step(r,{}) end
  world.step(r,{W.FIRE})
  for _=1,10 do
    world.step(r,{})
    for _,e in ipairs(r.events) do if e.kind=="tag" then tagged=r.tick end end
  end
end
check(tagged and not b.alive and a.score==1 and b.deaths==1,"the last hit tags: score "..a.score)
local wait=r.tick-tagged;check(wait<=W.RESPAWN,"still out")
while not b.alive do world.step(r,{});wait=wait+1 end
check(wait==W.RESPAWN and b.hp==W.HP and b.shield==W.SHIELD,"respawn after "..wait.." ticks with a shield")
b.x,b.z=6,3
for _=1,W.COOLDOWN do world.step(r,{}) end
world.step(r,{W.FIRE});for _=1,10 do world.step(r,{}) end
check(b.hp==W.HP,"spawn shield blocks a hit")
-- Walls stop bullets.
local walled={"#######","#..#..#","#..#..#","#..#..#","#######"}
r=room(walled);for i=3,4 do r.players[i].alive=false;r.players[i].respawn=9999;r.players[i].x=-50 end
a,b=r.players[1],r.players[2];a.x,a.z,a.yaw=2,3,0;b.x,b.z=6,3;b.shield=0
check(not world.lineOfSight(r,a,b),"wall blocks sight")
world.step(r,{W.FIRE});for _=1,30 do world.step(r,{}) end
check(b.hp==W.HP and W.shots(r,1)==0,"bullet stops at the wall")
-- Rapid fire: the pickup in the middle gives three shots in the air, fast, for a while.
local long={"#########","#.......#","#.......#","#.......#","#########"}
r=room(long);for i=3,4 do r.players[i].alive=false;r.players[i].respawn=9999;r.players[i].x=-50 end
r.pickup={x=4,z=3,ready=true,back=0}
a,b=r.players[1],r.players[2];a.x,a.z,a.yaw=2,3,0;b.x,b.z,b.yaw=8,2,180;b.shield=0
check(W.HP==5 and W.BOT_HP==2,"a person takes five hits, a bot two")
local powered
for _=1,10 do world.step(r,{W.FWD});for _,e in ipairs(r.events) do if e.kind=="power" then powered=e.seat end end end
check(powered==1 and a.rapid>0 and not r.pickup.ready,"walking over the pickup grabs rapid fire")
check(r.message:find("RAPID FIRE",1,true),"everyone hears who grabbed it")
a.x,a.z,a.yaw=2,3,0;a.cooldown=0
for _=1,6 do world.step(r,{W.FIRE}) end
check(W.shots(r,1)==W.RAPID_SHOTS,"rapid fire keeps three shots in the air: "..W.shots(r,1))
local rapidLeft=a.rapid;for _=1,rapidLeft do world.step(r,{}) end
check(a.rapid==0,"rapid fire runs out")
for _=1,20 do world.step(r,{}) end
a.cooldown=0;world.step(r,{W.FIRE});world.step(r,{W.FIRE})
check(W.shots(r,1)==1,"back to one shot after rapid fire")
while not r.pickup.ready do world.step(r,{}) end
check(r.message:find("BACK",1,true),"the pickup comes back")
a.x,a.z,a.yaw,a.cooldown=2,3,0,0;b.x,b.z,b.hp,b.shield,b.rapid=4,3,1,0,30
world.step(r,{W.FIRE});for _=1,6 do world.step(r,{}) end
check(not b.alive and b.rapid==0,"being tagged loses rapid fire")
-- Health packs: only a hurt Smiley picks one up; it heals to full and comes back later.
r=room(long);for i=3,4 do r.players[i].alive=false;r.players[i].respawn=9999;r.players[i].x=-50 end
r.health={{x=4,z=3,ready=true,back=0}}
a,b=r.players[1],r.players[2];a.x,a.z,a.yaw=2,3,0;b.x,b.z=8,2
for _=1,10 do world.step(r,{W.FWD}) end
check(r.health[1].ready and a.hp==W.HP,"a healthy Smiley leaves the pack alone")
a.x,a.z,a.hp=2,3,1
local healed
for _=1,10 do world.step(r,{W.FWD});for _,e in ipairs(r.events) do if e.kind=="heal" then healed=e.seat end end end
check(healed==1 and a.hp==W.HP and not r.health[1].ready,"a hurt Smiley is healed to full")
for _=1,W.HEALTH_BACK do world.step(r,{}) end
check(r.health[1].ready,"the health pack comes back")
-- Streaks: three tags in a row gets a shout-out; being tagged resets it.
r=room(box);a,b=r.players[1],r.players[2]
for i=3,4 do r.players[i].alive=false;r.players[i].respawn=9999;r.players[i].x=-50 end
local shout
for n=1,3 do
  a.x,a.z,a.yaw,a.cooldown=2,3,0,0;b.alive=true;b.x,b.z,b.hp,b.shield=5,3,1,0
  world.step(r,{W.FIRE});for _=1,6 do world.step(r,{});for _,e in ipairs(r.events) do if e.kind=="streak" then shout=e.n end end end
end
check(a.streak==3 and shout==3 and r.message:find("ON A TEAR",1,true),"three in a row gets a shout-out")
-- Deathmatch arenas: wall styles, hot floors, a placed rapid fire and health packs.
for n=1,3 do
  local st=world.new(1,n);local styles={}
  for z=1,st.height do for x=1,st.width do styles[world.look(st,x,z)]=true end end
  check(styles["#"] and styles["%"] and styles["&"] and styles[","],world.arenas[n].name.." mixes wall styles and hot floors")
  check(#st.health>=4,world.arenas[n].name.." has health packs")
  check(world.arenas[n].rows[st.pickup.z]:sub(st.pickup.x,st.pickup.x)=="R",world.arenas[n].name.." places rapid fire")
  for _,h in ipairs(st.health) do check(world.tile(st,h.x,h.z)==".","health pack on the floor") end
end
-- Help for people, handicaps for bots.
r=room(long);for i=3,4 do r.players[i].alive=false;r.players[i].respawn=9999;r.players[i].x=-50 end
a,b=r.players[1],r.players[2];world.setBot(r,2,true)
check(b.hp==W.BOT_HP,"a bot has fewer hits")
a.x,a.z,a.yaw=2,3,0;b.x,b.z,b.yaw,b.shield=6,2,180,0
check(world.aim(r,a)==b and bot.guide(r,1)=="fire","a rival a little off centre is lined up")
b.shield=5;check(not world.aim(r,a),"a shielded rival is not");b.shield=0
world.step(r,{W.FIRE});check(a.yaw>300 and a.yaw<360,"firing swings the view to the rival")
for _=1,12 do world.step(r,{0,W.SLEFT}) end
check(b.hp==W.BOT_HP-1,"a near miss still hits, even when the bot sidesteps")
a.yaw=90;check(not world.aim(r,a) and bot.guide(r,1)=="left","turned away: the arrow says left")
a.yaw=180;check(bot.guide(r,1)=="back","behind you")
b.x,b.z,b.yaw=3,4,0;world.step(r,{0,W.FWD});check(math.abs(b.x-3-W.BOT_SPEED)<1e-9 and W.BOT_SPEED<W.SPEED,"bots are slower")
world.setBot(r,2,false);check(b.hp==W.HP,"a person taking the seat starts with full health")
r=room({"#######","#.....#","#####.#","#.....#","#######"})
for i=3,4 do r.players[i].alive=false;r.players[i].x=-50 end
a,b=r.players[1],r.players[2];a.x,a.z,a.yaw=2,2,0;b.x,b.z=2,4
check(bot.guide(r,1)=="go","round a wall, the arrow follows the corridor")
-- Winning.
r=room(box);a,b=r.players[1],r.players[2]
for i=3,4 do r.players[i].alive=false;r.players[i].respawn=9999;r.players[i].x=-50 end
a.x,a.z,a.yaw=2,3,0;b.x,b.z=6,3;b.shield=0;b.hp=1;a.score=W.WIN-1
world.step(r,{W.FIRE});for _=1,10 do world.step(r,{}) end
check(r.phase=="over" and r.winner==1,"tenth tag wins")
local t=r.tick;world.step(r,{W.FWD});check(r.tick==t,"finished match is frozen")
-- Snapshot round trip.
s=world.new(5);world.step(s,{W.FWD+W.FIRE,W.RIGHT,0,W.FIRE})
local snap=world.snapshot(s,{"A","B","C","D"},"HBBB")
local copy=world.fromSnapshot(textutils.unserialize(textutils.serialize(snap)))
for i=1,4 do
  check(math.abs(copy.players[i].x-s.players[i].x)<.01 and copy.players[i].yaw==math.floor(s.players[i].yaw+.5)%360,"snapshot seat "..i)
end
local owners={};for _,bl in ipairs(copy.bullets) do owners[bl.owner]=true end
check(owners[1] and owners[4] and copy.tiles and copy.width==s.width,"snapshot bullets and arena")
check(copy.pickup and copy.pickup.ready and copy.pickup.x==s.pickup.x,"snapshot carries the pickup")
s.players[2].rapid=33;s.pickup.ready=false;s.pickup.back=99
local copy2=world.fromSnapshot(textutils.unserialize(textutils.serialize(world.snapshot(s))))
check(not copy2.players[2].bot and copy2.players[2].rapid==33 and not copy2.pickup.ready and copy2.pickup.back==99,"snapshot carries rapid fire")
s.health[2].ready=false;s.health[2].back=40
local copyH=world.fromSnapshot(textutils.unserialize(textutils.serialize(world.snapshot(s))))
check(copyH.health[1].ready and not copyH.health[2].ready and copyH.health[2].back==40,"snapshot carries health packs")
local s3=world.new(5,3)
local copy3=world.fromSnapshot(textutils.unserialize(textutils.serialize(world.snapshot(s3))),copy)
check(copy3.arena==3 and copy3.width==s3.width and copy3.height==s3.height,"snapshot switches the arena")
-- Four bots play a full match from a fixed seed.
local function botMatch(seed)
  local m=world.new(seed);local bots={}
  for i=1,4 do world.setBot(m,i,true) end
  for i=1,4 do bots[i]=bot.new(seed*10+i) end
  local shots=0
  while m.phase=="play" and m.tick<6000 do
    local inputs={}
    for i=1,4 do inputs[i]=bots[i]:input(m,i) end
    world.step(m,inputs)
    for _,e in ipairs(m.events) do if e.kind=="fire" then shots=shots+1 end end
  end
  return m,shots
end
local m,shots=botMatch(42)
local scores={};for i,pl in ipairs(m.players) do scores[i]=pl.score end
check(m.phase=="over" and m.winner,"bot match finishes: tick "..m.tick.." scores "..table.concat(scores,","))
local m2=botMatch(42)
check(m2.tick==m.tick and m2.winner==m.winner,"bot matches are deterministic")
for n,a in ipairs(world.arenas) do
  local am=world.new(1,n);local ab={}
  for i=1,4 do ab[i]=bot.new(10+i);world.setBot(am,i,true) end
  while am.phase=="play" and am.tick<6000 do
    local inputs={};for i=1,4 do inputs[i]=ab[i]:input(am,i) end;world.step(am,inputs)
  end
  check(am.phase=="over","bots finish a match in "..a.name)
end
-- Networking through a fake rednet hub: one game, found by broadcast; host plus clients.
local net=require("lib.net")
local clock=0
local function now() return clock end
local hub={queue={}}
local nodes={}
local function copy(msg) return textutils.unserialize(textutils.serialize(msg)) end
local function endpoint(id)
  return {isOpen=function() return true end,open=function() end,
    send=function(to,msg,proto) hub.queue[#hub.queue+1]={to=to,from=id,msg=copy(msg),proto=proto} end,
    broadcast=function(msg,proto)
      for other in pairs(nodes) do if other~=id then hub.queue[#hub.queue+1]={to=other,from=id,msg=copy(msg),proto=proto} end end
    end}
end
local function find(kind,fn) fn("top",{}) end
local function pump()
  while #hub.queue>0 do
    local m=table.remove(hub.queue,1)
    if nodes[m.to] then nodes[m.to]:handle(m.from,m.msg,m.proto) end
  end
end
local host=net.host({rn=endpoint(10),now=now,find=find,name="HOSTY",seed=9,id=10})
nodes[10]=host
check(host.online and net.PROTOCOL=="pine-face-v3","host is online")
local c1=net.client({rn=endpoint(11),now=now,find=find,name="ALICE",id=11});nodes[11]=c1
local c2=net.client({rn=endpoint(12),now=now,find=find,name="BOB",hostId=10,id=12});nodes[12]=c2
check(c1:join() and c1.phase=="finding","client looks for the game");pump()
check(c1.hostId==10,"client finds the host by broadcast");c2:join();pump()
check(c1.mySeat==2 and c2.mySeat==3 and c1.phase=="lobby","clients get seats 2 and 3")
check(host.seats[2].kind=="R" and host.seats[4].kind=="B" and c2.names[2]=="ALICE","lobby lists seats")
host:start();pump()
check(c1.phase=="play" and c1.state and c1.state.players[2],"start reaches clients with a snapshot")
local y0=host.state.players[2].yaw
clock=clock+100;c1:tick(W.RIGHT);pump()
host:tick(0);pump()
check(host.state.players[2].yaw==(y0+W.TURN)%360,"client input turns its own seat")
check(host.state.players[3].yaw==c2.state.players[3].yaw and c2.state.tick==host.state.tick,"clients mirror host ticks")
-- c2 goes silent: after the timeout a bot plays seat 3, and c2 can rejoin.
for _=1,35 do clock=clock+100;c1:tick(0);pump();host:tick(0);pump() end
check(host.seats[3].kind=="B" and host.seats[2].kind=="R","silent client replaced by a bot")
check(not c2:tick(0) and c2.phase=="play","dropped client still hears recent snapshots")
clock=clock+net.TIMEOUT+1
check(c2:tick(0) and c2.phase=="joining","a silent host is noticed and the client joins again")
pump()
check(c2.mySeat==3 and host.seats[3].kind=="R" and c2.phase=="play","dropped client rejoins its seat mid-match")
c1:close();pump()
check(host.seats[2].kind=="B","leaving frees the seat for a bot")
-- A late arrival joins the match in progress with no options at all.
local c3=net.client({rn=endpoint(13),now=now,find=find,name="CAROL",id=13,claim=true});nodes[13]=c3
c3:join();pump()
check(c3.hostId==10 and c3.phase=="play" and c3.mySeat,"a late arrival joins the running match")
local c4=net.client({rn=endpoint(14),now=now,find=find,name="DAN",id=14,claim=true});nodes[14]=c4
local c5=net.client({rn=endpoint(15),now=now,find=find,name="EVE",id=15,claim=true});nodes[15]=c5
c4:join();pump();c5:join();pump()
check(c4.mySeat and c5.phase=="waiting","a fifth player waits for a seat")
for _=1,40 do clock=clock+100;c3:tick(0);c4:tick(0);check(c5:tick(0)~="claim","a waiting player never starts a second game");pump();host:tick(0);pump() end
c4:close();pump()
for _=1,40 do clock=clock+100;c3:tick(0);c5:tick(0);pump();host:tick(0);pump() end
check(c5.phase=="play" and c5.mySeat,"the waiting player gets the freed seat")
check(host.seats[c5.mySeat].kind=="R" and host.seats[c5.mySeat].name=="EVE","the freed seat goes to the waiting player")
-- The host quits: its players look again, and one of them claims host. Still one game.
for id in pairs(nodes) do nodes[id]=nil end
local A=net.host({rn=endpoint(40),now=now,find=find,name="ANN",id=40});nodes[40]=A
local B=net.client({rn=endpoint(41),now=now,find=find,name="BEN",id=41,claim=true});nodes[41]=B
local Cc=net.client({rn=endpoint(42),now=now,find=find,name="CAT",id=42,claim=true});nodes[42]=Cc
B:join();Cc:join();pump()
check(B.mySeat==2 and Cc.mySeat==3,"two players join the first host")
A:close();nodes[40]=nil;pump()
check(B.phase=="finding" and Cc.phase=="finding","when the host leaves, players look for the game again")
local claimed={}
for _=1,20 do
  clock=clock+100
  for id,n in pairs(nodes) do
    if n.role=="client" and n:tick(0)=="claim" then claimed[#claimed+1]=id end
  end
  for _,id in ipairs(claimed) do if nodes[id].role=="client" then
    local h=net.host({rn=endpoint(id),now=now,find=find,name="NEW"..id,id=id});nodes[id]=h
  end end
  pump()
  -- Two claims at once: the higher ID hands over to the lower and joins it.
  for id,n in pairs(nodes) do if n.yieldTo then
    local to=n.yieldTo;n:handOver(to)
    local c=net.client({rn=endpoint(id),now=now,find=find,name="MOVED",id=id,claim=true});nodes[id]=c;c:joinHost(to)
  end end
  pump()
  for _,n in pairs(nodes) do if n.role=="host" then n:tick(0) end end
  pump()
end
local hosts=0;for _,n in pairs(nodes) do if n.role=="host" then hosts=hosts+1 end end
check(hosts==1 and nodes[41].role=="host","one player takes over as host: "..hosts.." hosts")
check(nodes[42].role=="client" and nodes[42].hostId==41 and nodes[42].mySeat,"and the other joins that game")
-- Two computers open Pine Face at the same moment: still one game.
for id in pairs(nodes) do nodes[id]=nil end
local H1=net.host({rn=endpoint(51),now=now,find=find,name="ONE",id=51});nodes[51]=H1
local H2=net.host({rn=endpoint(50),now=now,find=find,name="TWO",id=50});nodes[50]=H2
local P=net.client({rn=endpoint(52),now=now,find=find,name="PAT",id=52,hostId=51});nodes[52]=P
P:join();pump()
check(H1.yieldTo==50 or P.mySeat,"the higher ID host hears the other")
if H1.yieldTo then H1:handOver(50);local c=net.client({rn=endpoint(51),now=now,find=find,name="ONE",id=51,claim=true});nodes[51]=c;c:joinHost(50) end
clock=clock+net.HERE_EVERY;H2:tick(0);pump()
if nodes[51].yieldTo then nodes[51]:handOver(50);local c=net.client({rn=endpoint(51),now=now,find=find,name="ONE",id=51,claim=true});nodes[51]=c;c:joinHost(50) end
pump()
check(nodes[51].role=="client" and nodes[51].hostId==50,"the higher ID gives way and joins")
check(P.hostId==50 and P.mySeat and H2.seats[P.mySeat].name=="PAT","its players move to the one game")
local solo=net.host({rn=endpoint(20),now=now,find=function() end})
check(not solo.online and solo.seats[2].kind=="B","no modem means solo against bots")
solo:start();for _=1,20 do solo:tick(W.FWD) end
check(solo.state.tick==20,"solo host steps locally")
-- Arenas over the network, and a fire tap that comes and goes between two host ticks.
for id in pairs(nodes) do nodes[id]=nil end
local ah=net.host({rn=endpoint(30),now=now,find=find,name="ARENA",seed=3,id=30});nodes[30]=ah
local ac=net.client({rn=endpoint(31),now=now,find=find,name="FRED",hostId=30,id=31});nodes[31]=ac
ac:join();pump()
check(ah:nextArena() and ah.arena==2,"host picks the next arena");pump()
check(ac:view().arena==2,"players see the chosen arena in the lobby")
ah:start();pump()
check(ac.state.arena==2 and ac.state.width==#world.arenas[2].rows[1],"players get the chosen arena")
check(not ah:nextArena(),"arena is fixed during a match")
for _=1,20 do clock=clock+100;ac:tick(0);pump();ah:tick(0);pump() end
clock=clock+100;ac:tick(W.FIRE);pump();ac:tick(0);pump()
ah:tick(0);pump()
check(W.shots(ah.state,2)==1,"a quick fire tap between ticks still fires")
ah:tick(0);check(ah.seats[2].fire==nil,"the latched shot is used once")
-- Whole app, no options (as the arcade menu opens it): first one hosts, the rest join.
do
  local App=require("lib.app")
  local silent={play=function() end,tick=function() end}
  local apps={}
  local q={}
  local function rnFor(id)
    return {isOpen=function() return true end,open=function() end,
      send=function(to,msg,proto) q[#q+1]={to,id,copy(msg),proto} end,
      broadcast=function(msg,proto) for other in pairs(apps) do if other~=id then q[#q+1]={other,id,copy(msg),proto} end end end}
  end
  local function open(id) apps[id]=App.new({rednet=rnFor(id),id=id,find=find,now=now,sound=silent,seed=id});return apps[id] end
  local function run(ms)
    for _=1,ms/50 do
      clock=clock+50
      for _,app in pairs(apps) do app:update(clock) end
      while #q>0 do local m=table.remove(q,1);if apps[m[1]] then apps[m[1]]:handle({"rednet_message",m[2],m[3],m[4]}) end end
    end
  end
  local function hosts() local n=0;for _,a in pairs(apps) do if a.session.role=="host" then n=n+1 end end;return n end
  local first=open(7)
  check(first.session.phase=="finding","the first computer looks for a game")
  run(2000)
  check(first.session.role=="host","no game found: the first computer claims host")
  open(3);open(9);run(1000)
  check(hosts()==1 and apps[3].session.hostId==7 and apps[9].session.hostId==7,"later computers join that game")
  check(apps[3].session.phase=="lobby" and apps[9].session.mySeat,"joiners sit in the lobby")
  first:command("start");run(500)
  check(apps[3].session.phase=="play" and apps[9].session.state,"the host starts the one game for everyone")
  -- Two computers opening at the same moment with nobody hosting still make one game.
  apps={};q={}
  open(21);open(22);open(23);run(6000)
  check(hosts()==1,"three at once: one host, "..hosts().." hosts")
  local h;for id,a in pairs(apps) do if a.session.role=="host" then h=id end end
  for id,a in pairs(apps) do
    if id~=h then check(a.session.hostId==h and a.session.mySeat and a.session.phase=="lobby","computer "..id.." is in the one game") end
  end
  -- The host quits mid-match: the others carry on in one new game.
  apps[h]:command("start");run(500)
  apps[h].session:close();apps[h]=nil;run(8000)
  check(hosts()==1,"after the host quits there is again exactly one game: "..hosts())
  local nh;for id,a in pairs(apps) do if a.session.role=="host" then nh=id end end
  for id,a in pairs(apps) do if id~=nh then check(a.session.hostId==nh and a.session.mySeat,"computer "..id.." followed into the new game") end end
end
-- Input: held keys make a mask; taps pulse.
local input=require("lib.input")
local inp=input.new()
check(inp:event({"key",keys.up,false})=="held" and inp:mask()==W.FWD,"holding up moves")
check(inp:event({"key",keys.w,false})==nil and inp:event({"key_up",keys.up})==nil and inp:mask()==W.FWD,"two keys for one action")
check(inp:event({"key_up",keys.w})=="held" and inp:mask()==0,"release stops")
check(inp:event({"key",keys.enter,false})=="start" and inp:event({"key",keys.enter,true})==nil,"enter starts, repeats ignored")
check(inp:event({"key",keys.a,false})=="held" and inp:mask()==W.SLEFT,"A sidesteps left")
inp:event({"key_up",keys.a});check(inp:event({"key",keys.d,false})=="held" and inp:mask()==W.SRIGHT,"D sidesteps right")
inp:event({"key_up",keys.d});check(inp:event({"key",keys.q,false})=="held" and inp:mask()==W.LEFT,"Q turns left")
inp:event({"key_up",keys.q});check(inp:event({"key",keys.e,false})=="held" and inp:mask()==W.RIGHT,"E turns right")
inp:event({"key_up",keys.e});check(inp:event({"key",keys.s,false})=="held" and inp:mask()==W.BACK,"S runs backward")
inp:event({"key_up",keys.s})
check(inp:event({"key",keys.left,false})=="held" and inp:mask()==W.LEFT,"left arrow turns")
inp:event({"key_up",keys.left})
check(inp:event({"key",keys.backspace,false})=="quit","Backspace quits (Q turns now)")
check(inp:event({"key",keys.space,false})=="held","fire pressed");inp:event({"key_up",keys.space})
check(inp:mask()==W.FIRE,"a fire tap lasts until the next tick")
inp:decay();check(inp:mask()==0,"fire tap used up")
check(inp:event({"key",keys.m,false})=="arena","M picks the arena")
local ui=require("lib.ui")
local lay=ui.layout(51,19,{phase="play",role="host"})
local fire;for _,b in ipairs(lay.buttons) do if b.id=="fire" then fire=b end end
check(inp:event({"mouse_click",1,fire.x,fire.y},lay.buttons)=="held" and inp:mask()==W.FIRE,"fire button pulses")
inp:decay();check(inp:mask()==0,"pulse decays")
check(inp:event({"monitor_touch","other",fire.x,fire.y},lay.buttons,"mon")==nil,"foreign monitor ignored")
for _,size in ipairs({{39,19},{51,19},{82,40}}) do
  local l=ui.layout(size[1],size[2],{phase="play",role="host"})
  for _,b in ipairs(l.buttons) do check(b.x>=1 and b.x+b.w-1<=size[1] and b.y+b.h-1<=size[2],"button bounds") end
  check(l.scene.y+l.scene.h-1<l.buttons[1].y,"scene above buttons")
end
check(ui.layout(30,12).small,"tiny screen")
-- In play the 3D view is a move pad: middle goes, sides turn, bottom middle backs up.
local pad=ui.layout(51,19,{phase="play",role="host",state={}})
local zones={};for _,b in ipairs(pad.buttons) do if b.zone then zones[b.id]=b end end
check(zones.fwd and zones.back and zones.left and zones.right,"move-pad zones")
check(inp:event({"mouse_click",1,zones.fwd.x+1,zones.fwd.y+1},pad.buttons)=="held" and inp:mask()==W.FWD,"tapping the middle goes")
inp:decay();inp:decay();inp:decay();inp:decay()
check(inp:event({"mouse_click",1,zones.left.x,zones.left.y+2},pad.buttons)=="held" and inp:mask()==W.LEFT,"tapping the left side turns left")
inp:decay();inp:decay()
-- Render every phase into an offscreen window, and dump screens for review.
local render=require("lib.render")
local function dump(t,name)
  if not fs.exists("/results") then return end
  local w,h=t.getSize();local lines={};local pal={}
  for y=1,h do local text,fg,bg=t.getLine(y);lines[y]={text=text,fg=fg,bg=bg} end
  for i=0,15 do local r,g,b=t.getPaletteColor(2^i);pal[colors.toBlit(2^i)]=math.floor(r*255)*65536+math.floor(g*255)*256+math.floor(b*255) end
  local f=fs.open("/results/"..name..".json","w");f.write(textutils.serializeJSON({w=w,h=h,palette=pal,lines=lines}));f.close()
end
for _,size in ipairs({{39,19},{51,19},{82,40}}) do
  local old=term.current();local t=window.create(old,1,1,size[1],size[2],false)
  term.redirect(t)
  local painter=render.new(t)
  local h=net.host({rn=endpoint(30),now=now,find=find,name="HOSTY",seed=4})
  local v=h:view();painter:draw(v)
  check(t.getLine(5):find("I N E",1,true) or t.getLine(4):find("I N E",1,true),"lobby title at "..size[1])
  dump(t,"lobby-"..size[1])
  h:start()
  -- Walk the host Smiley a little so the view has company.
  for _=1,40 do h:tick(0) end
  h.state.players[1].x,h.state.players[1].z,h.state.players[1].yaw=2,6,0
  local count=painter:draw(h:view())
  check(count and count>10,"scene draws objects at "..size[1]..": "..tostring(count))
  check(t.getLine(1):find("YOU",1,true),"scoreboard at "..size[1])
  dump(t,"play-"..size[1])
  h.state.players[1].score=W.WIN;h.state.phase="over";h.state.winner=1;h.phase="over"
  painter:draw(h:view());check(t.getLine(4):find("YOU WIN",1,true),"results at "..size[1])
  dump(t,"over-"..size[1])
  painter:close();term.redirect(old)
end
-- A close-up: face another Smiley.
do
  local old=term.current();local t=window.create(old,1,1,51,19,false);term.redirect(t)
  local painter=render.new(t)
  local h=net.host({rn=endpoint(31),now=now,find=find,seed=4});h:start()
  local me,them=h.state.players[1],h.state.players[2]
  me.x,me.z,me.yaw=2,2,0;them.x,them.z,them.yaw,them.shield=4,2,180,0
  h.state.players[3].alive=false;h.state.players[4].alive=false
  painter:draw(h:view());dump(t,"faceoff-51")
  painter:close();term.redirect(old)
end
-- The real event loop: solo, hold forward, fire, open help, quit. Wall-clock timing.
do
  local App=require("lib.app")
  local old=term.current();local t=window.create(old,1,1,51,19,false)
  local palette={};for i=0,15 do palette[i]={t.getPaletteColor(2^i)} end
  local frames,final=0,nil
  local opts={terminal=true,solo=true,seed=3,record=function(kind) if kind=="frame" then frames=frames+1 end end}
  term.redirect(t)
  parallel.waitForAll(function() final=App.run(opts) end,function()
    sleep(.2);os.queueEvent("key",keys.enter,false)
    sleep(.3);os.queueEvent("key",keys.left,false)
    sleep(.5);os.queueEvent("key_up",keys.left);os.queueEvent("key",keys.space,false)
    sleep(.3);os.queueEvent("key_up",keys.space);os.queueEvent("key",keys.f1,false)
    sleep(.3);os.queueEvent("key",keys.q,false)
  end)
  term.redirect(old)
  local st=final.session.state
  check(st and st.tick>=10 and st.tick<=30,"real loop ran about 1.4 s of ticks: "..tostring(st and st.tick))
  check(st.players[1].yaw~=0 or st.players[1].x~=2,"held key steered the host Smiley")
  check(frames>=8,"frames drawn: "..frames)
  check(final.overlay=="help","help opened from the keyboard")
  for i=0,15 do
    local r,g,b=t.getPaletteColor(2^i)
    check(math.abs(r-palette[i][1])<1e-6 and math.abs(b-palette[i][3])<1e-6,"palette restored")
  end
end
print("bot match: "..m.tick.." ticks, "..shots.." shots, winner P"..m.winner.." scores "..table.concat(scores,","))
check(require("tests.sound")==true,"sound cues")
print("PASS Pine Face arena, movement, bullets, tags, respawn, snapshot, bot match, net, input, render, event loop")
return true
