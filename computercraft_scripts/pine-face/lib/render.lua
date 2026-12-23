local pine=require("vendor.Pine3D")
local world=require("lib.world")
local ui=require("lib.ui")
local render={}
local C=colors
local function tri(a,b,c,color)
  return {x1=a[1],y1=a[2],z1=a[3],x2=b[1],y2=b[2],z2=b[3],x3=c[1],y3=c[2],z3=c[3],c=color,forceRender=true}
end
local function quad(m,a,b,c,d,color)
  m[#m+1]=tri(a,b,c,color);m[#m+1]=tri(a,c,d,color)
end
local function cube(m,x0,y0,z0,x1,y1,z1,color)
  local p={{x0,y0,z0},{x1,y0,z0},{x1,y1,z0},{x0,y1,z0},{x0,y0,z1},{x1,y0,z1},{x1,y1,z1},{x0,y1,z1}}
  for _,f in ipairs({{1,2,3,4},{5,6,7,8},{1,2,6,5},{4,3,7,8},{1,4,8,5},{2,3,7,6}}) do
    quad(m,p[f[1]],p[f[2]],p[f[3]],p[f[4]],color)
  end
  return m
end
render.EYE=.45
-- A faceted Smiley ball facing +x, centred at eye height so faces meet you eye to eye.
local function smiley(color)
  local m={};local R=.42;local cy=render.EYE;local slices,stacks=8,4
  local function at(i,j)
    local lat=math.pi*(j/stacks-.5);local lon=2*math.pi*i/slices
    return {math.cos(lat)*math.cos(lon)*R,cy+math.sin(lat)*R,math.cos(lat)*math.sin(lon)*R}
  end
  for j=0,stacks-1 do for i=0,slices-1 do
    local a,b,c,d=at(i,j),at(i+1,j),at(i+1,j+1),at(i,j+1)
    if j==0 then m[#m+1]=tri(a,c,d,color) elseif j==stacks-1 then m[#m+1]=tri(a,b,c,color)
    else quad(m,a,b,c,d,color) end
  end end
  local f=R*.97
  cube(m,f-.02,cy+.05,-.14,f+.04,cy+.17,-.06,C.black)
  cube(m,f-.02,cy+.05,.06,f+.04,cy+.17,.14,C.black)
  cube(m,f-.03,cy-.16,-.13,f+.03,cy-.1,.13,C.black)
  cube(m,f-.06,cy-.12,-.19,f+.02,cy-.04,-.12,C.black)
  cube(m,f-.06,cy-.12,.12,f+.02,cy-.04,.19,C.black)
  return m
end
local seatColor={C.yellow,C.cyan,C.lime,C.red}
render.seatColor=seatColor
local smileys,shielded={},{}
for i,c in ipairs(seatColor) do smileys[i]=smiley(c);shielded[i]=smiley(C.white) end
local bulletModel=cube({},-.1,render.EYE-.1,-.1,.1,render.EYE+.1,.1,C.white)
local rapidBulletModel=cube({},-.06,render.EYE-.06,-.06,.06,render.EYE+.06,.06,C.orange)
-- The rapid-fire pickup: a spinning orange diamond with a white cap, floating at eye height.
local function diamond(top,bottom)
  local m={};local cy=render.EYE;local r=.2;local h=.24
  local ring={{r,cy,0},{0,cy,r},{-r,cy,0},{0,cy,-r}}
  for i=1,4 do
    local a,b=ring[i],ring[i%4+1]
    m[#m+1]=tri(a,b,{0,cy+h,0},i%2==0 and C.white or top)
    m[#m+1]=tri(b,a,{0,cy-h,0},bottom)
  end
  return m
end
local pickupModel=diamond(C.yellow,C.orange)
-- A health pack: a white box with a red cross on every side, sitting on the floor.
local function healthPack()
  local m=cube({},-.16,0,-.16,.16,.3,.16,C.white)
  -- A cross on each side: bars just proud of the faces, and one on the lid.
  cube(m,-.12,.11,-.165,.12,.19,.165,C.red);cube(m,-.04,.03,-.165,.04,.27,.165,C.red)
  cube(m,-.165,.11,-.12,.165,.19,.12,C.red);cube(m,-.165,.03,-.04,.165,.27,.04,C.red)
  cube(m,-.12,.3,-.04,.12,.305,.04,C.red);cube(m,-.04,.3,-.12,.04,.305,.12,C.red)
  return m
end
local healthModel=healthPack()
-- Wall face on the shared edge between a wall tile and the open tile (ox,oz) beside it.
-- Wall styles: blue tech, tan stone and hot rust, each a base strip, a body and a trim.
-- Stone and rust are taller-looking because their trim is thin.
local wallStyles={
  ["#"]={{0,.08,C.purple},{.08,.82,C.blue},{.82,1,C.lightBlue}},
  ["%"]={{0,.12,C.brown},{.12,.92,C.magenta},{.92,1,C.lightGray}},
  ["&"]={{0,.1,C.pink},{.1,.9,C.green},{.9,1,C.orange}},
}
local function wallFace(dx,dz,bands)
  local m={}
  local function pt(s,y)
    if dx~=0 then return {dx*.5,y,s} else return {s,y,dz*.5} end
  end
  for _,band in ipairs(bands) do
    quad(m,pt(-.5,band[1]),pt(.5,band[1]),pt(.5,band[2]),pt(-.5,band[2]),band[3])
  end
  return m
end
local faceModels={}
for style,bands in pairs(wallStyles) do
  for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}}) do faceModels[style..d[1]..","..d[2]]=wallFace(d[1],d[2],bands) end
end
local function floorTile(color)
  local m={};quad(m,{-.5,0,-.5},{.5,0,-.5},{.5,0,.5},{-.5,0,.5},color);return m
end
-- Plain floors are a grey checker; hot floors a dark red and rust checker.
local floorModels={["."]={floorTile(C.gray),floorTile(C.brown)},[","]={floorTile(C.pink),floorTile(C.green)}}
local function savePalette(t)
  local saved={}
  if t.getPaletteColor then for i=0,15 do
    local ok,r,g,b=pcall(t.getPaletteColor,2^i)
    if ok then saved[i]={r,g,b} end
  end end
  return saved
end
render.palette={
  [C.black]={.03,.03,.08},[C.white]={.97,.97,.97},[C.yellow]={1,.86,.1},
  [C.cyan]={.15,.85,.9},[C.lime]={.35,.9,.3},[C.red]={.95,.25,.3},
  [C.gray]={.24,.25,.3},[C.brown]={.32,.33,.4},[C.lightGray]={.6,.62,.68},
  [C.blue]={.16,.28,.78},[C.lightBlue]={.45,.65,1},[C.purple]={.3,.16,.55},
  [C.orange]={1,.55,.15},[C.pink]={.55,.08,.12},
  [C.magenta]={.62,.5,.34},[C.green]={.5,.17,.08},
}
local VIEW=8
function render.new(target)
  local t=target or term.current();local oldTerm=term.current()
  local saved=savePalette(t);local oldFg,oldBg=t.getTextColor(),t.getBackgroundColor()
  if t.setPaletteColor then for c,rgb in pairs(render.palette) do pcall(t.setPaletteColor,c,rgb[1],rgb[2],rgb[3]) end end
  -- Hidden back buffer: each frame is composed here and shown in one pass. Drawing straight
  -- on the monitor let players see the screen blank between frames, as a flicker.
  local screen=t;local oldW,oldH=screen.getSize()
  t=window.create(screen,1,1,oldW,oldH,false);term.redirect(t)
  local layout=ui.layout(oldW,oldH)
  local scene=layout.scene
  local frame=pine.newFrame(scene.x,scene.y,scene.w,scene.h)
  frame:setBackgroundColor(C.black);frame:setFoV(ui.FOV)
  local closed=false;local api={buttons={}}
  -- Static geometry is built once; each frame only picks what is near and in front.
  local walls,floors,players,bullets=nil,nil,{},{}
  local builtArena,pickup,packs
  local function build(state)
    walls,floors={},{}
    for z=1,state.height do for x=1,state.width do
      if world.tile(state,x,z)=="#" then
        for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}}) do
          if world.tile(state,x+d[1],z+d[2])~="#" then
            local style=world.look(state,x,z);if not wallStyles[style] then style="#" end
            walls[#walls+1]={x=x+d[1]*.5,z=z+d[2]*.5,nx=d[1],nz=d[2],
              obj=frame:newObject(faceModels[style..d[1]..","..d[2]],x,0,z)}
          end
        end
      else
        local pair=floorModels[world.look(state,x,z)] or floorModels["."]
        floors[#floors+1]={x=x,z=z,obj=frame:newObject(pair[(x+z)%2+1],x,0,z)}
      end
    end end
    for i=1,world.SEATS do
      players[i]={normal=frame:newObject(smileys[i],0,0,0),shield=frame:newObject(shielded[i],0,0,0)}
    end
    for i=1,world.SEATS*world.RAPID_SHOTS do
      bullets[i]={normal=frame:newObject(bulletModel,0,0,0),rapid=frame:newObject(rapidBulletModel,0,0,0)}
    end
    pickup=state.pickup and frame:newObject(pickupModel,state.pickup.x,0,state.pickup.z)
    packs={}
    for i,h in ipairs(state.health or {}) do packs[i]=frame:newObject(healthModel,h.x,0,h.z) end
  end
  local function drawScene(view)
    local s=view.state;local me=s.players[view.mySeat or 1]
    if not walls or builtArena~=s.arena then build(s);builtArena=s.arena end
    local yaw=math.rad(me.yaw);local fx,fz=math.cos(yaw),math.sin(yaw)
    local cx,cz=me.x-fx*.05,me.z-fz*.05
    local objects={}
    local function ahead(x,z,slack)
      local dx,dz=x-cx,z-cz
      return dx*dx+dz*dz<VIEW*VIEW and dx*fx+dz*fz>-slack
    end
    for _,f in ipairs(floors) do if ahead(f.x,f.z,.8) then objects[#objects+1]=f.obj end end
    for _,w in ipairs(walls) do
      if ahead(w.x,w.z,.8) and (cx-w.x)*w.nx+(cz-w.z)*w.nz>0 then objects[#objects+1]=w.obj end
    end
    for i,p in ipairs(s.players) do
      if i~=view.mySeat and p.alive and ahead(p.x,p.z,.4) then
        local o=(p.shield or 0)>0 and s.tick%2==0 and players[i].shield or players[i].normal
        o:setPos(p.x,0,p.z);o:setRot(0,-math.rad(p.yaw),0)
        objects[#objects+1]=o
      end
    end
    local used=0
    for _,b in ipairs(s.bullets) do
      if used<#bullets and ahead(b.x,b.z,.2) then
        used=used+1
        local owner=s.players[b.owner]
        local o=owner and (owner.rapid or 0)>0 and bullets[used].rapid or bullets[used].normal
        o:setPos(b.x,0,b.z);objects[#objects+1]=o
      end
    end
    local pk=s.pickup
    if pickup and pk and pk.ready and ahead(pk.x,pk.z,.4) then
      pickup:setPos(pk.x,math.sin(s.tick*.4)*.05,pk.z);pickup:setRot(0,s.tick*.35,0)
      objects[#objects+1]=pickup
    end
    for i,h in ipairs(s.health or {}) do
      if h.ready and packs[i] and ahead(h.x,h.z,.4) then packs[i]:setRot(0,s.tick*.2,0);objects[#objects+1]=packs[i] end
    end
    local flash=false
    for _,e in ipairs(s.events or {}) do if e.seat==view.mySeat and (e.kind=="hit" or e.kind=="tag") then flash=true end end
    frame:setBackgroundColor(flash and C.pink or C.black)
    frame:setCamera({x=cx,y=render.EYE+.05,z=cz,rotX=-90,rotY=me.yaw,rotZ=0})
    frame:drawObjects(objects);frame:drawBuffer()
    return #objects
  end
  function api:draw(view)
    if closed then return end
    local tw,th=screen.getSize()
    if tw~=oldW or th~=oldH then oldW,oldH=tw,th;t.reposition(1,1,tw,th) end
    local layout=ui.layout(tw,th,view)
    self.buttons=layout.buttons
    local sc=layout.scene
    if sc and (sc.x~=scene.x or sc.y~=scene.y or sc.w~=scene.w or sc.h~=scene.h) then
      scene=sc;frame:setSize(sc.x,sc.y,sc.w,sc.h)
    end
    t.setBackgroundColor(C.black);t.setTextColor(C.white);t.clear()
    local count
    if layout.showScene and view.state then count=drawScene(view) end
    ui.draw(t,view,layout)
    t.setVisible(true);t.setVisible(false)
    return count
  end
  function api:close()
    if closed then return end;closed=true
    if frame and frame.buffer and frame.buffer.blitWin then pcall(frame.buffer.blitWin.setVisible,false) end
    t=screen
    if t.setPaletteColor then for i,rgb in pairs(saved) do pcall(t.setPaletteColor,2^i,rgb[1],rgb[2],rgb[3]) end end
    pcall(t.setTextColor,oldFg);pcall(t.setBackgroundColor,oldBg)
    t.clear();t.setCursorPos(1,1);if term.redirect then term.redirect(oldTerm) end
  end
  return api
end
return render
