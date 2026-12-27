-- The race wall's camera director: cuts between cameras like a TV race broadcast,
-- snapping from car to car as they drive. Pure (no CC calls), so tests can run it
-- anywhere.
--
-- Shots:
--  grid       low on the track ahead of the grid, looking back at the cars (betting,
--             taking turns with the whole-track view)
--  chase      behind and above one car, swinging round the bends with it
--  incar      from the driver's seat: the car's own nose and wheels, the road ahead
--  headon     on the road ahead of a car, looking back as it bears down on the lens
--  trackside  a fixed TV camera post beside the track, panning as the car goes by
--  heli       high above one car, slowly circling
--  overhead   the whole circuit from high above, like an old top-down arcade racer
--  battle     side-on, tracking the two cars fighting over a place
--  crash      from the infield, drifting round a wreck
--  spin       the same, closer, on a car that has gone round
--  finish     low at the finish line for the last stretch and the result
-- Every few seconds the director cuts to the next camera AND the next car down the
-- order (leader, 2nd, 3rd, 4th, leader...), so every car gets screen time. A pass cuts
-- straight to the battle cam on the two cars involved. A crash or a spin takes the
-- picture at once. Once the leader is on the last
-- stretch it holds the finish camera.
local scene=require('derby.scene')
local M={}
M.hold=4 -- seconds per shot
M.betweenRaces=8 -- seconds per shot while betting is open
M.settle=2 -- a pass can't cut away from a shot younger than this
M.rest=10 -- seconds between battle cuts for passes
M.crashHold,M.spinHold=3.5,2 -- seconds on a wreck, and on a spin
M.order={'chase','trackside','incar','heli','overhead','trackside','headon','chase','battle'}
M.single={chase=true,incar=true,headon=true,trackside=true,heli=true,crash=true,spin=true}
M.overheadHeight,M.overheadBack,M.overheadFov=98,104,62

-- Places, best first, from race progress.
function M.ranks(positions)
 local r={}
 for i=1,#positions do r[i]=i end
 table.sort(r,function(a,b) if positions[a]~=positions[b] then return positions[a]>positions[b] end return a<b end)
 return r
end
local function lane(v,i) return (v.lanes or {})[i] or (i-1) end
-- A car's place on the map: x, z, heading, height, and its lap fraction.
local function world(v,i)
 local p=math.min(v.positions[i] or 0,1.05)*scene.laps
 local x,z,a,y=scene.pose(p,lane(v,i))
 return x,z,a,y,p
end
local function mid(v,list)
 local sx,sy,sz=0,0,0
 for _,i in ipairs(list) do local x,z,_,y=world(v,i); sx,sy,sz=sx+x,sy+y,sz+z end
 return sx/#list,sy/#list,sz/#list
end
-- Lap fraction for a distance along the road.
local function ahead(p,d) return p+d/scene.length end
-- The fixed camera post just ahead of lap fraction p.
function M.post(p)
 local u=p%1; local best,gap
 for n,post in ipairs(scene.posts) do
  local d=(post[1]-u-.015)%1
  if not gap or d<gap then best,gap=n,d end
 end
 -- Never look back across the start line: the gantry would fill the picture. Use the
 -- post behind the car instead and watch it drive away.
 if u+.015+gap>=1 then
  local back,bgap
  for n,post in ipairs(scene.posts) do
   local d=(u-post[1])%1
   if not bgap or d<bgap then back,bgap=n,d end
  end
  return back
 end
 return best
end

