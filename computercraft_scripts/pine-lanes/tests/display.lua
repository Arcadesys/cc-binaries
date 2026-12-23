local ui=require("lib.ui")
local ids={}
local function check(v,msg) assert(v,msg) end
for _,size in ipairs({{39,19},{51,19},{81,31},{120,40},{24,12},{2,2}}) do
  local w,h=size[1],size[2]
  for _,phase in ipairs({"SETUP","AIM","SIMULATE","PLAYBACK","RESULT","FINAL","HELP","PAUSED","DIAGNOSTIC","MASCOTS"}) do
    local bs=ui.layout(w,h,phase,"lane")
    for _,b in ipairs(bs) do
      check(b.x>=1 and b.y>=1,"positive origin")
      check(b.w>=1 and b.h>=1,"positive size")
      check(b.x+b.w-1<=w,"button right edge in bounds "..w.."x"..h.." "..phase.." "..b.id)
      check(b.y+b.h-1<=h,"button bottom edge in bounds "..w.."x"..h.." "..phase.." "..b.id)
      if w>=39 and h>=19 and phase=="AIM" then check(b.h>=2,"accessible target height") end
      ids[b.id]=true
    end
    if w>=39 and h>=19 then check(bs.rowH==(h<24 and 2 or h<36 and 3 or 5),"buttons grow with the screen") end
  end
end
for _,id in ipairs({"select_position","select_aim","select_power","select_hook","set","players_1","players_4","view","score","roll","help","pause","start","continue","skip","restart","quit"}) do
  check(ids[id],"layout exposes "..id)
end
for _,phase in ipairs({"HELP","PAUSED"}) do
  for _,b in ipairs(ui.layout(39,19,phase,"lane")) do check(b.id~="view","overlay does not promise ignored VIEW action") end
end

