-- What flies about when race cars hit things: wheels, bodywork, sparks and smoke, and the
-- tumbling wreck itself. Shared by the Grand Prix race wall and Pine 500. Just for show, so
-- each screen works out its own.
local scene=require('derby.scene')
local M={}
local pi,sin,cos,min,max,floor=math.pi,math.sin,math.cos,math.min,math.max,math.floor
M.ROLLS=8
M.MOST=34 -- pieces in the air at once
local function box(sx,sy,sz,c,top) local m={}; scene.box(m,-sx/2,-sy/2,-sz/2,sx,sy,sz,c,top); return m end
-- A car rolled over by angle r about its own length.
function M.rolled(model,r)
 local c,s=cos(r),sin(r); local out={}
 for n,t in ipairs(model) do
  local q={c=t.c,forceRender=true}
  for _,k in ipairs({'1','2','3'}) do
   local y,z=t['y'..k]-.4,t['z'..k]
   q['x'..k],q['y'..k],q['z'..k]=t['x'..k],y*c-z*s+.4,y*s+z*c
  end
  out[n]=q
 end
 return out
end
-- A tumbling wreck t tenths of a second after a big crash: how high it is, and which of the
-- ROLLS turns to draw. Over and over through the air, and down on its wheels (or not).
function M.tumble(t)
 local u=min(1,t/13)
 return max(0,math.abs(sin(u*pi*2))*2.6*(1-u)),floor(u*M.ROLLS*1.5)%M.ROLLS+1
end
function M.new()
 local self={}
 local bits,pool,frame={},{},nil
 local models={
  wheel=box(.55,.55,.3,colors.black,colors.gray),wing=box(1.3,.08,.4,colors.white),
  spark=box(.16,.16,.16,colors.yellow,colors.white),
  smoke={box(.7,.7,.7,colors.lightGray,colors.white),box(1.2,1.1,1.2,colors.lightGray,colors.white),box(1.8,1.5,1.8,colors.lightGray,colors.white)},
  dark={box(.5,.5,.5,colors.lightGray,colors.gray),box(.9,.8,.9,colors.lightGray,colors.gray),box(1.3,1.1,1.3,colors.lightGray,colors.gray)},
 }
 for i,b in ipairs(scene.bodies) do models[i]=box(.8,.1,.6,b[1]) end
 local seed=77
 local function r(a,b) seed=(seed*1103515245+12345)%2147483648; return a+(b-a)*seed/2147483648 end
 -- p: where from {x,z, y= (the road there), vx,vz= (moving, units a second)}. kind: a car's
 -- number throws a piece of its bodywork.
 local function throw(kind,p,life,speed,up)
  local base=p.y or 0
  if #bits>=M.MOST then table.remove(bits,1) end
  local a=r(0,2*pi)
  bits[#bits+1]={kind=kind,base=base,x=p.x+r(-.6,.6),y=base+.6,z=p.z+r(-.6,.6),vx=(p.vx or 0)*.6+cos(a)*speed,vz=(p.vz or 0)*.6+sin(a)*speed,
   vy=up,life=life,age=0,spin=r(-9,9),rot=a}
 end
 function self:crash(p,i)
  for _=1,3 do throw('wheel',p,5,r(3,8),r(7,13)) end
  for _=1,3 do throw(i,p,5,r(3,8),r(5,11)) end
  throw('wing',p,5,r(3,7),r(6,11))
  for _=1,3 do throw('dark',p,1.6,r(0,2),r(2,4)) end
 end
 function self:sparks(p,n) for _=1,n do throw('spark',p,.5,r(2,6),r(3,7)) end end
 -- how: 'wreck' (thick), 'spin' (tyres) or 'hurt' (a thin trail).
 function self:smoke(p,how)
  p={x=p.x,z=p.z,y=p.y}
  if how=='wreck' then throw('dark',p,1.5,.6,3) elseif how=='spin' then throw('smoke',p,.8,1,1.2) else throw('dark',p,.7,.4,2) end
 end
 function self:age(dt)
  for n=#bits,1,-1 do
   local b=bits[n]
   b.age=b.age+dt
   if b.age>b.life then table.remove(bits,n)
   else
    local smoke=b.kind=='smoke' or b.kind=='dark'
    b.x,b.y,b.z=b.x+b.vx*dt,b.y+b.vy*dt,b.z+b.vz*dt
    if not smoke then
     b.vy=b.vy-26*dt; b.rot=b.rot+b.spin*dt
     if b.y<b.base+.15 then b.y,b.vy=b.base+.15,-b.vy*.45; b.vx,b.vz,b.spin=b.vx*.6,b.vz*.6,b.spin*.5 end
    else b.vx,b.vz=b.vx*(1-min(1,3*dt)),b.vz*(1-min(1,3*dt)) end
   end
  end
 end
 -- Add everything in the air to list, as objects of Pine3D frame f.
 function self:draw(f,list)
  if f~=frame then pool,frame={},f end
  for n,b in ipairs(bits) do
   local m=models[b.kind]
   if b.kind=='smoke' or b.kind=='dark' then m=m[min(3,1+floor(b.age/b.life*3))] end
   pool[n]=pool[n] or f:newObject(m,0,0,0)
   local o=pool[n]; o:setModel(m); o:setPos(b.x,b.y,b.z); o:setRot(0,b.rot,0)
   list[#list+1]=o
  end
 end
 function self:clear() bits={} end
 function self:count() return #bits end
 return self
end
return M
