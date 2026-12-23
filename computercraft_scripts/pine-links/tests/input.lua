local input = require("lib.input")

local oldKeys, oldClock = keys, os.clock
keys = {left=1,right=2,up=3,down=4,q=5,e=6,space=7,tab=8,f=9,h=10,p=11,r=12,backspace=13,s=14,a=15,c=16,enter=17}
local now=1
os.clock=function() return now end
local buttons={
  {id="aim_left",x=1,y=11,w=12,h=3},
  {id="swing",x=1,y=17,w=25,h=3},
}

assert(input.action({"key",keys.left},buttons)=="aim_left")
assert(input.action({"key",keys.space},buttons)=="swing")
assert(input.action({"key",keys.s},buttons)=="skip")
assert(input.action({"key",keys.a},buttons)=="aim_cup")
assert(input.action({"key",keys.c},buttons)=="club_next")
assert(input.action({"key",keys.enter},buttons)=="swing")
assert(input.action({"key",keys.space,true},buttons)==nil) -- repeated key-down
assert(input.action({"key",keys.backspace},buttons)=="quit")
assert(input.action({"monitor_touch","right_monitor",1,12},buttons,"right_monitor")=="aim_left")
assert(input.action({"monitor_touch","left_monitor",1,12},buttons,"right_monitor")==nil)
assert(input.action({"monitor_touch","right_monitor",1,18},buttons,nil)==nil)
assert(input.action({"mouse_click",1,1,12},buttons)=="aim_left")
assert(input.action({"mouse_click",1,1,12},buttons,"right_monitor")==nil)

-- Two rapid touch activations of the primary swing target count once.
assert(input.action({"monitor_touch","right_monitor",2,18},buttons,"right_monitor")=="swing")
now=now+0.1
assert(input.action({"monitor_touch","right_monitor",2,18},buttons,"right_monitor")==nil)

keys,os.clock=oldKeys,oldClock
-- Touch: the course and the power slider report where they were tapped.
local ui=require("lib.ui")
local layout=ui.layout(51,19,"AIM")
local slider,course
for _,b in ipairs(layout) do if b.slider then slider=b elseif b.zone then course=b end end
assert(slider and course and course.id=="aim","AIM has a power slider and a course zone")
local p=input.action({"monitor_touch","m",slider.x+slider.w-1,slider.y},layout,"m")
assert(p:match("^power@") and tonumber(p:sub(7))>.95,"right end of the power slider")
local a=input.action({"monitor_touch","m",course.x,course.y+1},layout,"m")
assert(a:match("^aim@") and tonumber(a:sub(5))<.05,"left edge of the course")
assert(ui.aimTurn(0)==-ui.MAX_TURN and ui.aimTurn(.5)==0 and ui.aimTurn(1)==ui.MAX_TURN,"aim turns toward the tap")
-- Every button and heading fits in double-size letters on the smallest screen.
local big=require("lib.big")
for _,phase in ipairs({"TITLE","AIM","SHOT_PLAYBACK","SCORECARD","HELP","PAUSED"}) do
  for _,b in ipairs(ui.layout(39,19,phase)) do
    if b.label and b.label~="" then assert(big.pick(b.label,b.w,b.h),phase.." button cut off: "..b.label) end
    if b.id=="club_name" then for _,name in ipairs({"5 IRON","7 IRON","WEDGE","PUTTER"}) do assert(big.pick(name,b.w,b.h),name) end end
  end
  for _,x in ipairs({0,3,150}) do
    local title,line=ui.heading({phase=phase,strokes=12,mascot=5,scoreLabel="+12 over par",club={id="putter"},
      forecast={finish={phase="ready",lie="green",ball={x=x,y=0,z=0}}}})
    assert(big.pick(title,34,2),"title cut off: "..title)
    assert(big.pick(line,38,2),"heading cut off: "..tostring(type(line)=="table" and line[1] or line))
  end
end
return true
