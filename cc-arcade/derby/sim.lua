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
-- s.events keeps the last moves (pass, draft, block, spin, surge, finish) for the
-- camera director.
local M = { version = 3, dt = .1, distance = 450, laps = 2.5, lanes = 4 }
-- Version 3 keeps the race close and the lead changing hands:
--  * Rubber band: a car behind the leader gets a boost that grows with the gap, so
--    nobody runs away and nobody is left behind.
--  * Each car's pace swings up and down in long waves, so cars take turns being the
--    quick one and the order shuffles.
M.rubber = .01     -- boost per unit of road behind the leader
M.rubberMax = .15  -- the most the rubber band can add
M.wave = .4        -- size of each car's pace wave (whole swing)
M.wavePeriod = 40  -- ticks between new pace waves
M.frontStart,M.frontFade,M.closerKick = 1.06,.08,.06 -- car styles (see pace)
M.spread = .04     -- each car's built-in speed is this much either side of even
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
  s.cars[i]={distance=-(i-1)*.6, lane=i-1, target=i-1, speed=0, ability=1-M.spread+random(s)*2*M.spread, surge=0, push=1, spun=0}
 end
 s.horses=s.cars
 return s
end
local function event(s,kind,car,other)
 local list=s.events
 list[#list+1]={tick=s.tick,kind=kind,car=car,other=other}
 while #list>12 do table.remove(list,1) end
end
-- The nearest car ahead of car i in roughly the same lane, and the gap.
local function ahead(s,i,lane)
 local me=s.cars[i]; local best,gap
 for j,o in ipairs(s.cars) do
  if j~=i and not o.finish and math.abs(o.lane-lane)<.7 then
   local d=o.distance-me.distance
   if d>0 and (not gap or d<gap) then best,gap=j,d end
  end
 end
 return best,gap
end
-- Is lane clear of other cars within `room` units of car i?
local function clear(s,i,lane,room)
 if lane<0 or lane>M.lanes-1 then return false end
 local me=s.cars[i]
 for j,o in ipairs(s.cars) do
  if j~=i and not o.finish and math.abs(o.target-lane)<.7 and math.abs(o.distance-me.distance)<room then return false end
 end
 return true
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
  if r>.992 and c.spun==0 then c.surge=.35; event(s,'surge',i) end
  if r<.006 and c.spun==0 then c.spun=12; event(s,'spin',i) end
 end
 return v
end
function M.step(s)
 if #s.order == M.count then return s end
 s.tick=s.tick+1
 if s.tick%M.wavePeriod==1 then for _,c in ipairs(s.cars) do c.wind=(random(s)-.5)*M.wave end end
 -- The leader on the road (still racing), for the rubber band.
 local leader
 for i,c in ipairs(s.cars) do if not c.finish and (not leader or c.distance>s.cars[leader].distance) then leader=i end end
 local crossing={}
 for i,c in ipairs(s.cars) do
  if not c.finish then
   local p=math.max(0,c.distance/M.distance)
   local v=pace(s,i,c,p)+(c.wind or 0)+c.surge
   c.surge=c.surge*.9
   v=v+math.min(M.rubberMax,(s.cars[leader].distance-c.distance)*M.rubber)
   -- Slipstream from the car just ahead in this lane.
   local j,gap=ahead(s,i,c.lane)
   if j and gap<6 and gap>.8 then
    v=v+(i==3 and .24 or .06)
    if s.tick%20==0 then event(s,'draft',i,j) end
   end
   -- Stuck behind a slower car: pull out to pass if a lane is free, else sit behind.
   if j and gap<1.6 and v>s.cars[j].speed then
    local moved=false
    for _,d in ipairs({-1,1}) do
     if not moved and math.abs(c.target-c.lane)<.05 and clear(s,i,c.lane+d,2.2) then c.target=c.lane+d; moved=true end
    end
    if moved then
     -- The front-runner defends by moving across into the same lane.
     local o=s.cars[j]
     if j==1 and clear(s,j,c.target,1.2) and random(s)<.35 then o.target=c.target; event(s,'block',j,i) end
    else
     v=math.min(v,s.cars[j].speed+.01)
    end
   elseif math.abs(c.target-c.lane)<.05 and c.lane>0 and clear(s,i,c.lane-1,3) then
    c.target=c.lane-1 -- back to the shorter inside line
   end
   -- Outside lanes are longer.
   v=v*(1-.012*c.lane)
   if c.spun>0 then c.spun=c.spun-1; v=.15 end
   v=math.max(.03,v*c.ability)
   c.speed=v
   -- Steer toward the target lane.
   if c.lane<c.target then c.lane=math.min(c.target,c.lane+.25) elseif c.lane>c.target then c.lane=math.max(c.target,c.lane-.25) end
   local previous=c.distance
   c.distance=previous+v
   if c.distance>=M.distance then
    c.finish=(s.tick-1+(M.distance-previous)/v)*M.dt
    crossing[#crossing+1]={id=i,time=c.finish,tie=random(s)}
   end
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
function M.lanesOf(s)
 local out={}
 for i,c in ipairs(s.cars) do out[i]=c.lane end
 return out
end
return M
