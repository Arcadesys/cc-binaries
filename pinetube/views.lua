-- Pine Tube views: the 3D sets a video plays on, drawn with Pine3D.
--
-- This file only builds models and moves them; it makes no CC:Tweaked calls, so tests
-- can run it anywhere. tube.lua draws it.
--
-- The picture is a grid of little squares, one per video pixel (two triangles each).
-- Every new frame only recolours those triangles (and, for LANDSCAPE, moves them up and
-- down), so nothing is rebuilt while the video plays.
--
-- Colours: the converter gives each frame its own 13 colours. They go into 13 of the
-- computer's 16 colour slots (VIDEO below). The other 3 are the set: black, and two
-- "house" colours (gray and lightGray) that each view picks for its seats, cars or
-- neon lines.
--
-- Each view is a table:
--   id, name      short id for the command line, and the big title
--   house         {gray=0xRRGGBB, lightGray=0xRRGGBB}
--   build(C,w,h)  returns a state: .objects is a list of {model=,x=,y=,z=,rx=,ry=,rz=},
--                 .screens is a list of picture grids (see grid below)
--   step(st,t)    moves things for time t (seconds); returns eye, target
local M={}

M.VIDEO={'white','orange','magenta','lightBlue','yellow','lime','pink','cyan','purple','blue','brown','green','red'}
M.HOUSE={'gray','lightGray'}

