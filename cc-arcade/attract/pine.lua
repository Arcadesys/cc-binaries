-- Attract demos for the furball Pine3D games (pine-links, pine-lanes, ...): the game's own
-- App and renderer, with a small "brain" pressing its buttons instead of a player. The
-- game's code is not changed; the demo only calls the same actions a player's taps make.
local M={}
-- The game's own require, as its entry script (e.g. pine-links/golf.lua) builds it: its
-- folder first, then the arcade's shared Pine3D (derby/vendor) and modules.
function M.loader(dir,folder)
 local base='/'..fs.combine(dir,folder)
 local env=setmetatable({},{__index=_G})
 env.require,env.package=require('cc.require').make(env,base)
 env.package.path=env.package.path..';/'..fs.combine(base,'..','derby')..'/?.lua'
 env.package.path=env.package.path..';/'..fs.combine(base,'..')..'/?.lua'
 return env.require
end
-- game: {folder, options (extra App.new options, or a function(ctx, require) returning
--   them), step(app, dt, now), brain(app, now, memory, require), frame (seconds between
--   draws, default .1), setup(app, require, ctx)}
function M.run(ctx,game)
 local req=ctx.require or M.loader(ctx.dir or '',game.folder)
 local App=req('lib.app'); local render=req('lib.render')
 local t=ctx.target
 local options={sound=ctx.silent,seed=math.random(1,999999)}
 local extra=game.options
 if type(extra)=='function' then extra=extra(ctx,req) end
 for k,v in pairs(extra or {}) do options[k]=v end
 local app=App.new(options)
 term.redirect(t)
 local r=render.new(t)
 ctx.cleanup(function() if r.close then r:close() end end)
 local w,h=t.getSize()
 app.smallDisplay=w<39 or h<19; app.small=app.smallDisplay
 if game.setup then game.setup(app,req,ctx) end
 local memory={}
 local last=ctx.clock()
 local frame=game.frame or .1
 local timer=os.startTimer(frame)
 r:draw(app:view())
 while true do
  local _,id=os.pullEvent('timer')
  if id==timer then
   local now=ctx.clock()
   local dt=math.min(.25,now-last); last=now
   if game.step then game.step(app,dt,now) end
   game.brain(app,now,memory,req)
   r:draw(app:view())
   if r.buttons then app.buttons=r.buttons end
   timer=os.startTimer(frame)
  end
 end
end
-- How long the app has been in its current phase (phase read by get(app)).
function M.waited(memory,phase,now)
 if memory.phase~=phase then memory.phase=phase; memory.since=now end
 return now-memory.since
end
return M
