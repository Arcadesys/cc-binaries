-- Pine Lanes' screens: two big heading lines, the lane, then big buttons.
local big=require('lib.big')
local ui={}

-- Buttons for a phase. Rows count from the top of the button area; rolling uses one row,
-- so the lane gets the rest. players (how many are bowling) hides the player arrows for one.
function ui.layout(w,h,phase,camera,players)
  local rowH,_,sceneY=big.metrics(h)
  local rolling=phase=="SIMULATE" or phase=="PLAYBACK"
  local out={rows=rolling and 1 or 3,rowH=rowH}
  if w<39 or h<19 then
    out.rowH=math.min(rowH,h); out.small=true
    out[1]={id="quit",label="QUIT",x=1,y=math.max(1,h),w=w,h=1}
    return out
  end
  local startY=h-rowH*out.rows+1
  out.startY=startY
  -- items: {id,label,share of the width}; tall: how many rows high.
  local function row(r,items,tall)
    local total,room,x=0,w-(#items-1),1
    for _,it in ipairs(items) do total=total+(it[3] or 1) end
    for i,it in ipairs(items) do
      local bw=i==#items and w-x+1 or math.floor(room*(it[3] or 1)/total)
      out[#out+1]={id=it[1],label=it[2],x=x,y=startY+(r-1)*rowH,w=bw,h=rowH*(tall or 1)}
      x=x+bw+1
    end
  end
  local function zone(id) out[#out+1]={id=id,zone=true,x=1,y=sceneY,w=w,h=math.max(1,startY-sceneY)} end
  local menu={"pause","MENU"}
  local function scores(...)
    local items={{"score",camera=="score" and "BACK" or "SCORES"},...}
    if camera=="score" and players~=1 then
      table.insert(items,1,{"select_next",">"}); table.insert(items,1,{"select_prev","<"})
    end
    return items
  end

  if phase=="SETUP" then
    row(1,{{"players_1","1"},{"players_2","2"},{"players_3","3"},{"players_4","4"}},2)
    row(3,{{"start","START",2},menu})
  elseif phase=="MASCOTS" then
    row(1,{{"mascot_prev","<"},{"mascot_next",">"}},2)
    row(3,{{"mascot_confirm","LOCK IN",2},menu})
  elseif phase=="RESULT" then
    row(1,scores(menu))
    row(2,{{"continue","NEXT"}},2)
    if camera~="score" then zone("continue") end
  elseif phase=="FINAL" then
    row(1,scores())
    row(2,{{"restart","NEW GAME"}})
    row(3,{{"quit","QUIT"}})
  elseif phase=="PAUSED" then
    row(1,{{"start","RESUME"},{"restart","RESTART"}})
    row(2,{{"help","HELP"}})
    row(3,{{"quit","QUIT"}})
  elseif phase=="HELP" then
    row(1,{{"start","BACK TO GAME"}},2)
    row(3,{{"restart","RESTART"},{"quit","QUIT"}})
  elseif rolling then
    row(1,{{"skip","SKIP",2},menu})
    zone("skip")
  elseif camera=="score" then
    if players~=1 then row(1,{{"select_prev","<"},{"select_next",">"}}) end
    row(players~=1 and 2 or 1,{{"score","BACK",2},menu},players~=1 and 2 or 3)
  else
    row(1,{{"select_position","MOVE",9},{"select_aim","AIM",7},{"select_power","POWER",12},{"select_hook","HOOK",8}})
    -- The slider: tap anywhere along it to set the chosen value.
    out[#out+1]={id="set",label="",slider=true,x=1,y=startY+rowH,w=w,h=rowH}
    row(3,{{"roll","ROLL",2},{"view","VIEW"},menu})
  end
  return out
end

local function put(t,x,y,text,fg,bg,width)
  local w,h=t.getSize()
  if y<1 or y>h or x>w then return end
  width=math.max(0,math.min(width or #text,w-x+1))
  text=tostring(text):sub(1,width)
  t.setCursorPos(x,y); t.setTextColor(fg); t.setBackgroundColor(bg)
  t.write(text..string.rep(" ",math.max(0,width-#text)))
end

-- Settings in words: "MOVE LEFT 30", "AIM STRAIGHT", "POWER 60%", "NO HOOK".
function ui.setting(param,v)
  v=v or 0
  if param=="power" then return ("POWER %d%%"):format(v) end
  local side=(v<0 and "LEFT %d" or "RIGHT %d"):format(math.abs(v))
  if param=="aim" then return v==0 and "AIM STRAIGHT" or "AIM "..side end
  if param=="hook" then return v==0 and "NO HOOK" or "HOOK "..side end
  return v==0 and "MOVE CENTER" or "MOVE "..side
end

local function standing(view)
  local pins=view.snapshot and view.snapshot.pins
  local up,n={},0
  if not pins then for id=1,10 do up[id]=true end return up,10 end
  for _,p in ipairs(pins) do if not p.down then up[p.id]=true; n=n+1 end end
  return up,n
end

-- The two heading lines: whose turn it is, then the one thing that matters now.
function ui.heading(view)
  local phase=view.phase or "AIM"
  local many=(view.playerCount or 1)>1
  local rs=phase=="RESULT" and view.rollSummary or nil
  local player=rs and rs.player or view.currentPlayer or 1
  local frame=rs and rs.frame or view.frame or 1
  local turn=many and ("PLAYER %d FRAME %d"):format(player,frame)
    or ("FRAME %d BALL %d"):format(frame,rs and rs.ballNumber or view.ballNumber or 1)
  if phase=="SETUP" then return "PINE LANES",{"HOW MANY PLAYERS?","PLAYERS?"} end
  if phase=="MASCOTS" then
    local m=require("lib.mascots").get((view.mascots or {})[view.mascotPlayer or 1] or 1)
    return many and ("PLAYER %d MASCOT"):format(view.mascotPlayer or 1) or "PICK A MASCOT",m.name
  end
  if phase=="PAUSED" then return "PAUSED",turn end
  if phase=="HELP" then return "HOW TO PLAY","SET, THEN ROLL" end
  if view.camera=="score" and phase~="SIMULATE" and phase~="PLAYBACK" then
    local n=view.scorePlayer or player
    local card=(view.scorecards or {})[n]
    return many and ("PLAYER %d SCORES"):format(n) or "SCORES",("TOTAL %s"):format(card and (card.resolvedSubtotal or card.total) or 0)
  end
  if phase=="FINAL" then
    local ranks=view.rankings or {}
    if not many then return "GAME OVER",("SCORE %s"):format(ranks[1] and ranks[1].total or 0) end
    local tied=ranks[2] and ranks[2].place==1
    return "GAME OVER",tied and "TIE GAME!" or ("PLAYER %d WINS!"):format(ranks[1] and ranks[1].player or 1)
  end
  if rs then
    local count=rs.count or #(rs.knocked or {})
    return turn,rs.verdict or (count==0 and "NO PINS DOWN" or count==1 and "1 PIN DOWN" or count.." PINS DOWN")
  end
  if phase=="SIMULATE" or phase=="PLAYBACK" then return turn,"ROLLING..." end
  return turn,ui.setting(view.selected or "position",(view.settings or {})[view.selected or "position"])..(view.fine and " FINE" or "")
end

-- Pins still standing, as white numbered tiles. A fallen pin leaves a dot.
local pinCoords={
  [1]={7,4},[2]={5,3},[3]={9,3},[4]={3,2},[5]={7,2},[6]={11,2},
  [7]={1,1},[8]={5,1},[9]={9,1},[10]={13,1},
}
local function drawPins(t,view,y)
  local up,n=standing(view)
  -- A full rack says nothing the lane doesn't, so the picture stays clear.
  if n==10 then return end
  local w,h=t.getSize()
  local k=h>=36 and 2 or 1 -- twice the size on big monitors
  local x=w-16*k+1
  for r=0,4*k-1 do put(t,x,y+r,"",colors.white,colors.black,16*k) end
  for id=1,10 do
    local c=pinCoords[id]
    local px,py=x+c[1]*k,y+(c[2]-1)*k
    if up[id] then big.box(t,px,py,4*k-1,k,tostring(id),colors.black,colors.white)
    else big.box(t,px,py,4*k-1,k,".",colors.white,colors.black) end
  end
end

local help={"1. PICK MOVE, AIM, POWER OR HOOK","2. TAP THE BAR TO SET IT","3. TAP ROLL",
  "KEYS","1-4 PICK    LEFT/RIGHT SET","SPACE ROLL  F FINE   TAB VIEW","S SKIP   P MENU   R RESTART","BACKSPACE QUITS FROM THE MENU"}

function ui.draw(t,view,buttons)
  local w,h=t.getSize()
  local white,black,gold=colors.white,colors.black,colors.yellow
  if buttons.small then
    t.setBackgroundColor(black); t.setTextColor(white); t.clear()
    put(t,1,1,"PINE LANES",black,gold,w)
    put(t,1,2,"RESIZE TO 39x19",white,black,w)
    put(t,1,3,"TO PLAY OR QUIT",white,black,w)
    for _,b in ipairs(buttons) do put(t,b.x,b.y,"QUIT",black,colors.lime,b.w) end
    t.setCursorPos(1,h)
    return
  end
  local phase=view.phase or "AIM"
  local _,_,sceneY=big.metrics(h)
  local startY=buttons.startY
  big.heading(t,w,h,ui.heading(view))

  local function blank() for y=sceneY,startY-1 do put(t,1,y,"",white,black,w) end end
  local rolling=phase=="SIMULATE" or phase=="PLAYBACK"
  local top=sceneY
  if phase=="HELP" then
    blank()
    big.list(t,sceneY,w,startY-sceneY,help,4)
  elseif view.camera=="score" and not rolling and phase~="SETUP" and phase~="MASCOTS" and phase~="PAUSED" then
    blank(); ui.drawScore(t,view,sceneY,startY-sceneY)
  else
    top=sceneY+big.notice(t,sceneY,w,view.notice)
    if phase=="AIM" or phase=="RESULT" then drawPins(t,view,top)
    elseif phase=="FINAL" and (view.playerCount or 1)>1 then
      local ranks=view.rankings or {}
      local tall=math.max(1,math.min(4,math.floor((startY-top)/math.max(1,#ranks))))
      if tall==3 then tall=2 end
      local lines,cap={},9
      for i,r in ipairs(ranks) do
        lines[i]=("%d. PLAYER %d: %s"):format(r.place or i,r.player or i,r.total or "-")
        local _,scale=big.pick(lines[i],w-1,tall); cap=math.min(cap,scale or 1)
      end
      for i,line in ipairs(lines) do big.box(t,1,top+(i-1)*tall,w,tall,line,white,black,{left=true,cap=cap}) end
    end
  end

  for y=startY,h do put(t,1,y,"",white,black,w) end
  big.even(buttons)
  local go={roll=true,start=true,continue=true,mascot_confirm=true}
  for _,b in ipairs(buttons) do
    if b.slider then ui.drawSlider(t,b,view)
    elseif not b.zone then
      local active=b.id=="select_"..tostring(view.selected) or b.id=="players_"..tostring(view.playerCount)
      -- The chosen tile is light on dark while the others are dark on light.
      if active then
        local marked=">"..b.label.."<"
        local _,scale=big.pick(marked,b.w,b.h)
        big.box(t,b.x,b.y,b.w,b.h,scale and scale>=(b.cap or 1) and marked or b.label,gold,black,{cap=b.cap})
      elseif b.id=="quit" then big.box(t,b.x,b.y,b.w,b.h,b.label,white,colors.red,{cap=b.cap})
      else
        local main=go[b.id] or b.id=="restart" and phase=="FINAL"
        big.box(t,b.x,b.y,b.w,b.h,b.label,black,main and colors.lime or white,{edge=b.y+b.h-1<h,cap=b.cap})
      end
    end
  end
  t.setCursorPos(1,h)
end

-- Slider limits per setting (lib/app.lua's limits), for drawing and for taps.
ui.limits={position={-100,100},aim={-100,100},power={0,100},hook={-100,100}}
-- A white bar with an arrow at each end and a solid black block where the value sits.
-- The value itself is the heading's second line.
function ui.drawSlider(t,b,view)
  local param=view.selected or "position"
  local l=ui.limits[param]; local v=(view.settings or {})[param] or 0
  local mark=math.floor((v-l[1])/(l[2]-l[1])*(b.w-1)+.5)
  big.box(t,b.x,b.y,b.w,b.h,"",colors.black,colors.white,{edge=true})
  local arrow=b.h>=5 and 5 or 2
  big.box(t,b.x+1,b.y,arrow,b.h,"<",colors.black,colors.white,{edge=true})
  big.box(t,b.x+b.w-1-arrow,b.y,arrow,b.h,">",colors.black,colors.white,{edge=true})
  local track=b.y+math.floor((b.h-1)/2)
  put(t,b.x+arrow+2,track,("-"):rep(b.w-2*arrow-4),colors.black,colors.white)
  local x=math.max(0,math.min(b.w-3,mark-1))
  for y=b.y,b.y+b.h-1 do put(t,b.x+x,y,"",colors.white,colors.black,3) end
end

local function marksOf(frame)
  local list=frame.marks and #frame.marks>0 and frame.marks or frame.rolls or {}
  local out={}; for i=1,#list do out[i]=tostring(list[i]) end
  return table.concat(out," ")
end
-- One player's card: ten frames in two groups of five, then everyone's totals.
function ui.drawScore(t,view,y,room)
  local w=t.getSize()
  local n=math.max(1,view.scorePlayer or view.currentPlayer or 1)
  local card=(view.scorecards or {})[n]
  local frames=card and card.frames or {}
  local tall=(room or 0)>=16 and w>=80 and 2 or 1
  local names=tall==2 and 14 or 7
  local step=math.min(20,math.floor((w-names+1)/5))
  local gap=tall==1 and 1 or 0
  local function line(r,head,fg,bg,value)
    local at=y+(r-1)*tall
    big.box(t,1,at,w,tall,"",fg,bg)
    if tall==2 then big.box(t,1,at,names-1,2,head,fg,bg,{left=true}) else put(t,1,at,head,fg,bg) end
    for i=1,5 do
      local text=value and value(i) or ""
      if tall==2 then big.box(t,names+(i-1)*step,at,step,2,text,fg,bg,{left=true})
      else put(t,names+(i-1)*step,at,text,fg,bg) end
    end
  end
  for g=0,1 do
    local first=1+g*(3+gap)
    local function frame(i) return frames[g*5+i] or {} end
    line(first,"FRAME",colors.black,colors.yellow,function(i) return tostring(g*5+i) end)
    line(first+1,"PINS",colors.white,colors.black,function(i) return marksOf(frame(i)) end)
    line(first+2,"SCORE",colors.white,colors.black,function(i) local c=frame(i).cumulative return c and tostring(c) or "-" end)
  end
  local foot=y+(6+gap)*tall
  if card and card.pending then big.box(t,1,foot,w,tall,"BONUS PINS STILL TO COME",colors.yellow,colors.black,{left=true}) end
  if #(view.scorecards or {})>1 then
    local totals={}
    for i,c in ipairs(view.scorecards) do totals[i]=("P%d: %s"):format(i,c.total or "-") end
    big.box(t,1,foot+tall,w,tall,table.concat(totals,"   "),colors.white,colors.black,{left=true})
  end
end

ui.pinCoords=pinCoords
return ui
