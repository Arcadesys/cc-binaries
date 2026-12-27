-- Race-day sound for the display and the betting station. Notes go through casino.sound,
-- which holds them until the frame loop plays them, so sound never sleeps the event loop.
-- Times are milliseconds on os.epoch('utc'); the caller passes `now` and ticks the queue.
local M={}
-- Engines: a low didgeridoo drone, a note every ENGINE ms, warbling up and down a
-- semitone like a revving motor. Its pitch follows how fast the field is going.
local ENGINE=140
local PLACES={24,19,14,10}
function M.new(sound)
 local self={sound=sound or require('casino.sound')(),phase=nil,second=nil,placed=0,engineAt=0,beat=0}
 local function note(at,instrument,volume,pitch) self.sound:play(at,instrument,volume,pitch) end
 -- The display calls this with every snapshot. Joining mid-race stays quiet until a
 -- phase change is actually seen, so only real starts and finishes get fanfares.
 function self:hear(v,now)
  local phase=v.phase
  if phase~=self.phase then
   local was=self.phase
   if phase=='RUNNING' and was=='LOCKED' then
    for i,p in ipairs({12,16,19,24}) do note(now+(i-1)*90,'bell',1.2,p) end
    note(now,'snare',1.2,12); note(now,'basedrum',1.2,8)
    -- Engines roar off the line: a quick rev from low to high.
    for k=0,5 do note(now+k*60,'didgeridoo',1,6+k*3) end
    self.engineAt=now+400; self.lastAt=nil
   elseif phase=='RESULT' and was=='RUNNING' then
    for i,p in ipairs({12,16,19,24,19,24}) do note(now+400+(i-1)*130,'bell',1,p) end
    note(now+1100,'chime',1,24)
   elseif phase=='CANCELLED' then
    note(now,'bass',1,8); note(now+150,'bass',1,4); note(now+300,'bass',1,0)
   end
   self.phase=phase; self.second=nil; self.contact=nil; self.placed=#(v.order or {})
  end
  if phase=='LOCKED' and v.seconds and v.seconds>0 and v.seconds~=self.second then
   self.second=v.seconds
   if v.seconds<=3 then
    note(now,'pling',1,12+(3-v.seconds)*4)
    -- Drivers blip the throttle on the grid.
    for k=0,2 do note(now+120+k*70,'didgeridoo',.8,8+k*4) end
   else note(now,'hat',.6,18) end
  end
  if phase=='RUNNING' then
   -- Contact: a crash is a boom and a rattle of parts, a clip one sharp knock, a spin a
   -- falling squeal. What had already happened when we joined stays quiet.
   local states,clips,crashes=v.states or {},v.clips or {},v.crashes or {}
   local was=self.contact
   if was then
    local crash,clip,spin
    for i,state in ipairs(states) do
     if (crashes[i] or 0)>(was.crashes[i] or 0) then crash=true elseif (clips[i] or 0)>(was.clips[i] or 0) then clip=true end
     if state=='spin' and was.states[i]~='spin' then spin=true end
    end
    if crash then
     note(now,'basedrum',2,2); note(now,'snare',2,4); note(now+80,'snare',1.6,2)
     note(now+160,'basedrum',1.4,0); note(now+260,'snare',1,0); note(now+380,'snare',.6,0)
    elseif clip then note(now,'snare',1.4,8); note(now,'basedrum',1.2,8) end
    if spin and not crash then for k=0,4 do note(now+60+k*90,'flute',.9,23-k%2*2-k) end end
   end
   self.contact={states=states,clips=clips,crashes=crashes}
   -- How fast the field is going: the average progress per second, compared with an
   -- even pace (a whole race in about 44 seconds).
   local sum=0; for _,p in ipairs(v.positions or {}) do sum=sum+p end
   if self.lastAt and now>self.lastAt then
    local rate=(sum-self.lastSum)/#(v.positions or {1})/((now-self.lastAt)/1000)*44
    self.rate=(self.rate or 1)*.8+math.max(0,math.min(1.6,rate))*.2
   end
   self.lastAt,self.lastSum=now,sum
   -- Keep a steady beat even when frames come slower than the notes: schedule each due
   -- note at its own time (the queue plays it then). After a long gap, start afresh.
   if self.engineAt<now-500 then self.engineAt=now end
   while self.engineAt<=now+50 do
    local at=self.engineAt
    self.engineAt=at+ENGINE; self.beat=self.beat+1
    local pitch=math.floor(math.max(2,math.min(20,6+((self.rate or 1)-.8)*20))+.5)+self.beat%2
    note(at,'didgeridoo',.7,pitch)
    if self.beat%4==0 then note(at,'bass',.5,math.max(0,pitch-6)) end
   end
   local order=v.order or {}
   while self.placed<#order do
    self.placed=self.placed+1
    note(now,'bell',1.2,PLACES[self.placed] or 12); note(now,'snare',.8,16)
   end
  end
  self.sound:tick(now)
 end
 -- Betting station feedback.
 function self:move(now) note(now,'hat',.4,20); self.sound:tick(now) end
 function self:ticket(accepted,now)
  if accepted then note(now,'bell',1,12); note(now+100,'bell',1,16); note(now+200,'bell',1,19)
  else note(now,'bass',1,6); note(now+120,'bass',1,3) end
  self.sound:tick(now)
 end
 function self:tick(now) self.sound:tick(now) end
 return self
end
return M
