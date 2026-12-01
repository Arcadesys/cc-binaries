-- Pine Shut the Box attract demo: a practice round (free play wallet) where the bot rolls
-- and takes the game's suggested tiles.
local M={}
function M.run(ctx)
 require('pinebox.game').run({target=ctx.target,wallet=require('casino.wallet').exhibition('PINE SHUT THE BOX'),
  sound=ctx.silent,voice=ctx.quiet,button=function() end})
end
-- START, ROLL and TAKE by their hotkeys, and the middle button for whatever else is asked.
local STEPS={keys.s,keys.r,keys.t,keys.up}
function M.bot(ctx,now)
 ctx.next=ctx.next or now+1.5
 if now<ctx.next then return end
 ctx.next=now+1.3+math.random()*.5
 ctx.step=(ctx.step or 0)%#STEPS+1
 return {{'key',STEPS[ctx.step],false}}
end
return M
