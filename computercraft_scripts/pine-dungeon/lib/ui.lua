local world=require("lib.world")
local ui={}
local function put(t,x,y,s,fg,bg,width)
  local w,h=t.getSize()
  if y<1 or y>h or x>w then return end
  width=math.max(0,math.min(width or #s,w-x+1));s=tostring(s):sub(1,width)
  t.setCursorPos(x,y);t.setTextColor(fg);t.setBackgroundColor(bg)
  t.write(s..string.rep(" ",width-#s))
end
-- Touch first. The 3D view is the move pad: tap its left or right side to turn, the
-- middle to step forward (into a monster to strike it), the bottom middle to step back.
-- The map panel beside it toggles the full map. One row of tall buttons does the rest;
-- HELP and QUIT live in the MENU (and the arcade's X still leaves at any time).
function ui.layout(w,h,phase)
  local out={}
  if w<39 or h<19 then
    out.small=true;out[1]={id="quit",label="QUIT",x=1,y=math.max(1,h),w=w,h=1,tone="stop"}
    out.rowH=1;out.block=1
    return out
  end
  local bh=h>=25 and 4 or 3
  out.rowH=bh;out.block=bh
  local labels
  if phase=="won" or phase=="lost" then
    labels={{"new","NEW GAME","go"},{"quit","QUIT","stop"}}
  elseif phase=="menu" or phase=="help" then
    labels={{"resume","RESUME","go"},{"help",phase=="help" and "CONTROLS" or "HELP","plain"},{"new","NEW GAME","plain"},{"quit","QUIT","stop"}}
  else
    labels={{"attack","ATTACK","go"},{"heal","EAT","plain"},{"wait","WAIT","plain"},{"map","MAP","plain"},{"menu","MENU","plain"}}
  end
  local y=h-bh+1
  local cell=math.floor((w-(#labels-1))/#labels)
  local x=1
  for i,b in ipairs(labels) do
    local width=i==#labels and w-x+1 or cell
    out[#out+1]={id=b[1],label=b[2],tone=b[3],x=x,y=y,w=width,h=bh}
    x=x+width+1
  end
  if phase=="play" then
    -- Move-pad zones over the 3D view (rows 4 .. above the buttons, left of the map).
    local sw,sh=math.max(1,w-14),math.max(1,h-3-bh)
    local third=math.floor(sw/3)
    local midH=math.max(1,sh-math.max(1,math.floor(sh/3)))
    out.pad={x=1,y=4,w=sw,h=sh}
    out[#out+1]={id="turn_left",zone=true,x=1,y=4,w=third,h=sh}
    out[#out+1]={id="turn_right",zone=true,x=sw-third+1,y=4,w=third,h=sh}
    out[#out+1]={id="forward",zone=true,x=third+1,y=4,w=sw-2*third,h=midH}
    out[#out+1]={id="backward",zone=true,x=third+1,y=4+midH,w=sw-2*third,h=sh-midH}
    out[#out+1]={id="map",zone=true,x=sw+1,y=4,w=w-sw,h=sh}
  end
  return out
end
local TONES={go={colors.black,colors.lime},plain={colors.black,colors.white},stop={colors.white,colors.red}}
local function drawButtons(t,buttons)
  for _,b in ipairs(buttons) do
    if not b.zone then
      local tone=TONES[b.tone or "plain"] or TONES.plain
      local fg,bg=tone[1],tone[2]
      for y=b.y,b.y+b.h-1 do put(t,b.x,y,"",fg,bg,b.w) end
      local x=b.x+math.max(0,math.floor((b.w-#b.label)/2))
      put(t,x,b.y+math.floor((b.h-1)/2),b.label,fg,bg,#b.label)
    end
  end
end
-- Arrow chips on the move pad so its zones can be seen: dark on light, three cells wide.
local function drawPad(t,pad)
  if not pad then return end
  local function chip(x,y,s) put(t,x,y," "..s.." ",colors.black,colors.white,3) end
  local midY=pad.y+math.floor(pad.h/2)
  chip(pad.x,midY,"<");chip(pad.x+pad.w-3,midY,">")
  local cx=pad.x+math.floor(pad.w/2)-1
  chip(cx,pad.y,"^");chip(cx,pad.y+pad.h-1,"v")
end
function ui.draw(t,view,buttons)
  local w,h=t.getSize();local s=view.state;local p=s.player
  if buttons.small then
    t.setBackgroundColor(colors.black);t.setTextColor(colors.white);t.clear()
    put(t,1,1,"PINE DUNGEON",colors.black,colors.yellow,w)
    put(t,1,2,"RESIZE TO 39x19",colors.white,colors.black,w)
    put(t,1,3,"OR PRESS Q TO QUIT",colors.white,colors.black,w)
    drawButtons(t,buttons);return
  end
  local boss=world.boss(s)
  if boss and s.phase=="play" then
    local max=boss.maxHp or world.kinds.W.hp;local cells=10
    local full=math.max(0,math.ceil(boss.hp/max*cells))
    local bar=string.rep("#",full)..string.rep("-",cells-full)
    put(t,1,1,string.format("WARDEN [%s] %d/%d  FL %d/3",bar,boss.hp,max,s.floor),
      colors.white,boss.charging and colors.orange or colors.red,w)
  else
    put(t,1,1,"PINE DUNGEON | FLOOR "..s.floor.."/3 | "..string.upper(s.phase),colors.black,colors.yellow,w)
  end
  put(t,1,2,string.format("HEARTS %d/%d STEAK %d EMERALDS %d T%d",
    p.hp,p.maxHp,p.potions,p.gold,s.turn),colors.white,colors.black,w)
  put(t,1,3,s.message,boss and boss.charging and colors.orange or colors.yellow,colors.black,w)
  local sceneBottom=h-buttons.block
  if view.overlay=="help" then
    local lines={"TAP the view: sides turn, middle steps",
      "forward, bottom middle steps back.",
      "Keys: arrows/WASD move, SPACE attack,",
      ". wait, E eat, TAB map, P menu, Q quit.",
      "Move into a monster to strike it.",
      "@ YOU  z zombie  k skeleton  W Warden",
      "% STEAK  $ EMERALD  > LADDER  O PORTAL",
      "Slay the Warden, enter the portal."}
    for i,line in ipairs(lines) do put(t,1,3+i,line,colors.white,colors.black,w) end
  elseif view.overlay=="menu" then
    put(t,1,5,"PAUSED",colors.yellow,colors.black,w)
    put(t,1,7,"RESUME, HELP, NEW GAME or QUIT.",colors.white,colors.black,w)
  elseif s.phase=="won" or s.phase=="lost" then
    put(t,1,5,s.phase=="won" and "YOU BEAT THE DUNGEON!" or "YOU DIED!",colors.yellow,colors.black,w)
    put(t,1,7,string.format("FLOOR %d  EMERALDS %d  TURNS %d",s.floor,p.gold,s.turn),colors.white,colors.black,w)
  elseif view.map then
    put(t,1,4,"MAP: N UP  E RIGHT  @ YOU",colors.yellow,colors.black,w)
    for z=1,s.height do
      if z+4<=sceneBottom then
        local line={}
        for x=1,s.width do line[#line+1]=world.symbol(s,x,z) end
        put(t,2,z+4,table.concat(line),colors.white,colors.black,s.width)
      end
    end
    put(t,16,6,"z k W MOBS",colors.white,colors.black,w-15)
    put(t,16,7,"% STEAK",colors.white,colors.black,w-15)
    put(t,16,8,"$ EMERALD",colors.white,colors.black,w-15)
    put(t,16,9,"> LADDER O PORTAL",colors.white,colors.black,w-15)
  else
    local panelX=w-12
    put(t,panelX,4,"LOOK "..string.upper(p.facing).." N^",colors.yellow,colors.black,13)
    for z=1,s.height do
      local line={}
      for x=1,s.width do line[#line+1]=world.symbol(s,x,z) end
      put(t,panelX,4+z,table.concat(line),colors.white,colors.black,13)
    end
  end
  if not view.overlay and s.phase=="play" and not view.map then drawPad(t,buttons.pad) end
  drawButtons(t,buttons)
  t.setCursorPos(1,h)
end
return ui
