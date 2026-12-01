-- Pine Jack attract demo: practice blackjack (free play wallet, nothing is staked) where the
-- bot deals, hits about half the time and otherwise stands.
local M={}
function M.run(ctx)
 require('pinejack.game').run({target=ctx.target,wallet=require('casino.wallet').exhibition('PINE JACK'),
  sound=ctx.silent,voice=ctx.quiet,button=function() end})
end
-- Every 1.2 to 1.8 seconds: maybe HIT (H), then the middle button (DEAL, or STAND).
function M.bot(ctx,now)
 ctx.next=ctx.next or now+1.5
 if now<ctx.next then return end
 ctx.next=now+1.2+math.random()*.6
 if math.random()<.45 then return {{'key',keys.h,false}} end
 return {{'key',keys.up,false}}
end
return M
