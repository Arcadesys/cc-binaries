-- Pine Lanes attract demo: one bowler who picks a mascot, nudges the throw a little each
-- time and bowls the frames out.
local pine=require('attract.pine')
local M={}
local function set(app,name,fx) app:action('select_'..name); app:action(('set@%.3f'):format(fx)) end
function M.run(ctx)
 pine.run(ctx,{folder='pine-lanes',
  step=function(app,dt) app:tick(dt) end,
  brain=function(app,now,m)
   local phase=app.phase
   local waited=pine.waited(m,phase,now)
   if phase=='SETUP' then if waited>1.5 then app:action('start') end
   elseif phase=='MASCOTS' then
    if waited>.8 and not m.picked then m.picked=true; for _=1,math.random(0,3) do app:action('mascot_next') end end
    if waited>2 then app:action('mascot_confirm'); m.picked=nil end
   elseif phase=='AIM' then
    if waited>.8 and not m.set then
     m.set=true
     set(app,'position',.4+math.random()*.2); set(app,'aim',.45+math.random()*.1)
     set(app,'power',.7+math.random()*.25); set(app,'hook',.4+math.random()*.2)
    end
    if waited>2.2 then app:action('roll'); m.set=nil end
   elseif phase=='RESULT' then if waited>2 then app:action('continue') end
   elseif phase=='FINAL' then if waited>6 then app:action('restart') end end
  end})
end
return M
