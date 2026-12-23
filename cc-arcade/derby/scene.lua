-- Pine3D world for the four-car race: a flat circuit that fits on one screen, with one
-- road width and round corners, drawn in the flat-shaded style of early-90s PC racing
-- games. Every polygon is one solid colour; tops are bright and sides a darker shade of
-- the same colour.
--
-- y is up. The circuit is built from straights and arcs. Track position is a fraction of one lap
-- (0 = the start/finish line) and a lane (0 = inside line .. 3 = outside, fractions
-- allowed). The race itself is simulated in derby/sim.lua and knows nothing about the
-- shape; this file only turns its numbers into places on the map.
local mesh=require('casino.mesh')
local font=require('casino.font')
local bigtext=require('casino.bigtext')
local M={}
local pi,sin,cos,sqrt,floor=math.pi,math.sin,math.cos,math.sqrt,math.floor
-- Two-argument arctangent: math.atan2 where it exists (ComputerCraft, Lua 5.1/5.2),
-- else math.atan(y, x). A one-argument atan would face cars backwards on half the lap.
local atan2=math.atan2 or math.atan
M.laneWidth=1.7
M.lanes=4
M.laps=3     -- the race is three laps; it starts and finishes on the front straight
M.half=M.laneWidth*2 -- half the road width

