-- Pine Slots attract demo: practice spins (free play wallet), sometimes at max bet.
local M={}
M.redstone=true -- the pull arm is a player too
local KEYS
function M.run(ctx)
 KEYS={[keys.space]='arm',[keys.two]='max',[keys.one]='bet'}
 require('pineslots.machine').run({target=ctx.target,wallet=require('casino.wallet').exhibition('PINE SLOTS'),
  sound=ctx.silent,voice=ctx.quiet,
  -- Only the bot's keys: the real pull arm and buttons end the demo instead.
  controls={poll=function() return {} end,key=function(_,k) return KEYS[k] end}})
end
function M.bot(ctx,now)
 ctx.next=ctx.next or now+1.5
 if now<ctx.next then return end
 ctx.next=now+4+math.random()*1.5
 if math.random()<.25 then return {{'key',keys.two,false},{'key',keys.space,false}} end
 return {{'key',keys.space,false}}
end
return M
