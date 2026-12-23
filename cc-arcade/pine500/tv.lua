-- The spectator screen's camera director: cuts between cameras and cars like a race on
-- television. Home is the chase camera, behind a car. It leaves for whatever is going on:
-- wrecks, spins, close fights and changes of leader as they happen, and a short look from
-- another camera when nothing is; then it comes back. People are shown more often than
-- bots, and it waits at the line for the finish. Pure: no screen and no clock.
--
-- Shots:
--  grid       from ahead of the grid, looking back at the cars
--  chase      behind one car        incar   from its driver's seat
--  headon     looking back at it    heli    circling above it
--  trackside  a fixed camera beside the road, panning and zooming as it goes by
--  overhead   the whole track, with the cars drawn large
--  battle     side-on, two cars fighting over a place
--  crash      circling a wreck      spin    circling a car that has gone round
--  finish     at the line, for the winner
local scene=require('derby.scene')
local world=require('pine500.world')
local M={}
local cos,sin,min,max,sqrt=math.cos,math.sin,math.min,math.max,math.sqrt
M.chaseHold=10  -- seconds behind a car when nothing happens
M.hold=5        -- seconds a look from another camera lasts
M.crashHold=4   -- seconds on a wreck
M.crashRest=5   -- seconds before a second wreck can take the picture (a person's always does)
M.spinHold=3    -- seconds on a spin
M.fightRest=14  -- seconds before the picture goes to another fight
M.leadHold=15   -- ticks a new leader has to stay ahead to count as leading
M.close=15      -- how near two cars have to be to call it a fight
M.closest=9     -- how near before the picture goes to it
M.finishFrom=75 -- how far from the end the leader is when the picture goes to the line
M.away={'trackside','incar','heli','trackside','headon','overhead'}
local function human(kinds,i) local k=(kinds or ''):sub(i,i); return k=='H' or k=='R' end
local function gap(a,b) return sqrt((a.x-b.x)^2+(a.z-b.z)^2) end
-- The camera post a car is coming up to (scene.posts), or nil across the start line, where
-- the gantry would fill the picture.
function M.post(s)
 local u=(s+12)%scene.length/scene.length
 for n,post in ipairs(scene.posts) do if post[1]>=u then return n end end
end
function M.new()
 local d={step=0,turn=0,since=0,crashes={},was={},skip=0}
 function d:cut(shot,car,other,now) self.shot,self.car,self.other,self.since,self.post=shot,car,other,now,nil end
 -- Whose turn it is: people every other time, and down the order in between.
 function d:nextCar(st,ranks,kinds)
  local all,people={},{}
  for _,i in ipairs(ranks) do if not st.cars[i].fin then all[#all+1]=i; if human(kinds,i) then people[#people+1]=i end end end
  if #all==0 then return ranks[1] end
  self.turn=self.turn+1
  local n=math.floor((self.turn-1)/2)
  if #people>0 and self.turn%2==1 then return people[n%#people+1] end
  -- A bot's turn: the car hunting down the one ahead of it, if there is one.
  local _,hunter=self:fight(st,ranks,40)
  return hunter and self.turn%4==0 and hunter or all[(#people>0 and n or self.turn-1)%#all+1]
 end
 -- The two closest cars fighting over a place, nearer than reach: the one ahead, the one behind.
 function d:fight(st,ranks,reach)
  local ahead,behind
  for n=1,#ranks-1 do
   local a,b=st.cars[ranks[n]],st.cars[ranks[n+1]]
   if not a.fin and a.state=='drive' and b.state=='drive' and gap(a,b)<reach then reach,ahead,behind=gap(a,b),ranks[n],ranks[n+1] end
  end
  return ahead,behind
 end
 -- Back to the chase camera, or away from it for a moment. A person asking for the next
 -- camera (skip) goes straight from one to the next.
 function d:nextShot(st,ranks,kinds,now,skipped)
  local shot='chase'
  if self.shot=='chase' or skipped and self.step%#M.away~=0 then self.step=self.step+1; shot=M.away[(self.step-1)%#M.away+1] end
  self:cut(shot,self:nextCar(st,ranks,kinds),nil,now)
 end
 -- st: the race. cars: where the cars are at this moment. now: seconds. skip: how many
 -- times somebody has asked for the next camera. Returns the shot to draw.
 function d:update(st,cars,kinds,now,skip)
  local ranks={}; for i,p in ipairs(st.cars) do ranks[p.place]=i end
  local first=ranks[1]; local leader=st.cars[first]
  -- A new leader counts once it has stayed in front for a moment.
  if st.phase=='grid' then self.lead=nil
  elseif first~=self.lead then
   if first~=self.maybe then self.maybe,self.maybeAt=first,st.tick end
   if st.tick-self.maybeAt>=M.leadHold then
    local was=self.lead; self.lead=first
    if was then
     self.ledAt=st.tick
     if self.shot~='crash' and self.shot~='finish' and not leader.fin and ranks[2] and gap(leader,st.cars[ranks[2]])<M.close then self.foughtAt=now; self:cut('battle',first,ranks[2],now) end
    end
   end
  else self.maybe=nil end
  local fresh,round
  for i,p in ipairs(st.cars) do
   if self.crashes[i] and p.crashes>self.crashes[i] and p.state=='wreck' and (not fresh or human(kinds,i)) then fresh=i end
   self.crashes[i]=p.crashes
   if p.state=='spin' and self.was[i]=='drive' and (not round or human(kinds,i)) then round=i end
   self.was[i]=p.state
  end
  local atLine=not leader.fin and st.laps*scene.length-leader.dist<M.finishFrom and st.phase~='grid'
  if leader.fin and not self.wonAt then self.wonAt=now elseif not leader.fin then self.wonAt=nil end
  local home=true; for _,p in ipairs(st.cars) do if not p.fin then home=false end end
  if st.phase=='grid' then if self.shot~='grid' then self:cut('grid',first,nil,now) end
  elseif atLine or self.wonAt and (home or now-self.wonAt<5) then
   if self.shot~='finish' then self:cut('finish',first,nil,now) end
   self.car=first
  elseif fresh and (self.shot~='crash' or human(kinds,fresh)) and (human(kinds,fresh) or self.shot=='spin' and self.car==fresh or now-(self.crashAt or -99)>=M.crashRest) then
   self.crashAt=now; self:cut('crash',fresh,nil,now)
  elseif round and self.shot~='crash' and self.shot~='spin' then self:cut('spin',round,nil,now)
  else
   local skipped=skip and skip~=self.skip
   local hold=self.shot=='crash' and M.crashHold or self.shot=='spin' and M.spinHold or self.shot=='chase' and M.chaseHold or M.hold
   local ahead,behind
   -- A shot gets a moment on screen before a fight can take the picture.
   if self.shot~='crash' and self.shot~='spin' and self.shot~='battle' and now-self.since>=2 and now-(self.foughtAt or -99)>=M.fightRest then
    ahead,behind=self:fight(st,ranks,M.closest)
   end
   if skipped or not self.shot or self.shot=='grid' or self.shot=='finish' or now-self.since>=hold
    or self.shot=='battle' and gap(st.cars[self.car],st.cars[self.other])>M.close*1.7
    or self.shot~='crash' and st.cars[self.car].fin then self:nextShot(st,ranks,kinds,now,skipped)
   elseif ahead then self.foughtAt=now; self:cut('battle',ahead,behind,now) end
  end
  self.skip=skip or self.skip
  return self:camera(st,cars,now)
 end
 function d:camera(st,cars,now)
  local p=cars[self.car]; local t=now-self.since
  local shot={name=self.shot,car=self.car,other=self.other,ledAt=self.ledAt,lead=self.lead}
  -- Heights are above the car's own bit of road, unless they come from the course.
  local here=scene.height(p.s)
  local function at(ex,ey,ez,tx,ty,tz,fov) shot.eye,shot.target,shot.fov={ex,here+ey,ez},{tx,here+ty,tz},fov end
  local name=self.shot
  if name=='trackside' then
   local post=self.post and scene.posts[self.post]
   -- Once the car is well past, the next camera along picks it up.
   if not post or (p.s-post[1]*scene.length)%scene.length>32 and (p.s-post[1]*scene.length)%scene.length<scene.length/2 then self.post=M.post(p.s); post=self.post and scene.posts[self.post] end
   if post then
    local x,y,z=scene.beside(post[1],post[2],post[3])
    local far=sqrt((p.x-x)^2+(p.z-z)^2)
    at(x,y-here,z,p.x,.6,p.z,max(18,min(62,900/max(far,1))))
   else name='chase' end
  end
  local fx,fz=cos(p.road),-sin(p.road) -- along the road: steadier than the car itself
  if name=='grid' then
   local x,z=world.place(9-min(t,4)*.8,sin(t*.4)*1.5); local tx,tz=world.place(-12,0)
   at(x,2.6,z,tx,.4,tz,64)
  elseif name=='finish' then
   -- Just past the line on the infield side, turning with the winner as it goes by.
   local x,z=world.place(16,-(scene.half+2)); at(x,2.6,z,p.x,.8,p.z,58)
  elseif name=='chase' then at(p.x-fx*8,max(scene.height(p.s-8)-here,-1.5)+3.4,p.z-fz*8,p.x+fx*7,scene.height(p.s+7)-here+.9,p.z+fz*7,66)
  elseif name=='incar' then
   local cx,cz=cos(p.a),-sin(p.a); at(p.x-cx*1.15,1.3,p.z-cz*1.15,p.x+cx*10,max(scene.height(p.s+10)-here,-3)+.1,p.z+cz*10,80)
  elseif name=='headon' then
   local x,z=world.place(p.s+9.5-min(t,6)*.4,p.off*.8); at(x,max(scene.height(p.s+9.5)-here,-1.2)+1.7,z,p.x,.7,p.z,60)
  elseif name=='heli' then
   local a=t*.22-p.road; at(p.x+cos(a)*13,13,p.z+sin(a)*13,p.x+fx*3,0,p.z+fz*3,60)
  elseif name=='battle' then
   local q=cars[self.other] or p; local x,z=(p.x+q.x)/2,(p.z+q.z)/2
   -- From the infield wall (trees and billboards stand further out), a little ahead of
   -- them, so the pass reads across the picture.
   local back=max(7,(p.off+q.off)/2+scene.half+(scene.apron or 0)+1.5)
   at(x+fz*back+fx*3,3.4,z-fx*back+fz*3,x,.4,z,max(62,min(100,math.deg(2*math.atan((gap(p,q)/2+3.5)/back)))))
  elseif name=='crash' or name=='spin' then -- from the infield side
   local a=p.road+math.pi/2+t*.12-.25; at(p.x+cos(a)*9.5,4.2,p.z-sin(a)*9.5,p.x,.8,p.z,62)
  end
  if name=='overhead' then shot.overhead=true end
  shot.name=name
  return shot
 end
 return d
end
return M
