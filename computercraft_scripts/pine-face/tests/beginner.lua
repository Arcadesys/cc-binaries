-- A first match should be winnable. A slow, clumsy pretend player (it sees everything a
-- second late, aims up to 25 degrees off, and walks at half pace) must beat three bots in most
-- matches, and must still get tagged now and then so there is a game to play.
local world=require("lib.world")
local bot=require("lib.bot")
local LATE,OFF=10,25
local function match(seed,arena)
  local rng=seed*7919+arena
  local function random() rng=rng*16807%2147483647;return rng/2147483647 end
  local s=world.new(seed*31,arena);local bots={}
  for i=2,4 do bots[i]=bot.new(seed*10+i);world.setBot(s,i,true) end
  local seen,off,past=0,0,{}
  while s.phase=="play" and s.tick<6000 do
    local inputs={}
    for i=2,4 do inputs[i]=bots[i]:input(s,i) end
    local me,mask=s.players[1],0
    -- Where the arrows on the screen pointed a second ago.
    local way=bot.guide(s,1);past[s.tick]=way
    if s.tick%8==0 then off=(random()*2-1)*OFF end
    local was=past[s.tick-LATE]
    if me.alive and way then
      if way=="fire" then
        seen=seen+1
        if seen>LATE and s.tick%4==0 then mask=world.FIRE;me.yaw=(me.yaw+off/4)%360 end
      else
        seen=0
        if way=="left" then mask=world.LEFT elseif way=="right" or way=="back" then mask=world.RIGHT
        elseif was and s.tick%2==0 then
          mask=world.FWD
          local _,_,a=bot.guide(s,1)
          if a>8 then mask=mask+world.RIGHT elseif a<-8 then mask=mask+world.LEFT end
        end
      end
    end
    inputs[1]=mask;world.step(s,inputs)
  end
  return s
end
local wins,played,outs=0,0,0
for arena=1,#world.arenas do for seed=1,5 do
  local s=match(seed,arena);played=played+1;outs=outs+s.players[1].deaths
  if s.winner==1 then wins=wins+1 end
end end
print(("beginner: won %d of %d, tagged %.1f times a match"):format(wins,played,outs/played))
assert(wins>=played*.7,"a beginner should win most matches")
assert(outs>=played*.3,"the bots should still be a threat")
return true
