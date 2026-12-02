-- Entry: pineroulette [--demo] [--terminal | --monitor NAME]
local M={}
function M.run(args)
 require('casino.app').run(args or {},'pineroulette','PINE ROULETTE',function(t,wallet)
  require('pineroulette.game').run({target=t,wallet=wallet})
 end)
end
return M
