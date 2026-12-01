-- Pine3D world for the four-car race: a twisty road circuit with a hill, chicanes and a
-- hairpin, drawn in the flat-shaded style of early-90s PC racing games. Every polygon
-- is one solid colour; tops are bright and sides a darker shade of the same colour.
--
-- y is up. The circuit is a closed spline. Track position is a fraction of one lap
-- (0 = the start/finish line) and a lane (0 = inside line .. 3 = outside, fractions
-- allowed). The race itself is simulated in derby/sim.lua and knows nothing about the
-- shape; this file only turns its numbers into places on the map.
local mesh=require('casino.mesh')
local font=require('casino.font')
local bigtext=require('casino.bigtext')
local M={}
local pi,sin,cos,atan2,sqrt,floor=math.pi,math.sin,math.cos,math.atan,math.sqrt,math.floor
M.laneWidth=1.7
M.lanes=4
M.laps=3     -- the race is three laps; it starts and finishes on the front straight
M.half=M.laneWidth*2 -- half the road width

-- The circuit: control points (x, z, height), driven in this order. An original layout:
-- a long front straight, a fast sweeper, a chicane, a climb over the back hill, a
-- hairpin and a twisty run back to the line.
local S=1.3
local points={
 {-20,0,0},{20,0,0},{42,0,0},{58,-8,0},{64,-26,0},{54,-42,0},{34,-44,0},{22,-36,.4},
 {10,-46,1},{-4,-38,1.8},{-20,-48,3},{-40,-60,4},{-62,-58,3.4},{-76,-42,2},{-70,-26,.8},
 {-54,-28,.2},{-44,-16,0},{-50,-4,0},{-40,0,0},
}
for _,p in ipairs(points) do p[1],p[2]=p[1]*S,p[2]*S end