---------------------------------------------------------------- model helpers
local function sub(a,b) return {a[1]-b[1],a[2]-b[2],a[3]-b[3]} end
local function cross(a,b) return {a[2]*b[3]-a[3]*b[2],a[3]*b[1]-a[1]*b[3],a[1]*b[2]-a[2]*b[1]} end
local function dot(a,b) return a[1]*b[1]+a[2]*b[2]+a[3]*b[3] end
local function tri(m,a,b,c,color,facing,edge)
 if facing and dot(cross(sub(b,a),sub(c,a)),facing)<0 then b,c=c,b end
 m[#m+1]={x1=a[1],y1=a[2],z1=a[3],x2=b[1],y2=b[2],z2=b[3],x3=c[1],y3=c[2],z3=c[3],c=color,forceRender=not facing,outlineColor=edge}
end
local function quad(m,a,b,c,d,color,facing,edge) tri(m,a,b,c,color,facing,edge); tri(m,a,c,d,color,facing,edge) end
local function line(m,a,b,color)
 m[#m+1]={x1=a[1],y1=a[2],z1=a[3],x2=b[1],y2=b[2],z2=b[3],x3=b[1],y3=b[2],z3=b[3],c=color,forceRender=true,outlineColor=color}
end
-- A long glowing line cut into short pieces. Pine3D keeps one depth per triangle, so a
-- single long line can show through things standing on it; short pieces don't.
local function seg(m,a,b,color,step)
 local d=math.sqrt((b[1]-a[1])^2+(b[2]-a[2])^2+(b[3]-a[3])^2)
 local n=math.max(1,math.ceil(d/(step or 3)))
 for k=0,n-1 do
  local u,v=k/n,(k+1)/n
  line(m,{a[1]+(b[1]-a[1])*u,a[2]+(b[2]-a[2])*u,a[3]+(b[3]-a[3])*u},{a[1]+(b[1]-a[1])*v,a[2]+(b[2]-a[2])*v,a[3]+(b[3]-a[3])*v},color)
 end
end
local function box(m,x,y,z,sx,sy,sz,c,top)
 local x2,y2,z2=x+sx,y+sy,z+sz
 quad(m,{x,y,z},{x,y2,z},{x,y2,z2},{x,y,z2},c,{-1,0,0})
 quad(m,{x2,y,z},{x2,y2,z},{x2,y2,z2},{x2,y,z2},c,{1,0,0})
 quad(m,{x,y2,z},{x2,y2,z},{x2,y2,z2},{x,y2,z2},top or c,{0,1,0})
 quad(m,{x,y,z},{x2,y,z},{x2,y2,z},{x,y2,z},c,{0,0,-1})
 quad(m,{x,y,z2},{x2,y,z2},{x2,y2,z2},{x,y2,z2},c,{0,0,1})
end
M.tri,M.quad,M.line,M.seg,M.box=tri,quad,line,seg,box

local function obj(st,model,x,y,z)
 local o={model=model,x=x or 0,y=y or 0,z=z or 0,rx=0,ry=0,rz=0}
 st.objects[#st.objects+1]=o
 return o
end

-- A picture grid. `corner(i,j)` gives the 3D point of grid corner (i,j), i=0..cols
-- left to right and j=0..rows top to bottom. Each cell is two triangles; the grid
-- remembers which triangles belong to which video pixel.
--   sx, sy: take every sx-th / sy-th video pixel (a smaller grid for small faces)
--   facing: which way the picture faces (one-sided), or nil for both sides
local function grid(st,model,w,h,cols,rows,corner,facing,height)
 local g={model=model,first=#model+1,cols=cols,rows=rows,w=w,h=h,height=height}
 for j=0,rows-1 do
  for i=0,cols-1 do
   local a,b,c,d=corner(i,j),corner(i+1,j),corner(i+1,j+1),corner(i,j+1)
   -- Keep the corner order fixed (a b c, a c d) so LANDSCAPE can move corners later.
   local n=#model
   tri(model,a,b,c,1,facing); tri(model,a,c,d,1,facing)
   if facing then
    -- tri() may swap b and c to face the right way; remember the order it used.
    g.swapped=model[n+1].x2~=b[1] or model[n+1].y2~=b[2] or model[n+1].z2~=b[3]
   end
  end
 end
 st.screens[#st.screens+1]=g
 return g
end
M.grid=grid

---------------------------------------------------------------- frames
-- One frame from the converter: 13 colours (R,G,B bytes) then the pixels, two to a
-- byte, high half first. Returns {pal={0xRRGGBB x13}, px={colour number 0..12, ...},
-- lum={0..1 per colour}}.
function M.decode(s,w,h,ncol)
 ncol=ncol or #M.VIDEO
 local pal,lum={},{}
 for i=0,ncol-1 do
  local r,g,b=s:byte(i*3+1,i*3+3)
  pal[i+1]=r*65536+g*256+b
  lum[i+1]=(.299*r+.587*g+.114*b)/255
 end
 local px={}
 local o=ncol*3
 local n=w*h
 for i=1,math.ceil(n/2) do
  local v=s:byte(o+i)
  px[2*i-1]=math.floor(v/16)
  if 2*i<=n then px[2*i]=v%16 end
 end
 return {pal=pal,px=px,lum=lum}
end
function M.frameBytes(w,h,ncol) return (ncol or #M.VIDEO)*3+math.ceil(w*h/2) end

-- Paint a frame onto the loaded Pine3D models. `models[k]` is the collapsed model Pine3D
-- made for state.screens[k] (Pine3D object field 7). Colours go in field 11 of each
-- triangle; LANDSCAPE heights go in the y fields (2, 5, 8).
function M.paint(st,models,frame,C)
 local slots=st.slots
 if not slots then
  slots={}
  for i,n in ipairs(M.VIDEO) do slots[i-1]=C[n] end
  st.slots=slots
 end
 local px,lum=frame.px,frame.lum
 for k,g in ipairs(st.screens) do
  local m=models[k]
  local t=g.first
  local sx,sy=g.w/g.cols,g.h/g.rows
  local hs
  if g.height then
   -- Corner heights: the brightness of the pixel at that corner (edges reuse the
   -- nearest pixel), so bright parts of the picture rise into hills.
   hs={}
   for j=0,g.rows do
    local py=math.min(g.rows-1,j)
    for i=0,g.cols do
     local p=px[math.floor(py*sy)*g.w+math.floor(math.min(g.cols-1,i)*sx)+1] or 0
     hs[j*(g.cols+1)+i]=lum[p+1]*g.height
    end
   end
  end
  for j=0,g.rows-1 do
   local row=math.floor(j*sy)*g.w
   for i=0,g.cols-1 do
    local c=slots[px[row+math.floor(i*sx)+1] or 0]
    local t1,t2=m[t],m[t+1]
    t1[11]=c; t2[11]=c
    if hs then
     local A,B=hs[j*(g.cols+1)+i],hs[j*(g.cols+1)+i+1]
     local Cc,D=hs[(j+1)*(g.cols+1)+i+1],hs[(j+1)*(g.cols+1)+i]
     if g.swapped then
      t1[2],t1[5],t1[8]=A,Cc,B; t2[2],t2[5],t2[8]=A,D,Cc
     else
      t1[2],t1[5],t1[8]=A,B,Cc; t2[2],t2[5],t2[8]=A,Cc,D
     end
    end
    t=t+2
   end
  end
 end
end

---------------------------------------------------------------- views
M.list={}
local function add(v) M.list[#M.list+1]=v; M[v.id]=v end
function M.find(name)
 name=tostring(name):lower()
 local n=tonumber(name)
 if n and M.list[n] then return M.list[n],n end
 for i,v in ipairs(M.list) do if v.id==name then return v,i end end
end

-- A flat screen in the y-z plane at x=0, facing the camera at -x. Width 32 units,
-- height to match the video, bottom edge at `bottom`.
local SCREEN_W=32
local function flatScreen(st,w,h,bottom)
 local s=SCREEN_W/w
 local sh=h*s
 local m={}
 grid(st,m,w,h,w,h,function(i,j) return {0,bottom+sh-j*s,-SCREEN_W/2+i*s} end,{-1,0,0})
 obj(st,m,0,0,0)
 return sh
end
local function wave(t,period) return math.sin(t*2*math.pi/period) end

-- 1. THEATER: a big cinema screen between red curtains, rows of seats in front.
add{id='theater',name='THEATER',house={gray=0x6E0E1E,lightGray=0xE8B020},
 build=function(C,w,h)
  local st={objects={},screens={}}
  local sh=flatScreen(st,w,h,5)
  st.top=5+sh
  local set={}
  -- Gold frame round the screen.
  local z=SCREEN_W/2+.4
  line(set,{-.1,4.6,-z},{-.1,4.6,z},C.lightGray); line(set,{-.1,st.top+.4,-z},{-.1,st.top+.4,z},C.lightGray)
  line(set,{-.1,4.6,-z},{-.1,st.top+.4,-z},C.lightGray); line(set,{-.1,4.6,z},{-.1,st.top+.4,z},C.lightGray)
  -- Curtains: folds alternating red and black, both sides, and a pelmet across the top.
  for side=-1,1,2 do
   for k=0,4 do
    local z0,z1=side*(z+1+k*1.4),side*(z+1+(k+1)*1.4)
    quad(set,{-1-k*.3,0,z0},{-1-k*.3,st.top+4,z0},{-1-k*.3,st.top+4,z1},{-1-k*.3,0,z1},k%2==0 and C.gray or C.black,{-1,0,0})
   end
  end
  quad(set,{-1.2,st.top+1.2,-z-8},{-1.2,st.top+4,-z-8},{-1.2,st.top+4,z+8},{-1.2,st.top+1.2,z+8},C.gray,{-1,0,0},C.lightGray)
  -- Stage edge.
  quad(set,{-2,0,-z-8},{-2,2,-z-8},{-2,2,z+8},{-2,0,z+8},C.black,{-1,0,0})
  seg(set,{-2.05,2,-z-8},{-2.05,2,z+8},C.lightGray)
  obj(st,set,0,0,0)
  -- Seats: rows of seat backs, dark red with gold tops, in front of the camera.
  local seats={}
  for r=0,3 do
   local x=-10-r*3.2
   local y=r*.9
   for zz=-15,15,2.5 do
    local off=(r%2)*1.25
    quad(seats,{x,y,zz+off-1},{x,y+2,zz+off-1},{x,y+2,zz+off+1},{x,y,zz+off+1},C.gray,{-1,0,0})
    quad(seats,{x,y+2,zz+off-1},{x+.6,y+2,zz+off-1},{x+.6,y+2,zz+off+1},{x,y+2,zz+off+1},C.lightGray,{0,1,0})
   end
  end
  obj(st,seats,0,0,0)
  return st
 end,
 step=function(st,t)
  return {-30+wave(t,40)*1.5,7.5+wave(t,23)*.6,wave(t,31)*5},{0,st.top*.5,0}
 end}

-- 2. DRIVE-IN: the screen up on poles over a neon grid, a row of parked cars.
add{id='drivein',name='DRIVE-IN',house={gray=0x6A2CB0,lightGray=0xFF3FA4},
 build=function(C,w,h)
  local st={objects={},screens={}}
  local sh=flatScreen(st,w,h,7)
  st.top=7+sh
  local set={}
  -- Poles and a frame behind the screen.
  box(set,.3,0,-12,1,7,1,C.gray); box(set,.3,0,11,1,7,1,C.gray)
  line(set,{-.1,7,-16.3},{-.1,7,16.3},C.lightGray)
  line(set,{-.1,st.top+.3,-16.3},{-.1,st.top+.3,16.3},C.lightGray)
  -- Neon ground grid.
  for zz=-48,48,6 do seg(set,{-70,0,zz},{12,0,zz},C.lightGray) end
  for x=-70,12,6 do seg(set,{x,0,-48},{x,0,48},C.lightGray) end
  obj(st,set,0,0,0)
  -- Cars: a body and a cabin, facing the screen, two staggered rows.
  local cars={}
  for r=0,1 do
   for k=-2,2 do
    local x,zz=-16-r*9,k*7.5+(r==1 and 3.5 or 0)
    box(cars,x,.3,zz-1.4,5,1.2,2.8,C.gray,C.gray)
    box(cars,x+1.2,1.5,zz-1.1,2.4,1,2.2,C.black,C.gray)
   end
  end
  obj(st,cars,0,0,0)
  return st
 end,
 step=function(st,t)
  return {-44+wave(t,37)*2,8+wave(t,19),wave(t,29)*7},{0,st.top*.6,0}
 end}

-- 3. LANDSCAPE: the picture lies down like a map and its bright parts rise into hills.
add{id='landscape',name='LANDSCAPE',house={gray=0x101830,lightGray=0x30E8FF},
 build=function(C,w,h)
  local st={objects={},screens={}}
  local s=SCREEN_W/w
  st.len=h*s
  local m={}
  -- Row 0 (the top of the picture) is far away (big x), so the map reads upright.
  grid(st,m,w,h,w,h,function(i,j) return {st.len/2-j*s,0,-SCREEN_W/2+i*s} end,nil,6)
  obj(st,m,0,0,0)
  local set={}
  local L,Z=st.len/2+.5,SCREEN_W/2+.5
  seg(set,{-L,-.3,-Z},{L,-.3,-Z},C.lightGray); seg(set,{-L,-.3,Z},{L,-.3,Z},C.lightGray)
  seg(set,{-L,-.3,-Z},{-L,-.3,Z},C.lightGray); seg(set,{L,-.3,-Z},{L,-.3,Z},C.lightGray)
  obj(st,set,0,0,0)
  return st
 end,
 step=function(st,t)
  -- Swing round the front of the map, never far enough to see it from behind.
  local a=wave(t,48)*.6
  local r=25+wave(t,27)*2
  return {-math.cos(a)*r,15+wave(t,33)*2,math.sin(a)*r},{1,1,0}
 end}

-- 4. TV CUBE: a spinning box with the video on all four sides.
add{id='cube',name='TV CUBE',house={gray=0x141414,lightGray=0xFFD23F},
 build=function(C,w,h)
  local st={objects={},screens={}}
  -- Half as many squares per side, so four sides cost what one big screen does.
  local cols,rows=math.max(4,math.floor(w/2)),math.max(3,math.floor(h/2))
  local W=16; local H=W*h/w; local half=W/2
  local m={}
  local sides={
   {function(i,j) return {-half,H/2-j*H/rows,-half+i*W/cols} end,{-1,0,0}},
   {function(i,j) return {-half+i*W/cols,H/2-j*H/rows,half} end,{0,0,1}},
   {function(i,j) return {half,H/2-j*H/rows,half-i*W/cols} end,{1,0,0}},
   {function(i,j) return {half-i*W/cols,H/2-j*H/rows,-half} end,{0,0,-1}},
  }
  for _,sd in ipairs(sides) do grid(st,m,w,h,cols,rows,sd[1],sd[2]) end
  -- Lid and base in the house colour, edged in gold.
  quad(m,{-half,H/2,-half},{half,H/2,-half},{half,H/2,half},{-half,H/2,half},C.gray,{0,1,0},C.lightGray)
  quad(m,{-half,-H/2,-half},{half,-H/2,-half},{half,-H/2,half},{-half,-H/2,half},C.gray,{0,-1,0},C.lightGray)
  st.cube=obj(st,m,0,0,0)
  -- A gold ring on the floor under it.
  local ring={}
  for k=0,23 do
   local a,b=k*math.pi/12,(k+1)*math.pi/12
   line(ring,{math.cos(a)*14,-H/2-3,math.sin(a)*14},{math.cos(b)*14,-H/2-3,math.sin(b)*14},C.lightGray)
  end
  obj(st,ring,0,0,0)
  return st
 end,
 step=function(st,t)
  st.cube.ry=t*.35
  st.cube.y=wave(t,9)*.8
  return {-30,4+wave(t,21)*2,0},{0,-1,0}
 end}

-- 5. BIG SCREEN: no set, the picture fills the monitor. Easiest to watch.
add{id='big',name='BIG SCREEN',house={gray=0x000000,lightGray=0xFFFFFF},
 build=function(C,w,h)
  local st={objects={},screens={}}
  st.sh=flatScreen(st,w,h,0)
  return st
 end,
 step=function(st,t,aspect)
  -- Close enough that the picture fills the width (or the height, if the monitor is
  -- wider than the video). Pine3D's field of view (70 degrees) is across the width.
  aspect=aspect or 1.5
  local k=math.tan(math.rad(35))
  local d=math.max(SCREEN_W/2/k,st.sh/2*aspect/k)*1.02
  return {-d,st.sh/2,0},{0,st.sh/2,0}
 end}

-- 6. FULL SCREEN: no 3D at all. The video's own pixels, drawn straight onto the
-- monitor with the 2x3 block characters (each block is square), as big as fits with
-- the right shape, black bars at the sides or top. The most faithful picture.
add{id='screen',name='FULL SCREEN',flat=true,house={gray=0x000000,lightGray=0xFFFFFF}}

-- For FULL SCREEN: one frame as monitor rows. Returns a list of {text,fg,bg} strings
-- for term.blit, W characters wide, H rows. C is the colours table.
local HEX='0123456789abcdef'
local function blitChar(c) local k=0 while c>1 do c=c/2; k=k+1 end return HEX:sub(k+1,k+1) end
function M.cells(frame,fw,fh,W,H,C,cache)
 cache=cache or {}
 if cache.key~=table.concat({fw,fh,W,H},' ') then
  -- Which video column/row each block-pixel shows (-1: the black bars).
  local SW,SH=W*2,H*3
  local s=math.min(SW/fw,SH/fh)
  local dw,dh=math.floor(fw*s+.5),math.floor(fh*s+.5)
  local ox,oy=math.floor((SW-dw)/2),math.floor((SH-dh)/2)
  local xs,ys={},{}
  for x=0,SW-1 do local v=math.floor((x-ox)/s) xs[x]=(x>=ox and x<ox+dw) and math.min(fw-1,v) or -1 end
  for y=0,SH-1 do local v=math.floor((y-oy)/s) ys[y]=(y>=oy and y<oy+dh) and math.min(fh-1,v)*fw or -1 end
  cache.key,cache.xs,cache.ys=table.concat({fw,fh,W,H},' '),xs,ys
  cache.hex={}
  for i,n in ipairs(M.VIDEO) do cache.hex[i-1]=blitChar(C[n]) end
  cache.hex[-1]=blitChar(C.black)
 end
 local xs,ys,hex=cache.xs,cache.ys,cache.hex
 local px,pal=frame.px,frame.pal
 local rgb={[-1]=0}
 for i=0,#M.VIDEO-1 do rgb[i]=pal[i+1] or 0 end
 local function dist(a,b)
  local x,y=rgb[a],rgb[b]
  local dr=math.floor(x/65536)-math.floor(y/65536)
  local dg=math.floor(x/256)%256-math.floor(y/256)%256
  local db=x%256-y%256
  return dr*dr*3+dg*dg*4+db*db*2
 end
 local rows={}
 local v={}
 local char,space=string.char,' '
 for cy=0,H-1 do
  local tx,fx,bx={},{},{}
  local r0,r1,r2=ys[cy*3],ys[cy*3+1],ys[cy*3+2]
  for cx=0,W-1 do
   local a,b=xs[cx*2],xs[cx*2+1]
   -- The six block-pixels: left, right of each of the three rows.
   v[1]=(a<0 or r0<0) and -1 or px[r0+a+1] or 0
   v[2]=(b<0 or r0<0) and -1 or px[r0+b+1] or 0
   v[3]=(a<0 or r1<0) and -1 or px[r1+a+1] or 0
   v[4]=(b<0 or r1<0) and -1 or px[r1+b+1] or 0
   v[5]=(a<0 or r2<0) and -1 or px[r2+a+1] or 0
   v[6]=(b<0 or r2<0) and -1 or px[r2+b+1] or 0
   local c1=v[6]
   local same=true
   for k=1,5 do if v[k]~=c1 then same=false break end end
   local i=cx+1
   if same then
    tx[i],fx[i],bx[i]=space,hex[c1],hex[c1]
   else
    -- Two colours a block: the bottom-right one is the background; the most common
    -- other one the foreground; any third colour goes to the nearer of the two.
    local count,c2,best={},nil,0
    for k=1,5 do local c=v[k] if c~=c1 then count[c]=(count[c] or 0)+1 if count[c]>best then best,c2=count[c],c end end end
    local bits=0
    for k=1,5 do
     local c=v[k]
     if c==c2 or (c~=c1 and dist(c,c2)<dist(c,c1)) then bits=bits+2^(k-1) end
    end
    tx[i],fx[i],bx[i]=char(128+bits),hex[c2],hex[c1]
   end
  end
  rows[cy+1]={table.concat(tx),table.concat(fx),table.concat(bx)}
 end
 return rows,cache
end

return M
