-- Pine Face attract demo: a solo match, with the game's own bot driving seat 1 too, so four
-- bots chase each other round the arena. No network: the demo never shows up on other
-- cabinets as a lobby.
local pine=require('attract.pine')
local M={}
local noop=function() end
local offline={open=noop,close=noop,isOpen=function() return false end,broadcast=noop,send=noop,
 receive=function() return nil end,host=noop,unhost=noop,lookup=function() return nil end}
function M.run(ctx)
 pine.run(ctx,{folder='pine-face',frame=.1,
  options=function(c) return {solo=true,rednet=offline,now=function() return c.clock()*1000 end} end,
  setup=function(app,req)
   local driver=req('lib.bot').new(math.random(1,9999))
   app.mask=function(self)
    local s=self.session
    return s.state and driver:input(s.state,1) or 0
   end
  end,
  step=function(app,dt,now) app:update(now*1000) end,
  brain=function(app,now,m)
   local phase=app.session.phase
   local waited=pine.waited(m,phase,now)
   if (phase=='lobby' and waited>1.5) or (phase=='over' and waited>6) then app:command('start') end
  end})
end
return M