-- Sample the spline finely, then resample at equal distances so a lap fraction maps
-- straight to a place on the road.
local N=480
local px,py,pz={},{},{}
do
 local fine={}
 local n=#points
 local function cr(a,b,c,d,t)
  local t2,t3=t*t,t*t*t
  return .5*(2*b+(-a+c)*t+(2*a-5*b+4*c-d)*t2+(-a+3*b-3*c+d)*t3)
 end
 for k=1,n do
  local a,b,c,d=points[(k-2)%n+1],points[k],points[k%n+1],points[(k+1)%n+1]
  for j=0,23 do
   local t=j/24
   fine[#fine+1]={cr(a[1],b[1],c[1],d[1],t),cr(a[2],b[2],c[2],d[2],t),cr(a[3],b[3],c[3],d[3],t)}
  end
 end
 local cum={0}
 for i=2,#fine+1 do
  local p,q=fine[i-1],fine[(i-1)%#fine+1]
  cum[i]=cum[i-1]+sqrt((q[1]-p[1])^2+(q[2]-p[2])^2)
 end
 M.length=cum[#cum]
 local j=1
 for i=0,N-1 do
  local s=i/N*M.length
  while cum[j+1]<s do j=j+1 end
  local p,q=fine[j],fine[j%#fine+1]
  local f=(s-cum[j])/(cum[j+1]-cum[j])
  px[i],pz[i],py[i]=p[1]+(q[1]-p[1])*f,p[2]+(q[2]-p[2])*f,math.max(0,p[3]+(q[3]-p[3])*f)
 end
end
local function sample(i) i=i%N; return px[i],py[i],pz[i] end
-- Direction of travel at sample i, as a unit vector (x, z).
local function tangent(i)
 local x1,_,z1=sample(i-1); local x2,_,z2=sample(i+1)
 local dx,dz=x2-x1,z2-z1; local l=sqrt(dx*dx+dz*dz)
 return dx/l,dz/l
end

-- Track position for a fraction of one lap and a lane: x, z, heading, height, slope.
-- Heading a means the car faces (cos a, -sin a), which is how Pine3D turns a model
-- that points along +x. Lane 0 is on the inside of the circuit.
function M.pose(progress,lane)
 local u=(progress%1)*N
 local i=floor(u); local f=u-i
 local x1,y1,z1=sample(i); local x2,y2,z2=sample(i+1)
 local tx1,tz1=tangent(i); local tx2,tz2=tangent(i+1)
 local tx,tz=tx1+(tx2-tx1)*f,tz1+(tz2-tz1)*f
 local l=sqrt(tx*tx+tz*tz); tx,tz=tx/l,tz/l
 -- The inside of this clockwise circuit is to the right of travel: (tz, -tx).
 local off=(1.5-(lane or 1.5))*M.laneWidth
 local x,z=x1+(x2-x1)*f+tz*off,z1+(z2-z1)*f-tx*off
 local slope=(y2-y1)/(M.length/N)
 return x,z,atan2(-tz,tx),y1+(y2-y1)*f,slope
end
-- Where a car is for its share of the race (0..1) and lane.
-- A little past 1 lets finished cars roll on down the straight.
function M.carPose(raceProgress,lane)
 return M.pose(math.min(raceProgress,1.05)*M.laps,lane)
end
-- A point to the side of the track: offset > 0 is outside the circuit.
function M.beside(progress,offset,height)
 local x,z,a,y=M.pose(progress,1.5)
 local tx,tz=cos(a),-sin(a)
 return x-tz*offset,y+(height or 0),z+tx*offset
end
-- How hard the road turns at a lap fraction (radians per unit of road).
function M.curve(progress)
 local i=floor((progress%1)*N)
 local ax,az=tangent(i-2); local bx,bz=tangent(i+2)
 return atan2(ax*bz-az*bx,ax*bx+az*bz)/(4*M.length/N)
end

-- The palette: deep sky blue to pale horizon, two greens, asphalt, concrete, and a
-- bright and a dark shade of each car colour for flat shading. Colours keep their
-- usual meaning where it matters (red, yellow, white, black) so the leaderboard and
-- title bar read the same as before.
M.palette={
 white=0xf4f4f4,orange=0x9a1c1c,magenta=0x1d4c9c,lightBlue=0x4a98ff,yellow=0xffd21f,lime=0x6ee64a,
 pink=0xa8840c,gray=0x55555f,lightGray=0xaeb0b8,cyan=0xa8d8ff,purple=0x6a78a8,blue=0x2a4cb8,
 brown=0x2c6a26,green=0x3f9a32,red=0xe42828,black=0x101014,
}
function M.applyPalette(t)
 for name,hex in pairs(M.palette) do t.setPaletteColor(colors[name],hex) end
end
-- The darker shade of each colour, for faces that point sideways.
local function shade(c)
 local d={[colors.red]=colors.orange,[colors.lightBlue]=colors.magenta,[colors.lime]=colors.green,
  [colors.yellow]=colors.pink,[colors.white]=colors.lightGray,[colors.lightGray]=colors.gray,
  [colors.gray]=colors.black,[colors.green]=colors.brown,[colors.blue]=colors.magenta,[colors.cyan]=colors.purple}
 return d[c] or c
end
M.shade=shade

-- A box with flat shading: bright top, darker sides, culled faces.
local function box(m,x,y,z,sx,sy,sz,c,top)
 local x2,y2,z2=x+sx,y+sy,z+sz
 local q,s=mesh.quad,shade(c)
 q(m,{x,y,z},{x,y2,z},{x,y2,z2},{x,y,z2},s,{-1,0,0})
 q(m,{x2,y,z},{x2,y2,z},{x2,y2,z2},{x2,y,z2},s,{1,0,0})
 q(m,{x,y2,z},{x2,y2,z},{x2,y2,z2},{x,y2,z2},top or c,{0,1,0})
 q(m,{x,y,z},{x2,y,z},{x2,y2,z},{x,y2,z},c,{0,0,-1})
 q(m,{x,y,z2},{x2,y,z2},{x2,y2,z2},{x,y2,z2},c,{0,0,1})
end
M.box=box
-- Recentre a list of triangles on its middle so Pine3D can skip it when off screen.
local function piece(m)
 if #m==0 then return nil end
 local lo,hi={math.huge,math.huge,math.huge},{-math.huge,-math.huge,-math.huge}
 for _,t in ipairs(m) do
  for _,k in ipairs({{'x1','y1','z1'},{'x2','y2','z2'},{'x3','y3','z3'}}) do
   for n=1,3 do local v=t[k[n]]; if v<lo[n] then lo[n]=v end; if v>hi[n] then hi[n]=v end end
  end
 end
 local c={(lo[1]+hi[1])/2,(lo[2]+hi[2])/2,(lo[3]+hi[3])/2}
 for _,t in ipairs(m) do
  t.x1,t.y1,t.z1=t.x1-c[1],t.y1-c[2],t.z1-c[3]
  t.x2,t.y2,t.z2=t.x2-c[1],t.y2-c[2],t.z2-c[3]
  t.x3,t.y3,t.z3=t.x3-c[1],t.y3-c[2],t.z3-c[3]
 end
 return {model=m,x=c[1],y=c[2],z=c[3]}
end
local function add(list,m) local p=piece(m); if p then list[#list+1]=p end end

-- Block letters (the big-screen font) on a plane: point(u,v) maps the text plane to 3D.
local function letters(m,text,u0,v0,cell,color,point,facing)
 local u=u0
 for ch in text:gmatch('.') do
  local g=bigtext.glyphs[ch] or bigtext.glyphs[' ']
  for row,line in ipairs(g) do
   local v=v0-(row-1)*cell; local c=1
   while c<=#line do
    if line:sub(c,c)=='#' then
     local e=c; while e<#line and line:sub(e+1,e+1)=='#' do e=e+1 end
     local a,b=u+(c-1)*cell,u+e*cell
     mesh.quad(m,point(a,v),point(b,v),point(b,v-cell),point(a,v-cell),color,facing)
     c=e+1
    else c=c+1 end
   end
  end
  u=u+(#g[1]+1)*cell
 end
end
local function textWidth(text,cell) return (#text*4-1)*cell end

-- Trackside billboards: lap fraction, words, board and letter colours. Original
-- made-up sponsors in the spirit of the era.
M.signs={
 {.07,'PINE GP',colors.yellow,colors.red},{.19,'TURBO',colors.blue,colors.white},
 {.37,'IRON OIL',colors.red,colors.white},{.55,'GO GO',colors.white,colors.blue},
 {.73,'FAST',colors.yellow,colors.black},{.88,'PINE GP',colors.blue,colors.yellow},
}
-- Fixed TV camera posts beside the track (lap fraction, side, height): the director
-- cuts to the post just ahead of the car it is following.
M.posts={}
for k=0,13 do M.posts[#M.posts+1]={(k+.5)/14,k%2==0 and 10 or -9,k%2==0 and 6.5 or 2.5+k%3} end

-- The world, in layers that render.lua draws in order, each over the last:
--  sky    the horizon ring and distant hills (follows the camera)
--  ground grass and the banks under the hill
--  road   the road, kerbs and start line (flat, so it never hides anything upright)
--  solid  walls, signs, stands, trees, the gantry: everything that stands up
-- Pine3D sorts by whole triangles, so drawing flat layers first keeps the road from
-- poking through cars and walls.
function M.world()
 local W={sky={},ground={},road={},solid={}}
 -- Sky: pale at the horizon, darker above (the frame's background is the deep blue),
 -- with a ring of blue-grey hills.
 do
  local m={}; local R,n=480,24
  for k=0,n-1 do
   local a1,a2=k/n*2*pi,(k+1)/n*2*pi
   local x1,z1,x2,z2=cos(a1)*R,sin(a1)*R,cos(a2)*R,sin(a2)*R
   mesh.quad(m,{x1,-90,z1},{x2,-90,z2},{x2,40,z2},{x1,40,z1},colors.cyan)
   mesh.quad(m,{x1,40,z1},{x2,40,z2},{x2,110,z2},{x1,110,z1},colors.lightBlue)
   local r=R*.94; local h1,h2=14+12*sin(k*2.3),14+12*sin((k+1)*2.3)
   local mx,mz=cos((a1+a2)/2)*r,sin((a1+a2)/2)*r
   mesh.tri(m,{cos(a1)*r,-40,sin(a1)*r},{cos(a2)*r,-40,sin(a2)*r},{mx,math.max(h1,h2)+10*cos(k*1.7),mz},colors.purple)
   mesh.tri(m,{cos(a1)*r,-40,sin(a1)*r},{cos(a1)*r,h1,sin(a1)*r},{mx,math.max(h1,h2)+10*cos(k*1.7),mz},colors.purple)
  end
  W.sky=m
 end
 -- Grass in big tiles (so each tile is sorted on its own), light and dark like a mown
 -- lawn, out to the hills.
 do
  local size=40
  for gx=-5,4 do for gz=-5,3 do
   local m={}
   local x,z=gx*size,gz*size
   mesh.quad(m,{x,0,z},{x+size,0,z},{x+size,0,z+size},{x,0,z+size},(gx+gz)%2==0 and colors.green or colors.brown,{0,1,0})
   add(W.ground,m)
  end end
  local m={}; local F=900
  mesh.quad(m,{-F,-.05,-F},{F,-.05,-F},{F,-.05,-200},{-F,-.05,-200},colors.green,{0,1,0})
  mesh.quad(m,{-F,-.05,160},{F,-.05,160},{F,-.05,F},{-F,-.05,F},colors.green,{0,1,0})
  mesh.quad(m,{-F,-.05,-200},{-200,-.05,-200},{-200,-.05,160},{-F,-.05,160},colors.green,{0,1,0})
  mesh.quad(m,{160,-.05,-200},{F,-.05,-200},{F,-.05,160},{160,-.05,160},colors.green,{0,1,0})
  W.far=m
 end
 -- Road, kerbs on the bends, and banks where the road climbs.
 local steps=144
 local kerb=.7
 local function edge(u,off,h)
  local x,z,a,y=M.pose(u,1.5)
  local tx,tz=cos(a),-sin(a)
  -- off > 0 is outside (left of travel).
  return {x-tz*off,y+(h or 0),z+tx*off}
 end
 local roadChunk,bankChunk,solidChunk={}, {}, {}
 local per=12
 for n=0,steps-1 do
  local a,b=n/steps,(n+1)/steps
  local turn=math.abs(M.curve((a+b)/2))>.025
  local half=M.half
  mesh.quad(roadChunk,edge(a,-half),edge(b,-half),edge(b,half),edge(a,half),colors.gray,{0,1,0})
  local kc=n%2==0 and colors.red or colors.white
  -- Kerbs on the bends, a white edge line on the straights.
  mesh.quad(roadChunk,edge(a,half),edge(b,half),edge(b,half+kerb),edge(a,half+kerb),turn and kc or colors.white,{0,1,0})
  mesh.quad(roadChunk,edge(a,-half-kerb),edge(b,-half-kerb),edge(b,-half),edge(a,-half),turn and kc or colors.white,{0,1,0})
  -- A low concrete wall on the outside, both faces drawn.
  local wo=half+kerb+.4
  mesh.quad(solidChunk,edge(a,wo),edge(b,wo),edge(b,wo,1),edge(a,wo,1),n%8<4 and colors.lightGray or colors.white)
  -- Banks down to the grass where the road is up on the hill.
  local _,_,_,ya=M.pose(a,1.5); local _,_,_,yb=M.pose(b,1.5)
  if ya>.05 or yb>.05 then
   local function foot(u,off,y) local p=edge(u,off); local s=off>0 and 1 or -1; local q=edge(u,off+s*y*1.6); q[2]=0; return p,q end
   local p1,q1=foot(a,half+kerb,ya); local p2,q2=foot(b,half+kerb,yb)
   mesh.quad(bankChunk,p1,p2,q2,q1,colors.brown)
   p1,q1=foot(a,-half-kerb,ya); p2,q2=foot(b,-half-kerb,yb)
   mesh.quad(bankChunk,p1,p2,q2,q1,colors.brown)
  end
  if (n+1)%per==0 then add(W.road,roadChunk); add(W.ground,bankChunk); add(W.solid,solidChunk); roadChunk,bankChunk,solidChunk={},{},{} end
 end
 add(W.road,roadChunk); add(W.ground,bankChunk); add(W.solid,solidChunk)
 -- Start/finish: a chequered stripe across the road and a gantry over it.
 do
  local m={}
  local cells=8
  for k=0,cells-1 do
   for row=0,1 do
    local off1,off2=-M.half+2*M.half*k/cells,-M.half+2*M.half*(k+1)/cells
    local u1,u2=(row*.5)/M.length,(row*.5+.5)/M.length
    mesh.quad(m,edge(u1,off1,.03),edge(u2,off1,.03),edge(u2,off2,.03),edge(u1,off2,.03),(k+row)%2==0 and colors.white or colors.black,{0,1,0})
   end
  end
  add(W.solid,m)
  local g={}
  local x,_,z=edge(0,0)[1],0,edge(0,0)[3]
  local zl,zr=edge(0,M.half+1.6)[3],edge(0,-M.half-1.6)[3]
  box(g,x-.3,0,zl,.6,6,.6,colors.lightGray); box(g,x-.3,0,zr-.6,.6,6,.6,colors.lightGray)
  box(g,x-.4,5,zr-.6,.8,1.6,zl-zr+1.2,colors.black)
  -- "PINE GP" on the side that faces the cars coming to the line.
  letters(g,'PINE GP',-textWidth('PINE GP',.24)/2,1.3,.24,colors.yellow,function(u,v) return {x-.45,5.2+v,z+u} end,{-1,0,0})
  letters(g,'FINISH',-textWidth('FINISH',.24)/2,1.3,.24,colors.yellow,function(u,v) return {x+.45,5.2+v,z-u} end,{1,0,0})
  add(W.solid,g)
 end
 -- Grandstand outside the front straight, and a TV tower.
 do
  local g={}
  local z0=edge(0,M.half+kerb+3)[3]
  for row=0,4 do box(g,-34,0,z0+row*2.2,58,1+row*1.3,2.2,row%2==0 and colors.lightGray or colors.white) end
  -- The crowd: blocks of colour along each step.
  local crowd={colors.red,colors.yellow,colors.lightBlue,colors.white,colors.lime,colors.orange}
  for row=0,4 do for k=0,13 do
   mesh.quad(g,{-33+k*4,1+row*1.3+.01,z0+row*2.2+.4},{-30.4+k*4,1+row*1.3+.01,z0+row*2.2+.4},{-30.4+k*4,1+row*1.3+.01,z0+row*2.2+1.8},{-33+k*4,1+row*1.3+.01,z0+row*2.2+1.8},crowd[(k*3+row)%#crowd+1],{0,1,0})
  end end
  -- A red banner along the back of the top step.
  box(g,-34,6.2,z0+10.6,58,1.4,.4,colors.red)
  add(W.solid,g)
  local t={}
  local tx,_,tz=table.unpack(edge(.2,14))
  box(t,tx-1,0,tz-1,2,12,2,colors.lightGray); box(t,tx-2.2,12,tz-2.2,4.4,2,4.4,colors.blue,colors.white)
  add(W.solid,t)
 end
 -- Billboards on posts behind the outside wall, letters facing the road.
 for _,s in ipairs(M.signs) do
  local g={}
  local u,text,board,ink=s[1],s[2],s[3],s[4]
  local cell=.3
  local w=textWidth(text,cell)+1.2
  local x,y,z=M.beside(u,M.half+3,0)
  local _,_,a=M.pose(u,1.5)
  local tx,tz=cos(a),-sin(a)       -- along the road
  local nx,nz=tz,-tx                -- toward the road
  local function at(along,up,out) return {x+tx*along+nx*out,y+up,z+tz*along+nz*out} end
  for _,e in ipairs({-w/2,w/2-.3}) do mesh.quad(g,at(e,0,0),at(e+.3,0,0),at(e+.3,2,0),at(e,2,0),colors.gray) end
  mesh.quad(g,at(-w/2,2,0),at(w/2,2,0),at(w/2,4,0),at(-w/2,4,0),board)
  letters(g,text,-textWidth(text,cell)/2,3.75,cell,ink,function(uu,vv) return at(-uu,vv,.05) end,{nx,0,nz})
  add(W.solid,g)
 end
 -- Trees: chunky four-sided cones, kept clear of the road.
 do
  local seed=7
  local function rnd() seed=(seed*1103515245+12345)%2147483648; return seed/2147483648 end
  local groups={{},{},{},{}}
  local placed=0
  while placed<44 do
   local x,z=-120+rnd()*200,-110+rnd()*125
   local near=math.huge
   for i=0,N-1,4 do local d=(px[i]-x)^2+(pz[i]-z)^2; if d<near then near=d end end
   if near>14*14 and not (z>4 and z<26 and x>-40 and x<30) then
    local g=groups[(x<-20 and 1 or 2)+(z<-40 and 2 or 0)]
    local h,r=4+rnd()*3,1.4+rnd()*.8
    local top={x,h,z}
    local base={{x-r,1,z-r},{x+r,1,z-r},{x+r,1,z+r},{x-r,1,z+r}}
    for k=1,4 do
     local p,q=base[k],base[k%4+1]
     mesh.tri(g,p,q,top,k%2==0 and colors.green or colors.brown,{(p[1]+q[1])/2-x,.5,(p[3]+q[3])/2-z})
    end
    box(g,x-.25,0,z-.25,.5,1,.5,colors.pink)
    placed=placed+1
   end
  end
  for _,g in ipairs(groups) do add(W.solid,g) end
 end
 return W
end
-- Older callers: the road layer as one model.
function M.track()
 local W=M.world(); local m={}
 for _,p in ipairs(W.road) do for _,t in ipairs(p.model) do
  m[#m+1]={x1=t.x1+p.x,y1=t.y1+p.y,z1=t.z1+p.z,x2=t.x2+p.x,y2=t.y2+p.y,z2=t.z2+p.z,x3=t.x3+p.x,y3=t.y3+p.y,z3=t.z3+p.z,c=t.c,forceRender=t.forceRender}
 end end
 return m
end

-- Car colours (body, trim). Numbers on the engine cover and nose say which car is
-- which, so colour is never the only cue.
M.carScale=.82
M.bodies={{colors.red,colors.white},{colors.lightBlue,colors.white},{colors.lime,colors.black},{colors.yellow,colors.black}}
-- A chunky open-wheel racer facing +x, wheels on y=0. Flat shaded: bright tops, dark
-- sides. pitch tips the nose up (+) or down (-) for hills; spin turns the wheel marks.
function M.car(i,spin,pitch)
 local m={}; local body,trim=M.bodies[i][1],M.bodies[i][2]
 local dark=shade(body)
 local q=mesh.quad
 -- Tub and sidepods.
 box(m,-1.2,.18,-.36,2.3,.42,.72,body)
 box(m,-1.0,.18,-.78,1.45,.34,.42,body); box(m,-1.0,.18,.36,1.45,.34,.42,body)
 -- Nose: a wedge from the tub down to the front wing.
 local function v(x,y,z) return {x,y,z} end
 q(m,v(1.1,.6,-.3),v(2.1,.32,-.16),v(2.1,.32,.16),v(1.1,.6,.3),body,{.3,1,0})
 q(m,v(1.1,.18,-.36),v(2.1,.18,-.16),v(2.1,.32,-.16),v(1.1,.6,-.36),dark,{0,0,-1})
 q(m,v(1.1,.18,.36),v(2.1,.18,.16),v(2.1,.32,.16),v(1.1,.6,.36),dark,{0,0,1})
 q(m,v(2.1,.18,-.16),v(2.1,.18,.16),v(2.1,.32,.16),v(2.1,.32,-.16),dark,{1,0,0})
 -- Wings.
 box(m,1.75,.08,-.95,.45,.1,1.9,trim)
 box(m,-2.05,.95,-.85,.5,.1,1.7,trim)
 box(m,-1.95,.45,-.85,.35,.5,.08,dark); box(m,-1.95,.45,.77,.35,.5,.08,dark)
 -- Engine cover with the race number, cockpit and helmet.
 box(m,-1.55,.6,-.26,1.0,.28,.52,body)
 font.flat(m,.9,tostring(i),-.2,-.6,.16,trim)
 box(m,-.5,.6,-.24,.7,.05,.48,colors.black)
 box(m,-.42,.62,-.16,.32,.32,.32,trim,colors.yellow)
 font.flat(m,.61,tostring(i),-.08,1.0,.08,trim)
 -- Big exposed wheels.
 for _,w in ipairs({{1.1,-.95,.32},{1.1,.63,.32},{-1.25,-1.05,.42},{-1.25,.63,.42}}) do
  box(m,w[1]-.34,0,w[2],.68,.68,w[3],colors.black,colors.gray)
  local a=spin or 0
  local side=w[2]<0 and w[2]-.01 or w[2]+w[3]+.01
  q(m,{w[1]-.08+cos(a)*.2,.26+sin(a)*.2,side},{w[1]+.08+cos(a)*.2,.26+sin(a)*.2,side},{w[1]+.08+cos(a)*.2,.42+sin(a)*.2,side},{w[1]-.08+cos(a)*.2,.42+sin(a)*.2,side},colors.lightGray)
 end
 -- Scale to fit the lanes, then tip the nose for hills.
 local c,s=cos(pitch or 0),sin(pitch or 0)
 for _,t in ipairs(m) do
  for _,k in ipairs({{'x1','y1','z1'},{'x2','y2','z2'},{'x3','y3','z3'}}) do
   local x,y=t[k[1]]*M.carScale,t[k[2]]*M.carScale
   t[k[1]],t[k[2]],t[k[3]]=x*c-y*s,x*s+y*c,t[k[3]]*M.carScale
  end
 end
 return m
end
return M
