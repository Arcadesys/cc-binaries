-- Pine Links attract demo: the bot takes the game's own suggested shot each time, with a
-- little wobble in aim and power, and plays the hole out.
local pine=require('attract.pine')
local M={}
function M.run(ctx)
 pine.run(ctx,{folder='pine-links',
  step=function(app,dt) app:tick(dt) end,
  brain=function(app,now,m)
   local phase=app.phase
   local waited=pine.waited(m,phase,now)
   if phase=='TITLE' then if waited>1.5 then app:action('start') end
   elseif phase=='SCORECARD' then if waited>6 then app:action('start') end
   elseif phase=='AIM' and waited>2.2 then
    app.aim=(app.aim+(math.random()-.5)*6+540)%360-180
    app.power=math.max(1,math.min(100,app.power*(.9+math.random()*.2)))
    app:updateForecast()
    app:action('swing')
   end
  end})
end
return M
