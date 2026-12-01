-- Attract mode's title card: the game's name in big letters, its Pine Arcade emblem turning
-- on a pedestal, one line about the game, and the TOUCH TO PLAY band along the bottom.
-- Casino palette, light text on black, nothing told by colour alone.
local harness=require('attract.harness')
local M={}
local function line(t,y,text,fg,bg)
 local w,h=t.getSize(); if y<1 or y>h then return end
 if #text>w then text=text:sub(1,w) end
 local pad=math.max(0,math.floor((w-#text)/2))
 t.setCursorPos(1,y); t.setBackgroundColor(bg or colors.black); t.setTextColor(fg or colors.white)
 t.write(((' '):rep(pad)..text..(' '):rep(w)):sub(1,w))
end
-- Rows of the layout for a w x h screen: title rows, 3D rows (may be 0), description row.
function M.layout(w,h)
 local band=harness.bandRows(w,h)
 local big=h>=16 and 2 or 1
 local top=1+big+1 -- a blank row, the title, a blank row under it
 local about=h-band-1
 local scene=about-top-2
 if w<20 or scene<5 then scene=0 end
 return {band=band,big=big,titleY=2,sceneY=top+1,sceneRows=scene,aboutY=about}
end
-- item: {name, title, description}
function M.new(t,item)
 local pine,mesh,emblems
 local w,h=t.getSize()
 local L=M.layout(w,h)
 local f,objects
 local function build()
  objects=nil
  if L.sceneRows<=0 then return end
  pine=pine or require('derby.vendor.Pine3D'); mesh=mesh or require('casino.mesh'); emblems=emblems or require('pinearcade.emblems')
  local old=term.redirect(t)
  f=pine.newFrame(1,L.sceneY,w,L.sceneRows); f:setBackgroundColor(colors.black)
  f:setFoV(w/L.sceneRows>3 and 60 or 50)
  mesh.look(f,-6.4,2.6,0,0,1.15,0)
  local floor={}
  mesh.quad(floor,{-40,-.36,-40},{40,-.36,-40},{40,-.36,40},{-40,-.36,40},colors.black,{0,1,0})
  objects={f:newObject(floor,0,0,0),f:newObject(emblems.pedestal(true),0,0,0),f:newObject(emblems.model(item.name,item.title,false),0,0,0)}
  term.redirect(old)
 end
 local ok=pcall(build)
 if not ok then objects=nil end
 local api={}
 function api:draw(now)
  local ww,hh=t.getSize()
  if ww~=w or hh~=h then w,h=ww,hh; L=M.layout(w,h); if not pcall(build) then objects=nil end end
  local title=(item.title or item.name or 'GAME'):upper()
  t.setBackgroundColor(colors.black)
  for y=1,L.sceneY-1 do line(t,y,'') end
  local big=require('casino.bigtext')
  local bw=L.big==2 and big.width(title)
  if bw and bw<=w then
   big.draw(t,math.floor((w-bw)/2)+1,L.titleY,title,colors.yellow,colors.black)
  else line(t,L.titleY,title,colors.yellow) end
  if objects then
   local previous=term.redirect(t)
   objects[3]:setRot(0,now*.9,0)
   objects[3]:setPos(0,math.sin(now*2)*.06,0)
   f:drawObjects(objects); f:drawBuffer()
   term.redirect(previous)
  else
   for y=L.sceneY,L.aboutY-1 do line(t,y,'') end
  end
  line(t,L.aboutY-1,'')
  -- A description too long for the screen ends at a whole word.
  local about=item.description or ''
  if #about>w then about=about:sub(1,w):match('^(.*%S)%s') or about:sub(1,w) end
  line(t,L.aboutY,about,colors.white)
  harness.band(t,harness.BANNER)
 end
 return api
end
return M
