-- Pine 500: one computer's side of the race. It hosts or joins (pine500/net.lua), reads
-- the controls, steps or follows the race ten times a second, and draws as often as it
-- can in between, guessing each car's place forward so driving feels immediate.
local net=require('pine500.net')
local world=require('pine500.world')
local input=require('pine500.input')
local M={}
local App={}; App.__index=App
local TICK=100 -- ms
local function myName()
 local label=os.getComputerLabel and os.getComputerLabel()
 return (label and label~='' and label or 'PC'..(os.getComputerID and os.getComputerID() or 0)):sub(1,8)
end
-- options: watch (a spectator screen: follows the race, never drives or hosts), solo, join (false: join only; an id: that computer), rednet, find, now, id,
-- seed, sound, coin (pay to play), prize, prepaid, course, laps, hard (starts on HARD)
function M.new(options)
 options=options or {}
 local self=setmetatable({options=options,prepaid=options.prepaid,running=true,input=input.new(),camera=1,assist=true,
  now=options.now or function() return os.epoch('utc') end,sound=options.sound or require('pine500.sound').new()},App)
 self.rn=options.rednet or rednet
 if options.watch then
  self.session=net.client({rn=self.rn,name=myName(),id=options.id,find=options.find,now=self.now,watch=true}); self.session:join()
 elseif options.solo then self:becomeHost()
 else
  self.session=net.client({rn=self.rn,name=myName(),id=options.id,find=options.find,now=self.now,
   hostId=options.join and tonumber(options.join) or nil,claim=options.join==nil})
  if not self.session:join() and options.join==nil then self:becomeHost() end
 end
 return self
end
function App:becomeHost()
 local o=self.options
 self.session=net.host({rn=self.rn,solo=o.solo,name=myName(),id=o.id,find=o.find,now=self.now,course=o.course,laps=o.laps,hard=o.hard,
  seed=o.seed or os.epoch('utc')%100000})
 self.phase=nil
end
-- Another computer was already hosting: hand our players over and join that game.
function App:joinOther(to)
 local o=self.options
 self.session:handOver(to)
 self.session=net.client({rn=self.rn,name=myName(),id=o.id,find=o.find,now=self.now,claim=true})
 self.session:joinHost(to)
 self.overlay=nil; self.phase=nil
end
-- One credit per race on a house station (options.coin, set by the entry script).
function App:pay()
 if self.prepaid then self.prepaid=false; return true end
 if not self.options.coin then return true end
 local ok,message=self.options.coin()
 self.notice=not ok and message or nil
 return ok
end
function App:mask()
 if self.options.watch then return 0 end
 local m=self.overlay and 0 or self.input:mask()
 return m+(self.assist and world.HELP or 0)
end
function App:view()
 local v=self.session:view()
 v.overlay,v.camera,v.assist,v.auto=self.overlay,self.camera,self.assist,self.input.auto
 if self.notice then v.message=self.notice end
 v.time=self.now()/1000
 v.lapAt,v.skip=self.lapAt,self.skip
 if v.state and v.phase=='play' then
  local age=v.stateAt and math.max(0,math.min(.3,(self.now()-v.stateAt)/1000)) or 0
  world.use(v.state.course)
  v.cars=world.glide(v.state,v.mySeat,self:mask(),age)
 end
 return v
end
-- What a spectator screen's speaker plays: the whole race rather than one driver's.
function App:hearAll(st)
 for _,e in ipairs(st.events) do
  local cue
  if e.k=='count' or e.k=='green' or e.k=='crash' then cue=e.k
  elseif e.k=='lap' and e.n==st.laps and not self.lastLap then self.lastLap=true; cue='last'
  elseif e.k=='finish' and e.place==1 then cue='win' end
  if cue then self.sound:play(cue) end
 end
end
-- What the tyres of the car on this screen are doing, for the sound: worked out from how
-- it moved since the last word of the race, so it is the same for a host, a player who
-- joined and a spectator screen.
function App:feel(st)
 local i=self.onScreen or self.session.mySeat or 1
 local car,was=st.cars[i],self.felt
 local v=world.fast(car)
 local kind
 if car.state=='spin' then kind=v>3 and 'skid' or nil
 elseif car.state=='drive' and was and was.i==i and was.state=='drive' and st.tick>was.tick and st.tick-was.tick<=5 then
  local dt=(st.tick-was.tick)*TICK/1000
  local load=math.abs(world.wrap(car.a-was.a))/dt*v/world.GRIP -- 1 is all the tyres can hold
  if v>10 and load>(self.tyre=='skid' and .78 or .86) then kind='skid'
  elseif v>4 and world.onGrass(car) then kind='grass'
  elseif was.v>8 and (was.v-v)/dt>world.STOP*.7 then kind='brake' end
 end
 self.tyre=kind
 self.felt={i=i,tick=st.tick,a=car.a,v=v,state=car.state}
