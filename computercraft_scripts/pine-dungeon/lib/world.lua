-- Deterministic, turn-based dungeon state. No terminal or clock dependency.
--
-- Map glyphs:  # wall  . floor  @ start  > ladder  O End Portal
--   z zombie  k skeleton (shoots down open rows)  c creeper (hisses, then blows up)  W Warden
--   % steak  $ emeralds  = key  + locked door  & chest  * golden apple  ^ spike trap
local world={}
local maps={
  { -- 1 STONE HALLS: learn to move and fight
    "###########",
    "#@..#....>#",
    "#...#.....#",
    "#..z...$..#",
    "#....#....#",
    "#..%......#",
    "#......z.&#",
    "#.........#",
    "###########",
  },
  { -- 2 MOSSY CELLS: the ladder is locked in; the key is in the west cell
    "###########",
    "#@..z#.$#>#",
    "#....#..#.#",
    "#.##.#..+.#",
    "#.=#....#.#",
    "#..#.k..#.#",
    "#.%#....#.#",
    "#.......#&#",
    "###########",
  },
  { -- 3 SPIKE GALLERY: time the spikes, or fight the long way round
    "###########",
    "#@.^.^.^..#",
    "#.#######.#",
    "#.#=.+.c#.#",
    "#.#.#*#.#.#",
    "#.#.###.#.#",
    "#...$...k.#",
    "#%#######>#",
    "###########",
  },
  { -- 4 DEEP DARK: the Warden's arena; pillars block the sonic boom
    "###########",
    "#@........#",
    "#..#...#..#",
    "#.%.......#",
    "#....W...O#",
    "#.%.......#",
    "#..#...#..#",
    "#.........#",
    "###########",
  },
}
world.maps=maps
world.themes={
  {name="STONE HALLS",goal="Reach the ladder (>). Tap ^ to walk."},
  {name="MOSSY CELLS",goal="The ladder is locked. Find the key (=)."},
  {name="SPIKE GALLERY",goal="Cross spikes only while they show _"},
  {name="DEEP DARK",goal="A campfire warms you. Slay the Warden!"},
}
world.kinds={
  z={name="zombie",hp=2,dmg=1},
  k={name="skeleton",hp=3,dmg=2,arrow=1},
  c={name="creeper",hp=2,dmg=0,blast=4},
  W={name="Warden",hp=14,dmg=2},
}
-- Chest contents by floor and "z:x" (row:column); any chest not listed holds 10 emeralds.
-- A vault chest sits behind a locked door and pays more.
world.loot={
  [2]={["8:10"]={gold=20,steak=1,vault=true}},
}
world.spawns={{2,8},{10,8}} -- where the enraged Warden raises zombies
local BOOM_DAMAGE,BOOM_RANGE=4,5
local ARROW_RANGE,SPIKE_DAMAGE=4,2
local vectors={north={0,-1},south={0,1},west={-1,0},east={1,0}}
local facings={"north","east","south","west"}
local function key(x,z) return z..":"..x end
local function emit(state,e) state.events[#state.events+1]=e end
local function countChests()
  local n=0
  for _,rows in ipairs(maps) do for _,row in ipairs(rows) do
    for _ in row:gmatch("&") do n=n+1 end
  end end
  return n
end
world.totalChests=countChests()
local function loadFloor(state,number)
  local rows=assert(maps[number])
  state.floor=number; state.width=#rows[1]; state.height=#rows
  state.tiles={};state.monsters={};state.items={}
  for z,row in ipairs(rows) do
    assert(#row==state.width,"uneven dungeon row")
    state.tiles[z]={}
    for x=1,#row do
      local c=row:sub(x,x)
      state.tiles[z][x]=(c=="#" or c=="+" or c=="^") and c or "."
      if c=="@" then state.player.x=x;state.player.z=z
      elseif c==">" or c=="O" then state.exit={x=x,z=z};state.exitGlyph=c
      elseif world.kinds[c] then
        local hp=world.kinds[c].hp
        state.monsters[#state.monsters+1]={x=x,z=z,kind=c,hp=hp,maxHp=hp}
      elseif c=="%" or c=="$" or c=="=" or c=="&" or c=="*" then state.items[key(x,z)]=c end
    end
  end
end
function world.new()
  local state={player={x=0,z=0,hp=12,maxHp=12,potions=1,gold=0,keys=0,facing="east"},
    turn=0,phase="play",kills=0,chests=0,events={}}
  loadFloor(state,1)
  state.message=world.themes[1].goal
  return state
end
function world.tile(state,x,z)
  return state.tiles[z] and state.tiles[z][x] or "#"
end
-- Walls and locked doors block feet, monsters and sonic booms.
function world.solid(state,x,z)
  local t=world.tile(state,x,z)
  return t=="#" or t=="+"
end
-- Spikes stand up on even turns. The map shows what they will do after your next move,
-- so ^ means "do not end your move here" and _ means "safe to step on now".
function world.spikesUp(state,turn)
  return (turn or state.turn+1)%2==0
end
function world.monsterAt(state,x,z)
  for i,m in ipairs(state.monsters) do if m.hp>0 and m.x==x and m.z==z then return m,i end end
end
-- The living Warden on this floor, if any.
function world.boss(state)
  for _,m in ipairs(state.monsters) do if m.kind=="W" and m.hp>0 then return m end end
end
-- The End Portal stays sealed until the Warden falls.
function world.sealed(state)
  return state.floor==#maps and world.boss(state)~=nil
end
local function attack(state,m)
  local name=world.kinds[m.kind].name
  m.hp=m.hp-2
  if m.hp<=0 then
    state.kills=state.kills+1;emit(state,"kill:"..m.kind)
    if m.kind=="W" then state.message="The Warden falls! The End Portal opens."
    else state.message="You defeat the "..name.."." end
  else state.message="You hit the "..name..".";emit(state,"hit:"..m.kind) end
end
local function stepToward(state,m)
  local p=state.player
  local dx=p.x-m.x;local dz=p.z-m.z
  local attempts
  if math.abs(dx)>=math.abs(dz) then
    attempts={{m.x+(dx>0 and 1 or -1),m.z},{m.x,m.z+(dz>0 and 1 or -1)}}
  else attempts={{m.x,m.z+(dz>0 and 1 or -1)},{m.x+(dx>0 and 1 or -1),m.z}} end
  for _,pos in ipairs(attempts) do
    local x,z=pos[1],pos[2]
    if not world.solid(state,x,z) and not (x==p.x and z==p.z)
      and not world.monsterAt(state,x,z) and state.items[key(x,z)]~="&" then m.x=x;m.z=z;break end
  end
end
-- Straight row/column line with no wall or door between a and b.
local function lineOfSight(state,a,b,range)
  if a.x~=b.x and a.z~=b.z then return false end
  local d=math.abs(a.x-b.x)+math.abs(a.z-b.z)
  if d<1 or d>range then return false end
  local sx=b.x>a.x and 1 or b.x<a.x and -1 or 0
  local sz=b.z>a.z and 1 or b.z<a.z and -1 or 0
  for i=1,d-1 do
    if world.solid(state,a.x+sx*i,a.z+sz*i) then return false end
  end
  return true
end
world.lineOfSight=lineOfSight
-- Warden: slams when adjacent, otherwise telegraphs a two-turn sonic boom
-- down any open row or column. Returns damage dealt and an optional message.
local function bossAct(state,m)
  local p=state.player;local hits,msg=0,nil
  if not m.enraged and m.hp*2<=(m.maxHp or world.kinds.W.hp) then
    m.enraged=true;msg="The Warden roars! Zombies rise!";emit(state,"roar")
    for _,s in ipairs(world.spawns) do
      if not (s[1]==p.x and s[2]==p.z) and not world.monsterAt(state,s[1],s[2]) then
        local hp=world.kinds.z.hp
        state.monsters[#state.monsters+1]={x=s[1],z=s[2],kind="z",hp=hp,maxHp=hp,awake=true}
      end
    end
  end
  if m.rest and m.rest>0 then m.rest=m.rest-1;return hits,msg end
  if m.charging then
    m.charging=m.charging-1
    if m.charging>0 then return hits,msg or "WARDEN CHARGES! Break line of sight!" end
    m.charging=nil;m.rest=2
    if lineOfSight(state,m,p,BOOM_RANGE) then
      emit(state,"boom")
      return BOOM_DAMAGE,"SONIC BOOM hits you for "..BOOM_DAMAGE.."!"
    end
    emit(state,"boom_miss")
    return 0,"The sonic boom misses you!"
  end
  local d=math.abs(p.x-m.x)+math.abs(p.z-m.z)
  if d==1 then hits=world.kinds.W.dmg;m.rest=1;emit(state,"slam")
  elseif lineOfSight(state,m,p,BOOM_RANGE) then
    m.charging=2;msg="WARDEN CHARGES! Break line of sight!";emit(state,"charge")
  elseif m.enraged or state.turn%2==0 then stepToward(state,m) end
  return hits,msg
end
-- Creeper: walks up, hisses when beside you, and blows up on its next turn
-- unless you strike it first or step away (then it fizzles out and follows again).
local function creeperAct(state,m,d)
  if m.fuse then
    m.fuse=nil
    if d<=1 then
      m.hp=0;emit(state,"explode")
      return world.kinds.c.blast,"The creeper EXPLODES for "..world.kinds.c.blast.."!"
    end
    emit(state,"fizzle");return 0,"The creeper fizzles out."
  end
  if d==1 then m.fuse=true;emit(state,"hiss");return 0,"Creeper HISSES! Hit it or back away!" end
  if d<=4 then stepToward(state,m) end
  return 0
end
-- Skeleton: shoots an arrow down an open row or column, then reloads for two turns.
local function skeletonAct(state,m,d)
  local p=state.player
  if m.reload and m.reload>0 then m.reload=m.reload-1 end
  if d==1 then return world.kinds.k.dmg end
  if (m.reload or 0)==0 and lineOfSight(state,m,p,ARROW_RANGE) then
    m.reload=2;emit(state,"arrow")
    return world.kinds.k.arrow,"An arrow hits you!"
  end
  if d<=4 then stepToward(state,m) end
  return 0
end
local function enemiesAct(state)
  local p=state.player
  local hits,loud=0,nil
  for _,m in ipairs(state.monsters) do
    if m.hp>0 then
      local d=math.abs(p.x-m.x)+math.abs(p.z-m.z)
      if not m.awake and d<=4 then m.awake=true;emit(state,"alert:"..m.kind) end
      local h,msg=0,nil
      if m.kind=="W" then h,msg=bossAct(state,m)
      elseif m.kind=="c" then h,msg=creeperAct(state,m,d)
      elseif m.kind=="k" then h,msg=skeletonAct(state,m,d)
      elseif d==1 then h=world.kinds[m.kind].dmg
      elseif d<=4 then stepToward(state,m) end
      hits=hits+h;loud=msg or loud
    end
  end
  if state.tiles[p.z][p.x]=="^" and world.spikesUp(state,state.turn) then
    hits=hits+SPIKE_DAMAGE;emit(state,"spike")
    loud=loud or "Spikes! -"..SPIKE_DAMAGE.." hearts. Cross on _ only."
  end
  if hits>0 then
    p.hp=math.max(0,p.hp-hits);emit(state,"hurt")
    if loud then state.message=loud
    else state.message=state.message.." Mobs hit for "..hits.."." end
    if p.hp==0 then state.phase="lost";state.message="You died! NEW GAME or QUIT.";emit(state,"dead") end
  elseif loud then state.message=loud end
  -- Spikes about to rise right next to you click as a warning.
  if state.phase=="play" and world.spikesUp(state) then
    for dz=-1,1 do for dx=-1,1 do
      if world.tile(state,p.x+dx,p.z+dz)=="^" then emit(state,"clank");return end
    end end
  end
end
local function openChest(state,x,z)
  local p=state.player
  local loot=(world.loot[state.floor] or {})[key(x,z)] or {gold=10}
  state.items[key(x,z)]=nil;state.chests=state.chests+1
  p.gold=p.gold+(loot.gold or 0);p.potions=p.potions+(loot.steak or 0)
  state.message="Chest! +"..(loot.gold or 0).." emeralds"..((loot.steak or 0)>0 and " and a steak!" or "!")
  emit(state,loot.vault and "vault" or "chest")
end
-- Something in the way that is not a wall: a monster, a chest or a locked door.
-- Returns true when it used up the turn.
local function bump(state,x,z)
  local m=world.monsterAt(state,x,z)
  if m then attack(state,m);return true end
  if state.items[key(x,z)]=="&" then openChest(state,x,z);return true end
  if world.tile(state,x,z)=="+" then
    local p=state.player
    if p.keys>0 then
      p.keys=p.keys-1;state.tiles[z][x]=".";state.message="Click! The door swings open.";emit(state,"door")
      return true
    end
    state.message="Locked. Find a key (=) on this floor.";emit(state,"locked")
    return false,true
  end
end
function world.act(state,action)
  if state.phase~="play" then return false end
  state.events={}
  local p=state.player
  local consumed=false
  if action=="turn_left" or action=="turn_right" then
    for i,facing in ipairs(facings) do
      if p.facing==facing then
        p.facing=facings[(i+(action=="turn_left" and 2 or 0))%4+1]
        break
      end
    end
    state.message=action=="turn_left" and "You turn left." or "You turn right."
    emit(state,"turn");consumed=true
  elseif action=="forward" or action=="backward" then
    local v=vectors[p.facing];local step=action=="forward" and 1 or -1
    local x,z=p.x+v[1]*step,p.z+v[2]*step
    if world.tile(state,x,z)=="#" then state.message="A stone wall blocks the way.";return false end
    local m=world.monsterAt(state,x,z)
    if not m and x==state.exit.x and z==state.exit.z and world.sealed(state) then
      state.message="The End Portal is sealed while the Warden lives.";return false
    end
    local used,stop=bump(state,x,z)
    if stop then return false end
    if not used then
      p.x=x;p.z=z;state.message="You step "..action..".";emit(state,"step")
      local item=state.items[key(x,z)]
      if item then state.items[key(x,z)]=nil end
      if item=="$" then p.gold=p.gold+5;state.message="You found 5 emeralds.";emit(state,"coin")
      elseif item=="%" then p.potions=p.potions+1;state.message="You found a steak.";emit(state,"steak")
      elseif item=="=" then p.keys=p.keys+1;state.message="You found a KEY! Doors (+) open now.";emit(state,"key")
      elseif item=="*" then
        p.maxHp=p.maxHp+2;p.hp=p.maxHp;state.message="Golden apple! +2 max hearts, healed."
        emit(state,"apple")
      end
      if x==state.exit.x and z==state.exit.z then
        if state.floor==#maps then state.phase="won";state.message="Escaped with "..p.gold.." emeralds!"
        else
          loadFloor(state,state.floor+1);p.keys=0
          state.message=world.themes[state.floor].goal
          if state.floor==#maps then p.hp=p.maxHp end
        end
        state.turn=state.turn+1;return true
      end
    end
    consumed=true
  elseif action=="attack" then
    local v=vectors[p.facing];local x,z=p.x+v[1],p.z+v[2]
    local m=world.monsterAt(state,x,z)
    if m then attack(state,m)
    elseif state.items[key(x,z)]=="&" then openChest(state,x,z)
    else state.message="Your swing finds empty air.";emit(state,"whiff") end
    consumed=true
  elseif action=="heal" then
    if p.potions<1 then state.message="No steak left.";return false end
    if p.hp==p.maxHp then state.message="Hearts are already full.";return false end
    p.potions=p.potions-1;p.hp=math.min(p.maxHp,p.hp+5)
    state.message="You eat a steak (+5 hearts).";emit(state,"heal");consumed=true
  elseif action=="wait" then state.message="You wait.";consumed=true
  end
  if consumed then state.turn=state.turn+1;enemiesAct(state) end
  return consumed
end
function world.symbol(state,x,z)
  if x==state.player.x and z==state.player.z then return "@" end
  local m=world.monsterAt(state,x,z);if m then return m.kind end
  if state.items[key(x,z)] then return state.items[key(x,z)] end
  if x==state.exit.x and z==state.exit.z then return state.exitGlyph end
  local t=world.tile(state,x,z)
  if t=="^" then return world.spikesUp(state) and "^" or "_" end
  return t
end
return world
