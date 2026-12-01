-- Pine Grand Prix attract demo: the practice races the race wall runs with no house, on
-- this screen, with the cars' engines and the announcer kept quiet.
local M={}
function M.run(ctx)
 require('derby.app').display(nil,ctx.target,true)
end
return M
