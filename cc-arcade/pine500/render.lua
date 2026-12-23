-- The 3D picture: the Grand Prix scenery and cars (derby/scene.lua) seen from your car,
-- with wrecks that tumble, parts that fly off, and smoke.
local pine=require('derby.vendor.Pine3D')
local scene=require('derby.scene')
local mesh=require('casino.mesh')
local world=require('pine500.world')
local ui=require('pine500.ui')
local tv=require('pine500.tv')
local M={}
local pi,sin,cos,min,max,floor=math.pi,math.sin,math.cos,math.min,math.max,math.floor
local function box(sx,sy,sz,c,top) local m={}; scene.box(m,-sx/2,-sy/2,-sz/2,sx,sy,sz,c,top); return m end
-- A car rolled over by angle r about its own length, for tumbling wrecks.
local function rolled(model,r)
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
-- A car drawn larger, so it can be seen from right above the whole track.
local function larger(model,k)
 local out={}
 for n,t in ipairs(model) do
  local q={c=t.c,forceRender=true}
  for _,a in ipairs({'1','2','3'}) do q['x'..a],q['y'..a],q['z'..a]=t['x'..a]*k,t['y'..a]*k,t['z'..a]*k end
  out[n]=q
 end
 return out
end
local SIGHT=230^2
local ROLLS=8
function M.new(target)
 local t=target or term.current()
 assert(t.isColor(),'Pine 500 needs an advanced colour computer or monitor')
 local restore=require('derby.palette').save(t)
 scene.applyPalette(t)
 local home=term.current()
 local api={buttons={}}
 local L,f,W,course
 local function build(n,s)
  world.use(n); course=n
  term.redirect(t)
  f=pine.newFrame(s.x,s.y,s.w,s.h); f:setBackgroundColor(colors.blue)
  term.redirect(home)
  local w=scene.world()
  W={sky=f:newObject(w.sky,0,0,0),far=f:newObject(w.far,0,0,0),ground={},road={},solid={}}
  for _,layer in ipairs({'ground','road','solid'}) do
   for _,p in ipairs(w[layer]) do W[layer][#W[layer]+1]={x=p.x,z=p.z,top=p.top,o=f:newObject(p.model,p.x,p.y,p.z)} end
  end
  W.cars={}
  for i=1,world.SEATS do W.cars[i]={f:newObject(scene.car(i,0),0,0,0),scene.car(i,0),scene.car(i,pi/2),{},tilted={}} end
  W.bits={}
 end
 -- Bits flying about: wheels, bodywork, smoke and sparks. Just for show, so each screen
 -- works out its own.
 local bits,models={},{
  wheel=box(.55,.55,.3,colors.black,colors.gray),wing=box(1.3,.08,.4,colors.white),
  spark=box(.16,.16,.16,colors.yellow,colors.white),
  smoke={box(.7,.7,.7,colors.lightGray,colors.white),box(1.2,1.1,1.2,colors.lightGray,colors.white),box(1.8,1.5,1.8,colors.lightGray,colors.white)},
  dark={box(.5,.5,.5,colors.lightGray,colors.gray),box(.9,.8,.9,colors.lightGray,colors.gray),box(1.3,1.1,1.3,colors.lightGray,colors.gray)},
 }
 for i=1,world.SEATS do models[i]=box(.8,.1,.6,scene.bodies[i][1]) end
 local rnd={rnd=77}
 local function r(a,b) return a+(b-a)*world.random(rnd) end
 local function throw(kind,p,life,speed,up)
  local base=scene.height(p.s)
  if #bits>=34 then table.remove(bits,1) end
  local a=r(0,2*pi)
  bits[#bits+1]={kind=kind,base=base,x=p.x+r(-.6,.6),y=base+.6,z=p.z+r(-.6,.6),vx=(p.vx or 0)*.6+cos(a)*speed,vz=(p.vz or 0)*.6+sin(a)*speed,
   vy=up,life=life,age=0,spin=r(-9,9),rot=a}
 end
 local heard,smokeAt
 local function effects(st,cars,dt)
  if st.tick~=heard then
   heard=st.tick
   for _,e in ipairs(st.events) do
    local p=e.i and st.cars[e.i]
    if e.k=='crash' then
     for _=1,3 do throw('wheel',p,5,r(3,8),r(7,13)) end
     for _=1,3 do throw(e.i,p,5,r(3,8),r(5,11)) end
     throw('wing',p,5,r(3,7),r(6,11))
     for _=1,3 do throw('dark',p,1.6,r(0,2),r(2,4)) end
    elseif e.k=='wall' or e.k=='hit' then for _=1,min(4,1+floor(e.p/4)) do throw('spark',p,.5,r(2,6),r(3,7)) end end
   end
   if st.tick%2==0 then
    for i,p in ipairs(cars) do
     if p.state=='wreck' then throw('dark',{x=p.x,z=p.z,s=p.s},1.5,.6,3)
     elseif p.state=='spin' and world.fast(p)>6 then throw('smoke',{x=p.x,z=p.z,s=p.s},.8,1,1.2)
     elseif p.dmg>70 then throw('dark',{x=p.x,z=p.z,s=p.s},.7,.4,2) end
    end
   end
  end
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
 local eye
 local function look(ex,ey,ez,tx,ty,tz,fov,all)
  eye=not all and {ex,ey,ez}
  f:setFoV(fov); mesh.look(f,ex,ey,ez,tx,ty,tz)
  W.sky:setPos(ex,ey,ez)
  -- Leave out scenery that is well behind the camera.
  local dx,dz=tx-ex,tz-ez; local n=math.sqrt(dx*dx+dz*dz); if n<.01 then dx,dz,n=1,0,1 end
  dx,dz=dx/n,dz/n
  local out={}
  for _,layer in ipairs({'ground','road','solid'}) do
   out[layer]={}
   for _,p in ipairs(W[layer]) do
    -- (and on a long course, what is too far off to matter)
    if (p.x-ex)*dx+(p.z-ez)*dz>-32 and (all or not scene.long or layer=='ground' or (p.x-ex)^2+(p.z-ez)^2<SIGHT)
     and not (p.top and not all and scene.behindHill(ex,ey,ez,p.x,p.top,p.z)) then out[layer][#out[layer]+1]=p.o end
   end
  end
  f:drawObjects({W.sky})
  table.insert(out.ground,1,W.far); f:drawObjects(out.ground)
  f:drawObjects(out.road)
  return out.solid
 end
 -- The whole course from above, for the lobby.
 local function overhead()
  local x0,x1,z0,z1=scene.bounds()
  local cx,cz=(x0+x1)/2,(z0+z1)/2
  -- Far enough back for the width and the depth of it, whatever the screen's shape.
  local wide=L.scene.w*2/(L.scene.h*3)
  local d=max((x1-x0)/min(wide,2.6)*2.1,(z1-z0)*(scene.long and .95*wide or 2.15))
  return look(cx,d*.8,cz+d*.62,cx,0,cz+(scene.long and 26 or 7),60,true)
 end
 local yaw,last,director
 local function driving(v)
  local st,cars=v.state,v.cars or v.state.cars
  local me=cars[v.mySeat or 1]
  local dt=max(0,min(.3,v.time-(last or v.time))); last=v.time
  effects(st,cars,dt)
  -- The camera swings after the car, but does not spin round with it.
  local want=me.state=='drive' and me.a or me.road
  if not yaw or math.abs(world.wrap(want-yaw))>2.2 and me.state=='drive' then yaw=want end
  yaw=yaw+world.wrap(want-yaw)*min(1,dt*(v.camera==2 and 14 or 8))
  local fx,fz=cos(yaw),-sin(yaw)
  local solid
  local whole
  local h=scene.height; local here=h(me.s)
  if v.watch then
   director=director or tv.new()
   local shot=director:update(st,cars,v.kinds,v.time,v.skip); v.tv=shot; whole=shot.overhead
   if whole then solid=overhead()
   else solid=look(shot.eye[1],shot.eye[2],shot.eye[3],shot.target[1],shot.target[2],shot.target[3],shot.fov) end
  elseif me.state=='wreck' or me.fin then
   -- The replay camera: from the infield side, drifting round.
   local a=me.road+pi/2+(me.t%100)*.012-.25
   local back=me.fin and 13 or 9
   solid=look(me.x+cos(a)*back,here+4.2,me.z-sin(a)*back,me.x,here+.8,me.z,62)
  elseif v.camera==2 then
   solid=look(me.x-fx*1.15,here+1.3,me.z-fz*1.15,me.x+fx*10,max(h(me.s+10),here-3)+.1,me.z+fz*10,80)
  elseif v.camera==3 then
   solid=look(me.x-fx*6,here+40,me.z-fz*6,me.x+fx*7,here,me.z+fz*7,60)
  else
   solid=look(me.x-fx*7.4,max(h(me.s-7.4),here-1.5)+3.1,me.z-fz*7.4,me.x+fx*8,h(me.s+8)+1.35,me.z+fz*8,66)
  end
  for i,p in ipairs(cars) do
   local c=W.cars[i]
   -- A fresh car blinks while the others pass through it.
   if p.shield==0 or p.shield%4<2 or i==v.mySeat then
    local road=h(p.s); local y=0
    if whole then
     c[5]=c[5] or larger(c[2],scene.long and 8 or 4); c[1]:setModel(c[5])
    elseif p.state=='wreck' then
     local k=1
     if p.big then
      -- Over and over through the air, and down on its wheels (or not).
      local u=min(1,p.t/13); y=max(0,math.abs(sin(u*pi*2))*2.6*(1-u)); k=floor(u*ROLLS*1.5)%ROLLS+1
     end
     c[4][k]=c[4][k] or rolled(scene.car(i,0,0,true),(k-1)/ROLLS*2*pi)
     c[1]:setModel(c[4][k])
    else
     -- Wheels turning, and the nose up or down with the road.
     local turn=world.fast(p)>1 and floor(v.time*12+i)%2 or 0
     local lean=floor(math.deg((h(p.s+1.5)-h(p.s-1.5))/3*cos(p.a-p.road))/3+.5)
     local key=lean*2+turn
     if lean~=0 and not c.tilted[key] then c.tilted[key]=scene.car(i,turn*pi/2,math.rad(lean*3)) end
     c[1]:setModel(c.tilted[key] or c[2+turn])
    end
    c[1]:setPos(p.x,road+y,p.z); c[1]:setRot(0,p.a,0)
    if not eye or not scene.behindHill(eye[1],eye[2],eye[3],p.x,road+y+.7,p.z) then solid[#solid+1]=c[1] end
   end
  end
  for n,b in ipairs(bits) do
   local m=models[b.kind]
   if b.kind=='smoke' or b.kind=='dark' then m=m[min(3,1+floor(b.age/b.life*3))] end
   W.bits[n]=W.bits[n] or f:newObject(m,0,0,0)
   local o=W.bits[n]; o:setModel(m); o:setPos(b.x,b.y,b.z); o:setRot(0,b.rot,0)
   solid[#solid+1]=o
  end
  return solid
 end
 function api:draw(v)
  local previous=term.redirect(t)
  local w,h=t.getSize()
  L=ui.layout(w,h,v)
  if L.scene then
   local s=L.scene; local n=v.state and L.driving and v.state.course or v.course or 1
   if not f or n~=course then build(n,s); term.redirect(t)
   elseif self.sw~=s.w or self.sh~=s.h or self.sy~=s.y then f:setSize(s.x,s.y,s.w,s.h) end
   self.sw,self.sh,self.sy=s.w,s.h,s.y
   local solid
   if L.driving then solid=driving(v) else bits,yaw,last,director={},nil,nil,nil; solid=overhead() end
   f:drawObjects(solid); f:drawBuffer()
  end
  ui.draw(t,v,L)
  self.buttons=L.buttons
  term.redirect(previous)
 end
 function api:close() pcall(restore) end
 return api
end
return M
