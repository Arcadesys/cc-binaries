-- Pine Arcade screen: a Pine3D carousel of emblems on pedestals, big < and > tabs on its
-- edges, three text rows, then a row of tall touch buttons (PLAY first and widest).
-- Camera on -x looking +x; +z is screen right.
local pine=require('derby.vendor.Pine3D')
local mesh=require('casino.mesh')
local emblems=require('pinearcade.emblems')
local exit=require('pinearcade.exit')
local M={}
M.minW,M.minH=26,16
M.spacing=3.3
local function line(t,y,text,fg,bg,center)
 local w,h=t.getSize(); if y>h or y<1 then return end
 if center then text=string.rep(' ',math.max(0,math.floor((w-#text)/2)))..text end
 t.setCursorPos(1,y); t.setBackgroundColor(bg or colors.black); t.setTextColor(fg or colors.white)
 t.write((text..string.rep(' ',w)):sub(1,w))
end
-- Rows the touch buttons take: 2 on small screens, 3 when there's room.
function M.barRows(h) if h>=24 then return 3 end return 2 end
-- Rows the 3D view takes (from row 2).
function M.sceneRows(h) return math.max(1,h-4-M.barRows(h)) end
-- Button rectangles: options {{label, press, weight?, tone?}...}, widths by weight, one
-- blank column between buttons. A button with an empty label is left out.
function M.buttons(w,h,options)
 local list,total={},0
 for _,o in ipairs(options or {}) do if o.label and o.label~='' then list[#list+1]=o; total=total+(o.weight or 1) end end
 local out={}; if #list==0 then return out end
 local free=w-(#list-1); local x=1; local used=0
 for k,o in ipairs(list) do
  used=used+(o.weight or 1)
  local x2=k==#list and w or math.floor(free*used/total+.5)+(k-1)
  out[#out+1]={x1=x,x2=x2,y1=h-M.barRows(h)+1,y2=h,option=o}
  x=x2+2
 end
 return out
end
-- Light-on-dark or dark-on-light pairs; the words carry the meaning, colour only helps.
M.tones={go={colors.black,colors.lime},plain={colors.black,colors.white},boot={colors.black,colors.yellow},off={colors.white,colors.red}}
-- The big < and > tabs on the 3D view's edges (browse only).
function M.tabs(w,h)
 local tw=w>=60 and 5 or 3; local th=math.min(M.sceneRows(h),M.sceneRows(h)>=9 and 5 or 3)
 local y1=2+math.floor((M.sceneRows(h)-th)/2)
 return {{x1=1,x2=tw,y1=y1,y2=y1+th-1,text='<'},{x1=w-tw+1,x2=w,y1=y1,y2=y1+th-1,text='>'}}
end
-- Ring radius that keeps neighbours M.spacing apart.
function M.radius(n) return n<2 and 0 or M.spacing/(2*math.sin(math.pi/math.max(3,n))) end
-- items: {name, title, ...}. Models are built once and swapped when the boot choice moves.
function M.new(t,items)
 assert(t.isColor(),'Pine Arcade needs an advanced colour computer or monitor')
 local old=term.redirect(t)
 local w,h=t.getSize()
 local f=pine.newFrame(1,2,w,M.sceneRows(h)); f:setBackgroundColor(colors.black)
 local floor={}
 mesh.quad(floor,{-40,-.36,-40},{40,-.36,-40},{40,-.36,40},{-40,-.36,40},colors.black,{0,1,0})
 local floorObj=f:newObject(floor,0,0,0)
 local pedestals={plain=emblems.pedestal(false),lit=emblems.pedestal(true)}
 local slots={}
 for k,item in ipairs(items) do
  slots[k]={item=item,model={},emblem=f:newObject(emblems.model(item.name,item.title,false),0,0,0),stand=f:newObject(pedestals.plain,0,0,0)}
  if item.name=='boot' then slots[k].litModel=emblems.model('boot',nil,true); slots[k].plainModel=emblems.model('boot',nil,false) end
 end
 term.redirect(old)
 local api={frame=f}
 -- v: angle (ring rotation, radians), selected, spin, zoom 0..1, boot (name lit),
 -- title, subtitle, status, highlight, options {{label}...}
 function api:draw(v)
  local previous=term.redirect(t)
  local ww,hh=t.getSize()
  if ww~=w or hh~=h then w,h=ww,hh; f:setSize(1,2,w,M.sceneRows(h)) end
  if w<M.minW or h<M.minH then
   t.setBackgroundColor(colors.black); t.clear(); line(t,2,' PINE ARCADE needs '..M.minW..' x '..M.minH); line(t,4,' Use a bigger screen.')
   term.redirect(previous); return
  end
  local n=#slots; local R=M.radius(n)
  -- Pull in closer when a game is chosen; wide, short frames get a wider lens.
  local aspect=w/M.sceneRows(h)
  f:setFoV(aspect>3 and 64 or aspect>2 and 56 or 50)
  local zoom=v.zoom or 0
  local d=7.2-zoom*1.5
  mesh.look(f,-R-d,2.9-zoom*.7,0,-R,1.2,0)
  local objects={floorObj}
  for k,s in ipairs(slots) do
   local a=math.pi+(v.angle or 0)-(k-1)*2*math.pi/n
   local x,z=R*math.cos(a),R*math.sin(a)
   -- Only the chosen emblem and its neighbours are drawn; the rest of the ring would
   -- sit behind them and cost frames.
   local off=math.abs((a-math.pi+math.pi)%(2*math.pi)-math.pi)
   if n<2 or off<math.min(1.5*2*math.pi/n,math.rad(100)) then
    local lit=v.boot==s.item.name
    s.stand:setModel(lit and pedestals.lit or pedestals.plain)
    if s.litModel then s.emblem:setModel(lit and s.litModel or s.plainModel) end
    s.stand:setPos(x,0,z); s.emblem:setPos(x,0,z)
    local chosen=k==v.selected
    s.emblem:setRot(0,chosen and (v.spin or 0) or 0,0)
    s.emblem:setPos(x,chosen and (v.bob or 0) or 0,z)
    objects[#objects+1]=s.stand; objects[#objects+1]=s.emblem
   end
  end
  f:drawObjects(objects); f:drawBuffer()
  line(t,1,' PINE ARCADE',colors.yellow,colors.blue)
  -- The counter sits left of the X that leaves Pine Arcade (the same X every game gets).
  local b=exit.box(w,h)
  if v.counter then local c=v.counter..' '; t.setCursorPos(math.max(1,b.x1-1-#c),1); t.setTextColor(colors.white); t.setBackgroundColor(colors.blue); t.write(c) end
  exit.stamp(t)
  if v.tabs and n>1 then
   for _,tab in ipairs(M.tabs(w,h)) do
    local mid=math.floor((tab.y1+tab.y2)/2); local tw=tab.x2-tab.x1+1
    for y=tab.y1,tab.y2 do
     t.setCursorPos(tab.x1,y); t.setTextColor(colors.black); t.setBackgroundColor(colors.white)
     t.write(y==mid and ((' '):rep(math.floor(tw/2))..tab.text..(' '):rep(tw-math.floor(tw/2)-1)) or (' '):rep(tw))
    end
   end
  end
  local bar=M.barRows(h)
  line(t,h-bar-2,v.title or '',colors.yellow,colors.black,true)
  line(t,h-bar-1,v.subtitle or '',colors.white,colors.black,true)
  line(t,h-bar,v.status or '',v.highlight and colors.black or colors.lime,v.highlight and colors.yellow or colors.black,true)
  for y=h-bar+1,h do line(t,y,'') end
  for _,b in ipairs(M.buttons(w,h,v.options)) do
   local tone=M.tones[b.option.tone or 'plain'] or M.tones.plain
   local width=b.x2-b.x1+1; local label=b.option.label:sub(1,width)
   local mid=b.y1+math.floor((b.y2-b.y1+1)/2)
   for y=b.y1,b.y2 do
    local text=y==mid and label or ''
    local lp=math.max(0,math.floor((width-#text)/2))
    t.setCursorPos(b.x1,y); t.setTextColor(tone[1]); t.setBackgroundColor(tone[2])
    t.write((string.rep(' ',lp)..text..string.rep(' ',width)):sub(1,width))
   end
  end
  term.redirect(previous)
 end
 return api
end
return M
