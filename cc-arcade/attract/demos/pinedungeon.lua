-- Pine Dungeon attract demo: the bot wanders the dungeon, fights what it meets and drinks
-- a potion when it is hurt. Only the player's own actions are used (forward, turn_left,
-- turn_right, attack, heal, new), so the demo keeps working as the dungeon changes.
local pine=require('attract.pine')
local M={}
function M.run(ctx)
 pine.run(ctx,{folder='pine-dungeon',frame=.45,
  brain=function(app,now,m)
   local state=app.state
   local playing=state.phase=='play' and not app.overlay
   if not playing then
    m.over=m.over or now
    if now-m.over>5 then m.over=nil; app.overlay=nil; app:action('new') end
    return
   end
   m.over=nil
   local p=state.player or {}
   if p.hp and p.maxHp and p.hp<p.maxHp*.4 and (p.potions or 0)>0 and math.random()<.5 then app:action('heal'); return end
   local x,z,hp=p.x,p.z,p.hp
   local r=math.random()
   if m.blocked or r<.12 then
    app:action(math.random()<.5 and 'turn_left' or 'turn_right'); m.blocked=false
   elseif r<.22 then app:action('attack')
   else
    app:action('forward')
    -- Didn't move (a wall or a monster): fight once, then turn next time.
    if p.x==x and p.z==z and hp==p.hp then app:action('attack'); m.blocked=true end
   end
  end})
end
return M
