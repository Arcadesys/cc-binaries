-- Attract mode for an arcade cabinet: one game plays itself, silently, with TOUCH TO PLAY
-- on screen until someone taps; then the real game starts, and comes back here when it
-- ends or nobody has touched it for a while (set attract.idle SECONDS, 90 by default).
-- attract <game> [--terminal | --monitor NAME]
-- Hold Ctrl+T at the computer to leave attract mode.
local args={...}
local game=table.remove(args,1)
-- Players on the lockout list see a notice instead of this computer's screen (pinearcade/lockout.lua).
-- The screen is chosen inside it, so the game draws where the lockout can cover it.
require('pinearcade.lockout').run(function()
 local target
 for i,a in ipairs(args) do
  if a=='--terminal' then target=term.current() end
  if a=='--monitor' then target=assert(peripheral.wrap(args[i+1] or ''),'No monitor named '..tostring(args[i+1])); target.setTextScale(1) end
 end
 require('attract.app').run({dir=fs.getDir(shell.getRunningProgram()),game=game,target=target or require('derby.ui').target(),args=args})
end)