end
-- Sounds and notices from what happened this tick, from this driver's seat.
function App:hear()
 local s=self.session; local st=s.state
 if s.phase~=self.phase then
  local was=self.phase; self.phase=s.phase
  if s.phase=='play' then self.heard,self.lapAt,self.warned,self.lastLap=nil,nil,nil,nil; self.felt,self.tyre,self.tapAt,self.bend=nil,nil,nil,nil; self.notice=nil
  elseif s.phase=='over' and was=='play' and st then
   local me=st.cars[s.mySeat or 0]
   if me and me.fin==1 and self.options.prize and not st.easy then
    local ok,_,message=pcall(self.options.prize,1)
    if ok and message then self.notice=message end
   end
  end
 end
 if s.phase~='play' or not st or st.tick==self.heard then return end
 self.heard=st.tick
 self:feel(st)
 if self.options.watch then return self:hearAll(st) end
 local me=s.mySeat
 for _,e in ipairs(st.events) do
  local mine=e.i==me or e.j==me
  local cue
  if e.k=='count' then cue='count' elseif e.k=='green' then cue='green'
  elseif e.k=='crash' then cue=mine and 'crash' or 'crash_far'
  elseif mine and (e.k=='hit' or e.k=='wall') then
   if e.p>5 then cue=e.k elseif st.tick>=(self.tapAt or 0) then cue='tap'; self.tapAt=st.tick+3 end
  elseif mine and e.k=='back' then cue='back'
  elseif mine and e.k=='lap' then self.lapAt=st.tick; cue=e.n==st.laps and 'last' or 'lap'
  elseif mine and e.k=='finish' then cue=e.place==1 and 'win' or 'home' end
  if cue then self.sound:play(cue) end
 end
 local car=st.cars[me or 1]
 -- The yellow flag sounds once for each crash that comes up ahead.
 local _,_,who=world.hazard(st,me or 1)
 if who and who~=self.warned and car.state=='drive' then self.sound:play('yellow') end
 self.warned=who
 -- And so does each bend, before it: down for LEFT, up for RIGHT.
 local bend=st.phase=='race' and car.state=='drive' and not car.fin and world.bend(car) or nil
 if bend and bend~=self.bend then self.sound:play(bend=='LEFT' and 'left' or 'right') end
 self.bend=bend
end
function App:command(cmd)
 local s=self.session
 if cmd=='quit' then self.running=false; return true end
 if self.options.watch then
  if cmd=='camera' then self.skip=(self.skip or 0)+1; return true end
  return false
 end
 if cmd=='help' or cmd=='menu' then
  self.overlay=self.overlay~=cmd and cmd or nil; self.input:clear(); return true
 end
 if cmd=='resume' then self.overlay=nil; return true end
 if cmd=='camera' then self.camera=self.camera%3+1; return true end
 if cmd=='assist' then self.assist=not self.assist; return true end
 if cmd=='start' and s.role=='host' and s.phase~='play' then
  if not self:pay() then return true end
  self.overlay=nil; self.input:clear(); self.last=self.now(); s:start(); self:hear(); return true
 end
 if (cmd=='course' or cmd=='laps' or cmd=='level') and s.role=='host' then self.notice=nil; return s:choose(cmd) end
 if cmd=='retry' and s.role=='client' and s.phase=='lost' then
  if not self:pay() then return true end
  self:reconnect(); return true
 end
 return false
end
function App:reconnect()
 local s=self.session
 s.online=s.rn and net.openModems(s.rn,self.options.find or function(kind,fn) if peripheral then peripheral.find(kind,fn) end end)
 return s:join()
