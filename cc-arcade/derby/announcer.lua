-- The casino host calls the Pine Grand Prix. It reads the same snapshots the race wall
-- draws (phase, positions, order), so it works for the house race and the free demo.
-- Lines live in voice/host/race/. Calls are spaced out so the host never talks over
-- himself, and the big moments (start, final lap, winner) cut in front of chatter.
local M={}
M.LAPS=3          -- matches derby.scene.laps
M.LEAD_GAP=4500   -- ms between lead-change calls
M.SETTLE=3000     -- ms after the start before lead changes count
M.LINES={'race/open','race/closed','race/go','race/final','race/photo',
 'race/lead1','race/lead2','race/lead3','race/lead4','race/win1','race/win2','race/win3','race/win4'}

local function leader(v)
 local best,bestPos
 for i,p in ipairs(v.positions or {}) do if not bestPos or p>bestPos then best,bestPos=i,p end end
 return best,bestPos or 0
end
local function second(v,first)
 local best
 for i,p in ipairs(v.positions or {}) do if i~=first and (not best or p>best) then best=p end end
 return best or 0
end

function M.new(host)
 local self={host=host or require('casino.voice').host(),phase=nil,lead=nil,leadAt=0,startAt=0,final=false,winner=nil}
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
    h:say('race/go',{now=true}); self.startAt=now; self.final=false; self.winner=nil; self.photo=false
    self.lead=leader(v); self.leadAt=now
   elseif phase=='RUNNING' then
    -- Joined mid-race: stay quiet about what already happened.
    self.startAt=now-M.SETTLE; self.lead=leader(v); self.leadAt=now; self.final=true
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
   local first,pos=leader(v)
   if not self.final and pos*M.LAPS>=M.LAPS-1 then
    self.final=true
    h:say('race/final',{now=true}); self.leadAt=now; self.lead=first
    return
   end
   if self.final and not self.photo and pos>.97 and pos-second(v,first)<.004 then self.photo=true; h:say('race/photo',{now=true}) end
   if first~=self.lead and now-self.startAt>=M.SETTLE and now-self.leadAt>=M.LEAD_GAP and not h:busy() then
    h:say('race/lead'..first); self.leadAt=now
   end
   if first~=self.lead and (now-self.startAt<M.SETTLE or now-self.leadAt<M.LEAD_GAP) then return end
   self.lead=first
  end
 end
 return self
end
return M