local function mockTerm(w,h)
  local rows={}; for y=1,h do rows[y]=string.rep(" ",w) end
  local x,y=1,1
  local t={}
  function t.getSize() return w,h end
  function t.clear() for row=1,h do rows[row]=string.rep(" ",w) end end
  function t.setCursorPos(nx,ny) x,y=nx,ny end
  function t.setTextColor() end
  function t.setBackgroundColor() end
  function t.blit(s) t.write(s) end
  function t.write(s)
    local row=rows[y]; local left=row:sub(1,x-1); local right=row:sub(x+#s)
    rows[y]=(left..s..right):sub(1,w)
  end
  return t,rows
end
local ui=require("lib.ui")
local term39,rows39=mockTerm(39,19)
local buttons=ui.layout(39,19,"HELP")
ui.draw(term39,{phase="HELP",playerCount=1,currentPlayer=1,frame=1,ballNumber=1,settings={},lastInput="help"},buttons)
check(rows39[6]:find("TAP THE BAR",1,true)~=nil,"help instructions fit on minimum display")
check(rows39[12]:find("BACKSPACE QUITS FROM THE MENU",1,true)~=nil,"complete quit help is visible")
local scoreHelp,scoreHelpRows=mockTerm(39,19)
ui.draw(scoreHelp,{phase="HELP",camera="score",settings={}},ui.layout(39,19,"HELP","score"))
check(scoreHelpRows[6]:find("TAP THE BAR",1,true)~=nil,"help remains readable from score view")
local mini,miniRows=mockTerm(24,12)
ui.draw(mini,{phase="AIM",settings={}},ui.layout(24,12,"AIM"))
check(miniRows[1]:find("PINE LANES")~=nil and miniRows[2]:find("39x19")~=nil,"24x12 gets resize prompt and quit")
local tiny,tinyRows=mockTerm(17,6)
ui.draw(tiny,{phase="AIM",settings={}},ui.layout(17,6,"AIM"))
check(tinyRows[2]:find("RESIZE TO 39x19")~=nil,"17x6 prompt fits without overlapping panels")
local frames={}
for n=1,10 do frames[n]={marks={},rolls={},cumulative=nil} end
frames[10].marks={"X","X","X"}
local term51,rows51=mockTerm(51,19)
ui.draw(term51,{phase="AIM",camera="score",playerCount=1,currentPlayer=1,scorePlayer=1,frame=10,ballNumber=3,fine=true,
  settings={position=-32,aim=10,power=100,hook=0},scorecards={{frames=frames,total=300,resolvedSubtotal=300}},rankings={}},ui.layout(51,19,"AIM","score"))
check(rows51[10]:find("X X X")~=nil,"tenth-frame bonus marks remain visible")
-- Settings read as words, and the heading says when fine steps are on.
check(ui.setting("position",-32)=="MOVE LEFT 32" and ui.setting("aim",10)=="AIM RIGHT 10","sides are words")
check(ui.setting("aim",0)=="AIM STRAIGHT" and ui.setting("hook",0)=="NO HOOK" and ui.setting("power",60)=="POWER 60%","plain words")
local _,fineLine=ui.heading({phase="AIM",selected="power",settings={power=60},fine=true})
check(fineLine=="POWER 60% FINE","fine-mode state is visible")
frames[9].marks={"X"}
local pendingTerm,pendingRows=mockTerm(51,19)
ui.draw(pendingTerm,{phase="AIM",camera="score",playerCount=1,currentPlayer=1,scorePlayer=1,frame=9,ballNumber=1,
  settings={},scorecards={{frames=frames,total=240,pending=true}},rankings={}},ui.layout(51,19,"AIM","score"))
check(pendingRows[12]:find("BONUS PINS STILL TO COME")~=nil,"unresolved score is explicit")
-- The result heading names who bowled and what fell; strikes and spares say so.
local who,what=ui.heading({phase="RESULT",playerCount=2,currentPlayer=2,frame=3,ballNumber=1,rollSummary={player=1,frame=3,ballNumber=1,count=6}})
check(who=="PLAYER 1 FRAME 3" and what=="6 PINS DOWN","result names the bowler")
local _,strike=ui.heading({phase="RESULT",playerCount=1,rollSummary={player=1,frame=3,ballNumber=1,count=10,verdict="STRIKE!"}})
check(strike=="STRIKE!","a strike is called")
-- Every button and heading fits in double-size letters, with no text cut off, on the
-- smallest screen.
local big=require("lib.big")
for _,phase in ipairs({"SETUP","MASCOTS","AIM","PLAYBACK","RESULT","FINAL","HELP","PAUSED"}) do
  for _,camera in ipairs({"lane","score"}) do for players=1,2 do
    for _,b in ipairs(ui.layout(39,19,phase,camera,players)) do
      if b.label and b.label~="" then check(big.pick(b.label,b.w,b.h),phase.." button cut off: "..b.label) end
    end
    local worst={phase=phase,camera=camera,playerCount=players,currentPlayer=players,frame=10,ballNumber=3,selected="position",
      settings={position=-100},rankings={{player=2,place=1,total=300},{player=1,place=1,total=300}},mascots={5,5},mascotPlayer=players,
      rollSummary={player=players,frame=10,ballNumber=3,count=9}}
    local a,b=ui.heading(worst)
    check(big.pick(a,34,2),"title cut off: "..tostring(a)); check(big.pick(b,38,2),"heading cut off: "..tostring(b))
  end end
end
local pinModel=require("lib.render")._testPinModel
local function maxAxis(model,axis)
  local high=-math.huge
  for _,poly in ipairs(model) do for n=1,3 do high=math.max(high,poly[axis..n]) end end
  return high
end
check(maxAxis(pinModel(0,math.pi/2),"x")>.60,"fallen pin points +X when angle is zero")
check(maxAxis(pinModel(math.pi/2,math.pi/2),"z")>.60,"fallen pin points +Z at positive quarter turn")
local function span(model,axis)
  local low,high=math.huge,-math.huge
  for _,poly in ipairs(model) do for n=1,3 do
    local v=poly[axis..n]; low=math.min(low,v); high=math.max(high,v)
  end end
  return high-low
end
local ballModel=require("lib.render")._testBallModel()
check(math.abs(span(ballModel,"x")-span(ballModel,"z"))<.08*span(ballModel,"x"),"ball is round on the lane")
check(math.abs(span(pinModel(),"x")-span(pinModel(),"z"))<.05*span(pinModel(),"x"),"upright pin has a round footprint")
-- No flicker: nothing reaches the monitor while a frame is being drawn, only the finished
-- frame in one pass.
do
  local original,create=term.current(),window.create
  local early,shown,hidden=0,0,nil
  local monitor={}
  for k,v in pairs(original) do monitor[k]=v end
  for _,k in ipairs({"write","blit","clear","clearLine"}) do
    monitor[k]=function(...) early=early+1; return original[k](...) end
  end
  window.create=function(parent,x,y,w,h,visible)
    if parent~=monitor then
      local inner=create(parent,x,y,w,h,visible)
      if hidden and inner.setVisible==hidden.setVisible then inner.setVisible=function() end end
      return inner
    end
    assert(visible==false and not hidden,"one hidden buffer per screen")
    hidden={}
    for k,v in pairs(create(original,x,y,w,h,false)) do hidden[k]=v end
    hidden.setVisible=function(on) if on then shown=shown+1 end end
    return hidden
  end
  term.redirect(monitor)
  local ok,err=pcall(function()
    local r=require("lib.render").new(monitor)
    local app=require("lib.app").new({seed=1})
    early=0
    for n=1,3 do r:draw(app:view()); assert(early==0,"the monitor was drawn on before the frame was ready"); assert(shown==n,"each frame is shown once") end
    r:close()
  end)
  window.create=create; term.redirect(original); assert(ok,err)
end
return true