end
-- Keep up with the clock: the host steps the race, a player sends what they hold.
function App:update()
 local now=self.now(); local changed=false
 self.last=self.last or now
 local steps=0
 while now-self.last>=TICK and steps<3 do
  self.last=self.last+TICK; steps=steps+1
  local s=self.session
  if s.role=='host' then
   if s:tick(self:mask()) then s.stateAt=self.last; changed=true end
  else
   local r=s:tick(self:mask())
   if r=='claim' then self:becomeHost() end
   changed=changed or r and true
  end
  self.input:decay()
  self:hear()
 end
 if now-self.last>=TICK*3 then self.last=now end -- too far behind: let the time go
 local s=self.session
 -- Nobody stands at a spectator screen to press RETRY: it notices a new modem by itself.
 if self.options.watch and s.phase=='lost' and now-(self.triedAt or 0)>=2000 then
  self.triedAt=now; if self:reconnect() then changed=true end
 end
 if s.phase=='play' then
  changed=true
  local car=s.state and s.state.cars[self.onScreen or s.mySeat or 1]
  if car and car.state=='drive' then
   local revs=s.state.phase=='grid' and (world.bit(self:mask(),world.GAS) and .5 or .05) or world.fast(car)/world.TOP
   self.sound:engine(revs)
  end
  if car then self.sound:tyres(self.tyre,world.fast(car)/world.TOP) end
 end
 return changed
end
function App:handle(event)
 if event[1]=='rednet_message' then
  local r=self.session:handle(event[2],event[3],event[4])
  if r=='yield' then self:joinOther(self.session.yieldTo); return true end
  self:hear()
  return r and true or false
 end
 local result=self.input:event(event,self.buttons,self.monitorName)
 if result=='held' then
  -- Tell the host at once rather than at the next tick.
  if self.session.role=='client' then self.session:tick(self:mask()) end
  return true
 end
 if result then return self:command(result) end
 return false
end
function M.run(options)
 options=options or {}
 local render=require('pine500.render')
 local original=term.current()
 local fg,bg=original.getTextColor(),original.getBackgroundColor()
 local target,monitorName=original,nil
 if options.target then target=options.target
 elseif not options.terminal then
  if options.monitor then
   target=assert(peripheral.wrap(options.monitor),'Monitor not found: '..options.monitor); monitorName=options.monitor
   assert(target.isColor and target.isColor(),'Use an Advanced Monitor')
  else peripheral.find('monitor',function(name,mon) if not monitorName and mon.isColor() then target,monitorName=mon,name end end) end
 end
 -- A spectator screen is one big picture: the finest text, like the race wall.
 local scale
 if options.watch and target.setTextScale then
  scale=target.getTextScale and target.getTextScale() or 1; target.setTextScale(.5)
 end
 local app=M.new(options); app.monitorName=monitorName
 local renderer
 local ok,err=xpcall(function()
  renderer=render.new(target)
  local function draw()
   local v=app:view(); renderer:draw(v); app.buttons=renderer.buttons
   app.onScreen=v.tv and v.tv.car
  end
  draw()
  local w,h=target.getSize()
  local dirty=false
  local timer=os.startTimer(.05)
  while app.running do
   local event={os.pullEventRaw()}
   if event[1]=='terminate' then app.running=false
   elseif event[1]=='peripheral_detach' and event[2]==monitorName and monitorName then
    renderer:close(); target,monitorName,app.monitorName=original,nil,nil
    renderer=render.new(target); dirty=true
   elseif options.watch and not options.terminal and not options.target and not monitorName and event[1]=='peripheral' and peripheral.getType(event[2])=='monitor'
    and (not options.monitor or options.monitor==event[2]) and peripheral.wrap(event[2]).isColor() then
    -- A spectator screen that was taken down and put back up (or made bigger) carries on.
    renderer:close(); target,monitorName,app.monitorName=peripheral.wrap(event[2]),event[2],event[2]
    if target.setTextScale then scale=scale or 1; target.setTextScale(.5) end
    renderer=render.new(target); dirty=true
   elseif event[1]=='timer' and event[2]==timer then
    local nw,nh=target.getSize()
    if nw~=w or nh~=h then w,h=nw,nh; dirty=true end
    if options.brain then options.brain(app) end
    if app:update() then dirty=true end
    app.sound:tick()
    if dirty and app.running then draw(); dirty=false end
    timer=os.startTimer(.05)
   elseif app:handle(event) then dirty=true end
  end
 end,debug and debug.traceback or tostring)
 pcall(function() app.session:close() end)
 if renderer then renderer:close() end
 if scale then pcall(target.setTextScale,scale) end
 term.redirect(original); original.setTextColor(fg); original.setBackgroundColor(bg)
 if not ok then error(err,0) end
 if not options.target then original.clear(); original.setCursorPos(1,1) end
 return app
end
return M
