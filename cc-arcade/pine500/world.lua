-- Pine 500: the whole driving game, with no clock, screen or network, so a race from a
-- given seed always plays the same way. It drives on the Grand Prix's own scenery
-- (derby/scene.lua): its courses, its road and its cars.
--
-- A tick is a tenth of a second, worked out in SUB smaller steps so fast cars can't
-- jump through each other. Heading a travels along (cos a, -sin a) and grows as the car turns left; s is the distance
-- round the lap and off the distance from the middle of the road (+ is the outside).
--
-- Crashing, in the spirit of the 1989 Indianapolis 500 simulation: walls and cars are
-- solid, a scrape adds damage and costs top speed, a glancing hit spins you, and a hard
-- one wrecks the car. A wreck stays on the road for everyone else to miss (or not)
-- until it is towed; then the driver gets a fresh car where they crashed.
--
-- EASY (st.easy, the usual way to play) is for the people in the race, not the bots: the car
-- works its own gas and brakes, never leaves the driver short of road, and shrugs off
-- walls and other cars. The driver steers.
local scene=require('derby.scene')
local M={}
local sin,cos,abs,min,max,floor,pi=math.sin,math.cos,math.abs,math.min,math.max,math.floor,math.pi
M.SEATS=4
M.DT=.1; M.SUB=3
M.GAS,M.BRAKE,M.LEFT,M.RIGHT,M.HELP=1,2,4,8,16
M.TOP=48          -- top speed, road units a second
M.MPH=4.6         -- what the dashboard shows for each of those
M.ACC,M.STOP=17,34
M.GRIP=56         -- sideways pull the tyres hold
M.KERB=.7
M.EASY=.68        -- share of top speed on EASY
M.NOSE,M.R=.9,.85 -- a car is two circles, this far ahead of and behind its middle
M.COUNT=40        -- ticks of 3, 2, 1
M.TOW=35          -- ticks a wreck sits on the road
M.SHIELD=25       -- ticks a fresh car passes through the others
M.SPIN=14
M.AFTER=300       -- ticks the rest have to finish once somebody has won
M.WRECK=19        -- closing speed that wrecks a car
M.WALLWRECK=15    -- speed straight into a wall that wrecks a car
M.laps={5,10,20}
M.courses={
 {name='PINE SPEEDWAY',about='Fast oval. Flat out, if you dare.',half=5.6,apron=3.5,title='PINE 500',
  pieces={{70},{90,42},{30},{90,42},{140},{90,42},{30},{90,42},{70}}},
 {name='GRAND PRIX',about='The casino race track. Brake for the bends!',half=4.6,apron=2.4,title='PINE 500',pieces=scene.pieces},
 -- The real circuit's layout at about a third of its size, all eleven turns of it, and its
 -- hills to the same scale. Measured from OpenStreetMap (c) OpenStreetMap contributors and
 -- the AWS terrain tiles; the tightest corners are a little wider than life.
 {name='LAGUNA SECA',about='Eleven turns, and the Corkscrew over the top.',half=4.6,apron=2.4,title='PINE 500',
  pieces={{46.4},{12,90.4},{42.1},{26,90.7},{48.7},{199,14},{3},{-30,95.7},{15.1},{-93,16.1},{70.35376055},{-72,22.7},{37.7},
   {-21,115.5},{62.5},{115,22.1},{112.9},{53,14.1},{13.9},{28,101},{87.9},{-35,15.5},{3},{110,13},{3},{-76,13},{37.1},
   {109,27.9},{54.01840549},{-86,23.5},{67.6},{121,13},{57.1}},
  heights={{0,0},{70,.5},{115,2},{150,1},{185,0},{590,0},{646,1.8},{698,4.7},{750,6.1},{780,7.2},{827,12.2},{879,16.6},{915,18},
   {931,17.6},{956,13.7},{982,10.8},{1008,7.9},{1060,4},{1111,1.4},{1163,.4},{1200,0}}},
}
function M.bit(m,b) return floor((m or 0)/b)%2==1 end
-- Lay a course. Every computer in a race does this before it drives or draws.
function M.use(n)
 if M.course~=n then scene.use(M.courses[n]); M.course=n end
