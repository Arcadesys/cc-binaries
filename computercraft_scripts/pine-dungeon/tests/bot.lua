-- A simple player for test campaigns: it only chooses ordinary actions.
-- Shared by tests/run.lua (pure world) and tests/runtime.lua (real event loop).
local world=require("lib.world")
local bot={}
local dirs={{1,0,"east"},{0,1,"south"},{-1,0,"west"},{0,-1,"north"}}
local facingIndex={north=1,east=2,south=3,west=4}
function bot.relative(s,direction)
  if not direction then return nil end
  local difference=(facingIndex[direction]-facingIndex[s.player.facing])%4
  return ({[0]="forward",[1]="turn_right",[2]="backward",[3]="turn_left"})[difference]
end
local function passable(s,x,z,useKey)
  local t=world.tile(s,x,z)
  if t=="#" then return false end
  if t=="+" and not useKey then return false end
  return s.items[z..":"..x]~="&"
end
-- First direction of a shortest walk to goal {x,z}, or nil.
function bot.route(s,gx,gz,useKey)
  local p=s.player
  local q={{p.x,p.z,nil}};local seen={[p.x..":"..p.z]=true};local head=1
  while q[head] do
    local here=q[head];head=head+1
    if here[1]==gx and here[2]==gz then return here[3] end
    for _,d in ipairs(dirs) do
      local x,z=here[1]+d[1],here[2]+d[2];local k=x..":"..z
      if not seen[k] and passable(s,x,z,useKey) then
        seen[k]=true;q[#q+1]={x,z,here[3] or d[3]}
      end
    end
  end
end
local function goal(s)
  local p=s.player
  if bot.route(s,s.exit.x,s.exit.z,false) or p.keys>0 then
    return bot.route(s,s.exit.x,s.exit.z,p.keys>0)
  end
  for k,item in pairs(s.items) do
    if item=="=" then
      local z,x=k:match("^(%d+):(%d+)$");return bot.route(s,tonumber(x),tonumber(z),false)
    end
  end
end
local function dist(a,b) return math.abs(a.x-b.x)+math.abs(a.z-b.z) end
function bot.choose(s)
  local p=s.player;local boss=world.boss(s)
  if p.hp<=5 and p.potions>0 and p.hp<p.maxHp then return "heal" end
  local ahead={x=p.x,z=p.z}
  for _,d in ipairs(dirs) do if d[3]==p.facing then ahead.x=p.x+d[1];ahead.z=p.z+d[2] end end
  -- A hissing creeper: strike it if it is in front, otherwise back away.
  for _,m in ipairs(s.monsters) do
    if m.hp>0 and m.kind=="c" and m.fuse and dist(m,p)==1 then
      if m.x==ahead.x and m.z==ahead.z then return "attack" end
      for _,d in ipairs(dirs) do
        local x,z=p.x+d[1],p.z+d[2];local action=bot.relative(s,d[3])
        if (action=="forward" or action=="backward") and passable(s,x,z) and world.tile(s,x,z)~="+"
          and not world.monsterAt(s,x,z) and dist(m,{x=x,z=z})>=2 then return action end
      end
    end
  end
  if boss and boss.charging then
    for _,d in ipairs(dirs) do
      local x,z=p.x+d[1],p.z+d[2]
      if not world.solid(s,x,z) and not world.monsterAt(s,x,z) and x~=boss.x and z~=boss.z then
        return bot.relative(s,d[3])
      end
    end
  end
  local target;local best=99
  for _,m in ipairs(s.monsters) do
    if m.hp>0 then
      local d=dist(m,p)
      if d<best and (m.kind=="W" or d<=2) then best=d;target=m end
    end
  end
  if target then
    if best==1 and target.x==ahead.x and target.z==ahead.z then return "attack" end
    local action=bot.relative(s,bot.route(s,target.x,target.z,false))
    if action then return action end
  end
  local dir=goal(s);local action=bot.relative(s,dir)
  if action=="forward" or action=="backward" then
    for _,d in ipairs(dirs) do
      if d[3]==dir then
        local x,z=p.x+d[1],p.z+d[2]
        -- Do not end a move on spikes that are about to stand up.
        if world.tile(s,x,z)=="^" and world.spikesUp(s) and world.tile(s,p.x,p.z)~="^" then return "wait" end
      end
    end
  end
  return action
end
return bot
