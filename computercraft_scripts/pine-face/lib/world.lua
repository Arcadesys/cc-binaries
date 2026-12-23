-- Deterministic Smiley-tag arena. Fixed 0.1 s ticks; no terminal, clock or network.
-- Tile (x,z) covers [x-.5,x+.5] x [z-.5,z+.5]. Yaw is degrees: 0 faces +x (east),
-- 90 faces +z (south), so turning right adds yaw.
local world={}
-- Arenas: original maps. The first three are deathmatch-style: big rooms joined by
-- corridors and loops, with no dead ends. Walls: "#" blue tech, "%" tan stone, "&" hot
-- rust (all solid). Floors: "." plain, "," hot. 1-4 seat starts, "r" extra respawn
-- points, "R" the rapid-fire pickup, "+" a health pack. Every floor tile must be reachable.
world.arenas={
  {name="THE FOUNDRY",rows={
    "%%%%%%%%#############",
    "%1.....%######.....2#",
    "%.........r.........#",
    "%......%##,###......#",
    "%....r.%#&,&##.r....#",
    "%+.....%&&,&&#.....+#",
    "%%%.%%%%,,,,,####.###",
    "###.#&&&,&,&,&&&#.###",
    "###r,,,,,,R,,,,,,r###",
    "###.#&&&,&,&,&&&&.###",
    "###.###&,,,,,&%%#.#%%",
    "#+.....&&&,&&&.....+%",
    "#....r.##&,&#%.r....%",
    "#......##&,&#%......%",
    "#.........r.........%",
    "#3.....#######.....4%",
    "#############%%%%%%%%",
  }},
  {name="SLAG PIT",rows={
    "########################",
    "#1.........r..........2#",
    "#.#####.########.#####.#",
    "#.#####..+.r.....#####.#",
    "#.#%%%#####,,#####%%%#.#",
    "#.#.r.%,,,,,,,,,,&.r.#.#",
    "#.#...%,,,,,,,,,,&...%.#",
    "#.....%,,&,,,,&,,&.....#",
    "#+#...,,,,,R,,,,,,...%.#",
    "#.#...,,,,,,,,,,,,...%+#",
    "#.....%,,&,,,,&,,&.....#",
    "#.#...%,,,,,,,,,,&...%.#",
    "#.#.r.%,,,,,,,,,,&.r.%.#",
    "#.#%%%%&&&&,,&&&&&%%%%.#",
    "#.#####.....r.+..#####.#",
    "#.#####.########.#####.#",
    "#3..........r.........4#",
    "########################",
  }},
  {name="NINE ROOMS",rows={
    "%%%%%%%######%%%%%%",
    "%1....%....+#....2%",
    "%........r........%",
    "%..%............%.%",
    "%....r%.....#r....%",
    "%%%.%%%#...##%%.%%%",
    "#.....#,,,,,&....+#",
    "#......,,,,,&..r..#",
    "#..r..#,,R,,......#",
    "#+....#,,,,,&.....#",
    "###.###&...&&##.###",
    "%....r%.....#r....%",
    "%.%............%..%",
    "%........r........%",
    "%3....%+....#....4%",
    "%%%%%%%######%%%%%%",
  }},
  {name="PINE MAZE",rows={
    "################",
    "#1.....#......2#",
    "#.##.#.#.##.#..#",
    "#.#..#...#..#.##",
    "#.#.##.#r#.##..#",
    "#......#.......#",
    "###.##.###.#.#.#",
    "#...#..r.....#.#",
    "#.#...##.##.r..#",
    "#.#.#..r.....#.#",
    "#...#.##.#.###.#",
    "#.#.......r....#",
    "#.#.##.#.#.##.##",
    "#..r...#.#..#..#",
    "#3...#.....#..4#",
    "################",
  }},
  {name="RING ROAD",rows={
    "##################",
    "#1......#.......2#",
    "#.####..#..####..#",
    "#.#r...........#.#",
    "#.#.##########.#.#",
    "#...#........#...#",
    "#.#.#.##..##.#.#.#",
    "#.#...#....#...#.#",
    "###.#.#.r..#.#.###",
    "#...#...#r...#...#",
    "#.#.#.#....#.#.#.#",
    "#.#.#.##..##.#.#.#",
    "#...#........#...#",
    "#.#.####..####.#.#",
    "#.#r...........#.#",
    "#..####..#..####.#",
    "#3.......#......4#",
    "##################",
  }},
  {name="PILLAR HALL",rows={
    "################",
    "#1............2#",
    "#..#..#..#..#..#",
    "#..............#",
    "#.r#..#..#..#r.#",
    "#......##......#",
    "#..#..#..#..#..#",
    "#...#......#...#",
    "#...#......#...#",
    "#..#..#..#..#..#",
    "#......##......#",
    "#.r#..#..#..#r.#",
    "#..............#",
    "#..#..#..#..#..#",
    "#3............4#",
    "################",
  }},
  {name="TWIN COURTS",rows={
    "####################",
    "#1.....#....#.....2#",
    "#..##..#....#..##..#",
    "#..#r..........r#..#",
    "#......#.##.#......#",
    "####.###.##.###.####",
    "#......#....#......#",
    "#.#..#........#..#.#",
    "#.#..#.#.rr.#.#..#.#",
    "#......#....#......#",
    "####.###.##.###.####",
    "#......#.##.#......#",
    "#..#r..........r#..#",
    "#..##..#....#..##..#",
    "#3.....#....#.....4#",
    "####################",
  }},
}
world.map=world.arenas[1].rows
world.SEATS=4
world.FWD,world.BACK,world.LEFT,world.RIGHT,world.FIRE=1,2,4,8,16
world.SLEFT,world.SRIGHT=32,64 -- strafe (sidestep) left and right
world.TURN=15         -- degrees per tick
world.SPEED=.25       -- tiles per tick
world.RADIUS=.3       -- half-size of a player's collision box
world.HIT=.38         -- bullet-to-centre hit distance
world.BULLET_SPEED=.6
world.BULLET_LIFE=25
world.COOLDOWN=4
world.HP=5            -- hits a person can take
world.SHOTS=2         -- a person's shots in the air at once
-- People get help and bots are handicapped (state.players[n].bot), so a first match is
-- winnable. Bots walk and turn slowly, their shots can be sidestepped, and two hits tag one.
world.BOT_HP=2
world.BOT_SPEED=.15
world.BOT_TURN=9
world.BOT_BULLET=.35
-- Aim help for people: a shot fired within AIM degrees of a rival in plain sight goes
-- straight at it, the view swings to face it, and shots at bots bend after them by HOMING.
world.AIM=30
world.AIM_RANGE=8     -- as far as the 3D view draws
world.HOMING=12       -- degrees per tick
world.RESPAWN=12
world.SHIELD=30
world.BOT_SHIELD=8
world.WIN=10
-- Rapid fire: a glowing pickup in the middle of every arena. Grab it for RAPID ticks of
-- fast shooting (up to RAPID_SHOTS shots in the air, RAPID_COOLDOWN ticks apart). Being
-- tagged loses it. It comes back PICKUP_BACK ticks after someone takes it.
world.RAPID=80
world.RAPID_SHOTS=3
world.RAPID_COOLDOWN=1
world.PICKUP_BACK=150
world.PICKUP_REACH=.8
-- Health packs ("+"): a hurt Smiley that touches one is healed to full. Each comes back
-- HEALTH_BACK ticks after it is taken.
world.HEALTH_BACK=100
-- Tags in a row without being tagged earn a shout-out.
world.STREAKS={[3]="IS ON A TEAR!",[5]="IS UNSTOPPABLE!",[8]="IS A WALKING STORM!"}
world.WALLS={["#"]=true,["%"]=true,["&"]=true}
world.colors={"yellow","cyan","lime","red"}
local function bit(mask,b) return mask and math.floor(mask/b)%2==1 end
world.bit=bit
local function nextRandom(state)
  state.rng=state.rng*16807%2147483647
  return state.rng
