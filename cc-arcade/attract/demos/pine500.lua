-- Pine 500 attract demo: a solo race with a computer driver in your seat too. No network,
-- so the demo never shows up on other computers as a race to join.
local M={}
local noop=function() end
local quiet={play=noop,engine=noop,tyres=noop,tick=noop}
function M.run(ctx)
 local bot=require('pine500.bot')
 local driver,since,phase
 require('pine500.app').run({target=ctx.target,solo=true,hard=true,sound=quiet,now=function() return ctx.clock()*1000 end,
  seed=math.random(1,99999),course=math.random(1,2),
  brain=function(app)
   local s=app.session
   if not driver then
    driver=bot.new(math.random(1,9999))
    app.mask=function() return s.state and driver:input(s.state,1) or 0 end
   end
   if s.phase~=phase then phase,since=s.phase,ctx.clock() end
   if phase~='play' and ctx.clock()-since>(phase=='over' and 6 or 1.5) then app:command('start') end
   -- Show off a different view now and then.
   app.camera=math.floor(ctx.clock()/9)%3+1
  end})
end
return M