end
local function wrap(d) return (d+pi)%(2*pi)-pi end
M.wrap=wrap
local function random(st) st.rnd=(st.rnd*1103515245+12345)%2147483648; return st.rnd/2147483648 end
M.random=random
-- Where the road is beside (x, z), starting from a nearby distance s: s, off, the road's
-- heading and how hard it turns there.
function M.project(x,z,s)
 local cx,cz,a,k,off
 for _=1,3 do
  cx,cz,a,k=scene.centre(s)
  local tx,tz=cos(a),-sin(a)
  local d=(x-cx)*tx+(z-cz)*tz
  off=(z-cz)*tx-(x-cx)*tz
  s=s+d/max(.2,1+k*off)
 end
 return s%scene.length,off,a,k
end
-- The middle of the road at s, moved off toward the outside: x, z, heading.
function M.place(s,off)
 local x,z,a=scene.centre(s)
 return x+sin(a)*off,z+cos(a)*off,a
end
function M.limits()
 local edge=scene.half+M.KERB
 return -(edge+(scene.apron or 0))+M.R,edge+.4-M.R
end
function M.speed(p) return p.vx*cos(p.a)-p.vz*sin(p.a) end
function M.new(seed,course,laps,cars,easy)
 M.use(course)
 local st={easy=easy or nil,tick=0,phase='grid',count=M.COUNT,course=course,laps=laps,rnd=seed%2147483648,cars={},order={},events={}}
 for i=1,cars or M.SEATS do
  -- Two by two behind the line.
  local back=5+floor((i-1)/2)*7+(i-1)%2*2
  local off=(i%2==1 and -1 or 1)*scene.half*.42
  local x,z,a=M.place(-back,off)
  st.cars[i]={x=x,z=z,a=a,vx=0,vz=0,st=0,w=0,m=0,dmg=0,state='drive',t=0,shield=0,s=(-back)%scene.length,off=off,k=0,road=a,
   dist=-back,lap=1,crashes=0,place=i}
 end
 return st
