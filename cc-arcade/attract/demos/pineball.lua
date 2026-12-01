-- Pine Ball attract demo: a game against the CPU where the bot swings at most pitches,
-- sometimes early, sometimes late, and lets a few go by.
local pine=require('attract.pine')
local M={}
function M.run(ctx)
 pine.run(ctx,{folder='pine-ball',options={mode='cpu',innings=3},
  step=function(app,dt) app:advance(dt*1000) end,
  brain=function(app,now,m,req)
   local phase=app.phase
   local waited=pine.waited(m,phase,now)
   if phase=='SETUP' then if waited>1.5 then app:action('start') end
   elseif phase=='INTRO' then if waited>1.5 then app:action('swing') end
   elseif phase=='FINAL' then if waited>6 then app:action('restart') end
   elseif (phase=='WINDUP' or phase=='PITCH') and app.pitch and not app.swing then
    if m.pitch~=app.pitch then
     m.pitch=app.pitch; m.take=math.random()<.2
     -- Timing off by up to 90 ms either way: perfect, good, weak or a miss.
     m.off=(math.random()*2-1)*90
    end
    local drive=req('lib.baseball').SWING_DRIVE_MS or 0
    if not m.take and app.clock>=app.pitch.arrivesAt-drive+m.off then app:action('swing') end
   end
  end})
end
return M
