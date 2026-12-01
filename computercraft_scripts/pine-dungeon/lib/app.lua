local world=require("lib.world")
local App={};App.__index=App
function App.new(options)
  options=options or {}
  return setmetatable({state=world.new(),overlay=nil,map=false,running=true,
    options=options,prepaid=options.prepaid,small=false,sound=options.sound or require("lib.sound").new()},App)
end
-- One credit per new game on a house station (options.coin, set by the entry script).
-- A game paid for at launch (options.prepaid) skips its first charge.
function App:payToPlay()
  if self.prepaid then self.prepaid=false; return true end
  if not self.options.coin then return true end
  local ok,message=self.options.coin()
  if message then self.state.message=message end
  return ok
end
function App:view()
  return {state=self.state,overlay=self.overlay,map=self.map}
end
function App:emit(kind,data)
  if self.options.record then self.options.record(kind,data,self) end
end
local function snapshot(state)
  local foes=0
  for _,m in ipairs(state.monsters) do if m.hp>0 then foes=foes+m.hp end end
  local p=state.player
  return {x=p.x,z=p.z,hp=p.hp,potions=p.potions,gold=p.gold,floor=state.floor,
    kills=state.kills,foes=foes}
end
-- Iron prize when a game ends (options.prize from the entry script; casino/prizes.lua).
function App:award(value)
  if not self.options.prize then return end
  local ok, iron, message = pcall(self.options.prize, value)
  if ok and message then return message, iron end
end
local STEPS={"step","step_moss","step_gravel","step_sculk"}
local DAMAGE={"spike","arrow","explode","boom","slam"}
-- The world lists what happened this turn in state.events. The player's own result sounds
-- at once; the dungeon's reply (traps, arrows, blasts, Warden telegraphs) lands just after,
-- each a little later than the one before so the speaker plays them one by one.
function App:hear(before,action,consumed)
  local state,sound=self.state,self.sound
  local now=snapshot(state)
  local events={}
  for _,e in ipairs(state.events or {}) do events[e]=true end
  local function killed(kind) return events["kill:"..kind] end
  if now.floor~=before.floor then sound:play("descend");return
  elseif state.phase=="won" then sound:play("win");return
  elseif not consumed then sound:play(events.locked and "locked" or "blocked");return
  elseif killed("W") then sound:play("champion")
  elseif killed("k") then sound:play("kill_k")
  elseif killed("c") then sound:play("kill_c")
  elseif killed("z") then sound:play("kill")
  elseif events["hit:W"] then sound:play("hit_W")
  elseif events["hit:k"] then sound:play("hit_k")
  elseif events["hit:c"] then sound:play("hit_c")
  elseif events["hit:z"] then sound:play("hit")
  elseif events.whiff then sound:play("whiff")
  elseif events.door then sound:play("door")
  elseif events.vault then sound:play("vault")
  elseif events.chest then sound:play("chest")
  elseif events.turn then sound:play("turn")
  elseif events.heal then sound:play("heal")
  elseif events.step then
    sound:play(STEPS[state.floor] or "step")
    for _,pickup in ipairs({"coin","steak","key","apple"}) do
      if events[pickup] then sound:play(pickup,120) end
    end
  end
  local at=180
  local function later(cue) sound:play(cue,at);at=at+260 end
  for _,kind in ipairs({"z","k","W"}) do if events["alert:"..kind] then later("alert_"..kind) end end
  if events.hiss then later("hiss") end
  if events.fizzle then later("fizzle") end
  if events.boom_miss then later("boom_miss") end
  local loud=false
  for _,e in ipairs(DAMAGE) do if events[e] then later(e);loud=true end end
  if events.hurt and not loud then later("hurt") end
  if events.charge then later("warn") end
  if events.roar then later("roar") end
  if state.phase=="lost" then later("lose")
  elseif events.hurt and now.hp<=3 then later("heartbeat")
  elseif events.clank then later("clank") end
