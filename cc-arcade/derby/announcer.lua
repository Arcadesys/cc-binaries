-- The casino host calls the Pine Grand Prix. It reads the same snapshots the race wall
-- draws (phase, positions, order), so it works for the house race and the free demo.
-- Lines live in voice/host/race/. During the race the host only calls lead changes:
-- no final-lap or photo-finish chatter. Betting, the start and the winner still get a call.
local M={}
M.LEAD_GAP=4500   -- ms between lead-change calls
M.SETTLE=3000     -- ms after the start before lead changes count
M.HOLD=1500       -- ms a new leader must stay in front before the host calls it
M.LINES={'race/open','race/closed','race/go',
 'race/lead1','race/lead2','race/lead3','race/lead4','race/win1','race/win2','race/win3','race/win4'}

local function leader(v)
 local best,bestPos
 for i,p in ipairs(v.positions or {}) do if not bestPos or p>bestPos then best,bestPos=i,p end end
 return best
end

function M.new(host)
 local self={host=host or require('casino.voice').host(),phase=nil,lead=nil,leadAt=0,startAt=0,winner=nil,
  front=nil,frontAt=0}
 self.host:preload(M.LINES)
 -- v: snapshot. now: ms on os.epoch('utc').
 function self:hear(v,now)
  local h=self.host
  local phase=v.phase
  if phase~=self.phase then
   local was=self.phase
   self.phase=phase
   if phase=='OPEN' then h:say('race/open')
   elseif phase=='LOCKED' and was then h:say('race/closed')
   elseif phase=='RUNNING' and was=='LOCKED' then
    h:say('race/go',{now=true}); self.startAt=now; self.winner=nil
    self.lead=leader(v); self.leadAt=now; self.front=self.lead; self.frontAt=now
   elseif phase=='RUNNING' then
    -- Joined mid-race: stay quiet about what already happened.
    self.startAt=now-M.SETTLE; self.lead=leader(v); self.leadAt=now; self.front=self.lead; self.frontAt=now
   end
  end
  if phase=='RUNNING' or phase=='RESULT' then
   local order=v.order or {}
   if order[1] and not self.winner then
    self.winner=order[1]
    if self.startAt>0 then h:say('race/win'..order[1],{now=true}) end
    return
   end
   if phase~='RUNNING' or self.winner then return end
   local first=leader(v)
   if first~=self.front then self.front=first; self.frontAt=now end
   -- A lead change counts once the new leader has held it a moment, so a nose
   -- poking in front for a frame is not a call. A change back to the car we last
   -- called is not news either.
   if first==self.lead or now-self.frontAt<M.HOLD then return end
   if now-self.startAt<M.SETTLE or now-self.leadAt<M.LEAD_GAP or h:busy() then return end
   h:say('race/lead'..first); self.lead=first; self.leadAt=now
  end
 end
 return self
end
return M
