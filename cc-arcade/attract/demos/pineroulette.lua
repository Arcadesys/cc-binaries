-- Pine Roulette attract demo: practice roulette (free play wallet, nothing is staked)
-- where the bot drops a chip or two on random bets and spins.
local M={}
function M.run(ctx)
 require('pineroulette.game').run({target=ctx.target,wallet=require('casino.wallet').exhibition('PINE ROULETTE'),
  sound=ctx.silent,voice=ctx.quiet,button=function() end})
end
local LETTERS={'z','x','c','g','e','o'}
-- Every 1 to 1.5 seconds: CLEAR and a chip on a random bet, another chip, then SPIN.
function M.bot(ctx,now)
 ctx.next=ctx.next or now+1
 if now<ctx.next then return end
 ctx.moves=(ctx.moves or 0)+1
 if ctx.moves%3==0 then ctx.next=now+7; return {{'key',keys.space,false}} end
 ctx.next=now+1+math.random()*.5
 if ctx.moves%3==1 then return {{'key',keys.two,false},{'char',LETTERS[math.random(1,#LETTERS)]}} end
 return {{'char',LETTERS[math.random(1,#LETTERS)]}}
end
return M