end
local function event(st,e) if st then st.events[#st.events+1]=e end end
local function wreck(st,p,i,big)
 if not st or p.state=='wreck' or p.shield>0 then return end
 p.state,p.t,p.big,p.dmg='wreck',0,big and true or false,100
 p.crashes=p.crashes+1
 if abs(p.w)<3 then p.w=(random(st)<.5 and -1 or 1)*(4+random(st)*4) end
 event(st,{k='crash',i=i,big=p.big})
end
local function spin(st,p,i,way)
 if not st or p.easy or p.state~='drive' then return end
 p.state,p.t='spin',0
 p.w=(way<0 and -1 or 1)*(6+random(st)*2)
 event(st,{k='spin',i=i})
end
local function hurt(st,p,i,amount)
 if not st or p.easy or p.state=='wreck' or amount<=0 then return end
 p.dmg=min(100,p.dmg+amount)
 if p.dmg>=100 then wreck(st,p,i,false) end
end
-- Drive car p for dt seconds holding mask. st is nil when a screen is only guessing where
-- a car has got to since the last word from the host (M.glide): then nothing crashes.
function M.move(st,p,i,mask,dt)
 local fx,fz=cos(p.a),-sin(p.a)
 local u,w=p.vx*fx+p.vz*fz,p.vx*-fz+p.vz*fx -- forward, and sideways to the right
 local edge=scene.half+M.KERB
 local grass=M.onGrass(p)
 if p.state=='drive' then
  local gas,brake=M.bit(mask,M.GAS),M.bit(mask,M.BRAKE)
  if p.easy and not p.fin then gas=not brake end
  local want=(M.bit(mask,M.LEFT) and 1 or 0)-(M.bit(mask,M.RIGHT) and 1 or 0)
  local rate=(want==0 and 9 or 5)*dt
  p.st=p.st+max(-rate,min(rate,want-p.st))
  local top=M.TOP*(1-.18*p.dmg/100)*(p.pace or 1)*(p.draft and 1.07 or 1)*(grass and (p.easy and .8 or .55) or 1)*(p.easy and M.EASY or 1)
  if brake then
   if u>.5 then u=max(0,u-M.STOP*dt) elseif not gas then u=max(-8,u-10*dt) end
  elseif gas then
   if u<top then u=min(top,u+M.ACC*max(.12,1-(u/top)^2)*dt+(u<0 and 20*dt or 0)) else u=max(top,u-16*dt) end
  else u=u-min(abs(u),4*dt)*(u<0 and -1 or 1) end
  if p.easy and p.cap and u>p.cap then u=max(p.cap,u-22*dt) end
  local grip=M.GRIP*(grass and .5 or 1)
  -- How fast the wheel can turn the car: tight when slow, limited by the tyres when fast.
  local v=abs(u)
  local limit=min(2.2,v*.22,grip/max(v,1))
  local turn=p.st*limit*(u<0 and -1 or 1)
  local rel=wrap(p.a-p.road)
  if (p.easy or M.bit(mask,M.HELP)) and abs(rel)<1.3 and u>0 then
   -- Steering help: the car follows most of the bend by itself, LEFT and RIGHT lean it
   -- across the road at a gentle angle, and hands off straightens it up. A long lean still
   -- ends in the wall, and so does a bend taken faster than the tyres can hold.
   local lean=p.st*min(.6,(p.easy and 10 or 13)/max(v,1))
   -- (On EASY it follows the bend closer, and stops leaning when it runs out of road.)
   if p.easy then
    local _,hi=M.limits()
    local room=lean>0 and p.off+scene.half+1 or hi-p.off -- LEFT leans toward the inside, up to the grass
    lean=lean*max(-.5,min(1,(room-1.3)/3))
   end
   turn=p.k/max(.2,1+p.k*p.off)*u*cos(rel)*(p.easy and .92 or .82)+(lean-rel)*5
   turn=max(-limit*.97,min(limit*.97,turn))
  else turn=turn*1.18 end
  p.w=p.w-p.w*min(1,7*dt) -- a knock dies away
  local da=(turn+p.w)*dt
  p.a=p.a+da
  -- The car keeps going where it was going; the tyres pull it round to where it points.
  local c,s=cos(da),sin(da)
  u,w=u*c-w*s,u*s+w*c
  w=w-max(-grip*dt,min(grip*dt,w))
  u=u-abs(w)*.5*dt
  if abs(w)>8 then spin(st,p,i,da) end
 elseif p.state=='spin' or p.state=='wreck' then
  local slow=(p.state=='wreck' and 15 or 19)*dt
  local v=math.sqrt(u*u+w*w)
  local keep=v>0 and max(0,v-slow)/v or 0
  local da=p.w*dt
  p.a=p.a+da
  local c,s=cos(da),sin(da)
  u,w=(u*c-w*s)*keep,(u*s+w*c)*keep
  p.w=p.w*max(0,1-(p.state=='wreck' and 1 or .5)*dt)
  if v<2 then p.w=p.w*max(0,1-6*dt) end
 elseif p.state=='recover' then
  -- After a spin the driver gathers the car up and points it down the road.
  local rel=wrap(p.a-p.road)
  p.a=p.a-max(-5*dt,min(5*dt,rel))
  u,w=u*max(0,1-3*dt),w*max(0,1-6*dt)
 end
 fx,fz=cos(p.a),-sin(p.a)
 p.vx,p.vz=fx*u-fz*w,fz*u+fx*w
 p.x,p.z=p.x+p.vx*dt,p.z+p.vz*dt
 -- Walls, at the nose and at the tail.
 local lo,hi=M.limits()
 for e=1,-1,-2 do
  local ex,ez=p.x+fx*M.NOSE*e,p.z+fz*M.NOSE*e
  local s,off,a=M.project(ex,ez,p.s+M.NOSE*e)
  local over=off>hi and off-hi or off<lo and off-lo or 0
  if over~=0 then
   local nx,nz=-sin(a),-cos(a) -- toward the inside
   if over<0 then nx,nz=-nx,-nz end
   p.x,p.z=p.x+nx*abs(over),p.z+nz*abs(over)
   local vn=p.vx*nx+p.vz*nz
   if vn<0 then
    p.vx,p.vz=p.vx-1.3*vn*nx,p.vz-1.3*vn*nz
    -- Concrete drags along the side.
    local drag=min(.5,.02+.02*-vn)
    p.vx,p.vz=p.vx*(1-drag),p.vz*(1-drag)
    if st then
     if -vn>2 then event(st,{k='wall',i=i,p=-vn}) end
     if -vn>M.WALLWRECK and not p.easy then wreck(st,p,i,-vn>22)
     else
      hurt(st,p,i,(-vn-2)*2.6)
      if -vn>9 then spin(st,p,i,over*e) end
     end
    end
    -- A glancing hit turns the car along the wall.
    if p.state=='drive' then
     local rel=wrap(p.a-a)
     if abs(rel)<pi/2 then p.a=p.a-rel*.5 elseif abs(rel)>pi/2 then p.a=p.a-wrap(rel-pi)*.5 end
     fx,fz=cos(p.a),-sin(p.a)
    end
   end
  end
 end
 local was=p.s
 p.s,p.off,p.road,p.k=M.project(p.x,p.z,p.s)
 local ds=p.s-was
 if ds>scene.length/2 then ds=ds-scene.length elseif ds<-scene.length/2 then ds=ds+scene.length end
 p.dist=p.dist+ds
end
-- Two cars touching: push them apart, swap some speed, and see who comes off worst.
local function touch(st,i,j)
 local p,q=st.cars[i],st.cars[j]
 if p.shield>0 or q.shield>0 then return end
 local dx,dz=q.x-p.x,q.z-p.z
 local reach=2*(M.NOSE+M.R)
 if dx*dx+dz*dz>reach*reach then return end
 local best,bx,bz,ep,eq=2*M.R
 for a=1,-1,-2 do for b=1,-1,-2 do
  local x=q.x+cos(q.a)*M.NOSE*b-p.x-cos(p.a)*M.NOSE*a
  local z=q.z-sin(q.a)*M.NOSE*b-p.z+sin(p.a)*M.NOSE*a
  local d=math.sqrt(x*x+z*z)
  if d<best then best,bx,bz,ep,eq=d,x,z,a,b end
 end end
 if not bx then return end
 local nx,nz
 if best>.01 then nx,nz=bx/best,bz/best else nx,nz=-sin(p.a),-cos(p.a) end
 local push=(2*M.R-best)/2
 p.x,p.z,q.x,q.z=p.x-nx*push,p.z-nz*push,q.x+nx*push,q.z+nz*push
 local close=(p.vx-q.vx)*nx+(p.vz-q.vz)*nz
 if close<=0 then return end
 local imp=close*.65
 p.vx,p.vz,q.vx,q.vz=p.vx-nx*imp,p.vz-nz*imp,q.vx+nx*imp,q.vz+nz*imp
 event(st,{k='hit',i=i,j=j,p=close})
 for _,c in ipairs({{p,i,ep,-1},{q,j,eq,1}}) do
  local car=c[1]
  -- Being pushed at the nose or tail turns the car: + is a turn to the left.
  local side=(nx*-sin(car.a)+nz*-cos(car.a))*c[4]
  local kick=side*c[3]*imp*.55
  if close>M.WRECK and car.state~='wreck' and not car.easy then car.w=kick; wreck(st,car,c[2],close>28)
  else
   hurt(st,car,c[2],(close-2)*2)
   if car.state=='drive' then
    car.w=car.w+max(-4,min(4,kick))*(car.easy and .3 or 1)
    if abs(kick)>2.4 then spin(st,car,c[2],kick) end
   end
  end
 end
end
-- Race order: finishers first, then by distance.
function M.ranks(st)
 local r={}; for i=1,#st.cars do r[i]=i end
 table.sort(r,function(a,b)
  local p,q=st.cars[a],st.cars[b]
  if p.fin and q.fin then return p.fin<q.fin elseif p.fin or q.fin then return p.fin~=nil end
  if p.dist~=q.dist then return p.dist>q.dist end
  return a<b
 end)
 return r
end
-- Put a fresh car on the road where the old one stopped, on whichever side is clear.
local function tow(st,p,i)
 local best,room=0,-1
 for _,off in ipairs({0,-scene.half*.5,scene.half*.5}) do
  local x,z=M.place(p.s,off); local near=99
  for j,q in ipairs(st.cars) do if j~=i then near=min(near,math.sqrt((q.x-x)^2+(q.z-z)^2)) end end
  if near>room+.5 then best,room=off,near end
 end
 local x,z,a=M.place(p.s,best)
 p.x,p.z,p.a,p.vx,p.vz,p.w,p.st,p.off,p.road=x,z,a,0,0,0,0,best,a
 p.state,p.t,p.dmg,p.shield,p.big='drive',0,0,M.SHIELD,false
 event(st,{k='back',i=i})
end
-- How fast an EASY car may go here: slow enough for the bends it can see, and for a wreck
-- in its way.
function M.safe(st,p,i)
 local u=max(0,M.speed(p)); local cap=M.TOP
 for d=0,u*u/40+6,3 do
  local _,_,_,k=scene.centre(p.s+d)
  if abs(k)>.001 then cap=min(cap,math.sqrt(M.GRIP*.66/abs(k)+2*18*d)) end
 end
 for j,q in ipairs(st.cars) do
  local ahead=(q.s-p.s)%scene.length
  if j~=i and q.state~='drive' and ahead<5+u*.8 and abs(q.off-p.off)<2.2 then cap=min(cap,14) end
 end
 return cap
end
-- The next bend, as soon as there are seconds enough to get ready for it: 'LEFT' or 'RIGHT'.
function M.bend(p,seconds)
 local u=max(12,M.speed(p))
 for d=u*.4,u*(seconds or 2.4),3 do
  local _,_,_,k=scene.centre(p.s+d)
  if abs(k)>.015 then return k>0 and 'LEFT' or 'RIGHT' end
 end
end
-- One tick. inputs[i] is what driver i holds.
function M.step(st,inputs)
 st.tick=st.tick+1; st.events={}
 if st.phase=='over' then return end
 if st.phase=='grid' then
  st.count=st.count-1
  if st.count<=0 then st.phase='race'; event(st,{k='green'})
  else
   if st.count%10==0 then event(st,{k='count',n=st.count/10}) end
   return
  end
 end
 for i,p in ipairs(st.cars) do
  p.m=inputs[i] or 0
  p.easy=st.easy and st.humans and st.humans[i] or nil
  p.cap=p.easy and M.safe(st,p,i) or nil
  if p.fin then p.m=M.HELP end -- over the line: roll on and slow down
  p.t=p.t+1
  if p.shield>0 then p.shield=p.shield-1 end
  if p.state=='wreck' and p.t>=M.TOW then tow(st,p,i)
  elseif p.state=='spin' and (p.t>=M.SPIN or M.fast(p)<3 and p.t>=8) then p.state,p.t,p.w='recover',0,0
  elseif p.state=='recover' and (abs(wrap(p.a-p.road))<.15 or p.t>12) then p.state,p.t='drive',0 end
  -- Slipstream: tucked in behind another car there is less wind.
  p.draft=false
  local u=M.speed(p)
  if u>20 then
   for j,q in ipairs(st.cars) do
    if j~=i and q.state=='drive' and not p.draft then
     local dx,dz=q.x-p.x,q.z-p.z
     local ahead,side=dx*cos(p.a)-dz*sin(p.a),abs(dx*sin(p.a)+dz*cos(p.a))
     p.draft=ahead>2 and ahead<14 and side<1.4
    end
   end
  end
 end
 local dt=M.DT/M.SUB
 for _=1,M.SUB do
  for i,p in ipairs(st.cars) do M.move(st,p,i,p.m,dt) end
  for i=1,#st.cars-1 do for j=i+1,#st.cars do touch(st,i,j) end end
 end
 for i,p in ipairs(st.cars) do
  local lap=max(1,floor(p.dist/scene.length)+1)
  if lap>p.lap then
   p.lap=lap
   if lap>st.laps and not p.fin then
    st.order[#st.order+1]=i; p.fin=#st.order; p.time=st.tick
    st.ends=st.ends or st.tick+M.AFTER
    event(st,{k='finish',i=i,place=p.fin})
   elseif not p.fin then event(st,{k='lap',i=i,n=lap}) end
  end
 end
 for k,i in ipairs(M.ranks(st)) do st.cars[i].place=k end
 local done=true
 for i,p in ipairs(st.cars) do if not p.fin and (not st.humans or st.humans[i]) then done=false end end
 if #st.order==0 then done=false end
 -- A moment to watch the winner cross before the results come up.
 if done then st.ends=min(st.ends,st.lastHome or st.tick+40); st.lastHome=st.ends end
 if st.ends and st.tick>=st.ends then st.phase='over'; event(st,{k='over'}) end
end
function M.onGrass(p) return p.off<-(scene.half+M.KERB) end
function M.fast(p) return math.sqrt(p.vx*p.vx+p.vz*p.vz) end
-- Where every car has got to dt seconds after this state, for smooth pictures between
-- ticks: each keeps doing what it was doing, and seat me does what its driver holds now.
function M.glide(st,me,mask,dt)
 local out={}
 for i,p in ipairs(st.cars) do
  local q={}; for k,v in pairs(p) do q[k]=v end
  if q.easy and i==me then q.cap=M.safe(st,q,i) end
  if st.phase=='race' and dt>0 then M.move(nil,q,i,i==me and not p.fin and mask or p.m,dt) end
  out[i]=q
 end
 return out
end
-- The nearest trouble on the road ahead of car i (a wreck or a spinning car): how far,
-- which side of us it is on ('LEFT', 'RIGHT' or 'AHEAD'), and which car.
function M.hazard(st,i,reach)
 local p=st.cars[i]; local best,side,who
 for j,q in ipairs(st.cars) do
  if j~=i and (q.state=='wreck' or q.state=='spin') then
   local d=(q.s-p.s)%scene.length
   if d>3 and d<(reach or 110) and (not best or d<best) then
    best,who=d,j
    local o=q.off-p.off
    side=o>1.5 and 'RIGHT' or o<-1.5 and 'LEFT' or 'AHEAD'
   end
  end
 end
 return best,side,who
end
-- The spotter: is there a car right beside us? Returns left, right.
function M.beside(cars,i)
 local p=cars[i]; local l,r=false,false
 for j,q in ipairs(cars) do
  if j~=i then
   local dx,dz=q.x-p.x,q.z-p.z
   local ahead,right=dx*cos(p.a)-dz*sin(p.a),dx*sin(p.a)+dz*cos(p.a)
   if abs(ahead)<4.5 and abs(right)<5 then if right<0 then l=true else r=true end end
  end
 end
 return l,r
end
-- Snapshots for the network: short lists of rounded numbers.
local STATES={'drive','spin','wreck','recover'}
local CODE={}; for k,v in ipairs(STATES) do CODE[v]=k end
local function r3(v) return floor(v*1000+.5)/1000 end
function M.snapshot(st)
 local c={}
 local easy=st.easy and ''
 for i,p in ipairs(st.cars) do
  if easy then easy=easy..(st.humans and st.humans[i] and 'y' or 'n') end
  c[i]={r3(p.x),r3(p.z),r3(wrap(p.a)),r3(p.vx),r3(p.vz),r3(p.st),r3(p.w),p.m,floor(p.dmg+.5),CODE[p.state],p.t,p.shield,
   r3(p.dist),p.lap,p.crashes,p.place,p.fin or 0,(p.big and 1 or 0)+(p.draft and 2 or 0),r3(p.pace or 1)}
 end
 return {i=st.tick,ph=st.phase,n=st.count,co=st.course,l=st.laps,c=c,e=st.events,o=st.order,z=easy or nil}
end
function M.fromSnapshot(s)
 M.use(s.co)
 local st={easy=s.z and true or nil,tick=s.i,phase=s.ph,count=s.n,course=s.co,laps=s.l,events=s.e or {},order=s.o or {},cars={}}
 for i,v in ipairs(s.c) do
  local p={x=v[1],z=v[2],a=v[3],vx=v[4],vz=v[5],st=v[6],w=v[7],m=v[8],dmg=v[9],state=STATES[v[10]] or 'drive',t=v[11],shield=v[12],
   dist=v[13],lap=v[14],crashes=v[15],place=v[16],fin=v[17]>0 and v[17] or nil,big=v[18]%2==1,draft=v[18]>=2,pace=v[19],easy=s.z and s.z:sub(i,i)=='y' or nil}
  p.s,p.off,p.road,p.k=M.project(p.x,p.z,p.dist%scene.length)
  st.cars[i]=p
 end
 return st
end
return M
