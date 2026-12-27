-- Phase 5: the four-car race. The race engine, odds, the house's update path from the
-- old three-horse race, the camera director and the leaderboard text.
-- Execute with: python3 cc-arcade/tools/test_contracts.py --suite tests/four_car_race.lua
-- Pure Lua only; the 3D picture itself is checked with tools/screens/shoot.lua.
local count=0
local function check(v,msg) count=count+1; assert(v,msg) end
local function eq(a,b,msg) check(a==b,(msg or '')..': expected '..tostring(b)..', got '..tostring(a)) end
package.path='./?.lua;'..package.path
colors=colors or {}
for i,name in ipairs({'white','orange','magenta','lightBlue','yellow','lime','pink','gray','lightGray','cyan','purple','blue','brown','green','red','black'}) do colors[name]=colors[name] or math.tointeger(2^(i-1)) end
local sim=require('derby.sim')
local odds=require('derby.odds')
local house=require('derby.house')
local ledger=require('derby.ledger')
local director=require('derby.director')
local store=require('derby.store')

-- Race engine: four cars, every race finishes, and a restart mid-race replays exactly.
eq(sim.count,4,'Four cars'); eq(#sim.cars,4,'Four named cars')
local passes,leadChanges=0,0
for seed=1,200 do
 local a=sim.run(seed)
 eq(#a.order,4,'All four finish, seed '..seed)
 local seen={}; for _,i in ipairs(a.order) do check(not seen[i],'No car finishes twice'); seen[i]=true end
 for k=1,3 do check(a.cars[a.order[k]].finish<=a.cars[a.order[k+1]].finish,'Finish order follows crossing time') end
 local b=sim.new(seed); for _=1,173 do sim.step(b) end
 b=store.copy(b); while #b.order<4 do sim.step(b) end
 for k=1,4 do eq(b.order[k],a.order[k],'Restart replays the same result') end
 for _,e in ipairs(a.events or {}) do if e.kind=='pass' then passes=passes+1 end end
 local lanes=sim.lanesOf(a); eq(#lanes,4,'A lane for every car')
 for i=1,4 do check(lanes[i]>=0 and lanes[i]<=3,'Lanes stay on the track') end
end
local busy=0
for seed=1,200 do
 local r=sim.new(seed); local leader
 while #r.order<4 do
  sim.step(r)
  local ranks=director.ranks(sim.positions(r))
  if leader and ranks[1]~=leader then busy=busy+1 end
  leader=ranks[1]
 end
end
check(busy/200>=2,'The lead changes hands at least twice a race on average ('..busy/200 ..')')

-- Contact: cars are solid, and they clip, spin and crash. A crashed car always gets going
-- again, so every race still has four finishers.
do
 local races,clips,crashes,with=300,0,0,0
 for seed=1,races do
  local r=sim.new(seed); local any=0
  while #r.order<4 do
   local before={}; for i,c in ipairs(r.cars) do before[i]=c.state end
   sim.step(r)
   check(r.tick<900,'No car is ever stuck, seed '..seed)
   for i=1,3 do for j=i+1,4 do
    local a,b=r.cars[i],r.cars[j]
    if not a.finish and not b.finish and math.abs(a.lane-b.lane)<sim.wide-.01 and math.abs(a.distance-b.distance)<sim.long-.01 then
     error(('Cars %d and %d are inside each other, seed %d tick %d'):format(i,j,seed,r.tick))
    end
   end end
  end
  local c=sim.contact(r)
  for i=1,4 do clips=clips+c.clips[i]/2; any=any+c.crashes[i]; eq(c.states[i],'drive','Home and driving') end
  crashes=crashes+any; if any>0 then with=with+1 end
 end
 check(clips/races>2 and clips/races<8,'A few clips a race ('..clips/races..')')
 check(with/races>.35 and with/races<.75,'About half the races have a crash ('..with/races..')')
end

-- Odds: one schedule per car, matching this race version, and the house keeps an edge.
eq(odds.simulation,sim.version,'Odds were made for this race version')
eq(#odds.payouts,4,'Odds for four cars'); eq(#odds.wins,4,'Win counts for four cars')
local total=0; for i=1,4 do total=total+odds.wins[i] end
eq(total,odds.samples,'Every sample race has one winner')
local t2,t3=0,0; for i=1,4 do t2=t2+odds.second[i]; t3=t3+odds.third[i] end
eq(t2,odds.samples,'Every sample race has a 2nd'); eq(t3,odds.samples,'Every sample race has a 3rd')
for i=1,4 do
 for _,stake in ipairs({5,10,20}) do
  local pays=odds.payouts[i][tostring(stake)]
  local back=odds.places[tostring(stake)]
  check(pays>stake,'A winning ticket pays more than its stake')
  check(back[1]>0 and back[1]<stake and back[2]>0 and back[2]<back[1],'2nd gets some back, 3rd a bit less, at '..stake)
  local expected=(pays*odds.wins[i]+back[1]*odds.second[i]+back[2]*odds.third[i])/odds.samples
  check(expected<=stake*.9 and expected>stake*.8,'Car '..i..' at '..stake..' pays back about 90% ('..expected/stake..')')
 end
end

-- House: bets on cars 1 to 4 only.
local function host()
 local s=house.new(odds); s.bank=1000
 s.accounts['house-1']={name='ALPHA',balance=100}; s.accounts['house-2']={name='BETA',balance=100}; s.nextAccount=2
 house.nextRace(s,743)
 return s
end
-- Betting waits for the first ticket: no countdown until someone bets.
do
 local w=host()
 for _=1,house.betting+100 do house.tick(w,1) end
 eq(w.race.phase,'OPEN','No bets yet: betting stays open')
 local snap=house.snapshot(w); eq(snap.waiting,true,'Snapshot says it is waiting for the first bet'); eq(snap.seconds,house.betting/10,'Full time on the clock')
 house.bet(w,{id='w:a',account='house-1',race='race-1',horse=2,stake=5})
 eq(house.snapshot(w).waiting,nil,'The first bet starts the clock')
 for _=1,house.betting-1 do house.tick(w,1) end
 eq(w.race.phase,'OPEN','Two minutes to bet after the first ticket'); eq(house.snapshot(w).seconds,1,'One second left')
 house.tick(w,1); eq(w.race.phase,'LOCKED','Then bets close')
end
-- Settling: the winner pays in full, 2nd and 3rd get some back, 4th nothing.
do
 local t={horse=3,stake=10,returns=21,second=5,third=2}
 eq(house.won(t,{3,1,2,4}),21,'1st pays the win'); eq(house.won(t,{1,3,2,4}),5,'2nd gets half back')
 eq(house.won(t,{1,2,3,4}),2,'3rd gets a quarter back'); eq(house.won(t,{1,2,4,3}),0,'4th gets nothing')
 local w=host()
 local b=house.bet(w,{id='p:a',account='house-1',race='race-1',horse=2,stake=20})
 eq(b.ticket.second,odds.places['20'][1],'The ticket shows what 2nd gets'); eq(b.ticket.third,odds.places['20'][2],'And 3rd')
 eq(house.snapshot(w).places['10'][1],odds.places['10'][1],'The snapshot shows the place returns')
 for _=1,house.betting+50+2000 do house.tick(w,1); if w.race.phase=='RESULT' then break end end
 eq(w.race.phase,'RESULT','The race finishes')
 eq(w.accounts['house-1'].balance,80+house.won(b.ticket,w.race.sim.order),'Paid by finishing place')
end
local s=host()
eq(house.bet(s,{id='1:a',account='house-1',race='race-1',horse=4,stake=5}).ok,true,'Car 4 takes bets')
eq(house.bet(s,{id='1:b',account='house-2',race='race-1',horse=5,stake=5}).error,'Choose a car','No car 5')
eq(house.bet(s,{id='1:c',account='house-2',race='race-1',horse=0,stake=5}).error,'Choose a car','No car 0')
local snap=house.snapshot(s); eq(#snap.positions,4,'Four positions'); eq(#snap.lanes,4,'Four lanes'); eq(#snap.payouts,4,'Four payouts')
for i=1,4 do eq(snap.lanes[i],i-1,'Grid lanes') end
-- A full race settles once all four have finished.
eq(house.betting,1200,'Two minutes of betting between races')
for _=1,house.betting+100 do house.tick(s,1) end
eq(s.race.phase,'RUNNING','Race starts after betting and the countdown')
local guard=0; while s.race.phase=='RUNNING' and guard<2000 do house.tick(s,1); guard=guard+1 end
eq(s.race.phase,'RESULT','Race settles'); eq(#s.race.sim.order,4,'All four placed')

-- Update path: a race saved by the old three-horse version is refunded, not replayed.
local function oldRace(phase)
 local o=host()
 o.odds={version='sim-1-calibration-100000-v1',payouts={{['5']=11,['10']=23,['20']=47},{['5']=17,['10']=34,['20']=68},{['5']=12,['10']=25,['20']=50}}}
 o.race.payouts=o.odds.payouts; o.race.oddsVersion=o.odds.version
 assert(house.bet(o,{id='9:a',account='house-1',race='race-1',horse=2,stake=10}).ok)
 eq(o.accounts['house-1'].balance,90,'Old ticket paid for')
 o.race.phase=phase
 if phase~='OPEN' then o.race.sim={version=1,tick=120,seed=743} end
 return o
end
for _,phase in ipairs({'OPEN','LOCKED','RUNNING'}) do
 local o=oldRace(phase)
 eq(house.retire(o,odds),true,phase..' old race is retired')
 eq(o.race.phase,'CANCELLED',phase..' old race shows as cancelled')
 eq(o.accounts['house-1'].balance,100,phase..' old ticket refunded')
 eq(o.odds.version,odds.version,'New odds from now on')
 eq(#house.snapshot(o).payouts,4,'Snapshot shows four cars right away')
 for _=1,151 do house.tick(o,5) end
 eq(o.race.id,'race-2','Next race starts'); eq(o.race.oddsVersion,odds.version,'Next race uses the new odds')
 eq(house.retire(o,odds),false,'A current race is left alone')
end
local done=oldRace('RESULT'); done.race.tickets={}
eq(house.retire(done,odds),true,'A finished old race moves on'); eq(done.race.id,'race-2','Straight to the next race')
eq(done.race.phase,'OPEN','Next race takes bets'); eq(#done.race.payouts,4,'With four cars')
eq(house.retire(host(),odds),false,'Nothing to retire on a current host')

-- Director: the grid camera while betting, the finish camera at the end, and a pass cuts
-- to the two cars involved.
local d=director.new()
local shot,cam=d:update({phase='OPEN',positions={0,0,0,0},lanes={0,1,2,3}},0)
eq(shot,'grid','Grid shot while betting'); check(cam.eye and cam.target and cam.fov,'A full camera')
shot=d:update({phase='RUNNING',positions={.3,.2,.1,.05},lanes={0,1,2,3}},1)
check(shot~='grid','Leaves the grid when the race starts')
shot=d:update({phase='RUNNING',positions={.3,.2,.1,.31},lanes={0,1,2,3}},1.1)
check(shot~='battle','A pass straight after a cut waits (no strobing)')
d=director.new(); d:update({phase='RUNNING',positions={.3,.2,.1,.05},lanes={0,1,2,3}},1)
shot=d:update({phase='RUNNING',positions={.3,.2,.1,.31},lanes={0,1,2,3}},3.1)
eq(shot,'battle','Car 4 takes the lead: battle cam')
eq(d.focus[1],4,'Battle cam follows the passing car'); eq(d.focus[2],1,'and the car it passed')
local seen,carsSeen={},{}
for t=2,60,.1 do
 local shot,cam,on=d:update({phase='RUNNING',positions={.4,.39,.38,.37},lanes={0,1,2,3}},t)
 seen[shot]=true
 check(cam.eye[2]>0,'Camera stays above the ground ('..shot..')')
 if shot~='battle' and shot~='overhead' then check(on and #on==1,'A single-car shot names its car'); carsSeen[on[1]]=true end
end
for _,name in ipairs({'chase','trackside','incar','heli','overhead','headon','battle'}) do check(seen[name],'Uses the '..name..' shot') end
for i=1,4 do check(carsSeen[i],'The cameras visit car '..i) end
-- No strobing: a second pass right after a battle cut doesn't cut again.
do
 local e=director.new()
 e:update({phase='RUNNING',positions={.3,.2,.1,.05},lanes={0,1,2,3}},1)
 eq((e:update({phase='RUNNING',positions={.3,.2,.1,.31},lanes={0,1,2,3}},3.1)),'battle','Pass: battle cam')
 local since=e.since
 e:update({phase='RUNNING',positions={.3,.32,.1,.31},lanes={0,1,2,3}},4)
 eq(e.since,since,'A pass a second later holds the shot')
end
-- The track: a flat closed loop that fits on one screen, one road width, round corners
-- no tighter than a car can take, and cars that face the way they drive.
do
 local scene=require('derby.scene')
 local x0,z0=scene.pose(0,1.5); local x1,z1=scene.pose(1,1.5)
 check(math.abs(x0-x1)<1e-6 and math.abs(z0-z1)<1e-6,'The circuit closes')
 local top=0; for k=0,99 do local _,_,_,y=scene.pose(k/100,1.5); top=math.max(top,y) end
 eq(top,0,'The circuit is flat')
 local ax,az=scene.pose(.3,0); local bx,bz=scene.pose(.3,3)
 local gap=math.sqrt((ax-bx)^2+(az-bz)^2)
 check(math.abs(gap-3*scene.laneWidth)<.05,'Lanes sit side by side')
 local turns,tight=0,0
 for k=0,399 do local c=math.abs(scene.curve(k/400)); if c>.025 then turns=turns+1 end; tight=math.max(tight,c) end
 check(turns>40,'The circuit has corners')
 check(1/tight-1.5*scene.laneWidth>=9,'Even the inside lane turns no tighter than radius 9')
 local x0,x1,z0,z1=scene.bounds()
 check(x1-x0<=150 and z1-z0<=80,'The whole circuit fits in one wide view')
 -- Heading matches the direction of travel in every lane, all the way round.
 local worst=0
 for lane=0,3 do for k=0,999 do
  local xa,za,a=scene.pose(k/1000,lane); local xb,zb=scene.pose((k+1)/1000,lane)
  local dx,dz=xb-xa,zb-za; local l=math.sqrt(dx*dx+dz*dz)
  local dot=(dx*math.cos(a)-dz*math.sin(a))/l
  worst=math.max(worst,math.deg(math.acos(math.min(1,dot))))
 end end
 check(worst<3,'Cars face along the road ('..worst..' degrees off at worst)')
 -- On screen: a car swings round smoothly, leans a little into a lane change, and a
 -- jump (a new race) snaps straight to the road.
 local h=scene.steer(nil,0,0,1,0,0); eq(h,0,'Straight ahead')
 h=scene.steer(0,0,0,1,0,math.pi/2)
 check(h>0 and h<math.pi/2,'Turns toward a new heading over a few frames')
 local lean=scene.steer(0,0,0,1,-.3,0)
 check(lean>.1 and lean<=math.pi/6,'Leans into a lane change, no more than 30 degrees')
 eq(scene.steer(0,0,0,-50,0,math.pi),math.pi,'A jump backwards snaps to the road')
end
-- A crash takes the picture at once, holds it, then the race goes on; so does a spin.
do
 local e=director.new()
 local function v(states,crashes,lead) return {phase='RUNNING',positions={lead or .3,.2,.1,.05},lanes={0,1,2,3},states=states,crashes=crashes} end
 local ok={'drive','drive','drive','drive'}
 e:update(v(ok,{0,0,0,0}),1)
 local shot,cam,on=e:update(v({'drive','drive','wreck','drive'},{0,0,1,0}),1.2)
 eq(shot,'crash','Crash camera'); eq(on[1],3,'On the car that crashed'); check(cam.eye[2]>1,'Above the road')
 eq((e:update(v({'spin','drive','wreck','drive'},{0,0,1,0}),2)),'crash','A spin does not take the picture from a crash')
 eq((e:update(v({'drive','drive','wreck','drive'},{0,0,1,0}),4)),'crash','It holds')
 check((e:update(v(ok,{0,0,1,0}),4.8))~='crash','Then back to the race')
 eq((e:update(v({'drive','spin','drive','drive'},{0,0,1,0}),7)),'spin','Spin camera')
 eq((e:update(v({'drive','drive','drive','wreck'},{0,0,1,1},.95),8)),'finish','The finish comes first')
 e=director.new(); e:update(v({'drive','drive','wreck','drive'},{0,0,2,0}),1)
 check(e.shot~='crash','A screen that joins later does not replay an old crash')
end
eq((d:update({phase='RUNNING',positions={.95,.9,.9,.9},lanes={0,1,2,3}},41)),'finish','Finish camera for the last stretch')
eq((d:update({phase='RESULT',positions={1,1,1,1},lanes={0,1,2,3},order={2,1,3,4}},42)),'finish','Finish camera for the result')

-- Leaderboard text: odds while betting, places and gaps while racing. Every row names its
-- car by number, so colour is never the only cue.
local render=require('derby.render')
do
 local rows=render.rows({phase='OPEN',payouts=odds.payouts})
 eq(#rows,4,'Four rows while betting')
 for i=1,4 do eq(rows[i].left,tostring(i),'Car number'); check(rows[i].right:find(tostring(odds.payouts[i]['5'])),'Shows what 5 pays') end
 rows=render.rows({phase='RUNNING',positions={.3,.5,.4,.1}})
 eq(rows[1].car,2,'Leader first'); eq(rows[1].left,'1ST','Place'); check(rows[1].text:find('^2 '),'Number with the name')
 check(rows[1].right:find('LAP'),'Leader shows the lap'); check(rows[2].right:find('^%-'),'Others show the gap')
 rows=render.rows({phase='RUNNING',positions={.3,.5,.4,.1},states={'spin','drive','wreck','drive'}})
 eq(rows[2].right,'CRASHED','The board says who crashed'); eq(rows[3].right,'SPINNING','and who is spinning')
 rows=render.rows({phase='RESULT',positions={1,1,1,1},order={3,1,4,2}})
 eq(rows[1].car,3,'Winner first'); eq(rows[1].right,'WINNER','Winner marked'); eq(rows[4].car,2,'Last car last')
end
-- Betting kiosk on a pretend monitor: pick a car, a stake, confirm; one ticket sent.
keys=keys or setmetatable({},{__index=function(t,k) rawset(t,k,k); return k end})
local screen=dofile('tools/screens/screen.lua')
local station=require('derby.station')
local buttons=require('casino.buttons')
for _,size in ipairs({{39,19},{50,26},{82,40}}) do
 local W,H=size[1],size[2]
 local monitor=screen.new(W,H)
 local snap={ok=true,id='race-1',phase='OPEN',paused=false,seconds=45,payouts=odds.payouts}
 local calls,card={},{account='house-1'}
 local client={}
 function client:read(q) if q.op=='lookup' then return {ok=true,balance=12} end local r={}; for k,v in pairs(snap) do r[k]=v end return r end
 function client:mutate(q) calls[#calls+1]=q; snap.ticket={horse=q.horse,stake=q.stake,returns=odds.payouts[q.horse][tostring(q.stake)],round='r',transaction='t'}; return {ok=true} end
 local k=station.new(client,monitor,{card=function() return card end})
 k:refresh(); k:draw()
 eq(k.step,'pick','Starts on the car list ('..W..'x'..H..')')
 local tiles=station.tiles(W,H)
 for i=2,4 do check(tiles[i].y1>tiles[i-1].y2,'Car tiles do not overlap') end
 eq(tiles[4].y2,H,'Car tiles fill the screen')
 k:touch(5,tiles[3].y1); eq(k.step,'stake','Touching a car asks how much'); eq(k.car,3,'Car 3 picked'); k:draw()
 local panel=buttons.layout(W,H,k:options())
 k:touch(panel[4].x1,panel[4].y1); eq(k.step,'stake','Can\'t bet 20 with 12 credits'); eq(k.status,'NOT ENOUGH CREDITS','Says why')
 k:touch(panel[3].x1,panel[3].y1); eq(k.step,'review','Stake 10 goes to review'); eq(k.stake,10,'Stake 10'); k:draw()
 k:key(keys.backspace); eq(k.step,'stake','Backspace goes back'); k:key(keys.three); eq(k.step,'review','Key 3 picks BET 10')
 card=nil; k:key(keys.two); eq(#calls,0,'Card removed: nothing sent'); eq(k.step,'pick','Back to the start')
 card={account='house-1'}; k:refresh()
 k:key(keys.three); k:key(keys.three); k:draw()
 local confirm=buttons.layout(W,H,k:options())[2]
 k:touch(confirm.x2,confirm.y2)
 eq(#calls,1,'One ticket sent'); eq(calls[1].horse,3,'For car 3'); eq(calls[1].stake,10,'For 10 credits'); eq(calls[1].race,'race-1','For this race')
 eq(k.status,'TICKET ACCEPTED','Ticket accepted'); k:draw()
 k:touch(5,tiles[1].y1); eq(k.step,'pick','No second ticket'); eq(#calls,1,'Still one ticket')
 snap.phase='LOCKED'; snap.ticket=nil; k:refresh(); k:key(keys.one); eq(k.step,'pick','Bets closed: no picking'); eq(k.status,'BETS CLOSED','Says bets are closed')
 snap.phase='OPEN'; k.status=''; k:refresh(); k:key(keys.two); eq(k.step,'stake','Picked'); snap.phase='LOCKED'; k:refresh(); eq(k.step,'pick','Closing mid-bet starts again')
 snap.phase='RESULT'; snap.positions={1,1,1,1}; snap.order={2,4,1,3}; snap.ticket={horse=2,stake=5,returns=15,round='r',transaction='t'}; k:refresh(); k:draw()
end
-- Sound: a crash, a clip and a spin each have their own; joining mid-race stays quiet.
do
 local notes={}
 local s=require('derby.sfx').new({play=function(_,at,i) notes[i]=(notes[i] or 0)+1 end,tick=function() end})
 local ok={'drive','drive','drive','drive'}
 local function hear(states,clips,crashes,t) notes={}; s:hear({phase='RUNNING',order={},positions={.1,.1,.1,.1},states=states,clips=clips,crashes=crashes},t) end
 hear(ok,{3,3,0,0},{1,0,0,0},1000); eq(notes.snare,nil,'What happened before is quiet')
 hear(ok,{4,4,0,0},{1,0,0,0},1100); eq(notes.snare,1,'A clip knocks')
 hear({'wreck','drive','drive','drive'},{5,5,0,0},{2,0,0,0},1200); check(notes.snare>=3,'A crash rattles')
 hear({'wreck','spin','drive','drive'},{5,5,0,0},{2,0,0,0},1300); check((notes.flute or 0)>=3,'A spin squeals')
 hear({'wreck','spin','drive','drive'},{5,5,0,0},{2,0,0,0},1400); eq(notes.flute,nil,'once')
end
print(('PASS four-car race (%d checks)'):format(count))
