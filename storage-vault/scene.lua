-- Storage Vault: the 3D scene and its camera director, with no CC:Tweaked calls, so
-- tests can run it anywhere.
--
-- The Refined Storage disk drive stands in the middle with its 8 disks lit by how full
-- the network is. Behind it, a skyline of crate towers, one per item you hold the most
-- of: each crate is 10 times more items than the one below it, so a tower of 6 crates is
-- about a million. When an item's count changes, little cubes fly between its tower and
-- the drive: into the drive when you stored more, out when you took some.
--
-- The look is the cyberspace city from Hackers (1995): a black void, a glowing blue
-- grid for a floor, dark towers traced in neon edges, and a drive that glows cyan.
--
-- A director cuts between shots like a sports broadcast: a slow orbit of the whole
-- vault, a close-up of the drive, then close-ups of the items that changed most.
local M={}

---------------------------------------------------------------- meshes
local function sub(a,b) return {a[1]-b[1],a[2]-b[2],a[3]-b[3]} end
local function cross(a,b) return {a[2]*b[3]-a[3]*b[2],a[3]*b[1]-a[1]*b[3],a[1]*b[2]-a[2]*b[1]} end
local function dot(a,b) return a[1]*b[1]+a[2]*b[2]+a[3]*b[3] end
local function tri(m,a,b,c,color,facing)
 if facing and dot(cross(sub(b,a),sub(c,a)),facing)<0 then b,c=c,b end
 m[#m+1]={x1=a[1],y1=a[2],z1=a[3],x2=b[1],y2=b[2],z2=b[3],x3=c[1],y3=c[2],z3=c[3],c=color,forceRender=not facing}
end
local function quad(m,a,b,c,d,color,facing) tri(m,a,b,c,color,facing); tri(m,a,c,d,color,facing) end
-- Box from (x,y,z) to (x+sx,y+sy,z+sz). top/side colours optional.
local function box(m,x,y,z,sx,sy,sz,c,top,side)
 local x2,y2,z2=x+sx,y+sy,z+sz
 quad(m,{x,y,z},{x,y2,z},{x,y2,z2},{x,y,z2},c,{-1,0,0})
 quad(m,{x2,y,z},{x2,y2,z},{x2,y2,z2},{x2,y,z2},side or c,{1,0,0})
 quad(m,{x,y2,z},{x2,y2,z},{x2,y2,z2},{x,y2,z2},top or c,{0,1,0})
 quad(m,{x,y,z},{x2,y,z},{x2,y2,z},{x,y2,z},side or c,{0,0,-1})
 quad(m,{x,y,z2},{x2,y,z2},{x2,y2,z2},{x,y2,z2},side or c,{0,0,1})
end
M.box=box
-- Give every triangle from index `from` on a glowing edge colour (Pine3D draws a
-- triangle's outlineColor around it).
local function glow(m,from,edge)
 for i=from,#m do m[i].outlineColor=edge end
end
M.glow=glow

---------------------------------------------------------------- items
-- Colours for common items; anything else gets a steady colour from its name.
M.itemColors={
 iron='lightGray',gold='yellow',diamond='cyan',emerald='lime',redstone='red',lapis='blue',
 coal='gray',cobble='gray',stone='lightGray',deepslate='gray',dirt='brown',log='brown',plank='orange',
 copper='orange',quartz='white',amethyst='purple',obsidian='purple',sand='yellow',glass='lightBlue',
 netherrack='red',wool='white',bone='white',string='white',slime='lime',ender='green',
}
local SPARE={'orange','magenta','lightBlue','yellow','lime','pink','cyan','purple','red','green'}
-- Dull colours swapped for bright ones, so every tower glows against the black.
M.neon={gray='white',lightGray='white',black='white',brown='orange',blue='lightBlue',green='lime'}
local function bright(name) return M.neon[name] or name end
function M.colorName(id)
 id=tostring(id or '')
 local short=id:match(':(.+)$') or id
 -- Longest names first, so "redstone" wins over "stone".
 local names={}; for key in pairs(M.itemColors) do names[#names+1]=key end
 table.sort(names,function(a,b) if #a~=#b then return #a>#b end return a<b end)
 for _,key in ipairs(names) do if short:find(key,1,true) then return bright(M.itemColors[key]) end end
 local h=0; for i=1,#id do h=(h*31+id:byte(i))%997 end
 return bright(SPARE[h%#SPARE+1])
end
-- "minecraft:cobbled_deepslate" -> "COBBLED DEEPSLATE"
function M.pretty(item)
 if item.label and item.label~='' then return (item.label:gsub('[%[%]]','')):upper() end
 local short=tostring(item.name or '?'):match(':(.+)$') or tostring(item.name or '?')
 return (short:gsub('_',' ')):upper()
end
-- 1234 -> "1,234"; 1234567 -> "1.2M"
function M.amount(n)
 n=math.floor(n or 0)
 local sign=n<0 and '-' or ''; n=math.abs(n)
 if n>=1e9 then return sign..('%.1fB'):format(n/1e9) end
 if n>=1e6 then return sign..('%.1fM'):format(n/1e6) end
 local s=tostring(n)
 while true do local k; s,k=s:gsub('^(%d+)(%d%d%d)','%1,%2'); if k==0 then break end end
 return sign..s
end
-- Crates in a tower: one for 1-9 items, two for 10-99, and so on (at most 7).
function M.crates(count)
 if not count or count<1 then return 0 end
 return math.min(7,math.floor(math.log(count,10))+1)
end
M.crate=.9

---------------------------------------------------------------- layout
M.towerMax=8
M.radius=6.2
-- Where tower k of n stands: an arc behind the drive, biggest in the middle.
function M.towerSpot(k,n)
 local order={}; local mid=(n+1)/2
 -- 1 in the middle, then alternate right and left.
 local slot
 if k==1 then slot=math.ceil(mid) else
  local step=math.floor(k/2)
  slot=math.ceil(mid)+(k%2==0 and step or -step)
 end
 slot=math.max(1,math.min(n,slot))
 local spread=math.min(150,n*22)
 local a=n>1 and math.rad(-spread/2+(slot-1)*spread/(n-1)) or 0
 return 1.2+math.cos(a)*M.radius*.7,math.sin(a)*M.radius
end
-- How full disk k of 8 is when the whole network is `fill` full.
function M.diskFill(k,fill)
 if not fill then return nil end
 return math.max(0,math.min(1,fill*8-(k-1)))
end
function M.ledColor(f)
 if f==nil then return 'lightBlue' end
 if f<=0 then return 'gray' end
 if f>=1 then return 'red' end
 if f>=.75 then return 'yellow' end
 return 'lime'
end
M.drive={x=-1,y=0,z=-1.6,sx=2,sy=4,sz=3.2}

-- Build every model for a storage reading. s = {items={{name,label,count,change}},
-- fill=0..1 or nil, online=bool}. C is the colours table (colors in CC).
function M.build(s,C)
 local out={floor={},drive={},towers={},cube={}}
 -- Floor: a black plane traced with a blue grid that runs off into the dark.
 for i=-5,5 do for j=-5,5 do
  quad(out.floor,{i*2,0,j*2},{i*2+2,0,j*2},{i*2+2,0,j*2+2},{i*2,0,j*2+2},C.black,{0,1,0})
 end end
 glow(out.floor,1,C.blue)
 -- The drive: a black cabinet traced in cyan, with a glowing top and 8 disks on its front.
 local d=M.drive
 box(out.drive,d.x,d.y,d.z,d.sx,d.sy,d.sz,C.black,C.cyan,C.black)
 glow(out.drive,1,C.cyan)
 quad(out.drive,{d.x,d.sy+.01,d.z+.3},{d.x+d.sx,d.sy+.01,d.z+.3},{d.x+d.sx,d.sy+.01,d.z+d.sz-.3},{d.x,d.sy+.01,d.z+d.sz-.3},C.lightBlue,{0,1,0})
 for k=1,8 do
  local col=(k-1)%2; local row=math.floor((k-1)/2)
  local y=d.sy-.5-row*.9; local z=d.z+.35+col*1.35
  box(out.drive,d.x-.02,y-.6,z,.02,.6,1.15,C.black)
  local f=M.diskFill(k,s.fill)
  if s.online==false then f=0 end
  -- The disk itself sticks out of the slot, and its light shows its fill.
  box(out.drive,d.x-.25,y-.5,z+.1,.25,.4,.75,C.lightGray,C.white)
  box(out.drive,d.x-.3,y-.45,z+.9,.3,.3,.15,C[M.ledColor(f)])
 end
 -- Towers.
 local n=math.min(M.towerMax,#(s.items or {}))
 out.spots={}
 for k=1,n do
  local it=s.items[k]; local m={}
  local c=C[M.colorName(it.name)] or C.white
  local crates=M.crates(it.count)
  for i=1,crates do
   -- Dark crates traced in the item's neon colour, each with a glowing lid, so the
   -- count of crates still reads.
   box(m,-.45,(i-1)*M.crate,-.45,.9,M.crate-.08,.9,C.gray,c,C.gray)
  end
  glow(m,1,c)
  local x,z=M.towerSpot(k,n)
  out.towers[k]={model=m,x=x,z=z,height=crates*M.crate,item=it}
  out.spots[k]={x=x,z=z,height=crates*M.crate,name=it.name}
 end
 box(out.cube,-.15,-.15,-.15,.3,.3,.3,C.white)
 -- A yellow plate on the floor marks the item the camera is showing.
 out.spotlight={}
 quad(out.spotlight,{-.85,.02,-.85},{.85,.02,-.85},{.85,.02,.85},{-.85,.02,.85},C.yellow,{0,1,0})
 return out
end

---------------------------------------------------------------- flying cubes
-- Cubes for one scan: for each tower whose count changed, a few cubes between the
-- drive's top and the tower, spread over `period` seconds.
function M.flights(spots,items,now,period)
 local out={}
 for k,spot in ipairs(spots) do
  local change=items[k].change or 0
  if change~=0 then
   local n=math.min(6,M.crates(math.abs(change)))
   local top={M.drive.x+M.drive.sx/2,M.drive.sy+.3,M.drive.z+M.drive.sz/2}
   local at={spot.x,spot.height+.4,spot.z}
   for i=1,n do
    local from,to=at,top
    if change<0 then from,to=top,at end
    out[#out+1]={from=from,to=to,t0=now+(i-1)*period/(n+1),dur=1.1,color=M.colorName(items[k].name)}
   end
  end
 end
 return out
end
function M.flightPos(f,now)
 local u=(now-f.t0)/f.dur
 if u<0 or u>1 then return nil end
 local e=u*u*(3-2*u)
 local p={}
 for i=1,3 do p[i]=f.from[i]+(f.to[i]-f.from[i])*e end
 p[2]=p[2]+math.sin(math.pi*u)*2.2
 return p
end

---------------------------------------------------------------- director
M.shotTime=6
M.push=.7 -- seconds of the punch-in at the start of each shot
-- The running order: wide, drive, then the items that changed most (or the biggest).
function M.shots(s)
 local list={{kind='wide'},{kind='drive'}}
 local n=math.min(M.towerMax,#(s.items or {}))
 local order={}
 for k=1,n do order[#order+1]=k end
 table.sort(order,function(a,b)
  local ca,cb=math.abs(s.items[a].change or 0),math.abs(s.items[b].change or 0)
  if ca~=cb then return ca>cb end
  return a<b
 end)
 -- Shots name the item, so a new reading that reorders the towers can't mix them up.
 for i=1,math.min(3,#order) do list[#list+1]={kind='item',name=s.items[order[i]].name} end
 return list
end
local function lerp3(a,b,u) return {a[1]+(b[1]-a[1])*u,a[2]+(b[2]-a[2])*u,a[3]+(b[3]-a[3])*u} end
-- Camera {eye, target} for a shot, t seconds in.
-- The tower or item a shot is about, by name.
function M.find(list,name)
 for i,v in ipairs(list or {}) do if v.name==name then return v,i end end
end
function M.camera(shot,t,spots)
 local eye,target
 if shot.kind=='wide' then
  local a=math.rad(180+math.sin(t*.18)*55)
  target={2,1.8,0}
  eye={target[1]+math.cos(a)*15,7.5,target[3]+math.sin(a)*15}
 elseif shot.kind=='drive' then
  local d=M.drive
  target={d.x,d.sy*.55,d.z+d.sz/2}
  -- A slow swing around the front of the drive.
  local a=math.rad(180+math.sin(t*.45)*35)
  eye={d.x+math.cos(a)*6.5,d.sy*.75,target[3]+math.sin(a)*6.5}
 else
  -- From outside the ring, looking past the tower at the drive behind it.
  local s=M.find(spots,shot.name) or {x=0,z=0,height=1}
  target={s.x,math.max(.8,s.height*.55),s.z}
  local dx,dz=s.x-1.2,s.z
  local len=math.sqrt(dx*dx+dz*dz); if len<.1 then dx,dz,len=1,0,1 end
  dx,dz=dx/len,dz/len
  local a=math.sin(t*.4)*.6
  local ox,oz=dx*math.cos(a)-dz*math.sin(a),dx*math.sin(a)+dz*math.cos(a)
  local back=4.2+s.height*.6
  eye={s.x+ox*back,s.height*.8+1.4,s.z+oz*back}
 end
 -- Broadcast punch-in: start further out and snap to the shot.
 if t<M.push then
  local u=1-t/M.push; u=u*u
  eye=lerp3(eye,lerp3(target,eye,1.6),u)
 end
 return eye,target
end
-- Words under the picture for a shot: two big lines.
function M.caption(shot,s)
 if shot.kind=='item' then
  local it=M.find(s.items,shot.name)
  if it then
   local change=it.change or 0
   local delta=change>0 and ('  +'..M.amount(change)) or change<0 and ('  '..M.amount(change)) or ''
   return M.pretty(it),M.amount(it.count)..delta
  end
 end
 if s.online==false then
  if s.why=='link' then return 'BRIDGE NOT LINKED','TOUCH IT TO RS CABLE' end
  if s.why=='power' then return 'STORAGE HAS NO POWER','POWER THE CONTROLLER' end
  return 'STORAGE OFFLINE','CHECK THE CONTROLLER'
 end
 local kinds=#(s.items or {})
 local second=M.amount(s.total or 0)..' ITEMS  '..kinds..' KINDS'
 if s.fill then return ('STORAGE %d%% FULL'):format(math.floor(s.fill*100+.5)),second end
 return 'STORAGE VAULT',second
end
return M
