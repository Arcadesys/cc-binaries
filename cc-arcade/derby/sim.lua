-- Pure, versioned race simulation: four cars, four lanes. Distances and time do not
-- depend on the renderer, so the host, the displays and the odds all agree.
--
-- Version 2 races cars that jockey for position:
--  * Slipstream: a car close behind another in the same lane gets a tow.
--  * Blocking: a faster car stuck behind a slower one must change lanes to pass.
--  * Defending: the FRONT-RUNNER moves over to block a car trying to pass it.
--  * The inside lane is shortest, so cars drift back to it when it's clear.
--  * Each car has a style: FRONT-RUNNER (fast start, tyres fade), CLOSER (saves its
--    push for the last lap), DRAFTER (huge tow, weak in clean air), WILDCARD (big
--    swings, can spin out or find a surge).
--  * Cars are solid: they can't drive through each other. See version 4 below.
-- s.events keeps the last moves (pass, draft, block, clip, spin, crash, back, surge,
-- finish).
local M = { version = 4, dt = .1, distance = 450, laps = 2.5, lanes = 4 }
-- Version 3 keeps the race close and the lead changing hands:
--  * Rubber band: a car behind the leader gets a boost that grows with the gap, so
--    nobody runs away and nobody is left behind.
--  * Each car's pace swings up and down in long waves, so cars take turns being the
--    quick one and the order shuffles.
M.rubber = .015    -- boost per unit of road behind the leader
M.rubberMax = .25 -- the most the rubber band can add
M.wave = .5        -- size of each car's pace wave (whole swing)
M.wavePeriod = 40  -- ticks between new pace waves
M.frontStart,M.frontFade,M.closerKick = 1.02,.08,.06 -- car styles (see pace)
M.spread = .04     -- each car's built-in speed is this much either side of even
-- Version 4 makes the cars solid and lets them clip, spin and crash, as in Pine 500. A
-- wreck sits in the road until it is towed, then a fresh car sets off from the same place,
-- so all four always finish and every ticket is settled by finishing place.
M.long = 1.55      -- a car's length in race distance (with room for the tight bends)
M.wide = .98       -- a car's width in lanes
M.dive = .05       -- chance each tick that a stuck driver goes for a gap that isn't there
M.tap = .65        -- closing speed at which running into the car ahead counts as a clip
M.clipWreck,M.clipSpin = .2,.18 -- how often a clip wrecks a car, or spins it
M.look = 9         -- how far ahead a driver sees trouble
M.late = .16       -- how often a driver doesn't see it until it is close
M.spinFor,M.tow,M.settleIn = 10,24,8 -- ticks: a spin, a wreck in the road, getting going again
M.cars = {
 {name="RED BLAZE", style="FRONT-RUNNER", color='red'},
 {name="BLUE COMET", style="CLOSER", color='blue'},
 {name="GREEN GHOST", style="DRAFTER", color='lime'},
 {name="GOLD STORM", style="WILDCARD", color='yellow'},
}
M.horses = M.cars -- older callers
M.count = #M.cars
local function random(s)
 s.rng = (s.rng * 48271) % 2147483647
 return s.rng / 2147483647
end
function M.new(seed)
 local s={seed=seed, rng=math.floor(seed)%2147483646+1, tick=0, cars={}, order={}, events={}, version=M.version}
 for _=1,8 do random(s) end
 for i=1,M.count do
  -- Grid: staggered so nobody starts level, each in its own lane.
  s.cars[i]={distance=-(i-1)*.6, lane=i-1, target=i-1, speed=0, ability=1-M.spread+random(s)*2*M.spread, surge=0, push=1, state='drive', t=0, rest=0, clips=0, crashes=0}
 end
 s.horses=s.cars
 return s
