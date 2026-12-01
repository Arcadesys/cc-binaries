-- The race wall's camera director: picks shots like a TV race broadcast. Pure (no CC
-- calls), so tests can run it anywhere.
--
-- Shots:
--  grid     low at the start line, looking along the cars (betting and countdown)
--  heli     high and wide, following the pack
--  chase    behind and above the leader
--  battle   side-on, tracking the two cars fighting over a place
--  corner   a fixed camera on the next bend, panning as the pack goes by
--  finish   low at the finish line for the last stretch and the result
-- A new pass cuts straight to the battle. Otherwise the director changes shot every
-- few seconds, and holds the finish camera once the leader is on the last stretch.
local scene=require('derby.scene')
local M={}
M.hold=5 -- seconds per shot
M.order={'heli','chase','corner','battle'}

-- Places, best first, from race progress.
function M.ranks(positions)
 local r={}
 for i=1,#positions do r[i]=i end
 table.sort(r,function(a,b) if positions[a]~=positions[b] then return positions[a]>positions[b] end return a<b end)
 return r
end
local function world(v,i)
 local x,z,a=scene.carPose(v.positions[i] or 0,(v.lanes or {})[i] or (i-1))
 return x,z,a
end
local function mid(v,list)
 local sx,sz=0,0
 for _,i in ipairs(list) do local x,z=world(v,i); sx,sz=sx+x,sz+z end
 return sx/#list,sz/#list
end

function M.new()
 local d={shot='grid',since=0,focus=nil,ranks=nil,cut=0}
 -- v: snapshot {phase, positions, lanes, order}. now: seconds. Returns the shot name
 -- and the camera {eye={x,y,z}, target={x,y,z}, fov}.
 function d:update(v,now)
  local positions=v.positions or {0,0,0,0}
  local ranks=M.ranks(positions)
  local leader=positions[ranks[1]] or 0
  local want
  if v.phase=='OPEN' or v.phase=='LOCKED' or v.phase==nil then want='grid'
  elseif v.phase=='RESULT' or v.phase=='CANCELLED' then want='finish'
  elseif leader>.93 then want='finish'
  else
   -- A pass since the last frame: cut to those two cars.
   if self.ranks then
    for place,i in ipairs(ranks) do
     local before; for k,j in ipairs(self.ranks) do if j==i then before=k end end
     if before and place<before and place<#ranks then self.focus={i,ranks[place+1]}; want='battle'; self.cut=self.cut+1 end
    end
   end
   if not want then
    if self.shot=='grid' or self.shot=='finish' or now-self.since>=M.hold then
     local k=1; for n,s in ipairs(M.order) do if s==self.shot then k=n%#M.order+1 end end
     want=M.order[k]
     if want=='battle' then
      -- The closest pair on track.
      local best,pair=math.huge
      for n=1,#ranks-1 do local gap=positions[ranks[n]]-positions[ranks[n+1]]; if gap<best then best,pair=gap,{ranks[n],ranks[n+1]} end end
      self.focus=pair
     end
    else want=self.shot end
   end
  end
  if want~=self.shot or (want=='battle' and self.cut~=self.lastCut) then self.shot=want; self.since=now; self.lastCut=self.cut end
  self.ranks=ranks
  return self.shot,M.camera(self.shot,v,ranks,self.focus,now-self.since)
 end
 return d
end

-- Camera for a shot, t seconds into it.
function M.camera(shot,v,ranks,focus,t)
 local eye,target,fov
 if shot=='grid' then
  -- In front of the grid, looking back at the cars' noses with the gantry behind.
  local x,z=scene.pose(0,1.5)
  eye={x+11,2.6,z+2+math.sin(t*.3)*2}; target={x-1,.7,z}; fov=58
 elseif shot=='finish' then
  -- From outside the track just past the line, looking back across it at the cars
  -- crossing, with both gantry legs out of the way.
  local x,z=scene.pose(0,1.5)
  eye={x+4,3,z+13}; target={x+2,.6,z}; fov=58
  -- Once there's a winner, pan with it as it rolls on down the straight.
  local win=v.order and v.order[1]
  if win then local wx,wz=world(v,win); target={wx,.6,wz} end
 elseif shot=='heli' then
  local x,z=mid(v,ranks)
  local a=t*.12
  eye={x-math.cos(a)*24,22,z+18+math.sin(a)*6}; target={x,0,z}; fov=60
 elseif shot=='chase' then
  local x,z,a=world(v,ranks[1])
  eye={x-math.cos(a)*7,3.2,z-math.sin(a)*7}; target={x+math.cos(a)*4,.6,z+math.sin(a)*4}; fov=70
 elseif shot=='battle' then
  local pair=focus or {ranks[1],ranks[2]}
  local x,z=mid(v,pair)
  local _,_,a=world(v,pair[1])
  -- Side-on from outside the track, slightly ahead, so the overtake reads left to right.
  local ox,oz=-math.sin(a),math.cos(a)
  local out=(x*ox+z*oz)>=0 and 1 or -1
  eye={x+ox*out*9+math.cos(a)*3,2.6,z+oz*out*9+math.sin(a)*3}; target={x,.6,z}; fov=58
 else -- corner: the bend ahead of the pack
  local p=(v.positions[ranks[1]] or 0)*scene.laps%1
  local bendCentre=(p<.25 or p>.85) and 20 or -20
  local side=bendCentre>0 and 1 or -1
  eye={bendCentre+side*(scene.radius(5)+4),5,(p<.25 or p>.85) and 6 or -6}
  local x,z=mid(v,ranks); target={x,.5,z}; fov=55
 end
 return {eye=eye,target=target,fov=fov}
end
return M