function M.new()
 local d={shot='grid',since=0,focus=nil,ranks=nil,cut=0,next=0,car=nil,step=0}
 -- v: snapshot {phase, positions, lanes, order}. now: seconds. Returns the shot name,
 -- the camera {eye={x,y,z}, target={x,y,z}, fov}, and the car(s) it is on.
 function d:update(v,now)
  local positions=v.positions or {0,0,0,0}
  local ranks=M.ranks(positions)
  local leader=positions[ranks[1]] or 0
  local want
  -- Cars that have just crashed or started to spin (snapshots from an older house don't say).
  local wrecked,round
  local states,crashes=v.states or {},v.crashes or {}
  for _,i in ipairs(ranks) do
   if self.crashes and (crashes[i] or 0)>(self.crashes[i] or 0) and states[i]=='wreck' then wrecked=wrecked or i end
   if self.states and states[i]=='spin' and self.states[i]~='spin' then round=round or i end
  end
  self.crashes,self.states={},{}; for i=1,#ranks do self.crashes[i],self.states[i]=crashes[i] or 0,states[i] end
  local held=self.shot=='crash' and M.crashHold or self.shot=='spin' and M.spinHold
  if v.phase=='OPEN' then
   -- Two minutes of betting: swap between the grid and the whole track every 8 s.
   want=math.floor(now/M.betweenRaces)%2==0 and 'grid' or 'overhead'
  elseif v.phase=='LOCKED' or v.phase==nil then want='grid'
  elseif v.phase=='RESULT' or v.phase=='CANCELLED' then want='finish'
  elseif leader>.93 then want='finish'
  elseif wrecked and self.shot~='crash' then want='crash'; self.car=wrecked; self.cut=self.cut+1
  elseif round and not wrecked and not held then want='spin'; self.car=round; self.cut=self.cut+1
  elseif held and now-self.since<held then want=self.shot
  else
   -- A pass since the last frame: cut to those two cars, unless the picture only just
   -- cut or the last battle was very recent (no strobing when cars swap back and forth).
   if self.ranks and self.shot~='battle' and not held and (self.shot=='grid' or now-self.since>=M.settle) and now-(self.battleAt or -math.huge)>=M.rest then
    for place,i in ipairs(ranks) do
     local before; for k,j in ipairs(self.ranks) do if j==i then before=k end end
     if before and place<before and place<#ranks and not want then self.focus={i,ranks[place+1]}; want='battle'; self.cut=self.cut+1; self.battleAt=now end
    end
   end
   if not want then
    if self.shot=='grid' or self.shot=='finish' or held or now-self.since>=M.hold then
     self.step=self.step+1
     want=M.order[(self.step-1)%#M.order+1]
     -- Next car down the order each cut, so the picture snaps from car to car.
     self.next=self.next%#ranks+1
     self.car=ranks[self.next]
     if want=='battle' then
      -- The closest pair on track.
      local best,pair=math.huge
      for n=1,#ranks-1 do local gap=positions[ranks[n]]-positions[ranks[n+1]]; if gap<best then best,pair=gap,{ranks[n],ranks[n+1]} end end
      self.focus=pair
     elseif want=='trackside' then
      local _,_,_,_,p=world({positions=positions,lanes=v.lanes},self.car)
      self.post=M.post(p)
     end
     self.cut=self.cut+1
    else want=self.shot end
   end
  end
  if want~=self.shot or self.cut~=self.lastCut then self.shot=want; self.since=now; self.lastCut=self.cut end
  self.ranks=ranks
  local cars
  if self.shot=='battle' then cars=self.focus elseif M.single[self.shot] then cars={self.car or ranks[1]} end
  return self.shot,M.camera(self.shot,v,ranks,self.shot=='battle' and self.focus or self.car,now-self.since,self.post),cars
 end
 return d
end

-- Camera for a shot, t seconds into it. focus is a car number (or a pair for battle).
function M.camera(shot,v,ranks,focus,t,post)
 local eye,target,fov
 local car=type(focus)=='number' and focus or ranks[1]
 if shot=='grid' then
  -- On the track ahead of the grid, looking back at the cars' noses and the gantry.
  local x,z,_,y=scene.pose(ahead(0,20),1.5+math.sin(t*.3)*1.2)
  local tx,tz,_,ty=scene.pose(ahead(0,-1),1.5)
  eye={x,y+2.2,z}; target={tx,ty+2.2,tz}; fov=56
 elseif shot=='finish' then
  -- Outside the track just past the line, looking back across it.
  local x,y,z=scene.beside(ahead(0,5),13,3.2)
  local tx,tz,_,ty=scene.pose(ahead(0,-3),1.5)
  eye={x,y,z}; target={tx,ty+.5,tz}; fov=58
  -- Once there's a winner, pan with it as it rolls on down the straight.
  local win=v.order and v.order[1]
  if win then local wx,wz,_,wy=world(v,win); target={wx,wy+.5,wz} end
 elseif shot=='chase' then
  local _,_,_,_,p=world(v,car)
  local x,z,_,y=scene.pose(ahead(p,-7),lane(v,car))
  local tx,tz,_,ty=scene.pose(ahead(p,6),lane(v,car))
  eye={x,y+2.6,z}; target={tx,ty+.4,tz}; fov=66
 elseif shot=='incar' then
  -- Just behind the driver's helmet, looking down the road: the car's own nose and
  -- front wheels fill the bottom of the picture.
  local x,z,a,y,p=world(v,car)
  local fx,fz=math.cos(a),-math.sin(a)
  local tx,tz,_,ty=scene.pose(ahead(p,16),lane(v,car))
  eye={x-fx*.7,y+1.2,z-fz*.7}; target={tx,ty-.2,tz}; fov=72
 elseif shot=='headon' then
  local _,_,_,_,p=world(v,car)
  local x,z,_,y=scene.pose(ahead(p,9-math.min(t,4)*.8),lane(v,car)+.4)
  local tx,tz,_,ty=world(v,car)
  eye={x,y+1.1,z}; target={tx,ty+.5,tz}; fov=56
 elseif shot=='trackside' then
  local spot=scene.posts[post or 1]
  local x,y,z=scene.beside(spot[1],spot[2],spot[3])
  local tx,tz,_,ty=world(v,car)
  -- Zoom in like a TV camera operator: tighter the further away the car is.
  local dist=math.sqrt((tx-x)^2+(tz-z)^2)
  eye={x,y,z}; target={tx,ty+.5,tz}; fov=math.max(16,math.min(55,700/math.max(dist,1)))
 elseif shot=='overhead' then
  -- The whole circuit at once, from high above the near side of the track.
  local x0,x1,z0,z1=scene.bounds()
  local cx,cz=(x0+x1)/2,(z0+z1)/2
  eye={cx,M.overheadHeight,cz+M.overheadBack}; target={cx,0,cz-2}; fov=M.overheadFov
 elseif shot=='crash' or shot=='spin' then
  -- From the infield, where nothing stands in the way, drifting slowly round.
  local x,z,a,y=world(v,car)
  local r=a+math.pi/2+t*.12-.25; local back=shot=='crash' and 9.5 or 8
  eye={x+math.cos(r)*back,y+4.2,z-math.sin(r)*back}; target={x,y+.8,z}; fov=62
 elseif shot=='heli' then
  local x,z,_,y=world(v,car)
  local a=t*.25
  eye={x+math.cos(a)*16,y+15,z+math.sin(a)*16}; target={x,y,z}; fov=60
 else -- battle
  local pair=type(focus)=='table' and focus or {ranks[1],ranks[2]}
  local x,y,z=mid(v,pair)
  local ax,az,a=world(v,pair[1]); local bx,bz=world(v,pair[2])
  local back=7+math.sqrt((ax-bx)^2+(az-bz)^2)*.9
  -- Side-on from the infield (the outside has walls and billboards in the way),
  -- slightly ahead, so the overtake reads across the screen.
  local fx,fz=math.cos(a),-math.sin(a)
  local ox,oz=fz,-fx
  eye={x+ox*back+fx*3,y+2.4,z+oz*back+fz*3}; target={x,y+.5,z}; fov=58
 end
 return {eye=eye,target=target,fov=fov}
end
return M