end
local function event(s,kind,car,other)
 local list=s.events
 list[#list+1]={tick=s.tick,kind=kind,car=car,other=other}
 while #list>12 do table.remove(list,1) end
end
-- The nearest car ahead of car i in its way, and the distance to it.
local function ahead(s,i,lane)
 local me=s.cars[i]; local best,gap
 for j,o in ipairs(s.cars) do
  if j~=i and not o.finish and math.abs(o.lane-lane)<M.wide then
   local d=o.distance-me.distance
   if d>0 and (not gap or d<gap) then best,gap=j,d end
  end
 end
 return best,gap
end
-- Is lane clear of other cars within `room` of car i, with no wreck coming up in it?
local function clear(s,i,lane,room)
 if lane<0 or lane>M.lanes-1 then return false end
 local me=s.cars[i]
 for j,o in ipairs(s.cars) do
  if j~=i and not o.finish and (math.abs(o.target-lane)<M.wide or math.abs(o.lane-lane)<M.wide) then
   local d=o.distance-me.distance
   if math.abs(d)<room or (o.state~='drive' and d>0 and d<M.look) then return false end
  end
 end
 return true
end
local function wreck(s,i)
 local c=s.cars[i]
 if c.state=='wreck' then return end
 c.state,c.t,c.surge='wreck',0,0; c.crashes=c.crashes+1
 -- It slides across the road as it stops.
 c.target=math.max(0,math.min(M.lanes-1,c.lane+(random(s)-.5)*2))
 event(s,'crash',i)
end
local function spin(s,i)
 local c=s.cars[i]
 if c.state~='drive' then return end
 c.state,c.t,c.surge='spin',0,0
 event(s,'spin',i)
end
-- Car i has run into car j: from behind (nose), or side to side. close: how much faster.
local function clip(s,i,j,nose,close)
 local a,b=s.cars[i],s.cars[j]
 local parked=b.state~='drive' or a.state~='drive'
 if a.rest>0 and b.rest>0 then return end
 if nose and close<M.tap and not parked then return end -- just leaning on the car in front
 a.rest,b.rest=M.settleIn,M.settleIn
 a.clips,b.clips=a.clips+1,b.clips+1
 event(s,'clip',i,j)
 local r=random(s)
 if parked then
  -- Into (or hit by) a car that is out of control.
  local hit=a.state=='drive' and i or b.state=='drive' and j
  if hit and nose and close>.45 and r<.6 then wreck(s,hit) elseif hit and r<.75 then spin(s,hit) end
 else
  -- The car in front is the one that usually gets turned round.
  local front,back=i,j; if a.distance<b.distance then front,back=j,i end
  local out=random(s)<.6 and front or back
  if r<M.clipWreck then wreck(s,out) elseif r<M.clipWreck+M.clipSpin then spin(s,out) end
 end
end
-- Keep the cars out of each other. Whichever way they came together is the way they are
-- pushed apart: nose to tail, the one behind drops back; side by side, both move over.
local function solid(s)
 local met={}
 for pass=1,10 do
  local moved=false
  for i=1,M.count-1 do for j=i+1,M.count do
   local a,b=s.cars[i],s.cars[j]
   if not a.finish and not b.finish then
    local gap,side=math.abs(a.distance-b.distance),math.abs(a.lane-b.lane)
    if gap<M.long-1e-6 and side<M.wide-1e-6 then
     moved=true
     local front,back=i,j; if a.distance<b.distance then front,back=j,i end
     local f,k=s.cars[front],s.cars[back]
     local sideways=math.abs(a.from-b.from)<M.long-1e-3 and math.abs(a.was-b.was)>=M.wide-1e-3
     -- Boxed in: if moving over doesn't settle it, drop back.
     if pass>6 then sideways=false end
     if not met[i*10+j] then
      met[i*10+j]=true
      if sideways then
       -- The one that moved over did the hitting.
       local ma,mb=math.abs(a.lane-a.was),math.abs(b.lane-b.was)
       if ma>=mb then clip(s,i,j,false,0) else clip(s,j,i,false,0) end
      else clip(s,back,front,true,k.speed-f.speed) end
     end
     if sideways then
      local left,right=a,b; if a.was>b.was then left,right=b,a end
      local push=(M.wide-(right.lane-left.lane))/2
      left.lane,right.lane=left.lane-push,right.lane+push
      if left.lane<0 then right.lane,left.lane=right.lane-left.lane,0 end
      if right.lane>M.lanes-1 then left.lane,right.lane=left.lane-(right.lane-M.lanes+1),M.lanes-1 end
      -- Each goes back to its own side.
      left.target=math.min(left.target,math.floor(left.was+.5)); right.target=math.max(right.target,math.floor(right.was+.5))
     else
      k.distance=f.distance-M.long
      k.speed=math.min(k.speed,f.speed)
     end
    end
   end
  end end
  if not moved then return end
 end
end
-- What car i would do in clean air this tick.
local function pace(s,i,c,p)
 local r=random(s)
 local v
 if i==1 then v=M.frontStart-M.frontFade*p+(r-.5)*.12 -- front-runner fades
 elseif i==2 then v=.93+(p>.6 and M.closerKick or 0)*c.push+(r-.5)*.12 -- closer kicks on the last lap
 elseif i==3 then v=.96+(r-.5)*.12 -- drafter: plain in clean air
 else
  v=1.0+(r-.5)*.5 -- wildcard
  if c.state=='drive' then
   if r>.992 then c.surge=.35; event(s,'surge',i) end
   if r<.0015 then spin(s,i) end
  end
 end
 return v
end
-- A wrecked car is towed and a fresh one set down where it stopped, once there is room.
local function tow(s,i,c)
 for n=0,M.lanes-1 do
  local at=math.floor(c.lane+.5)
  local lane=(at+n)%M.lanes
  local room=true
  for j,o in ipairs(s.cars) do
   if j~=i and not o.finish and (math.abs(o.lane-lane)<M.wide or math.abs(o.target-lane)<M.wide) then
    local d=o.distance-c.distance
    -- Nobody there, and nobody about to arrive.
    if math.abs(d)<M.long+.3 or (d<0 and d>-5 and o.state=='drive' and c.t<M.tow*2) then room=false end
   end
  end
  if room then
   c.lane,c.target,c.state,c.t,c.speed,c.back,c.seen=lane,lane,'drive',0,0,0,nil
   event(s,'back',i); return
  end
 end
end
-- One driver's tick: how fast, and which lane.
local function drive(s,i,c,leader)
 local p=math.max(0,c.distance/M.distance)
 local v=pace(s,i,c,p)+(c.wind or 0)+c.surge
 c.surge=c.surge*.9
 if c.state~='drive' then return v end
 v=v+math.min(M.rubberMax,(s.cars[leader].distance-c.distance)*M.rubber)
 local settled=math.abs(c.target-c.lane)<.05
 local j,gap=ahead(s,i,c.lane)
 local o=j and s.cars[j]
 if o and o.state~='drive' then
  -- Trouble ahead. Some drivers see it late.
  if c.seen~=j then c.seen=j; c.reach=random(s)<M.late and 2.4 or M.look end
  if gap<c.reach then
   local dodge
   for _,d in ipairs({1,-1}) do
    local lane=math.floor(c.lane+.5)+d
    if not dodge and clear(s,i,lane,M.long+.3) then dodge=lane end
   end
   if dodge then c.target=dodge end
   -- Slow down if there is nowhere to go, or not enough road left to get by.
   if math.abs(c.target-o.lane)<M.wide or gap<M.long+1.5 then v=math.min(v,math.max(.05,(gap-M.long)*.4)) end
  end
 elseif o then
  c.seen=nil
  -- Slipstream from the car just ahead in this lane.
  if gap<6 then
   v=v+(i==3 and .24 or .06)
   if s.tick%20==0 then event(s,'draft',i,j) end
  end
  -- Stuck behind a slower car: pull out to pass if a lane is free, else sit behind.
  if gap<M.long+.8 and v>o.speed then
   local moved=false
   if settled then
    for _,d in ipairs({-1,1}) do
     if not moved and clear(s,i,math.floor(c.lane+.5)+d,M.long+.65) then c.target=math.floor(c.lane+.5)+d; moved=true end
    end
    if moved then
     -- The front-runner defends by moving across into the same lane, sometimes too late.
     if j==1 and o.state=='drive' and clear(s,j,c.target,M.long) and random(s)<.35 then o.target=c.target; event(s,'block',j,i) end
    elseif random(s)<M.dive*(i==4 and 2 or 1) then
     -- Out of patience: goes for a gap that isn't there.
     local d=random(s)<.5 and -1 or 1
     local lane=math.floor(c.lane+.5)+d
     if lane<0 or lane>M.lanes-1 then lane=lane-2*d end
     c.target=lane; moved=true
    end
   end
   if not moved then v=math.min(v,o.speed+math.max(0,gap-M.long)*.5) end
  end
 else c.seen=nil end
 if settled and c.target>0 and not (o and gap<M.long+.8) and clear(s,i,c.target-1,M.long+1.5) then
  c.target=math.max(0,math.floor(c.target+.5)-1) -- back to the shorter inside line
 end
 -- Outside lanes are longer.
 v=math.max(.03,v*(1-.012*c.lane)*c.ability)
 -- A fresh car has to get up to speed.
 if c.back then c.back=c.back+1; v=math.min(v,c.back*.12); if c.back>10 then c.back=nil end end
 return v
end
function M.step(s)
 if #s.order == M.count then return s end
 s.tick=s.tick+1
 if s.tick%M.wavePeriod==1 then for _,c in ipairs(s.cars) do c.wind=(random(s)-.5)*M.wave end end
 -- The leader on the road (still racing), for the rubber band.
 local leader
 for i,c in ipairs(s.cars) do if not c.finish and (not leader or c.distance>s.cars[leader].distance) then leader=i end end
 for i,c in ipairs(s.cars) do
  c.from,c.was=c.distance,c.lane
  if not c.finish then
   c.t=c.t+1; c.rest=math.max(0,c.rest-1)
   if c.state=='wreck' and c.t>=M.tow then tow(s,i,c)
   elseif c.state=='spin' and c.t>=M.spinFor then c.state,c.t='drive',0; c.target=math.floor(c.lane+.5) end
   local v=drive(s,i,c,leader)
   local across=.25
   if c.state=='wreck' then v=math.max(0,c.speed-.09); across=v*.1
   elseif c.state=='spin' then v=math.max(.3,c.speed-.09); across=0 end
   c.speed=v
   c.was=c.lane -- (a tow moves it)
   if c.lane<c.target then c.lane=math.min(c.target,c.lane+across) elseif c.lane>c.target then c.lane=math.max(c.target,c.lane-across) end
   c.distance=c.distance+v
  end
 end
 solid(s)
 local crossing={}
 for i,c in ipairs(s.cars) do
  if not c.finish and c.distance>=M.distance then
   c.finish=(s.tick-1+math.max(0,math.min(1,(M.distance-c.from)/math.max(1e-9,c.distance-c.from))))*M.dt
   c.state='drive'
   crossing[#crossing+1]={id=i,time=c.finish,tie=random(s)}
  end
 end
 -- Passes: who moved ahead of whom this tick.
 local rank={}
 for i,c in ipairs(s.cars) do rank[#rank+1]=i end
 table.sort(rank,function(a,b) return s.cars[a].distance>s.cars[b].distance end)
 if s.rank then
  for place,i in ipairs(rank) do
   local before; for k,j in ipairs(s.rank) do if j==i then before=k end end
   if before and place<before and not s.cars[i].finish then event(s,'pass',i,s.rank[place]) end
  end
 end
 s.rank=rank
 table.sort(crossing,function(a,b) if a.time==b.time then return a.tie<b.tie end return a.time<b.time end)
 for _,x in ipairs(crossing) do s.order[#s.order+1]=x.id; event(s,'finish',x.id) end
 return s
end
function M.run(seed)
 local s=M.new(seed)
 while #s.order<M.count do M.step(s) end
 return s
end
function M.positions(s)
 local out={}
 for i,c in ipairs(s.cars) do out[i]=math.max(0,math.min(1,c.distance/M.distance)) end
 return out
end
-- What the screens need to show contact: how each car is ('drive', 'spin' or 'wreck'), and
-- how many times it has been clipped and wrecked, so a screen that misses a tick still
-- sees that something happened.
function M.contact(s)
 local out={states={},clips={},crashes={}}
 for i,c in ipairs(s.cars) do out.states[i],out.clips[i],out.crashes[i]=c.state,c.clips,c.crashes end
 return out
end
function M.lanesOf(s)
 local out={}
 for i,c in ipairs(s.cars) do out[i]=c.lane end
 return out
end
return M
