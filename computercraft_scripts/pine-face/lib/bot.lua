-- Bot Smileys: chase the nearest rival through the maze, turn to face it, fire when lined up.
-- They go easy on people: only the closest bot hunts a person, it takes REACT ticks to get
-- its first shot off, waits PAUSE ticks between shots, and its aim wanders by up to WOBBLE.
-- Each bot keeps a little memory (route, jitter, stuck counter) but reads only world state.
local world=require("lib.world")
local bot={REACT=10,PAUSE=12,WOBBLE=9}
local Bot={};Bot.__index=Bot
function bot.new(seed)
  return setmetatable({rng=(seed or 7)%2147483646+1,route=nil,routeAge=0,jitter=0,
    stuck=0,lastX=nil,lastZ=nil,wander=0},Bot)
end
function Bot:random(n)
  self.rng=self.rng*16807%2147483647
  return self.rng%n+1
end
local dirs={{1,0},{-1,0},{0,1},{0,-1}}
-- Breadth-first route from tile a to tile b; returns the list of tiles after a.
local function route(state,ax,az,bx,bz)
  local key=function(x,z) return z*256+x end
  local prev={[key(ax,az)]=false};local q={{ax,az}};local head=1
  while q[head] do
    local x,z=q[head][1],q[head][2];head=head+1
    if x==bx and z==bz then
      local path={};local k=key(x,z)
      while prev[k] do path[#path+1]={k%256,math.floor(k/256)};k=prev[k] end
      local out={};for i=#path,1,-1 do out[#out+1]=path[i] end
      return out
    end
    for _,d in ipairs(dirs) do
      local nx,nz=x+d[1],z+d[2];local k=key(nx,nz)
      if prev[k]==nil and world.tile(state,nx,nz)~="#" then prev[k]=key(x,z);q[#q+1]={nx,nz} end
    end
  end
end
bot.route=route
local function steer(mask,diff,tolerance)
  if diff>tolerance then mask=mask+world.RIGHT elseif diff<-tolerance then mask=mask+world.LEFT end
  return mask
end
-- Is another bot closer to this person than we are?
local function hunted(state,me,person)
  local mine=(person.x-me.x)^2+(person.z-me.z)^2
  for _,o in ipairs(state.players) do
    if o~=me and o.bot and o.alive then
      local d=(person.x-o.x)^2+(person.z-o.z)^2
      if d<mine or (d==mine and o.seat<me.seat) then return true end
    end
  end
  return false
end
-- The way to the nearest rival, for the arrows on a player's screen: "fire" (lined up now),
-- "go", "left", "right" or "back", then the rival when lined up and the angle to it.
function bot.guide(state,seat)
  local me=state.players[seat]
  if not me or not me.alive then return nil end
  local rival,angle=world.aim(state,me)
  if rival then return "fire",rival,angle end
  local near,best=nil,math.huge
  for _,o in ipairs(state.players) do
    local d=(o.x-me.x)^2+(o.z-me.z)^2
    if o~=me and o.alive and d<best then near,best=o,d end
  end
  if not near then return nil end
  local goal=near
  if not world.lineOfSight(state,me,near) then
    -- Round a corner: point at the farthest step of the route that is in plain sight.
    local path=route(state,world.tileAt(me.x),world.tileAt(me.z),world.tileAt(near.x),world.tileAt(near.z)) or {}
    for i,step in ipairs(path) do
      local at={x=step[1],z=step[2]}
      if i>1 and not world.lineOfSight(state,me,at) then break end
      goal=at
    end
  end
  local a=world.wrap(world.bearing(me.x,me.z,goal.x,goal.z)-me.yaw)
  local way=math.abs(a)<=world.AIM and "go" or math.abs(a)>=135 and "back" or a<0 and "left" or "right"
  return way,nil,a
end
function Bot:input(state,seat)
  local me=state.players[seat]
  if not me or not me.alive or state.phase~="play" then self.route=nil;return 0 end
  local target,best=nil,math.huge
  for _,o in ipairs(state.players) do
    if o.seat~=seat and o.alive and (o.bot or not hunted(state,me,o)) then
      local d=(o.x-me.x)^2+(o.z-me.z)^2
      if d<best then best=d;target=o end
    end
  end
  if state.tick%15==0 then self.jitter=self:random(2*bot.WOBBLE+1)-bot.WOBBLE-1 end
  self.pause=math.max(0,(self.pause or 0)-1)
  -- Unstick: if pressing forward got us nowhere, back off and turn for a moment.
  if self.lastX and math.abs(me.x-self.lastX)+math.abs(me.z-self.lastZ)<.01 and self.pushing then
    self.stuck=self.stuck+1 else self.stuck=0 end
  self.lastX,self.lastZ=me.x,me.z;self.pushing=false
  if self.wander>0 then
    self.wander=self.wander-1;self.route=nil
    return world.BACK+(self.wanderDir or world.LEFT)
  end
  if self.stuck>6 then
    self.stuck=0;self.wander=4;self.wanderDir=self:random(2)==1 and world.LEFT or world.RIGHT
    return world.BACK+self.wanderDir
  end
  local mask=0
  if target and world.lineOfSight(state,me,target) then
    self.route=nil;self.seen=(self.seen or 0)+1
    local diff=world.wrap(world.bearing(me.x,me.z,target.x,target.z)-me.yaw+self.jitter)
    mask=steer(mask,diff,(me.bot and world.BOT_TURN or world.TURN)/2)
    -- The reaction time gives you a moment to act when a bot rounds a corner.
    if self.seen>bot.REACT and self.pause==0 and math.abs(diff)<9 then
      mask=mask+world.FIRE;self.pause=(me.rapid or 0)>0 and math.floor(bot.PAUSE/3) or bot.PAUSE
    end
    if best>2.5^2 and math.abs(diff)<40 then mask=mask+world.FWD;self.pushing=true
    elseif best<1.2^2 then mask=mask+world.BACK end
    return mask
  end
  self.seen=0
  -- Out of sight: follow a grid route toward the target (or a random spawn point).
  local tx,tz=world.tileAt(me.x),world.tileAt(me.z)
  self.routeAge=self.routeAge+1
  if not self.route or #self.route==0 or self.routeAge>12 then
    local goal=target
    -- The rapid-fire pickup is worth a detour when it is closer than the nearest rival.
    local pk=state.pickup
    if pk and pk.ready and (me.rapid or 0)==0 and (not target or (pk.x-me.x)^2+(pk.z-me.z)^2<best) then goal=pk end
    -- Hurt bots go for the nearest health pack.
    if me.hp<world.maxHp(me) then
      local near=math.huge
      for _,h in ipairs(state.health or {}) do
        local d=(h.x-me.x)^2+(h.z-me.z)^2
        if h.ready and d<near and d<64 then near=d;goal=h end
      end
    end
    if not goal then goal=state.spawns[self:random(#state.spawns)] end
    self.route=route(state,tx,tz,world.tileAt(goal.x),world.tileAt(goal.z)) or {}
    self.routeAge=0
  end
  local step=self.route[1]
  while step and step[1]==tx and step[2]==tz do table.remove(self.route,1);step=self.route[1] end
  if not step then return 0 end
  local aimX,aimZ=step[1],step[2]
  -- Re-centre in the current tile before turning a corner so the box clears the walls.
  if step[1]~=tx and math.abs(me.z-tz)>.12 then aimX,aimZ=(tx+step[1])/2,tz
  elseif step[2]~=tz and math.abs(me.x-tx)>.12 then aimX,aimZ=tx,(tz+step[2])/2 end
  local diff=world.wrap(world.bearing(me.x,me.z,aimX,aimZ)-me.yaw)
  mask=steer(mask,diff,(me.bot and world.BOT_TURN or world.TURN)/2)
  if math.abs(diff)<35 then mask=mask+world.FWD;self.pushing=true end
  return mask
end
return bot