end
function App:action(action)
  if not action then return false end
  if action=="quit" then self.running=false;self:emit("quit");return true end
  if self.small then return false end
  if action=="new" then
    if self.overlay or self.state.phase~="play" then
      if not self:payToPlay() then return true end
      self.state=world.new();self.overlay=nil;self.map=false;self:emit("new")
      self.sound:play("start")
      return true
    end
    return false
  end
  if action=="resume" then
    if self.overlay then self.overlay=nil;return true end
    return false
  end
  if action=="help" then
    if self.overlay=="help" then self.overlay=nil else self.overlay="help" end
    return true
  end
  if action=="menu" then
    if self.overlay=="menu" then self.overlay=nil else self.overlay="menu" end
    return true
  end
  if self.overlay or self.state.phase~="play" then return false end
  if action=="map" then self.map=not self.map;return true end
  local before=snapshot(self.state)
  local wasPlaying=self.state.phase=="play"
  local consumed=world.act(self.state,action)
  self:hear(before,action,consumed)
  if wasPlaying and self.state.phase=="won" then
    local won=self:award(1)
    if won then self.state.message=won end
  end
  if consumed then self:emit("turn",{action=action,turn=self.state.turn,
    floor=self.state.floor,hp=self.state.player.hp,phase=self.state.phase}) end
  return consumed or true -- show blocked moves and no-potion feedback
end
function App.run(options)
  options=options or {}
  local render=require("lib.render");local input=require("lib.input")
  local original=term.current()
  local fg,bg,blink=original.getTextColor(),original.getBackgroundColor(),original.getCursorBlink()
  local target,monitorName=original,nil
  if not options.terminal then
    if options.monitor then
      target=assert(peripheral.wrap(options.monitor),"Monitor not found: "..options.monitor)
      monitorName=options.monitor;assert(target.isColor and target.isColor(),"Use an Advanced Monitor")
    else peripheral.find("monitor",function(name,mon)
      if not monitorName and mon.isColor() then target=mon;monitorName=name end
    end) end
  end
  local app=App.new(options);local renderer,width,height
  local function rebuild()
    if renderer then pcall(function() renderer:close() end) end
    term.redirect(target);renderer=render.new(target)
    width,height=target.getSize();app.small=width<39 or height<19
  end
  local ok,err=xpcall(function()
    rebuild()
    local function draw()
      local start=os.epoch("utc")
      renderer:draw(app:view())
      app:emit("frame",{width=width,height=height,renderMs=os.epoch("utc")-start})
    end
    draw()
    local timer=os.startTimer(.25)
    while app.running do
      local event={os.pullEventRaw()}; if app.sound.event then app.sound:event(table.unpack(event)) end;local changed=false
      if event[1]=="terminate" then app.running=false
      elseif event[1]=="peripheral_detach" and event[2]==monitorName then
        target=original;monitorName=nil;app.overlay="menu"
        app.state.message="Monitor detached. RESUME here.";rebuild();changed=true
      elseif (event[1]=="monitor_resize" and event[2]==monitorName)
        or (event[1]=="term_resize" and not monitorName) then
        app.overlay="menu";app.state.message="Display resized. RESUME when ready."
        rebuild();changed=true
      elseif event[1]=="timer" and event[2]==timer then
        local w,h=target.getSize()
        if w~=width or h~=height then
          app.overlay="menu";app.state.message="Display resized. RESUME when ready."
          rebuild();changed=true
        end
        app.sound:tick();timer=os.startTimer(.25)
      else
        local action=input.action(event,renderer.buttons,monitorName)
        if action then changed=app:action(action);app.sound:tick() end
      end
      if app.running and changed then draw() end
    end
  end,debug.traceback)
  if renderer then pcall(function() renderer:close() end) end
  term.redirect(original);original.setTextColor(fg);original.setBackgroundColor(bg);original.setCursorBlink(blink)
  app:emit("exit",{ok=ok,error=err})
  if not ok then error(err,0) end
  return app
end
return App
