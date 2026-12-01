-- Pine Wallpapers: looping 3D scenes for a big back-wall monitor, drawn with Pine3D.
--
-- This file only builds models and moves them; it makes no CC:Tweaked calls, so tests
-- can run it anywhere. wallpaper.lua draws it.
--
-- Each scene is a table:
--   id, name        short id for the command line, and the title shown on switching
--   palette         colour name -> 0xRRGGBB, applied to the monitor while it plays
--   build(C,v)      returns a state whose .objects is a list of
--                   {model=, x=, y=, z=, rx=, ry=, rz=, hidden=}
--                   v (optional) is a random variant: v.seed shuffles where things sit
--   step(state,t,fx) moves the objects for time t (seconds) and returns eye, target.
--                   fx.beat is the music beat (see disco.lua): pulse, n, phase, big
--
-- Everything is big, bold and high contrast: solid shapes with glowing edges on black.
-- Nothing depends on fine detail. Every scene loops forever without a visible seam.
local M={}

---------------------------------------------------------------- model helpers
local function sub(a,b) return {a[1]-b[1],a[2]-b[2],a[3]-b[3]} end
local function cross(a,b) return {a[2]*b[3]-a[3]*b[2],a[3]*b[1]-a[1]*b[3],a[1]*b[2]-a[2]*b[1]} end
local function dot(a,b) return a[1]*b[1]+a[2]*b[2]+a[3]*b[3] end
-- One triangle. With `facing` it is one-sided (turned to face that way); without, it
-- shows from both sides.
local function tri(m,a,b,c,color,facing,edge)
 if facing and dot(cross(sub(b,a),sub(c,a)),facing)<0 then b,c=c,b end
 m[#m+1]={x1=a[1],y1=a[2],z1=a[3],x2=b[1],y2=b[2],z2=b[3],x3=c[1],y3=c[2],z3=c[3],c=color,forceRender=not facing,outlineColor=edge}
end
local function quad(m,a,b,c,d,color,facing,edge) tri(m,a,b,c,color,facing,edge); tri(m,a,c,d,color,facing,edge) end
-- A glowing line: a flat triangle that only draws its outline.
local function line(m,a,b,color)
 m[#m+1]={x1=a[1],y1=a[2],z1=a[3],x2=b[1],y2=b[2],z2=b[3],x3=b[1],y3=b[2],z3=b[3],c=color,forceRender=true,outlineColor=color}
end
-- Box from (x,y,z) to (x+sx,y+sy,z+sz).
local function box(m,x,y,z,sx,sy,sz,c,top,side,edge)
 local x2,y2,z2=x+sx,y+sy,z+sz
 quad(m,{x,y,z},{x,y2,z},{x,y2,z2},{x,y,z2},side or c,{-1,0,0},edge)
 quad(m,{x2,y,z},{x2,y2,z},{x2,y2,z2},{x2,y,z2},side or c,{1,0,0},edge)
 quad(m,{x,y2,z},{x2,y2,z},{x2,y2,z2},{x,y2,z2},top or c,{0,1,0},edge)
 quad(m,{x,y,z},{x2,y,z},{x2,y,z2},{x,y,z2},c,{0,-1,0},edge)
 quad(m,{x,y,z},{x2,y,z},{x2,y2,z},{x,y2,z},c,{0,0,-1},edge)
 quad(m,{x,y,z2},{x2,y,z2},{x2,y2,z2},{x,y2,z2},c,{0,0,1},edge)
end
-- A flat disc (polygon with n sides) in the y-z plane, seen from both sides.
local function disc(m,r,n,color,edge,x)
 x=x or 0
 for i=0,n-1 do
  local a,b=2*math.pi*i/n,2*math.pi*(i+1)/n
  tri(m,{x,0,0},{x,math.sin(a)*r,math.cos(a)*r},{x,math.sin(b)*r,math.cos(b)*r},color,nil,edge)
 end
end
-- A coin or casino chip: an n-sided cylinder lying in the y-z plane, thickness along x.
-- `stripe` colours every other side band, like the edge spots on a chip.
local function coin(m,r,thick,n,face,side,stripe,edge)
 local h=thick/2
 for i=0,n-1 do
  local a,b=2*math.pi*i/n,2*math.pi*(i+1)/n
  local p,q={math.sin(a)*r,math.cos(a)*r},{math.sin(b)*r,math.cos(b)*r}
  tri(m,{-h,0,0},{-h,p[1],p[2]},{-h,q[1],q[2]},face,{-1,0,0},edge)
  tri(m,{h,0,0},{h,p[1],p[2]},{h,q[1],q[2]},face,{1,0,0},edge)
  quad(m,{-h,p[1],p[2]},{h,p[1],p[2]},{h,q[1],q[2]},{-h,q[1],q[2]},(stripe and i%2==0) and stripe or side,{0,(p[1]+q[1])/2,(p[2]+q[2])/2})
 end
end
M.tri,M.quad,M.line,M.box,M.disc,M.coin=tri,quad,line,box,disc,coin

-- A steady pseudo-random sequence: the same seed always builds the same scene.
function M.rng(seed)
 local s=seed
 return function(lo,hi)
  s=(s*1103515245+12345)%2147483648
  local u=s/2147483648
  if lo then return lo+u*(hi-lo) end
  return u
 end
end
-- v wrapped into [lo, lo+len).
function M.wrap(v,lo,len) return lo+(v-lo)%len end
local function obj(state,model,x,y,z)
 local o={model=model,x=x or 0,y=y or 0,z=z or 0,rx=0,ry=0,rz=0}
 state.objects[#state.objects+1]=o
 return o
end
-- A floor of glowing grid lines from x=0 to x=len, z from -half to half. Two copies
-- slide toward the camera so the floor seems to rush past forever.
local function gridFloor(state,len,half,step,color,y)
 local m={}
 for z=-half,half,step do line(m,{0,y,z},{len,y,z},color) end
 for x=0,len,step do line(m,{x,y,-half},{x,y,half},color) end
 return {obj(state,m,0,0,0),obj(state,m,len,0,0)},len
end
local function slide(pair,len,offset)
 pair[1].x=-(offset%len); pair[2].x=pair[1].x+len
end

M.list={}
local function add(scene) M.list[#M.list+1]=scene; M[scene.id]=scene end

---------------------------------------------------------------- 1. sunset drive
-- Synthwave: a striped sunset over neon mountains, and a pink grid road racing at you.
add{id='sunset',name='SUNSET DRIVE',
 palette={black=0x0D0019,purple=0x3B0A6B,magenta=0xFF2BD6,pink=0xFF5FA2,orange=0xFF8A1E,yellow=0xFFE940,cyan=0x23F2FF,red=0xFF2E4E,white=0xFFFFFF},
 build=function(C,v)
  local s={objects={}}
  s.floor,s.len=gridFloor(s,45,30,3,C.magenta,0)
  -- The road: cyan edges and a dashed yellow middle line, also sliding.
  local road={}
  line(road,{0,.01,-2.2},{60,.01,-2.2},C.cyan); line(road,{0,.01,2.2},{60,.01,2.2},C.cyan)
  for x=0,57,3 do quad(road,{x,.02,-.18},{x+1.6,.02,-.18},{x+1.6,.02,.18},{x,.02,.18},C.yellow,{0,1,0}) end
  s.road={obj(s,road,0,0,0),obj(s,road,60,0,0)}
  -- The sun: a big disc cut into bands, yellow at the top to hot pink at the bottom,
  -- with black gaps that widen towards the horizon.
  local sun={}; local r=16; local bands=12
  local cols={C.yellow,C.yellow,C.yellow,C.orange,C.orange,C.orange,C.pink,C.pink,C.magenta,C.magenta,C.magenta,C.magenta}
  for i=0,bands-1 do
   local y0=r-(i+1)*2*r/bands; local y1=r-i*2*r/bands
   local gap=i>=5 and (i-4)*.5 or 0
   y0=y0+gap
   if y1>y0 then
    local w0,w1=math.sqrt(math.max(0,r*r-y0*y0)),math.sqrt(math.max(0,r*r-y1*y1))
    quad(sun,{0,y0,-w0},{0,y0,w0},{0,y1,w1},{0,y1,-w1},cols[i+1])
   end
  end
  s.sun=obj(s,sun,95,8,0)
  -- Mountains: dark purple peaks traced in pink, with a valley in the middle for the sun.
  local mt={}; local rand=M.rng(v and v.seed or 7)
  local function range(x,z0,z1,lo,hi,fill,edge)
   local z=z0
   while z<z1 do
    local w=rand(5,9)
    local mid=math.abs(z+w/2)
    local h=rand(lo,hi)*(mid<14 and .35 or 1)
    tri(mt,{x,0,z},{x,h,z+w/2+rand(-1,1)},{x,0,z+w},fill,{-1,0,0},edge)
    z=z+w*.7
   end
  end
  range(78,-90,90,6,16,C.purple,C.pink)
  range(70,-80,80,4,10,C.black,C.cyan)
  s.mountains=obj(s,mt,0,0,0)
  -- Stars.
  local stars={}
  for _=1,40 do
   local y,z=rand(14,40),rand(-70,70)
   local k=rand(.25,.5)
   quad(stars,{0,y-k,z-k},{0,y-k,z+k},{0,y+k,z+k},{0,y+k,z-k},C.white)
  end
  s.stars=obj(s,stars,110,0,0)
  return s
 end,
 step=function(s,t)
  slide(s.floor,s.len,t*9); slide(s.road,60,t*9)
  local sway=math.sin(t*.25)*1.1
  return {0,1.7+math.sin(t*.4)*.15,sway},{20,3.2,sway*.4}
 end}

---------------------------------------------------------------- 2. neon city
-- Hackers-style cyberspace city: fly down an avenue of black towers traced in neon,
-- with light trails streaking past.
add{id='city',name='NEON CITY',
 palette={black=0x000006,blue=0x1D4BFF,cyan=0x00FFFF,magenta=0xFF1FE6,lime=0x5CFF2E,yellow=0xFFEE00,orange=0xFF8A00,red=0xFF2A2A,white=0xFFFFFF,gray=0x14142A},
 build=function(C,v)
  local s={objects={},towers={},trails={}}
  s.floor,s.len=gridFloor(s,64,40,4,C.blue,0)
  local neon={C.cyan,C.magenta,C.lime,C.yellow,C.orange,C.cyan,C.magenta}
  local rand=M.rng(v and v.seed or 21)
  s.L=72
  for side=-1,1,2 do
   for k=0,11 do
    local h=rand(4,16); local w=rand(2.2,3.6); local c=neon[math.floor(rand(1,#neon+.99))]
    local m={}
    box(m,-w/2,0,-w/2,w,h,w,C.black,c,C.black,c)
    -- Bands of light up the street-facing side, so each tower still reads as a building.
    -- (Solid strips standing out from the wall, so they never flicker into it.)
    for y=1.5,h-1,2.2 do
     box(m,-w/2+.3,y,side>0 and -w/2-.2 or w/2,w-.6,.7,.2,c)
    end
    local z=side*(7.5+rand(0,4))
    s.towers[#s.towers+1]={o=obj(s,m,0,0,z),x0=k*6+rand(0,2)}
   end
  end
  -- Light trails: long glowing bars zooming along the avenue at different heights.
  local tc={C.white,C.red,C.cyan,C.yellow,C.magenta,C.white}
  for i=1,6 do
   local m={}
   box(m,-1.6,-.12,-.12,3.2,.24,.24,tc[i])
   s.trails[i]={o=obj(s,m,0,rand(2,9),rand(-3.5,3.5)),x0=rand(0,s.L),speed=(i%2==0) and -26 or 30}
  end
  return s
 end,
 step=function(s,t)
  local go=t*7
  slide(s.floor,s.len,go)
  for _,tw in ipairs(s.towers) do tw.o.x=M.wrap(tw.x0-go,-8,s.L) end
  for _,tr in ipairs(s.trails) do tr.o.x=M.wrap(tr.x0+tr.speed*t-go,-10,s.L+10) end
  local h=5.5+math.sin(t*.3)*2
  local sway=math.sin(t*.21)*1.6
  return {0,h,sway},{14,h+1.5+math.sin(t*.17)*2,-sway*.5}
 end}

---------------------------------------------------------------- 3. high roller
-- Giant red dice tumbling over a green felt table, with cards and casino chips
-- circling them.
local function die(C)
 local m={}; local r=1.2
 box(m,-r,-r,-r,2*r,2*r,2*r,C.red,C.red,C.red,C.white)
 local pip=.25; local o=.6
 local spots={
  [1]={{0,0}},[2]={{-o,-o},{o,o}},[3]={{-o,-o},{0,0},{o,o}},
  [4]={{-o,-o},{-o,o},{o,-o},{o,o}},[5]={{-o,-o},{-o,o},{0,0},{o,-o},{o,o}},
  [6]={{-o,-o},{-o,0},{-o,o},{o,-o},{o,0},{o,o}},
 }
 -- Faces: +x 1, -x 6, +y 2, -y 5, +z 3, -z 4 (opposite faces add to 7).
 local faces={{1,{1,0,0}},{6,{-1,0,0}},{2,{0,1,0}},{5,{0,-1,0}},{3,{0,0,1}},{4,{0,0,-1}}}
 local e=r+.05
 for _,f in ipairs(faces) do
  local n=f[2]
  for _,p in ipairs(spots[f[1]]) do
   local a,b=p[1],p[2]
   local function at(u,v)
    if n[1]~=0 then return {n[1]*e,u,v} elseif n[2]~=0 then return {u,n[2]*e,v} else return {u,v,n[3]*e} end
   end
   quad(m,at(a-pip,b-pip),at(a+pip,b-pip),at(a+pip,b+pip),at(a-pip,b+pip),C.white,n)
  end
 end
 return m
end
local function card(C,suitColor)
 local m={}
 -- A white card with a big diamond on both sides.
 quad(m,{0,-1.4,-1},{0,-1.4,1},{0,1.4,1},{0,1.4,-1},C.white)
 for _,x in ipairs({-.08,.08}) do
  quad(m,{x,0,-.7},{x,-1,0},{x,0,.7},{x,1,0},suitColor)
 end
 return m
end
add{id='dice',name='HIGH ROLLER',
 palette={black=0x020602,green=0x0E7A35,red=0xE3132B,white=0xFFFFFF,yellow=0xFFC51F,blue=0x2457FF,purple=0x9B2CFF,orange=0xFF7A00,gray=0x1C1C1C},
 build=function(C,v)
  local s={objects={},cards={},chips={}}
  -- The felt: a green octagon with a gold rail.
  local felt={}
  for i=0,7 do
   local a,b=2*math.pi*i/8,2*math.pi*(i+1)/8
   tri(felt,{0,0,0},{math.cos(a)*14,0,math.sin(a)*14},{math.cos(b)*14,0,math.sin(b)*14},C.green,{0,1,0})
   quad(felt,{math.cos(a)*14,0,math.sin(a)*14},{math.cos(b)*14,0,math.sin(b)*14},{math.cos(b)*15.5,.6,math.sin(b)*15.5},{math.cos(a)*15.5,.6,math.sin(a)*15.5},C.yellow,{0,1,0})
  end
  obj(s,felt,0,-4,0)
  s.d1=obj(s,die(C),0,0,-1.8); s.d2=obj(s,die(C),0,0,1.8)
  local suits={C.red,C.black,C.red,C.black}
  for i=1,4 do s.cards[i]=obj(s,card(C,suits[i]),0,0,0) end
  local chipCols={C.blue,C.purple,C.orange,C.red,C.blue,C.purple}
  for i=1,6 do
   local m={}; coin(m,.8,.25,10,chipCols[i],chipCols[i],C.white)
   s.chips[i]=obj(s,m,0,0,0)
  end
  return s
 end,
 step=function(s,t)
  s.d1.rx,s.d1.ry,s.d1.rz=t*.9,t*.6,t*.35; s.d1.y=math.sin(t*.8)*.6
  s.d2.rx,s.d2.ry,s.d2.rz=-t*.5,t*.8,-t*.7; s.d2.y=math.sin(t*.8+2)*.6
  for i,c in ipairs(s.cards) do
   local a=t*.45+i*math.pi/2
   c.x,c.z,c.y=math.cos(a)*5.2,math.sin(a)*5.2,math.sin(t*.6+i)*1.2+.5
   c.ry=-a+t*1.2
  end
  for i,c in ipairs(s.chips) do
   local a=-t*.3+i*math.pi/3
   c.x,c.z=math.cos(a)*8,math.sin(a)*8
   c.y=M.wrap(6-t*1.6-i*1.5,-3.5,10)
   c.rz,c.ry=t*2+i,t*1.3+i
  end
  local a=t*.12
  return {math.cos(a)*11,3.2+math.sin(t*.2),math.sin(a)*11},{0,.2,0}
 end}

---------------------------------------------------------------- 4. data tunnel
-- Fly through a twisting tunnel of neon rings, data blocks rushing past.
local function ring(C,color,r,inner,n)
 local m={}
 for i=0,n-1 do
  local a,b=2*math.pi*i/n,2*math.pi*(i+1)/n
  local ca,sa,cb,sb=math.cos(a),math.sin(a),math.cos(b),math.sin(b)
  quad(m,{0,sa*inner,ca*inner},{0,sa*r,ca*r},{0,sb*r,cb*r},{0,sb*inner,cb*inner},color)
 end
 return m
end
add{id='tunnel',name='DATA TUNNEL',
 palette={black=0x000000,cyan=0x00F6FF,magenta=0xFF00D4,lime=0x7CFF00,yellow=0xFFF200,orange=0xFF7B00,white=0xFFFFFF,blue=0x2A3BFF},
 build=function(C,v)
  local s={objects={},rings={},blocks={}}
  local cols={C.cyan,C.magenta,C.lime,C.yellow,C.orange,C.blue}
  s.gap=4; s.count=16; s.L=s.gap*s.count
  for i=1,s.count do
   local n=(i%2==0) and 4 or 8
   s.rings[i]=obj(s,ring(C,cols[(i-1)%#cols+1],4,3.2,n),0,0,0)
  end
  local rand=M.rng(v and v.seed or 3)
  for i=1,8 do
   local m={}; box(m,-.35,-.35,-.35,.7,.7,.7,C.black,C.white,C.black,C.white)
   s.blocks[i]={o=obj(s,m,0,0,0),x0=rand(0,s.L),y=rand(-2,2),z=rand(-2,2)}
  end
  return s
 end,
 step=function(s,t)
  local go=t*10
  local function curve(w) return math.sin(w*.045)*3,math.sin(w*.031+1)*3.5 end
  for i,r in ipairs(s.rings) do
   local x=M.wrap(i*s.gap-go,-2,s.L)
   local y,z=curve(x+go)
   r.x,r.y,r.z=x,y,z
   r.rx=(x+go)*.03
  end
  for _,b in ipairs(s.blocks) do
   local x=M.wrap(b.x0-go*1.8,-2,s.L)
   local y,z=curve(x+go)
   b.o.x,b.o.y,b.o.z=x,y+b.y,z+b.z
   b.o.rx,b.o.ry=t*2,t*1.5
  end
  local ey,ez=curve(go)
  local ty,tz=curve(go+8)
  return {0,ey,ez},{8,ty,tz}
 end}

---------------------------------------------------------------- 5. lucky sevens
-- Jackpot: three giant red 7s spinning in front of a turning purple sunburst, gold coins
-- floating up.
local function seven(C)
 local m={}; local h=.35
 -- The outline of a 7 in the z-y plane (z to the right, y up), as two shapes.
 local shapes={
  {{-1.6,2.2},{1.6,2.2},{1.6,1.2},{-1.6,1.2}},          -- top bar
  {{.45,1.2},{1.6,1.2},{-.15,-2.2},{-1.3,-2.2}},        -- the slanted stroke
 }
 for _,p in ipairs(shapes) do
  local a,b,c,d=p[1],p[2],p[3],p[4]
  for _,x in ipairs({-h,h}) do
   quad(m,{x,a[2],a[1]},{x,b[2],b[1]},{x,c[2],c[1]},{x,d[2],d[1]},C.red,{x<0 and -1 or 1,0,0},C.yellow)
  end
  for i=1,4 do
   local u,v=p[i],p[i%4+1]
   quad(m,{-h,u[2],u[1]},{h,u[2],u[1]},{h,v[2],v[1]},{-h,v[2],v[1]},C.orange,nil,C.yellow)
  end
 end
 return m
end
add{id='sevens',name='LUCKY SEVENS',
 palette={black=0x0A0000,red=0xFF1430,orange=0xB8000F,yellow=0xFFD21F,brown=0xFF9A00,white=0xFFFFFF,purple=0x2A0050,magenta=0x6A0095},
 build=function(C,v)
  local s={objects={},sevens={},coins={}}
  local burst={}; local n=16
  for i=0,n-1 do
   local a,b=2*math.pi*i/n,2*math.pi*(i+1)/n
   tri(burst,{0,0,0},{0,math.sin(a)*30,math.cos(a)*30},{0,math.sin(b)*30,math.cos(b)*30},i%2==0 and C.purple or C.magenta)
  end
  s.burst=obj(s,burst,18,0,0)
  for i=1,3 do s.sevens[i]=obj(s,seven(C),0,0,(i-2)*4.4) end
  local rand=M.rng(v and v.seed or 77)
  for i=1,10 do
   local m={}; coin(m,.55,.18,8,C.yellow,C.brown,nil)
   s.coins[i]={o=obj(s,m,0,0,0),x=rand(3,10),z=rand(-11,11),y0=rand(0,14),speed=rand(1.2,2.2)}
  end
  return s
 end,
 step=function(s,t)
  s.burst.rx=t*.15
  for i,o in ipairs(s.sevens) do
   -- Spin like reels landing: a fast turn, then a rest facing you.
   local cycle=(t*.5+i*.18)%4
   local u=math.min(1,cycle)
   o.ry=(u*u*(3-2*u))*2*math.pi
   o.y=math.sin(t*1.2+i)*.3
  end
  for _,c in ipairs(s.coins) do
   c.o.x,c.o.z=c.x,c.z
   c.o.y=M.wrap(c.y0+t*c.speed,-7,16)
   c.o.ry=t*2+c.z
  end
  return {-14,.6+math.sin(t*.3)*.6,math.sin(t*.2)*1.5},{4,.3,0}
 end}

---------------------------------------------------------------- 6. warp speed
-- Hyperspace: streaks of starlight rushing past, with big neon hoops flying through.
add{id='warp',name='WARP SPEED',
 palette={black=0x00000A,white=0xFFFFFF,lightBlue=0x8FD8FF,cyan=0x00E5FF,magenta=0xFF3DF2,blue=0x3050FF,purple=0x7A2CFF},
 build=function(C,v)
  local s={objects={},hoops={}}
  local m={}; local rand=M.rng(v and v.seed or 5)
  s.L=80
  local cols={C.white,C.white,C.lightBlue,C.cyan,C.white,C.magenta}
  for i=1,90 do
   local a=rand(0,2*math.pi); local r=rand(2.5,16)
   local x=rand(0,s.L); local len=rand(3,8)
   local y,z=math.sin(a)*r,math.cos(a)*r
   local k=.07+r*.012
   -- A thin bar pointing along the flight.
   quad(m,{x,y-k,z},{x+len,y-k,z},{x+len,y+k,z},{x,y+k,z},cols[(i%#cols)+1])
   quad(m,{x,y,z-k},{x+len,y,z-k},{x+len,y,z+k},{x,y,z+k},cols[(i%#cols)+1])
  end
  s.stars={obj(s,m,0,0,0),obj(s,m,s.L,0,0)}
  local hc={C.magenta,C.cyan,C.purple}
  for i=1,3 do s.hoops[i]=obj(s,ring(C,hc[i],7,6.2,12),0,0,0) end
  return s
 end,
 step=function(s,t)
  slide(s.stars,s.L,t*40)
  for i,h in ipairs(s.hoops) do
   h.x=M.wrap(i*s.L/3-t*24,-4,s.L)
   h.rx=t*.4+i
  end
  local roll=math.sin(t*.15)*1
  return {0,0,0},{10,math.sin(t*.23)*1.2,roll}
 end}

---------------------------------------------------------------- 7. disco ball
-- A giant mirror ball spinning over a lit dance floor, beams of coloured light sweeping
-- out of it. Beams and floor tiles take turns on the beat.
local function sphere(r,lat,lon,cols,edge)
 local m={}
 local function p(a,b) return {math.cos(a)*math.cos(b)*r,math.sin(a)*r,math.cos(a)*math.sin(b)*r} end
 for i=0,lat-1 do
  local a0,a1=math.pi*i/lat-math.pi/2,math.pi*(i+1)/lat-math.pi/2
  for j=0,lon-1 do
   local b0,b1=2*math.pi*j/lon,2*math.pi*(j+1)/lon
   local am,bm=(a0+a1)/2,(b0+b1)/2
   local n={math.cos(am)*math.cos(bm),math.sin(am),math.cos(am)*math.sin(bm)}
   local c=cols[(i+j)%#cols+1]
   if i==0 then tri(m,p(a0,b0),p(a1,b0),p(a1,b1),c,n,edge)
   elseif i==lat-1 then tri(m,p(a0,b0),p(a1,b0),p(a0,b1),c,n,edge)
   else quad(m,p(a0,b0),p(a1,b0),p(a1,b1),p(a0,b1),c,n,edge) end
  end
 end
 return m
end
add{id='discoball',name='DISCO BALL',
 palette={black=0x000000,white=0xFFFFFF,lightGray=0xB4C3DC,lightBlue=0x8EE6FF,magenta=0xFF1FD2,cyan=0x00EEFF,yellow=0xFFE81F,lime=0x6BFF1F,purple=0x8A2BFF,gray=0x2A2A40},
 build=function(C,v)
  local s={objects={},beams={},tiles={}}
  local rand=M.rng(v and v.seed or 11)
  s.ball=obj(s,sphere(3.2,8,14,{C.white,C.lightGray,C.lightBlue},C.gray),0,4,0)
  local chain={}; line(chain,{0,7.2,0},{0,30,0},C.lightGray); obj(s,chain,0,0,0)
  -- Three groups of light beams fanning out of the ball, mostly downwards.
  local bc={C.magenta,C.cyan,C.yellow}
  for g=1,3 do
   local m={}
   for _=1,6 do
    local a=rand(0,2*math.pi); local el=rand(-1.05,.25)
    local d={math.cos(el)*math.cos(a),math.sin(el),math.cos(el)*math.sin(a)}
    local L=28; local w=1.3
    local sx,sz=-math.sin(a)*w,math.cos(a)*w
    tri(m,{0,0,0},{d[1]*L+sx,d[2]*L,d[3]*L+sz},{d[1]*L-sx,d[2]*L,d[3]*L-sz},bc[g])
   end
   s.beams[g]=obj(s,m,0,4,0)
  end
  -- The dance floor: 9 x 9 big tiles in four colours, in diagonal stripes.
  local tc={C.magenta,C.cyan,C.yellow,C.lime}
  local groups={{},{},{},{}}
  for ix=-4,4 do for iz=-4,4 do
   local g=(ix+iz)%4+1
   local x,z=ix*3.3,iz*3.3
   quad(groups[g],{x-1.5,0,z-1.5},{x+1.5,0,z-1.5},{x+1.5,0,z+1.5},{x-1.5,0,z+1.5},tc[g],{0,1,0})
  end end
  for g=1,4 do s.tiles[g]=obj(s,groups[g],0,-6,0) end
  s.spin=(v and rand(.45,.8)) or .6
  return s
 end,
 step=function(s,t,fx)
  local beat=fx and fx.beat or {n=math.floor(t*2),pulse=0}
  s.ball.ry=t*s.spin
  for g,b in ipairs(s.beams) do
   b.ry=t*s.spin; b.hidden=(beat.n%3==g-1)
  end
  -- One stripe of tiles rests on each beat, so the light seems to run across the floor.
  for g,tl in ipairs(s.tiles) do tl.hidden=(beat.n%4==g-1) end
  local a=t*.14
  return {math.cos(a)*17,-1+math.sin(t*.21)*1.2,math.sin(a)*17},{0,2.2,0}
 end}

---------------------------------------------------------------- 8. bass drop
-- A giant 3D graphic equaliser: columns of blocks jumping to the beat, bass on the
-- left, white caps falling back down.
add{id='eq',name='BASS DROP',
 palette={black=0x000000,lime=0x39FF3A,yellow=0xFFE61F,red=0xFF1F3A,white=0xFFFFFF,magenta=0xC21FFF,blue=0x1F3BFF,cyan=0x00F0FF},
 build=function(C,v)
  local s={objects={},cols={},caps={}}
  local rand=M.rng(v and v.seed or 9)
  s.rows=8; s.n=12
  local models={}
  local function block(c) local m={}; box(m,-.85,0,-.85,1.7,.78,1.7,c); return m end
  local lime,yel,red=block(C.lime),block(C.yellow),block(C.red)
  local cap={}; box(cap,-.85,0,-.85,1.7,.25,1.7,C.white)
  for i=1,s.n do
   local z=(i-(s.n+1)/2)*2.1
   s.cols[i]={}
   for j=1,s.rows do
    local m=j<=4 and lime or (j<=6 and yel or red)
    s.cols[i][j]=obj(s,m,0,(j-1)*.95,z)
   end
   s.caps[i]=obj(s,cap,0,0,z)
   s.cols[i].f=rand(1.2,3.4); s.cols[i].p=rand(0,6.3); s.cols[i].g=rand(.5,1.6)
  end
  -- A purple grid floor and a blue back wall of lines.
  local fl={}
  for z=-16,16,2 do line(fl,{-12,-.05,z},{12,-.05,z},C.magenta) end
  for x=-12,12,2 do line(fl,{x,-.05,-16},{x,-.05,16},C.magenta) end
  obj(s,fl,0,0,0)
  local wall={}
  for y=0,14,2 do line(wall,{8,y,-18},{8,y,18},C.blue) end
  for z=-18,18,3 do line(wall,{8,0,z},{8,14,z},C.blue) end
  obj(s,wall,0,0,0)
  return s
 end,
 step=function(s,t,fx)
  local bpm=fx and fx.beat and fx.beat.bpm or 120
  local function level(i,tt)
   local c=s.cols[i]
   local b=tt*bpm/60; local pulse=math.exp(-(b-math.floor(b))*4)
   local bass=1-(i-1)/(s.n-1)
   local wave=.5+.5*math.sin(tt*c.f+c.p)*math.sin(tt*c.g+i)
   return math.max(1,math.min(s.rows,(.2+.45*wave+.55*pulse*(.35+.65*bass))*s.rows))
  end
  for i=1,s.n do
   local lv=level(i,t)
   for j=1,s.rows do s.cols[i][j].hidden=j>lv+.5 end
   -- The cap rests on the highest recent level and falls back slowly.
   local top=lv
   for k=1,6 do top=math.max(top,level(i,t-k*.12)-k*k*.06) end
   s.caps[i].y=math.floor(top+.5)*.95+.1
  end
  local sway=math.sin(t*.13)*5
  return {-17,6+math.sin(t*.19)*1.5,sway},{0,3.6,sway*.3}
 end}

---------------------------------------------------------------- 9. laser show
-- Fans of laser beams sweeping out over a dancing crowd from a stage of speakers.
local function fan(color,n,spread,len,w)
 local m={}
 for i=0,n-1 do
  local a=-spread+2*spread*i/(n-1)
  local d={-math.cos(a),0,math.sin(a)}
  local sx,sz=math.sin(a)*w,math.cos(a)*w
  tri(m,{0,0,0},{d[1]*len+sx,0,d[3]*len+sz},{d[1]*len-sx,0,d[3]*len-sz},color)
  tri(m,{0,0,0},{d[1]*len,w,d[3]*len},{d[1]*len,-w,d[3]*len},color)
 end
 return m
end
add{id='lasers',name='LASER SHOW',
 palette={black=0x000000,lime=0x2BFF2B,magenta=0xFF1FE0,cyan=0x00F2FF,purple=0x7A1FFF,blue=0x2244FF,yellow=0xFFEA1F,white=0xFFFFFF,gray=0x3C1C70},
 build=function(C,v)
  local s={objects={},crowd={},fans={}}
  local rand=M.rng(v and v.seed or 13)
  -- The stage: a long black block traced in cyan, speaker stacks on each side.
  local st={}; box(st,0,0,-14,4,2.5,28,C.black,C.black,C.black,C.cyan)
  for _,z in ipairs({-12,-9,9,12}) do box(st,.5,2.5,z-1.2,2.4,5,2.4,C.black,C.black,C.black,C.magenta) end
  obj(s,st,26,0,0)
  local fl={}
  for x=-4,26,3 do line(fl,{x,0,-24},{x,0,24},C.blue) end
  obj(s,fl,0,0,0)
  -- Three emitters: green on the left, pink on the right, blue in the middle.
  local spec={{C.lime,-9,8},{C.magenta,9,8},{C.cyan,0,9.5}}
  for i,f in ipairs(spec) do
   s.fans[i]={o=obj(s,fan(f[1],7,.75,46,.45),27,f[3],f[2]),p=rand(0,6.3)}
  end
  -- The crowd: a row of heads and shoulders, black against the light, bobbing on the beat.
  local person={}
  box(person,-.4,0,-.7,.8,1.2,1.4,C.gray)
  box(person,-.3,1.25,-.3,.6,.6,.6,C.gray)
  for i=1,16 do
   s.crowd[i]={o=obj(s,person,rand(5,9),0,(i-8.5)*2.4+rand(-.4,.4)),k=i%2}
  end
  return s
 end,
 step=function(s,t,fx)
  local beat=fx and fx.beat or {n=math.floor(t*2),pulse=0,big=false}
  for i,f in ipairs(s.fans) do
   f.o.rz=math.sin(t*.6+f.p)*.35-.12
   f.o.ry=math.sin(t*.37+f.p*2)*.5
   -- The middle fan only fires on every other beat, all three on the big bars.
   f.o.hidden=(i==3 and not beat.big and beat.n%2==1)
  end
  for _,c in ipairs(s.crowd) do
   c.o.y=((beat.n+c.k)%2==0) and beat.pulse*.5 or 0
  end
  local sway=math.sin(t*.11)*3
  return {-3,3.2,sway},{20,5.5,-sway*.4}
 end}

---------------------------------------------------------------- 10. roulette
-- A roulette wheel turning under the camera; the ball circles the rim, slows, drops into
-- a pocket and rides round, then is spun again.
add{id='roulette',name='ROULETTE',
 palette={black=0x050505,red=0xE8102A,green=0x0FA347,yellow=0xFFC61F,brown=0x5A2A0A,white=0xFFFFFF,orange=0xFF8A00,gray=0x202020},
 build=function(C,v)
  local s={objects={}}
  local rand=M.rng(v and v.seed or 17)
  local n=18; s.pockets=n
  local w={}
  for i=0,n-1 do
   local a0,a1=2*math.pi*i/n,2*math.pi*(i+1)/n
   local c=i==0 and C.green or (i%2==1 and C.red or C.gray)
   local function p(r,a,y) return {math.cos(a)*r,y or 0,math.sin(a)*r} end
   quad(w,p(3.4,a0),p(7.6,a0),p(7.6,a1),p(3.4,a1),c,{0,1,0})
   line(w,p(3.4,a0,.05),p(7.6,a0,.05),C.yellow)
   -- The sloping wooden bowl around the pockets, with a gold rim.
   quad(w,p(7.6,a0),p(9.6,a0,1.3),p(9.6,a1,1.3),p(7.6,a1),C.brown,{0,1,0})
   line(w,p(9.6,a0,1.32),p(9.6,a1,1.32),C.yellow)
   -- The gold hub.
   tri(w,{0,.5,0},p(3.4,a0,.1),p(3.4,a1,.1),C.yellow,{0,1,0})
  end
  -- The turret: a gold cross on the hub.
  box(w,-2.4,.4,-.25,4.8,.4,.5,C.yellow,C.yellow,C.orange)
  box(w,-.25,.4,-2.4,.5,.4,4.8,C.yellow,C.yellow,C.orange)
  box(w,-.4,.4,-.4,.8,1.6,.8,C.yellow,C.yellow,C.orange)
  s.wheel=obj(s,w,0,0,0)
  local b={}; box(b,-.35,-.35,-.35,.7,.7,.7,C.white)
  s.ball=obj(s,b,0,0,0)
  s.turn=rand(.35,.6); s.T=14
  s.seed=v and v.seed or 17
  return s
 end,
 step=function(s,t)
  local W=t*s.turn
  s.wheel.ry=W
  local cycle=math.floor(t/s.T); local u=(t%s.T)/s.T
  local pocket=math.floor(M.rng(s.seed+cycle*31)()*s.pockets)
  -- A point at angle phi on the wheel is at world angle phi - W.
  local land=(pocket+.5)*2*math.pi/s.pockets-W
  local r,y,ang
  if u<.6 then
   local k=u/.6
   ang=land+26*(1-k)^2
   r=8.6-math.max(0,k-.75)/.25*3
   y=1.1-math.max(0,k-.75)/.25*.7+math.abs(math.sin(k*40))*math.max(0,k-.75)*.6
  else
   ang=land; r=5.6; y=.4
  end
  s.ball.hidden=u<.03
  s.ball.x,s.ball.y,s.ball.z=math.cos(ang)*r,y,math.sin(ang)*r
  local a=t*.07
  return {math.cos(a)*13,11+math.sin(t*.2),math.sin(a)*13},{0,0,0}
 end}

function M.find(id)
 id=tostring(id or ''):lower()
 for i,s in ipairs(M.list) do if s.id==id then return s,i end end
 local n=tonumber(id)
 if n and M.list[n] then return M.list[n],n end
end
return M
