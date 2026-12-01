local world=require("lib.world")
local App=require("lib.app")
local input=require("lib.input")
local ui=require("lib.ui")
local render=require("lib.render")
local function check(value,message) assert(value,message) end
local bot=require("tests.bot")
local function pathExists(rows,throughDoors)
  local start,goal
  for z,row in ipairs(rows) do for x=1,#row do
    local c=row:sub(x,x)
    if c=="@" then start={x,z} elseif (c==">" or c=="O") then goal={x,z} end
  end end
  check(start and goal,"each floor has a start and exit")
  local q={start};local seen={[start[1]..":"..start[2]]=true};local head=1
  while q[head] do
    local here=q[head];head=head+1
    if here[1]==goal[1] and here[2]==goal[2] then return true end
    for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}}) do
      local x,z=here[1]+d[1],here[2]+d[2]
      local c=rows[z] and rows[z]:sub(x,x)
      if c and c~="" and c~="#" and c~="&" and (throughDoors or c~="+") then
        local k=x..":"..z
        if not seen[k] then seen[k]=true;q[#q+1]={x,z} end
      end
    end
  end
  return false
end
for i,rows in ipairs(world.maps) do
  check(pathExists(rows,true),"floor "..i.." has a reachable exit")
  local doors=table.concat(rows):find("+",1,true)
  if doors then check(table.concat(rows):find("=",1,true),"floor "..i.." has a key for its door") end
end
check(not pathExists(world.maps[2],false),"floor 2's ladder is behind the locked door")
check(#world.maps==4 and world.totalChests>=2,"four floors with treasure chests")
local function campaign()
  local c=world.new()
  for _=1,800 do
    if c.phase~="play" then break end
    local action=bot.choose(c)
    check(action,"campaign route exists on floor "..c.floor.." at "..c.player.x..","..c.player.z)
    world.act(c,action)
  end
  return c
end
local won=campaign()
check(won.phase=="won","full campaign defeats the Warden: phase="..won.phase.." floor="..won.floor.." hp="..won.player.hp.." turn="..won.turn.." at "..won.player.x..","..won.player.z.." "..won.player.facing.." msg="..won.message)
print("campaign: "..won.turn.." turns, hp "..won.player.hp.."/"..won.player.maxHp..", emeralds "..won.player.gold..", chests "..won.chests)
local s=world.new()
check(s.floor==1 and s.player.hp==12 and #s.monsters>0,"new adventure")
s.monsters={}
local turn=s.turn
check(world.act(s,"turn_left") and s.player.facing=="north" and s.player.x==2
  and s.player.z==2 and s.turn==turn+1,"left turn rotates in place and consumes a turn")
check(not world.act(s,"forward") and s.turn==turn+1 and s.player.facing=="north",
  "wall does not consume a turn or change facing")
check(world.act(s,"turn_right") and s.player.facing=="east","right turn rotates in place")
s.monsters={{x=s.player.x+1,z=s.player.z,kind="z",hp=2}}
check(world.act(s,"forward"),"attack by moving into monster")
check(s.kills==1 and s.player.x==2 and s.turn==3,"monster defeated without entering its square")
check(world.act(s,"forward") and s.player.x==3,"dead monster no longer blocks")
s.items["3:3"]="$";s.monsters={}
check(world.act(s,"turn_right") and s.player.facing=="south","turn toward gold")
check(world.act(s,"forward") and s.player.gold==5,"gold pickup")
s.items["3:4"]="%";check(world.act(s,"turn_left") and s.player.facing=="east","turn toward potion")
check(world.act(s,"forward") and s.player.potions==2,"potion pickup")
check(world.act(s,"backward") and s.player.x==3 and s.player.z==3
  and s.player.facing=="east","backward step keeps facing")
local rear=world.new();rear.monsters={{x=2,z=2,kind="z",hp=2}};rear.player.x=3
check(world.act(rear,"backward") and rear.kills==1 and rear.player.x==3
  and rear.player.facing=="east","backward step attacks a monster behind without turning")
local turning=world.new();turning.monsters={{x=3,z=2,kind="z",hp=2}}
check(world.act(turning,"turn_left") and turning.player.hp==11,
  "turning consumes a turn and allows adjacent monster attack")
turning.monsters={}
for _=1,4 do world.act(turning,"turn_right") end
check(turning.player.facing=="north" and turning.player.x==2 and turning.player.z==2,
  "four right turns return to the same position and facing")
s.player.hp=4;check(world.act(s,"heal") and s.player.hp==9 and s.player.potions==1,"healing consumes potion")
check(world.act(s,"attack") and s.turn==11,"empty attack consumes turn")
local death=world.new();death.monsters={{x=death.player.x+1,z=death.player.z,kind="k",hp=3}}
death.player.hp=1;world.act(death,"wait")
check(death.phase=="lost" and death.player.hp==0,"enemy turn can defeat player")
local stairs=world.new();stairs.monsters={}
stairs.exit={x=stairs.player.x+1,z=stairs.player.z}
world.act(stairs,"forward");check(stairs.floor==2 and stairs.player.hp==12,"stairs retain player state")
stairs.monsters={};stairs.floor=#world.maps;stairs.exit={x=stairs.player.x+1,z=stairs.player.z}
world.act(stairs,"forward");check(stairs.phase=="won","last stairs end game")
check(not world.act(stairs,"backward"),"ended game cannot move")
-- Warden checks
local function arena()
  local a=world.new();a.player.hp=12
  a.floor=#world.maps;a.tiles={};a.items={};a.monsters={}
  for z=1,9 do a.tiles[z]={};for x=1,11 do a.tiles[z][x]=(x==1 or x==11 or z==1 or z==9) and "#" or "." end end
  a.width,a.height=11,9;a.exit={x=10,z=5};a.exitGlyph="O"
  a.player.x,a.player.z,a.player.facing=2,5,"east"
  a.monsters={{x=6,z=5,kind="W",hp=14,maxHp=14}}
  return a
end
local a=arena()
check(world.sealed(a),"portal sealed while Warden lives")
a=arena();a.player.x=9;a.monsters[1].x=2;a.monsters[1].z=2
check(not world.act(a,"forward") and a.phase=="play" and a.player.x==9,"portal blocks stepping while sealed")
a=arena();world.act(a,"wait")
check(a.monsters[1].charging==2,"Warden telegraphs sonic boom in open line")
world.act(a,"wait");check(a.player.hp==12,"no damage during warning")
world.act(a,"wait");check(a.player.hp==8,"unbroken line takes sonic boom")
a=arena();world.act(a,"wait")
a.tiles[5][4]="#";world.act(a,"wait");world.act(a,"wait")
check(a.player.hp==12,"pillar breaks line of sight and dodges boom")
a=arena();a.monsters[1].hp=7;a.monsters[1].x=3;a.monsters[1].charging=nil
world.act(a,"wait");local zs=0
for _,m in ipairs(a.monsters) do if m.kind=="z" then zs=zs+1 end end
check(a.monsters[1].enraged and zs==2,"enrage summons two zombies")
world.act(a,"wait");zs=0
for _,m in ipairs(a.monsters) do if m.kind=="z" then zs=zs+1 end end
check(zs==2,"summon happens once")
a=arena();a.monsters[1].hp=2;a.monsters[1].x=3
check(world.act(a,"attack") and not world.boss(a) and not world.sealed(a),"killing the Warden opens the portal")
-- New floor features on a bare room: floor 1 with everything cleared out.
local function room()
  local r=world.new();r.monsters={};r.items={}
  for z=2,r.height-1 do for x=2,r.width-1 do r.tiles[z][x]="." end end
  r.player.x,r.player.z,r.player.facing=2,2,"east"
  return r
end
local function has(st,e) for _,v in ipairs(st.events) do if v==e then return true end end return false end
local r=room();r.tiles[2][3]="+"
check(not world.act(r,"forward") and r.turn==0 and has(r,"locked"),"locked door blocks without a key and costs no turn")
r.items["3:2"]="=";world.act(r,"turn_right");world.act(r,"forward")
check(r.player.keys==1 and has(r,"key"),"key pickup")
world.act(r,"backward");world.act(r,"turn_left")
check(world.act(r,"forward") and r.tiles[2][3]=="." and r.player.keys==0 and r.player.x==2 and has(r,"door"),
  "a key opens the door in place")
check(world.act(r,"forward") and r.player.x==3,"walk through the open door")
r=room();r.items["2:3"]="&"
check(world.act(r,"forward") and r.player.x==2 and r.player.gold==10 and r.chests==1 and has(r,"chest"),
  "bumping a chest opens it without moving")
r=room();r.floor=2;r.items["2:3"]="&";world.loot[2]["2:3"]={gold=20,steak=1,vault=true}
world.act(r,"attack");world.loot[2]["2:3"]=nil
check(r.player.gold==20 and r.player.potions==2 and has(r,"vault"),"ATTACK opens a vault chest too")
r=room();r.items["2:3"]="*";world.act(r,"forward")
check(r.player.maxHp==14 and r.player.hp==14 and has(r,"apple"),"golden apple raises max hearts")
-- Spikes: the map shows ^ when ending a move there hurts, _ when it is safe.
r=room();r.tiles[2][3]="^"
check(world.spikesUp(r)==(world.symbol(r,3,2)=="^"),"spike glyph shows the coming state")
if world.spikesUp(r) then world.act(r,"wait") end
check(world.symbol(r,3,2)=="_","spikes show _ when it is safe to step on")
local hp=r.player.hp;world.act(r,"forward")
check(r.player.x==3 and r.player.hp==hp,"stepping on lowered spikes is safe")
check(world.spikesUp(r),"now they show ^: leave or get hurt")
world.act(r,"wait");check(r.player.hp==hp-2 and has(r,"spike"),"standing on spikes as they rise hurts")
-- Creeper: hisses when beside you, explodes next turn unless you strike or step away.
r=room();r.monsters={{x=4,z=2,kind="c",hp=2,maxHp=2}}
world.act(r,"wait");check(r.monsters[1].x==3 and not r.monsters[1].fuse,"creeper creeps closer")
world.act(r,"wait");check(r.monsters[1].fuse and has(r,"hiss"),"creeper hisses beside you")
world.act(r,"wait");check(r.player.hp==8 and r.monsters[1].hp==0 and has(r,"explode"),"creeper explodes for 4")
r=room();r.monsters={{x=3,z=2,kind="c",hp=2,maxHp=2,fuse=true}}
check(world.act(r,"attack") and r.kills==1 and r.player.hp==12,"one hit kills a hissing creeper")
r=room();r.player.x=3;r.monsters={{x=4,z=2,kind="c",hp=2,maxHp=2,fuse=true}}
world.act(r,"backward");check(r.player.hp==12 and has(r,"fizzle"),"stepping back makes the creeper fizzle")
-- Skeleton archer: shoots down an open line, then reloads.
r=room();r.monsters={{x=5,z=2,kind="k",hp=3,maxHp=3}}
world.act(r,"wait");check(r.player.hp==11 and has(r,"arrow"),"skeleton shoots an arrow")
world.act(r,"wait");check(not has(r,"arrow"),"skeleton reloads")
r=room();r.monsters={{x=5,z=2,kind="k",hp=3,maxHp=3}};r.tiles[2][4]="#"
world.act(r,"wait");check(r.player.hp==12,"walls stop arrows")
local floors=world.new();floors.monsters={};floors.exit={x=floors.player.x+1,z=floors.player.z}
world.act(floors,"forward");check(floors.floor==2 and floors.message==world.themes[2].goal,"each floor names its goal")
local app=App.new()
app:action("forward");local x,turn,facing=app.state.player.x,app.state.turn,app.state.player.facing
app:action("help");app:action("turn_left")
check(app.state.player.x==x and app.state.turn==turn and app.state.player.facing==facing,
  "help preserves position, turn, and facing")
app:action("help");app:action("map");check(app.map,"map toggles")
app:action("menu");app:action("new")
check(app.state.turn==0 and not app.overlay and not app.map,"new game resets state and view")
local buttons=ui.layout(39,19,"play")
local byId={};for _,b in ipairs(buttons) do byId[b.id]=b end
check(byId.forward and byId.backward and byId.turn_left and byId.turn_right and byId.forward.zone,
  "the 3D view is the move pad: forward, back and both turns are touch zones")
check(byId.turn_left.x==1 and byId.turn_right.x>byId.forward.x and byId.backward.y>byId.forward.y,
  "left side turns left, right side turns right, bottom middle steps back")
for _,id in ipairs({"attack","heal","wait","map","menu"}) do check(byId[id],"button "..id) end
for _,b in ipairs(buttons) do
  check(b.h>=3 and b.x>=1 and b.y>=1 and b.x+b.w-1<=39 and b.y+b.h-1<=19,
    "39x19 button bounds and tap height")
end
local menu=ui.layout(39,19,"menu");local inMenu={}
for _,b in ipairs(menu) do inMenu[b.id]=true end
check(inMenu.resume and inMenu.help and inMenu.new and inMenu.quit,"HELP and QUIT live in the menu")
local tiny=ui.layout(24,12,"play")
check(tiny.small and tiny[1].id=="quit","small screen has quit")
check(input.action({"monitor_touch","right",byId.forward.x,byId.forward.y},buttons,"left")==nil,
  "foreign monitor touch rejected")
check(input.action({"monitor_touch","left",byId.forward.x,byId.forward.y},buttons,"left")=="forward",
  "a tap on the middle of the view steps forward")
check(input.action({"monitor_touch","left",byId.attack.x,byId.attack.y},buttons,"left")=="attack",
  "monitor tap uses visible rectangle")
check(input.action({"key",keys.right,true},buttons,nil)==nil,"held key ignored")
check(input.action({"key",keys.right,false},buttons,nil)=="turn_right","keyboard turn")
check(input.action({"key",keys.down,false},buttons,nil)=="backward","keyboard backward")
for _,size in ipairs({{39,19},{51,19}}) do
  local old=term.current();local t=window.create(old,1,1,size[1],size[2],false)
  term.redirect(t)
  local painter=render.new(t)
  painter:draw(App.new():view())
  local title=t.getLine(1)
  check(title:find("PINE DUNGEON",1,true)~=nil,"rendered title at "..size[1])
  check(#painter.buttons>=10,"touch targets at "..size[1])
  painter:close();term.redirect(old)
end
check(require("tests.sound")==true,"sound cues")
print("PASS Pine Dungeon maps, combat, loot, stairs, input, state, 39x19 and 51x19 Pine3D")
return true
