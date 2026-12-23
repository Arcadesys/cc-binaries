local world=require("lib.world")
local ui={FOV=70} -- the 3D view's width in degrees
local C=colors
local seatBg={C.yellow,C.cyan,C.lime,C.red}
local function put(t,x,y,s,fg,bg,width)
  local w,h=t.getSize()
  if y<1 or y>h or x>w then return end
  s=tostring(s);width=math.max(0,math.min(width or #s,w-x+1));s=s:sub(1,width)
  t.setCursorPos(x,y);t.setTextColor(fg);t.setBackgroundColor(bg)
  t.write(s..string.rep(" ",width-#s))
end
ui.put=put
local function center(t,y,s,fg,bg)
  local w=t.getSize();put(t,math.max(1,math.floor((w-#s)/2)+1),y,s,fg,bg)
end
-- Touch first. In play the 3D view is the move pad: tap its left or right side to turn,
-- the middle to go, the bottom middle to back up. One tall FIRE button and MENU sit
-- below it. Buttons are dark on light (or white on red for QUIT); words carry meaning.
local function buttonsFor(view)
  local play={{"fire","FIRE","go",3},{"menu","MENU","plain",1}}
  if not view then return play end
  if view.overlay then return {{"resume","RESUME","go",2},{"help","HELP","plain",1},{"quit","QUIT","stop",1}} end
  local host=view.role=="host"
  if view.phase=="play" then return play
  elseif view.phase=="lobby" then
    return host and {{"start","START","go",2},{"arena","ARENA","plain",1},{"help","HELP","plain",1},{"quit","QUIT","stop",1}} or {{"help","HELP","plain",1},{"quit","QUIT","stop",1}}
  elseif view.phase=="over" then
    return host and {{"start","NEW MATCH","go",2},{"arena","ARENA","plain",1},{"quit","QUIT","stop",1}} or {{"quit","QUIT","stop",1}}
  elseif view.phase=="lost" then return {{"retry","RETRY","go",2},{"quit","QUIT","stop",1}}
  end
  return {{"quit","QUIT","stop",1}}
end
function ui.layout(w,h,view)
  local out={buttons={}}
  if w<39 or h<19 then
    out.small=true;out.buttons[1]={id="quit",label="QUIT",x=1,y=h,w=w,h=1,tone="stop"}
    return out
  end
  local bh=h>=22 and 3 or 2
  local labels=buttonsFor(view)
  local units=0;for _,b in ipairs(labels) do units=units+b[4] end
  local free=w-(#labels-1);local x=1;local used=0
  for i,b in ipairs(labels) do
    used=used+b[4]
    local x2=i==#labels and w or math.floor(free*used/units+.5)+(i-1)
    out.buttons[i]={id=b[1],label=b[2],tone=b[3],x=x,y=h-bh+1,w=x2-x+1,h=bh}
    x=x2+2
  end
  local radarW=w>=46 and 12 or 0
  out.scene={x=1,y=3,w=w-radarW,h=h-2-bh}
  if radarW>0 then out.radar={x=w-radarW+1,y=3,w=radarW,h=h-2-bh} end
  out.showScene=view~=nil and view.phase=="play" and not view.overlay and view.state~=nil
  if out.showScene then
    -- Move-pad zones over the 3D view; the buttons above stay first for hit tests.
    local sc=out.scene;local third=math.floor(sc.w/3)
    local midH=math.max(1,sc.h-math.max(1,math.floor(sc.h/3)))
    out.pad=sc
    local z=out.buttons
    z[#z+1]={id="left",zone=true,x=sc.x,y=sc.y,w=third,h=sc.h}
    z[#z+1]={id="right",zone=true,x=sc.x+sc.w-third,y=sc.y,w=third,h=sc.h}
    z[#z+1]={id="fwd",zone=true,x=sc.x+third,y=sc.y,w=sc.w-2*third,h=midH}
    z[#z+1]={id="back",zone=true,x=sc.x+third,y=sc.y+midH,w=sc.w-2*third,h=sc.h-midH}
  end
  return out
end
local TONES={go={C.black,C.yellow},plain={C.black,C.white},stop={C.white,C.red}}
local function drawButtons(t,buttons)
  for _,b in ipairs(buttons) do
    if not b.zone then
      local tone=TONES[b.tone or "plain"] or TONES.plain
      local fg,bg=tone[1],tone[2]
      for y=b.y,b.y+b.h-1 do put(t,b.x,y,"",fg,bg,b.w) end
      put(t,b.x+math.max(0,math.floor((b.w-#b.label)/2)),b.y+math.floor((b.h-1)/2),b.label,fg,bg,math.min(#b.label,b.w))
    end
  end
end
-- Arrow chips on the move pad so its zones can be seen.
local function drawPad(t,pad)
  local function chip(x,y,s) put(t,x,y," "..s.." ",C.black,C.white,3) end
  local midY=pad.y+math.floor(pad.h/2)
  chip(pad.x,midY,"<");chip(pad.x+pad.w-3,midY,">")
  local cx=pad.x+math.floor(pad.w/2)-1
  chip(cx,pad.y,"^");chip(cx,pad.y+pad.h-1,"v")
end
-- A big solid arrow at the side of the view (or the top, for straight on) shows the way to
-- the nearest rival. When a rival is lined up, brackets stand either side of it instead.
local function drawGuide(t,view,pad)
  local way=view.guide;if not way then return end
  local n=math.max(3,math.floor(pad.h/6));local midY=pad.y+math.floor(pad.h/2)
  local function bar(x,y,w)
    local x2=math.min(pad.x+pad.w-1,x+w-1);x=math.max(pad.x,x)
    if x2>=x and y>=pad.y and y<pad.y+pad.h then put(t,x,y,"",C.black,C.yellow,x2-x+1) end
  end
  if way=="fire" then
    local d=1
    local me,rival=view.state.players[view.mySeat],view.locked
    if me and rival then d=math.max(.8,math.sqrt((rival.x-me.x)^2+(rival.z-me.z)^2)) end
    local half=pad.w/2;local lens=half/math.tan(math.rad(ui.FOV/2))
    local x=pad.x+half+lens*math.tan(math.rad(view.lockAngle or 0))
    local r=math.min(half-3,math.max(3,lens*.45/d+1));local tall=math.max(2,math.min(math.floor(pad.h/2)-1,math.floor(r*2/3+.5)))
    for _,side in ipairs({-1,1}) do
      local edge=math.floor(x+side*r+.5)
      for y=midY-tall,midY+tall do bar(side<0 and edge-1 or edge,y,2) end
      for _,y in ipairs({midY-tall,midY+tall}) do bar(side<0 and edge-1 or edge-2,y,4) end
    end
  elseif way=="go" then
    local cx=pad.x+math.floor(pad.w/2)
    for i=0,n do bar(cx-2*i-1,pad.y+i,4*i+3) end
  else
    local right=way=="right" or (way=="back" and (view.lockAngle or 0)>0)
    for i=-n,n do
      local w=2*(n+1-math.abs(i))
      bar(right and pad.x+pad.w-2*(n+1) or pad.x+2*(n+1)-w,midY+i,w)
    end
  end
end
local WAYS={go="RIVAL AHEAD: GO",left="RIVAL: TURN LEFT",right="RIVAL: TURN RIGHT",back="RIVAL BEHIND YOU"}
local function name(view,i)
  local n=view.names and view.names[i] or "P"..i
  if i==view.mySeat then return "YOU" end
  return n
end
local function scoreboard(t,view)
  local w=t.getSize();local cell=math.floor(w/4);local s=view.state
  for i=1,4 do
    local x=(i-1)*cell+1;local p=s and s.players[i]
    local label=string.format("%d %s",i,name(view,i))
    local score=p and tostring(p.score) or ""
    local width=i==4 and w-x+1 or cell
    local text=(" "..label):sub(1,width-#score-1)
    text=text..string.rep(" ",width-#text-#score-1)..score.." "
    local dead=p and not p.alive
    put(t,x,1,text,dead and C.gray or C.black,seatBg[i],width)
  end
end
local arrows={[0]="\26",[1]="\25",[2]="\27",[3]="\24"}
local wallBg={["#"]=C.blue,["%"]=C.lightGray,["&"]=C.green}
local function radar(t,view,box)
  local s=view.state;local me=s.players[view.mySeat or 1]
  local rw=box.w-1;local rh=math.min(box.h,rw)
  local ox,oz=math.floor(me.x+.5)-math.floor(rw/2),math.floor(me.z+.5)-math.floor(rh/2)
  for row=0,rh-1 do
    local text,fgs,bgs={}, {}, {}
    for col=0,rw-1 do
      local x,z=ox+col,oz+row;local ch=" ";local fg,bg=C.white,C.black
      if x>=1 and z>=1 and x<=s.width and z<=s.height and world.tile(s,x,z)=="#" then bg=wallBg[world.look(s,x,z)] or C.blue end
      for _,h in ipairs(s.health or {}) do if h.ready and h.x==x and h.z==z then ch="+";fg=C.red;bg=C.white end end
      local pk=s.pickup
      if pk and pk.ready and pk.x==x and pk.z==z then ch="R";fg=C.black;bg=C.orange end
      for _,b in ipairs(s.bullets) do if math.floor(b.x+.5)==x and math.floor(b.z+.5)==z then ch="\7";fg=C.white end end
      for i,p in ipairs(s.players) do
        if p.alive and math.floor(p.x+.5)==x and math.floor(p.z+.5)==z then
          if i==view.mySeat then ch=arrows[math.floor(((p.yaw+45)%360)/90)];fg=C.white;bg=C.gray
          else ch=tostring(i);fg=C.black;bg=seatBg[i] end
        end
      end
      text[#text+1]=ch;fgs[#fgs+1]=colors.toBlit(fg);bgs[#bgs+1]=colors.toBlit(bg)
    end
    t.setCursorPos(box.x+1,box.y+row);t.blit(table.concat(text),table.concat(fgs),table.concat(bgs))
  end
  for row=0,box.h-1 do put(t,box.x,box.y+row," ",C.white,C.gray,1) end
  local y=box.y+rh
  if y<=box.y+box.h-1 then put(t,box.x+1,y," RADAR",C.lightGray,C.black,rw) end
  local p=me
  if y+1<=box.y+box.h-1 then put(t,box.x+1,y+1,string.format(" TAGS %d",p.score),C.white,C.black,rw) end
  if y+2<=box.y+box.h-1 then put(t,box.x+1,y+2,string.format(" OUTS %d",p.deaths or 0),C.white,C.black,rw) end
  if y+3<=box.y+box.h-1 then put(t,box.x+1,y+3," WIN AT "..world.WIN,C.lightGray,C.black,rw) end
end
local help={
  "PINE FACE - Smiley tag in a maze.",
  "TAP the view: sides turn, middle goes,",
  "bottom middle backs up. FIRE shoots.",
  "Keys: W/S run  A/D sidestep",
  "Q/E turn  SPACE fire (arrows work too)",
  "Grab the orange diamond: RAPID FIRE!",
  "Hurt? White box, red cross: full health.",
  "Yellow arrow: way to the nearest rival.",
  "Yellow brackets and a chirp: FIRE! Close",
  "is good enough, shots find the rival.",
  "2 hits tag a bot. You can take "..world.HP..".",
  "First to "..world.WIN.." tags wins.",
  "TAB scores  P menu  BACKSPACE quit",
  "Host: M picks the arena in the lobby.",
}
local function lobby(t,view,top)
  local w=t.getSize()
  put(t,1,top,"",C.black,C.yellow,w);center(t,top,"P I N E   F A C E",C.black,C.yellow)
  local kinds=view.kinds or ""
  for i=1,4 do
    local k=kinds:sub(i,i)
    local who=k=="B" and "BOT" or (view.names and view.names[i] or "?")
    if i==view.mySeat then who=who.." (YOU)" end
    local tag=k=="B" and "computer" or (i==1 and "host" or "player")
    put(t,3,top+1+i,string.format(" P%d ",i),C.black,seatBg[i],4)
    put(t,8,top+1+i,who.."  ",C.white,C.black,w-8)
    put(t,8+#who+2,top+1+i,tag,C.lightGray,C.black,w)
  end
  local arena=world.arenas[world.arenaIndex(view.arena)]
  put(t,2,top+6,"ARENA: "..arena.name..(view.role=="host" and "  (tap ARENA)" or ""),C.white,C.black,w-2)
  put(t,2,top+7,view.message or "",C.yellow,C.black,w-2)
  if view.role=="host" and view.online then
    put(t,2,top+8,"Other computers: open Pine Face to join.",C.lightGray,C.black,w-2)
  elseif view.role=="client" and view.hostId then
    put(t,2,top+8,"Game hosted by computer #"..view.hostId,C.lightGray,C.black,w-2)
  end
end
local function results(t,view,top)
  local s=view.state;local w=t.getSize()
  local winner=s and s.winner
  put(t,1,top,"",C.black,winner and seatBg[winner] or C.yellow,w)
  center(t,top,winner and (name(view,winner)=="YOU" and "YOU WIN!" or ("P"..winner.." "..name(view,winner).." WINS!")) or "MATCH OVER",
    C.black,winner and seatBg[winner] or C.yellow)
  local order={1,2,3,4}
  table.sort(order,function(a,b) return s.players[a].score>s.players[b].score or
    (s.players[a].score==s.players[b].score and a<b) end)
  for row,i in ipairs(order) do
    local p=s.players[i]
    put(t,3,top+1+row,string.format(" P%d ",i),C.black,seatBg[i],4)
    put(t,8,top+1+row,string.format("%-10s %2d tags %2d outs",name(view,i),p.score,p.deaths or 0),C.white,C.black,w-8)
  end
  if view.phase=="over" then
    put(t,2,top+6,"NEXT ARENA: "..world.arenas[world.arenaIndex(view.arena)].name,C.white,C.black,w-2)
    put(t,2,top+7,view.role=="host" and "Tap NEW MATCH to play again." or "Waiting for the host...",C.yellow,C.black,w-2)
  end
end
function ui.draw(t,view,layout)
  local w,h=t.getSize()
  if layout.small then
    t.setBackgroundColor(C.black);t.clear()
    put(t,1,1,"PINE FACE",C.black,C.yellow,w)
    put(t,1,2,"Needs 39x19 or larger",C.white,C.black,w)
    drawButtons(t,layout.buttons);return
  end
  local s=view.state
  scoreboard(t,view)
  local me=s and s.players[view.mySeat or 1]
  local status=view.message or ""
  if view.phase=="play" and me then
    local hearts=string.rep("\3",me.alive and me.hp or 0)..string.rep(" ",math.max(0,world.HP-(me.alive and me.hp or 0)))
    put(t,1,2," "..hearts.." ",C.red,C.black,world.HP+2)
    local statusFg=nil
    if not me.alive then status="TAGGED! Back in "..math.max(1,math.ceil((me.respawn or 0)/10)).."s"
    elseif (me.rapid or 0)>0 then status="RAPID FIRE "..math.ceil(me.rapid/10).."s";statusFg=C.black
    elseif view.guide=="fire" then status="LINED UP: FIRE!"
    elseif (me.shield or 0)>0 then status="SHIELDED"
    elseif view.guide and not view.news then status=WAYS[view.guide]
    elseif s.message and s.message~="" then status=s.message end
    put(t,world.HP+3,2,status,statusFg or ((not me.alive) and C.red or C.yellow),statusFg and C.orange or C.black,statusFg and #status or w-world.HP-2)
  elseif view.phase=="joining" or view.phase=="finding" or view.phase=="waiting" or view.phase=="lost" then
    put(t,1,2," "..status,C.yellow,C.black,w)
  end
  local sc=layout.scene;local top=sc.y+1
  if view.overlay=="help" then
    for i,line in ipairs(help) do put(t,2,top+i-1,line,C.white,C.black,w-2) end
  elseif view.overlay=="menu" then
    center(t,top+1,"MENU",C.yellow,C.black)
    center(t,top+3,"The match keeps running!",C.white,C.black)
    center(t,top+4,"RESUME or QUIT",C.white,C.black)
  elseif view.overlay=="scores" and s then results(t,view,top)
  elseif view.phase=="finding" then
    center(t,top+2,"P I N E   F A C E",C.black,C.yellow)
    center(t,top+4,"Looking for a game on the network...",C.white,C.black)
    center(t,top+5,"None? Then this computer hosts it.",C.lightGray,C.black)
  elseif view.phase=="lobby" or view.phase=="joining" or view.phase=="waiting" then lobby(t,view,top)
  elseif view.phase=="over" and s then results(t,view,top)
  elseif view.phase=="lost" then
    center(t,top+2,"PINE FACE",C.yellow,C.black)
    center(t,top+4,view.message or "Disconnected",C.white,C.black)
  elseif layout.showScene and not me.alive then
    center(t,sc.y+math.floor(sc.h/2),"  TAGGED  ",C.white,C.red)
  end
  if layout.radar and s and view.phase=="play" and not view.overlay then radar(t,view,layout.radar) end
  if layout.showScene and layout.pad then drawPad(t,layout.pad);drawGuide(t,view,layout.pad) end
  if view.guide=="fire" and layout.showScene then
    -- The FIRE button turns red and its words change, so colour is not the only sign.
    for _,b in ipairs(layout.buttons) do if b.id=="fire" and not b.zone then b.label="FIRE NOW!";b.tone="stop" end end
  end
  drawButtons(t,layout.buttons)
  t.setCursorPos(1,h)
end
return ui