end
function world.random(state,n) return nextRandom(state)%n+1 end
-- Arena number n, clamped to the list (1 when unknown).
function world.arenaIndex(n)
  n=math.floor(tonumber(n) or 1)
  if n<1 or n>#world.arenas then n=1 end
  return n
end
local function load(state,arena)
  state.arena=world.arenaIndex(arena or state.arena)
  local rows=world.arenas[state.arena].rows
  state.width=#rows[1];state.height=#rows;state.tiles={};state.looks={};state.spawns={};state.seatSpawn={}
  state.health={};local rapid
  for z,row in ipairs(rows) do
    assert(#row==state.width,"uneven arena row "..z)
    state.tiles[z]={};state.looks[z]={}
    for x=1,#row do
      local c=row:sub(x,x)
      local wall=world.WALLS[c]
      state.tiles[z][x]=wall and "#" or "."
      -- What the tile looks like: its wall style, or "," for a hot floor.
      state.looks[z][x]=(wall or c==",") and c or "."
      if c=="R" then rapid={x=x,z=z}
      elseif c=="+" then state.health[#state.health+1]={x=x,z=z,ready=true,back=0}
      elseif not wall and c~="." and c~="," then
        state.spawns[#state.spawns+1]={x=x,z=z}
        local seat=tonumber(c);if seat then state.seatSpawn[seat]=#state.spawns end
      end
    end
  end
  -- The rapid-fire pickup sits on "R", or else the open tile nearest the middle.
  if not rapid then
    local cx,cz=(state.width+1)/2,(state.height+1)/2;local best
    for z=1,state.height do for x=1,state.width do
      if state.tiles[z][x]=="." then
        local d=(x-cx)^2+(z-cz)^2
        if not best or d<best.d-1e-9 then best={x=x,z=z,d=d} end
      end
    end end
    rapid=best
  end
  state.pickup={x=rapid.x,z=rapid.z,ready=true,back=0}
end
function world.tile(state,x,z)
  local row=state.tiles[z];return row and row[x] or "#"
end
-- The look of a tile: "#", "%" or "&" for walls, "." or "," for floors.
function world.look(state,x,z)
  local row=state.looks and state.looks[z];return row and row[x] or world.tile(state,x,z)
end
local function tileAt(v) return math.floor(v+.5) end
world.tileAt=tileAt
function world.solid(state,px,pz)
  return world.tile(state,tileAt(px),tileAt(pz))=="#"
end
-- Does a box of half-size r centred at (px,pz) touch a wall?
local function blocked(state,px,pz,r)
  for z=tileAt(pz-r),tileAt(pz+r) do
    for x=tileAt(px-r),tileAt(px+r) do
      if world.tile(state,x,z)=="#" then return true end
    end
  end
  return false
end
world.blocked=blocked
-- Yaw from (ax,az) toward (bx,bz), in degrees.
function world.bearing(ax,az,bx,bz)
  return math.deg(math.atan2 and math.atan2(bz-az,bx-ax) or math.atan(bz-az,bx-ax))
end
function world.wrap(a)
  a=a%360;if a>180 then a=a-360 end;return a
end
-- Straight segment with no wall tile on it.
function world.lineOfSight(state,a,b)
  local dx,dz=b.x-a.x,b.z-a.z
  local steps=math.max(1,math.ceil(math.sqrt(dx*dx+dz*dz)/.1))
  for i=1,steps-1 do
    if world.solid(state,a.x+dx*i/steps,a.z+dz*i/steps) then return false end
  end
  return true
end
local function facingCentre(state,x,z)
  return world.bearing(x,z,(state.width+1)/2,(state.height+1)/2)
end
function world.maxHp(p) return p.bot and world.BOT_HP or world.HP end
local function place(state,p,spawn)
  p.x,p.z=spawn.x,spawn.z
  p.yaw=math.floor(facingCentre(state,p.x,p.z)/90+.5)*90%360
  p.hp=world.maxHp(p);p.alive=true;p.respawn=0;p.shield=p.bot and world.BOT_SHIELD or world.SHIELD;p.cooldown=0;p.rapid=0
end
-- The spawn farthest from every living player; ties go to the seeded RNG.
local function freeSpawn(state,who)
  local best,bestD={},-1
  for _,s in ipairs(state.spawns) do
    local d=math.huge
    for _,o in ipairs(state.players) do
      if o~=who and o.alive then d=math.min(d,(o.x-s.x)^2+(o.z-s.z)^2) end
    end
    if d>bestD+1e-9 then best={s};bestD=d elseif math.abs(d-bestD)<=1e-9 then best[#best+1]=s end
  end
  return best[world.random(state,#best)]
end
function world.new(seed,arena)
  local state={tick=0,phase="play",rng=(seed or 1)%2147483646+1,players={},bullets={},events={},
    message="First to "..world.WIN.." tags wins!"}
  load(state,arena)
  for seat=1,world.SEATS do
    local p={seat=seat,score=0,deaths=0}
    place(state,p,state.spawns[state.seatSpawn[seat]])
    p.shield=0
    state.players[seat]=p
  end
  return state
end
-- Say whether a bot or a person has this seat. A person taking over starts with full health.
function world.setBot(state,seat,isBot)
  local p=state.players[seat]
  if (p.bot or false)~=isBot then p.bot=isBot;if p.alive then p.hp=world.maxHp(p) end end
end
-- The rival this player is lined up with: in plain sight, unshielded and nearest the middle
-- of the view. Returns the rival and the angle to it, or nil.
function world.aim(state,p)
  if not p or not p.alive then return nil end
  local best,angle
  for _,o in ipairs(state.players) do
    if o~=p and o.alive and (o.shield or 0)<=0 and (o.x-p.x)^2+(o.z-p.z)^2<=world.AIM_RANGE^2 then
      local a=world.wrap(world.bearing(p.x,p.z,o.x,o.z)-p.yaw)
      if math.abs(a)<=world.AIM and (not best or math.abs(a)<math.abs(angle)) and world.lineOfSight(state,p,o) then best,angle=o,a end
    end
  end
  return best,angle
end
local function event(state,e) state.events[#state.events+1]=e end
local function hit(state,victim,owner)
  if victim.shield>0 then event(state,{kind="block",seat=victim.seat,by=owner});return end
  victim.hp=victim.hp-1
  event(state,{kind="hit",seat=victim.seat,by=owner})
  if victim.hp>0 then return end
  victim.alive=false;victim.respawn=world.RESPAWN;victim.deaths=victim.deaths+1;victim.rapid=0;victim.streak=0
  local shooter=state.players[owner];shooter.score=shooter.score+1;shooter.streak=(shooter.streak or 0)+1
  event(state,{kind="tag",seat=victim.seat,by=owner})
  state.message="P"..owner.." tagged P"..victim.seat.."!"
  local shout=world.STREAKS[shooter.streak]
  if shout then state.message="P"..owner.." "..shout;event(state,{kind="streak",seat=owner,n=shooter.streak}) end
  if shooter.score>=world.WIN and state.phase=="play" then
    state.phase="over";state.winner=owner;state.message="P"..owner.." WINS!"
  end
end
local function crowded(state,p,x,z)
  for _,o in ipairs(state.players) do
    if o~=p and o.alive then
      local before=(o.x-p.x)^2+(o.z-p.z)^2;local after=(o.x-x)^2+(o.z-z)^2
      if after<(2*world.RADIUS)^2 and after<before then return true end
    end
  end
  return false
end
local function move(state,p,dx,dz)
  if dx~=0 and not blocked(state,p.x+dx,p.z,world.RADIUS) and not crowded(state,p,p.x+dx,p.z) then p.x=p.x+dx end
  if dz~=0 and not blocked(state,p.x,p.z+dz,world.RADIUS) and not crowded(state,p,p.x,p.z+dz) then p.z=p.z+dz end
end
-- How many of a seat's shots are in the air.
function world.shots(state,seat)
  local n=0
  for _,b in ipairs(state.bullets) do if b.owner==seat then n=n+1 end end
  return n
end
local function stepPlayer(state,p,mask)
  if not p.alive then
    p.respawn=p.respawn-1
    if p.respawn<=0 then place(state,p,freeSpawn(state,p));event(state,{kind="spawn",seat=p.seat}) end
    return
  end
  if p.shield>0 then p.shield=p.shield-1 end
  if p.cooldown>0 then p.cooldown=p.cooldown-1 end
  local turn=p.bot and world.BOT_TURN or world.TURN
  if bit(mask,world.LEFT) then p.yaw=(p.yaw-turn)%360 end
  if bit(mask,world.RIGHT) then p.yaw=(p.yaw+turn)%360 end
  local dir=(bit(mask,world.FWD) and 1 or 0)-(bit(mask,world.BACK) and 1 or 0)
  local side=(bit(mask,world.SRIGHT) and 1 or 0)-(bit(mask,world.SLEFT) and 1 or 0)
  if dir~=0 or side~=0 then
    -- Strafing is right-angled to facing; going diagonally is no faster than straight.
    local r=math.rad(p.yaw);local fx,fz=math.cos(r),math.sin(r)
    local mx,mz=fx*dir-fz*side,fz*dir+fx*side
    local len=math.sqrt(mx*mx+mz*mz)
    local speed=p.bot and world.BOT_SPEED or world.SPEED
    move(state,p,mx/len*speed,mz/len*speed)
  end
  if p.rapid>0 then
    p.rapid=p.rapid-1
    if p.rapid==0 then event(state,{kind="rapid_end",seat=p.seat}) end
  end
  local pk=state.pickup
  if pk and pk.ready and (p.x-pk.x)^2+(p.z-pk.z)^2<world.PICKUP_REACH^2 then
    pk.ready=false;pk.back=world.PICKUP_BACK;p.rapid=world.RAPID
    event(state,{kind="power",seat=p.seat})
    state.message="P"..p.seat.." GRABBED RAPID FIRE!"
  end
  if p.hp<world.maxHp(p) then
    for _,h in ipairs(state.health or {}) do
      if h.ready and (p.x-h.x)^2+(p.z-h.z)^2<world.PICKUP_REACH^2 then
        h.ready=false;h.back=world.HEALTH_BACK;p.hp=world.maxHp(p)
        event(state,{kind="heal",seat=p.seat});break
      end
    end
  end
  local limit=p.rapid>0 and world.RAPID_SHOTS or p.bot and 1 or world.SHOTS
  if bit(mask,world.FIRE) and p.cooldown==0 and world.shots(state,p.seat)<limit then
    local yaw,rival,angle=p.yaw,nil,nil
    if not p.bot then rival,angle=world.aim(state,p) end
    if rival then
      yaw=p.yaw+angle
      -- Swing the view round too, unless the player is turning it.
      if not bit(mask,world.LEFT) and not bit(mask,world.RIGHT) then p.yaw=yaw%360 end
    end
    local r=math.rad(yaw);local cx,cz=math.cos(r),math.sin(r)
    local bx,bz=p.x+cx*.3,p.z+cz*.3
    p.cooldown=p.rapid>0 and world.RAPID_COOLDOWN or world.COOLDOWN
    if not world.solid(state,bx,bz) then
      local speed=p.bot and world.BOT_BULLET or world.BULLET_SPEED
      state.bullets[#state.bullets+1]={x=bx,z=bz,dx=cx*speed,dz=cz*speed,
        life=world.BULLET_LIFE*world.BULLET_SPEED/speed,owner=p.seat,chase=rival and rival.bot and rival.seat or nil}
      event(state,{kind="fire",seat=p.seat})
    end
  end
end
local SUBSTEPS=4
local function stepBullet(state,b)
  local prey=b.chase and state.players[b.chase]
  if prey and prey.alive then
    local now=world.bearing(0,0,b.dx,b.dz)
    local a=world.wrap(world.bearing(b.x,b.z,prey.x,prey.z)-now)
    local r=math.rad(now+math.max(-world.HOMING,math.min(world.HOMING,a)))
    b.dx,b.dz=math.cos(r)*world.BULLET_SPEED,math.sin(r)*world.BULLET_SPEED
  end
  for _=1,SUBSTEPS do
    b.x=b.x+b.dx/SUBSTEPS;b.z=b.z+b.dz/SUBSTEPS
    if world.solid(state,b.x,b.z) then return false end
    for _,p in ipairs(state.players) do
      if p.alive and p.seat~=b.owner and (p.x-b.x)^2+(p.z-b.z)^2<world.HIT^2 then
        hit(state,p,b.owner);return false
      end
    end
  end
  b.life=b.life-1
  return b.life>0
end
-- inputs[seat] is a FWD|BACK|LEFT|RIGHT|FIRE mask.
function world.step(state,inputs)
  state.events={}
  if state.phase~="play" then return end
  state.tick=state.tick+1
  for seat,p in ipairs(state.players) do stepPlayer(state,p,inputs and inputs[seat] or 0) end
  local kept={}
  for _,b in ipairs(state.bullets) do if stepBullet(state,b) then kept[#kept+1]=b end end
  state.bullets=kept
  local pk=state.pickup
  if pk and not pk.ready then
    pk.back=pk.back-1
    if pk.back<=0 then pk.ready=true;pk.back=0;event(state,{kind="pickup_back"});state.message="RAPID FIRE IS BACK!" end
  end
  for _,h in ipairs(state.health or {}) do
    if not h.ready then h.back=h.back-1;if h.back<=0 then h.ready=true;h.back=0 end end
  end
end
local function round(v) return math.floor(v*100+.5)/100 end
-- Compact copy for the wire. Names and kinds ride along so clients need no lobby state.
function world.snapshot(state,names,kinds)
  local p,b={},{}
  for i,pl in ipairs(state.players) do
    p[i]={round(pl.x),round(pl.z),math.floor(pl.yaw+.5)%360,pl.hp,pl.score,pl.alive and 1 or 0,
      pl.shield,pl.respawn,pl.deaths,pl.rapid or 0,pl.bot and 1 or 0}
  end
  for _,bl in ipairs(state.bullets) do b[#b+1]={round(bl.x),round(bl.z),bl.owner} end
  local pk=state.pickup
  local h={};for i,hp in ipairs(state.health or {}) do h[i]=hp.ready and 0 or hp.back end
  return {t=state.tick,a=state.arena,ph=state.phase,u=pk and {pk.ready and 1 or 0,pk.back} or nil,h=h,w=state.winner,m=state.message,p=p,b=b,e=state.events,
    n=names,k=kinds}
end
-- A render-ready state rebuilt from a snapshot.
function world.fromSnapshot(snap,base)
  local state=base or {}
  if not state.tiles or state.arena~=world.arenaIndex(snap.a) then load(state,snap.a) end
  state.tick=snap.t;state.phase=snap.ph;state.winner=snap.w;state.message=snap.m
  state.events=snap.e or {};state.players=state.players or {};state.bullets={}
  for i,v in ipairs(snap.p) do
    local pl=state.players[i] or {seat=i};state.players[i]=pl
    pl.x,pl.z,pl.yaw,pl.hp,pl.score=v[1],v[2],v[3],v[4],v[5]
    pl.alive=v[6]==1;pl.shield=v[7];pl.respawn=v[8];pl.deaths=v[9];pl.rapid=v[10] or 0;pl.bot=v[11]==1
  end
  for _,v in ipairs(snap.b or {}) do state.bullets[#state.bullets+1]={x=v[1],z=v[2],owner=v[3]} end
  if state.pickup and snap.u then state.pickup.ready=snap.u[1]==1;state.pickup.back=snap.u[2] or 0 end
  for i,hp in ipairs(state.health or {}) do local b=(snap.h or {})[i] or 0;hp.ready=b==0;hp.back=b end
  return state
end
return world
