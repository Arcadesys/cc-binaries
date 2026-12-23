-- The computer drivers. A bot holds the same controls a person does: it aims at a line
-- on the road ahead, brakes for bends it can't take flat out, and steers for the gap when
-- a car or a wreck is in the way. Bots keep the race close: they ease off a little when
-- far ahead of the best human and push a little when far behind.
local scene=require('derby.scene')
local world=require('pine500.world')
local M={}
local Bot={}; Bot.__index=Bot
function M.new(seed)
 local r={rnd=seed*7919%2147483648}
 return setmetatable({rnd=r,skill=.93+.06*world.random(r),line=(world.random(r)-.5)*.9,wait=0},Bot)
end
function Bot:pace(st,i,humans)
 local best
 for j,p in ipairs(st.cars) do if humans and humans[j] and (not best or p.dist>best) then best=p.dist end end
 local gap=best and st.cars[i].dist-best or 0
 -- On EASY they drive at the people's own pace, wait for them, and never run away.
 if st.easy and best then return (self.skill+math.max(-.22,math.min(.10,.05-gap*.004)))*world.EASY end
 return self.skill+math.max(-.07,math.min(.04,-gap*.0012))
end
function Bot:input(st,i,humans)
 local p=st.cars[i]
 p.pace=self:pace(st,i,humans)
 if p.state~='drive' then return world.HELP end
 local u=math.max(0,world.speed(p))
 -- Pick a line: our own favourite, unless someone slower is in it.
 self.wait=self.wait-1
 if self.wait<=0 then
  self.wait=3
  if world.random(self.rnd)<.02 then self.line=(world.random(self.rnd)-.5)*.9 end
  local want=self.line*scene.half
  local best,score
  for _,off in ipairs({want,-scene.half*.62,0,scene.half*.62}) do
   local cost=math.abs(off-want)*.4+math.abs(off-p.off)*.5
   for j,q in ipairs(st.cars) do
    if j~=i then
     local ahead=(q.s-p.s+20)%scene.length-20
     local closing=u-world.speed(q)
     local reach=q.state=='drive' and 5+math.max(0,closing)*.9 or 12+u*1.1
     if ahead>-3.5 and ahead<reach and math.abs(q.off-off)<2.3 then cost=cost+(q.state=='drive' and 8 or 25)*(1.3-math.max(0,ahead)/reach) end
    end
   end
   if not score or cost<score then best,score=off,cost end
  end
  self.aim=best
 end
 local look=5+u*.32
 local x,z=world.place(p.s+look,self.aim)
 local want=(math.atan2 or math.atan)(-(z-p.z),x-p.x)
 local err=world.wrap(want-p.a)
 local m=world.HELP
 if err>.045 then m=m+world.LEFT elseif err<-.045 then m=m+world.RIGHT end
 -- Slow enough for every bend between here and where we could stop for it?
 local brake=false
 for d=0,u*u/50+6,3 do
  local _,_,_,k=scene.centre(p.s+d)
  k=math.abs(k)
  if k>0 then
   local top=math.sqrt(world.GRIP*.95/k)*self.skill
   if u>math.sqrt(top*top+2*24*d) then brake=true break end
  end
 end
 -- Boxed in behind a wreck: slow down rather than drive into it.
 for j,q in ipairs(st.cars) do
  if j~=i and world.speed(q)<u*.5 then
   local ahead=(q.s-p.s)%scene.length
   if ahead<4+u*.55 and math.abs(q.off-p.off)<2 then brake=true end
  end
 end
 return m+(brake and world.BRAKE or world.GAS)
end
return M
