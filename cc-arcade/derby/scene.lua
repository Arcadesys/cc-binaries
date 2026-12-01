-- Pine3D meshes for the four-car race: a stadium oval with four lanes, kerbs, a
-- start/finish line, grandstand and a big infield screen, plus the cars.
-- y is up. The near straight runs along +x at z = +radius; cars drive anticlockwise
-- seen from above.
local M={}
local pi=math.pi
M.inner=14   -- radius of the inside edge of the road
M.laneWidth=1.7
M.lanes=4
M.laps=3     -- the race is three laps; it starts and finishes on the near straight
M.length=80+2*pi*(M.inner+M.laneWidth*2)
-- Lane centre radius for a lane number 0 (inside) .. 3 (outside); fractions allowed.
function M.radius(lane) return M.inner+M.laneWidth*(lane+.5) end
-- Track position for a fraction of one lap and a lane: x, z, heading (radians).
function M.pose(progress,lane)
 local u=progress%1
 local r=M.radius(lane or 1.5)
 local bend=pi*r
 local d=u*(80+2*bend)
 if d<40 then return -20+d,r,0
 elseif d<40+bend then local a=(d-40)/r; return 20+math.sin(a)*r,math.cos(a)*r,a
 elseif d<80+bend then return 20-(d-40-bend),-r,pi
 else local a=(d-80-bend)/r; return -20-math.sin(a)*r,-math.cos(a)*r,pi+a end
end
-- Where a car is for its share of the race (0..1) and lane.
-- A little past 1 lets finished cars roll on down the straight.
function M.carPose(raceProgress,lane)
 return M.pose(math.min(raceProgress,1.05)*M.laps,lane)
end

local function tri(m,a,b,c,color)
 m[#m+1]={x1=a[1],y1=a[2],z1=a[3],x2=b[1],y2=b[2],z2=b[3],x3=c[1],y3=c[2],z3=c[3],c=color,forceRender=true}
end
local function quad(m,a,b,c,d,color) tri(m,a,b,c,color); tri(m,a,c,d,color) end
M.quad=quad
function M.box(m,x,y,z,sx,sy,sz,c,top)
 local a={x,y,z}; local b={x+sx,y,z}; local d={x,y,z+sz}; local e={x,y+sy,z}; local f={x+sx,y+sy,z}; local g={x+sx,y+sy,z+sz}; local h={x,y+sy,z+sz}; local j={x+sx,y,z+sz}
 quad(m,a,b,f,e,c); quad(m,d,h,g,j,c); quad(m,a,e,h,d,c); quad(m,b,j,g,f,c); quad(m,e,f,g,h,top or c)
end
-- A strip along the track between two lane offsets (lane units), at height y.
local function band(m,steps,from,to,y,color,every)
 for n=0,steps-1 do
  if not every or every(n) then
   local a,b=n/steps,(n+1)/steps
   local x1,z1=M.pose(a,from); local x2,z2=M.pose(a,to)
   local x3,z3=M.pose(b,to); local x4,z4=M.pose(b,from)
   quad(m,{x1,y,z1},{x2,y,z2},{x3,y,z3},{x4,y,z4},type(color)=='function' and color(n) or color)
  end
 end
end
function M.track()
 local m={}; local steps=64
 -- Grass, then the road and its edges.
 quad(m,{-70,-.1,-55},{70,-.1,-55},{70,-.1,55},{-70,-.1,55},colors.green)
 band(m,steps,-.5,3.5,0,colors.gray)
 -- Kerbs on the bends: red and white blocks, so the corners read at a glance.
 local function onBend(n) local u=(n+.5)/steps; local bend=pi*M.radius(1.5); local d=u*(80+2*bend); return (d>40 and d<40+bend) or d>80+bend end
 band(m,steps,-.75,-.5,.02,function(n) return n%2==0 and colors.red or colors.white end,onBend)
 band(m,steps,3.5,3.75,.02,function(n) return n%2==0 and colors.red or colors.white end,onBend)
 -- Dashed lane lines.
 for _,l in ipairs({.5,1.5,2.5}) do band(m,steps*2,l-.04,l+.04,.03,colors.lightGray,function(n) return n%2==0 end) end
 -- Outer wall, low, with white top.
 band(m,steps,3.9,4.1,.9,colors.white)
 -- Start/finish line: a chequered strip across the near straight at x = -20.
 local z0,z1=M.radius(-.5),M.radius(3.5)
 local cells=8
 for k=0,cells-1 do
  for row=0,1 do
   local za=z0+(z1-z0)*k/cells; local zb=z0+(z1-z0)*(k+1)/cells
   quad(m,{-20+row*.5,.04,za},{-19.5+row*.5,.04,za},{-19.5+row*.5,.04,zb},{-20+row*.5,.04,zb},(k+row)%2==0 and colors.white or colors.black)
  end
 end
 -- Gantry over the line.
 for _,z in ipairs({z0-.8,z1+.8}) do M.box(m,-20,0,z,.5,5,.5,colors.lightGray) end
 M.box(m,-20.2,4.6,z0-.8,.9,1,z1-z0+2.1,colors.black,colors.yellow)
 -- Grandstand outside the far straight; the big screen in the infield.
 for n=0,3 do M.box(m,-18,0,-M.radius(4)-2-n*2,36,1.2+n*1.2,2,n%2==0 and colors.lightGray or colors.gray) end
 M.box(m,-19,6.2,-M.radius(4)-10.5,38,.25,4,colors.red)
 M.box(m,-8,0,-2,.6,5,.6,colors.gray); M.box(m,8,0,-2,.6,5,.6,colors.gray)
 M.box(m,-9,4,-2.3,18,6,.4,colors.black,colors.gray)
 for i=1,4 do M.box(m,-8+(i-1)*4.1,5,-1.85,3.6,4,.1,({colors.red,colors.lightBlue,colors.lime,colors.yellow})[i]) end
 return m
end
-- Car colours (body, trim). Numbers on the roof and doors say which car is which,
-- so colour is never the only cue.
M.bodies={{colors.red,colors.white},{colors.lightBlue,colors.white},{colors.lime,colors.black},{colors.yellow,colors.black}}
local font=require('casino.font')
-- A car facing +x, wheels on y=0. spin turns the wheels' tread marks.
function M.car(i,spin)
 local m={}; local body,trim=M.bodies[i][1],M.bodies[i][2]
 -- Floor pan, body, nose and cabin.
 M.box(m,-1.5,.25,-.75,3,.45,1.5,body)
 M.box(m,1.5,.25,-.6,.5,.3,1.2,body)
 M.box(m,-.7,.7,-.55,1.3,.45,1.1,colors.black,body)
 -- Rear wing.
 M.box(m,-1.55,.95,-.8,.3,.08,1.6,trim)
 M.box(m,-1.45,.7,-.1,.12,.25,.2,trim)
 -- Stripe and the race number on the roof, big and in the trim colour.
 M.box(m,-1.5,.705,-.12,3.5,.01,.24,trim)
 font.flat(m,1.17,tostring(i),-.25,.45,.22,trim)
 -- Wheels, with a lighter mark that moves as they turn.
 for _,w in ipairs({{-1,-.8},{-1,.62},{1,-.8},{1,.62}}) do
  M.box(m,w[1]-.3,0,w[2],.6,.55,.18,colors.black)
  local a=spin or 0
  M.box(m,w[1]-.1+math.cos(a)*.18,.22+math.sin(a)*.18,w[2]+(w[2]<0 and -.01 or .01),.12,.12,.2,colors.gray)
 end
 return m
end
return M