-- The circuit: a flat, one-screen layout in the spirit of the old top-down arcade
-- racers. Straights joined by round corners of a fixed radius, all at one road width,
-- so a car never has to turn harder than it can. An original layout: the front
-- straight, two wide corners, a back straight with a bite out of the middle (a dip
-- into the infield and out again), two wide corners and home.
-- Each piece is {length} for a straight or {degrees, radius} for a corner: positive
-- degrees turn left (toward the infield), negative turn right.
M.corner=18   -- radius of the four big corners
M.bend=12     -- radius of the four bends in the bite
M.pieces={
 {50},{90,M.corner},{30},{90,M.corner},
 {14},{90,M.bend},{14},{-90,M.bend},{24},{-90,M.bend},{14},{90,M.bend},{14},
 {90,M.corner},{30},{90,M.corner},{50},
}
M.title='PINE GP' -- on the gantry over the start line
-- Another course can be laid with M.use (Pine 500 does): {pieces=, half= (half the road
-- width), title=, apron= (a strip of grass this wide, then a wall, on the inside too),
-- heights= ({{distance, height}, ...} round the lap, for a course with hills)}.
local N=480
local segs,px,pz={},{},{}
local centre
local lumps={}
local hills -- the course's heights, with the slope at each, or nil when it is flat
-- Walk the pieces once: where each starts (x, z, heading) and how far along it is.
-- Heading a means travel along (cos a, -sin a), the way Pine3D turns a model that
-- points along +x; left of travel is (-sin a, -cos a).
function M.use(course)
 M.half,M.title,M.apron=course.half or M.half,course.title or M.title,course.apron
 segs={}
 local x,z,a,s=0,0,0,0
 for _,p in ipairs(course.pieces) do
  local g={x=x,z=z,a=a,s=s}
  if p[2] then
   local turn,r=math.rad(p[1]),p[2]
   g.turn,g.r,g.len=turn,r,math.abs(turn)*r
   local side=turn>0 and 1 or -1
   g.cx,g.cz=x+side*r*-sin(a),z+side*r*-cos(a)
   a=a+turn
   x,z=g.cx-side*r*-sin(a),g.cz-side*r*-cos(a)
  else
   g.len=p[1]
   x,z=x+cos(a)*p[1],z-sin(a)*p[1]
  end
  s=s+g.len; segs[#segs+1]=g
 end
 M.length=s
 assert(math.abs(x)<1e-6 and math.abs(z)<1e-6 and math.abs(a-2*pi)<1e-6,'scene: the circuit must close')
 M.long=s>700 -- too big to draw the whole of it every frame
 M.setPosts()
 hills,lumps=nil,{}
 if course.heights then
  local k=course.heights; hills={}
  for i,p in ipairs(k) do
   local a,b=k[i-1],k[i+1]
   local s0,h0=a and a[1] or k[#k][1]-s,a and a[2] or k[#k][2]; local s1,h1=b and b[1] or k[1][1]+s,b and b[2] or k[1][2]
   hills[i]={p[1],p[2],(h1-h0)/(s1-s0)}
  end
 end
 -- Sample the centre line for tree placement.
 for i=0,N-1 do px[i],pz[i]=centre(i/N*M.length) end
end
-- Centre line at a distance along the road: x, z, heading, and how hard it turns
-- there (radians per unit of road; + is left).
function centre(s)
 s=s%M.length
 local lo,hi=1,#segs
 while lo<hi do local m=floor((lo+hi+1)/2); if segs[m].s<=s then lo=m else hi=m-1 end end
 local g=segs[lo]; local d=s-g.s
 if not g.turn then return g.x+cos(g.a)*d,g.z-sin(g.a)*d,g.a,0 end
 local side=g.turn>0 and 1 or -1
 local a=g.a+side*d/g.r
 return g.cx-side*g.r*-sin(a),g.cz-side*g.r*-cos(a),a,side/g.r
end
M.centre=function(s) return centre(s) end
-- Height of the road at a distance along it: a smooth curve through the course's heights.
function M.height(s)
 if not hills then return 0 end
 s=s%M.length
 local n=#hills
 while n>1 and hills[n][1]>s do n=n-1 end
 local a,b=hills[n],hills[n+1] or hills[1]
 local len=(b[1]-a[1])%M.length; local u=(s-a[1])/len
 local v=u*u
 return math.max(0,(2*v*u-3*v+1)*a[2]+(v*u-2*v+u)*len*a[3]+(3*v-2*v*u)*b[2]+(v*u-v)*len*b[3])
end
-- Height of the ground anywhere: just under the road beside it, levelling out further off.
function M.ground(x,z)
 if not hills then return 0 end
 local sum,weight,near=0,0,math.huge
 for i=0,N-1,3 do
  local d=(px[i]-x)^2+(pz[i]-z)^2
  local w=1/(d*d+400); sum,weight=sum+w*M.height(i/N*M.length),weight+w
  if d<near then near=d end
 end
 local far=math.max(0,math.min(1,(110-sqrt(near))/70))
 return math.max(0,sum/weight-.4)*far
end
-- Does a hill stand between the eye and a point? The picture is painted flat things first,
-- so without this a car over the brow shows through the road. Heights are looked up on a
-- coarse grid and remembered.
local function lump(i,k)
 local n=i*10000+k; local y=lumps[n]
 if not y then y=M.ground(i*10,k*10); lumps[n]=y end
 return y
end
function M.behindHill(ex,ey,ez,x,y,z)
 if not hills then return false end
 local far=sqrt((x-ex)^2+(z-ez)^2); local n=floor(far/8)
 for q=1,n-1 do
  local u=q/n; local gx,gz=(ex+(x-ex)*u)/10,(ez+(z-ez)*u)/10
  local i,k=floor(gx),floor(gz); local a,b=gx-i,gz-k
  local ground=(lump(i,k)*(1-a)+lump(i+1,k)*a)*(1-b)+(lump(i,k+1)*(1-a)+lump(i+1,k+1)*a)*b
  if ground>ey+(y-ey)*u then return true end
 end
 return false
end
-- Fixed TV camera posts beside the track (lap fraction, side, height): the director
-- cuts to the post just ahead of the car it is following.
M.posts={}
function M.setPosts()
 local n=M.long and 28 or 14
 M.posts={}
 for k=0,n-1 do M.posts[k+1]={(k+.5)/n,k%2==0 and 10 or -9,k%2==0 and 6.5 or 2.5+k%3} end
end
M.use({pieces=M.pieces})

-- Track position for a fraction of one lap and a lane: x, z, heading, height, slope.
-- Lane 0 is on the inside of the circuit (left of travel). The race's own circuit is flat.
function M.pose(progress,lane)
 local x,z,a=centre((progress%1)*M.length)
 local off=(1.5-(lane or 1.5))*M.laneWidth
 return x-sin(a)*off,z-cos(a)*off,a,M.height((progress%1)*M.length),0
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
 local _,_,_,k=centre((progress%1)*M.length)
 return k
end
-- How far the whole circuit reaches, for the overhead camera: min x, max x, min z, max z.
function M.bounds()
 local x0,x1,z0,z1=math.huge,-math.huge,math.huge,-math.huge
 for i=0,N-1 do
  x0,x1,z0,z1=math.min(x0,px[i]),math.max(x1,px[i]),math.min(z0,pz[i]),math.max(z1,pz[i])
 end
 local e=M.half+1.1
 return x0-e,x1+e,z0-e,z1+e
end

-- A car's heading on screen: it points where it is actually going (so it angles a
-- little into a lane change) and swings round smoothly instead of snapping.
-- previous: last heading (or nil), (x0,z0)->(x1,z1): how it moved since, road: the
-- road's heading there.
function M.steer(previous,x0,z0,x1,z1,road)
 local function wrap(d) return (d+pi)%(2*pi)-pi end
 local want=road
 local dx,dz=x0 and x1-x0 or 0,z0 and z1-z0 or 0
 if dx*dx+dz*dz>.0025 then
  local moved=atan2(-dz,dx)
  -- Only trust the motion when it roughly agrees with the road (not a reset or a
  -- jump between races); never more than 30 degrees off the road.
  local off=wrap(moved-road)
  if math.abs(off)<pi/2 then want=road+math.max(-pi/6,math.min(pi/6,off)) end
 end
 if not previous then return want end
 local d=wrap(want-previous)
 if math.abs(d)>pi/2 then return want end
 return previous+d*.6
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

-- The world, in layers that render.lua draws in order, each over the last:
--  sky    the horizon ring and distant hills (follows the camera)
--  ground grass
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
  local gx0,gx1,gz0,gz1=-5,4,-5,3
  if M.long then
   local x0,x1,z0,z1=M.bounds()
   gx0,gx1,gz0,gz1=floor(x0/size)-2,floor(x1/size)+2,floor(z0/size)-2,floor(z1/size)+2
  end
  for gx=gx0,gx1 do for gz=gz0,gz1 do
   local m={}
   local x,z=gx*size,gz*size
   local c=(gx+gz)%2==0 and colors.green or colors.brown
   local up=0
   if hills then for i=0,2 do for k=0,2 do up=math.max(up,M.ground(x+i*size/2,z+k*size/2)) end end end
   if up<.3 then mesh.quad(m,{x,0,z},{x+size,0,z},{x+size,0,z+size},{x,0,z+size},c,{0,1,0})
   else
    -- On a hill the tile bends in the middle.
    local h=size/2
    for i=0,1 do for k=0,1 do
     local ax,az=x+i*h,z+k*h
     local function at(ex,ez) return {ex,M.ground(ex,ez),ez} end
     mesh.quad(m,at(ax,az),at(ax+h,az),at(ax+h,az+h),at(ax,az+h),c)
    end end
   end
   add(W.ground,m)
  end end
  local m={}; local F=900
  local x0,x1,z0,z1=gx0*size,(gx1+1)*size,gz0*size,(gz1+1)*size
  if not M.long then x1=160 end
  mesh.quad(m,{-F,-.05,-F},{F,-.05,-F},{F,-.05,z0},{-F,-.05,z0},colors.green,{0,1,0})
  mesh.quad(m,{-F,-.05,z1},{F,-.05,z1},{F,-.05,F},{-F,-.05,F},colors.green,{0,1,0})
  mesh.quad(m,{-F,-.05,z0},{x0,-.05,z0},{x0,-.05,z1},{-F,-.05,z1},colors.green,{0,1,0})
  mesh.quad(m,{x1,-.05,z0},{F,-.05,z0},{F,-.05,z1},{x1,-.05,z1},colors.green,{0,1,0})
  W.far=m
 end
 -- Road, kerbs on the bends, and a low wall on the outside.
 local steps=M.long and floor(M.length/3.4/12)*12 or 216
 local kerb=.7
 local function edge(u,off,h)
  local x,z,a,y=M.pose(u,1.5)
  local tx,tz=cos(a),-sin(a)
  -- off > 0 is outside (right of travel).
  return {x-tz*off,y+(h or 0),z+tx*off}
 end
 local roadChunk,solidChunk={},{}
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
  if M.apron then
   local wi=-half-kerb-M.apron
   mesh.quad(solidChunk,edge(a,wi),edge(b,wi),edge(b,wi,1),edge(a,wi,1),n%8<4 and colors.white or colors.lightGray)
  end
  if (n+1)%per==0 then add(W.road,roadChunk); add(W.solid,solidChunk); roadChunk,solidChunk={},{} end
 end
 add(W.road,roadChunk); add(W.solid,solidChunk)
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
  -- The race's name on the side that faces the cars coming to the line.
  letters(g,M.title,-textWidth(M.title,.24)/2,1.3,.24,colors.yellow,function(u,v) return {x-.45,5.2+v,z+u} end,{-1,0,0})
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
  local tx,ty,tz=table.unpack(edge(.2,14))
  box(t,tx-1,ty,tz-1,2,12,2,colors.lightGray); box(t,tx-2.2,ty+12,tz-2.2,4.4,2,4.4,colors.blue,colors.white)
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
 -- Trees: chunky four-sided cones, kept clear of the road and the TV camera posts.
 do
  local seed=7
  local function rnd() seed=(seed*1103515245+12345)%2147483648; return seed/2147483648 end
  local groups={{},{},{},{}}
  local placed=0
  local x0,z0,wide,deep=-110,-110,220,125
  if M.long then local a,b,c,d=M.bounds(); x0,z0,wide,deep=a-40,c-40,b-a+80,d-c+80 end
  while placed<(M.long and 90 or 44) do
   local x,z=x0+rnd()*wide,z0+rnd()*deep
   local near=math.huge
   for i=0,N-1,4 do local d=(px[i]-x)^2+(pz[i]-z)^2; if d<near then near=d end end
   -- Nor just below a drop in the road, where it would show through the brow.
   if hills and near<70*70 then
    local y=M.ground(x,z)
    for i=0,N-1,4 do if (px[i]-x)^2+(pz[i]-z)^2<70*70 and M.height(i/N*M.length)>y+3 then near=0 end end
   end
   if near>20*20 and not (z>4 and z<26 and x>-40 and x<30) then
    local g
    if M.long then local k=#groups+1; groups[k]={top=M.ground(x,z)+2}; g=groups[k] -- each on its own, to hide behind hills
    else g=groups[(x<-20 and 1 or 2)+(z<-40 and 2 or 0)] end
    local y=M.ground(x,z)
    local h,r=4+rnd()*3,1.4+rnd()*.8
    local top={x,y+h,z}
    local base={{x-r,y+1,z-r},{x+r,y+1,z-r},{x+r,y+1,z+r},{x-r,y+1,z+r}}
    for k=1,4 do
     local p,q=base[k],base[k%4+1]
     mesh.tri(g,p,q,top,k%2==0 and colors.green or colors.brown,{(p[1]+q[1])/2-x,.5,(p[3]+q[3])/2-z})
    end
    box(g,x-.25,y,z-.25,.5,1,.5,colors.pink)
    placed=placed+1
   end
  end
  local order={}; for k in pairs(groups) do order[#order+1]=k end
  table.sort(order); for _,k in ipairs(order) do add(W.solid,groups[k]); if groups[k].top then W.solid[#W.solid].top=groups[k].top end end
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
-- wreck draws what is left after a big crash: no wings, and one wheel still on.
function M.car(i,spin,pitch,wreck)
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
 if not wreck then
  box(m,1.75,.08,-.95,.45,.1,1.9,trim)
  box(m,-2.05,.95,-.85,.5,.1,1.7,trim)
  box(m,-1.95,.45,-.85,.35,.5,.08,dark); box(m,-1.95,.45,.77,.35,.5,.08,dark)
 end
 -- Engine cover with the race number, cockpit and helmet.
 box(m,-1.55,.6,-.26,1.0,.28,.52,body)
 font.flat(m,.9,tostring(i),-.2,-.6,.16,trim)
 box(m,-.5,.6,-.24,.7,.05,.48,colors.black)
 box(m,-.42,.62,-.16,.32,.32,.32,trim,colors.yellow)
 font.flat(m,.61,tostring(i),-.08,1.0,.08,trim)
 -- Big exposed wheels.
 for _,w in ipairs(wreck and {{-1.25,.63,.42}} or {{1.1,-.95,.32},{1.1,.63,.32},{-1.25,-1.05,.42},{-1.25,.63,.42}}) do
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
