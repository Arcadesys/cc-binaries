-- Attract mode: one game on one cabinet. While nobody plays, the screen loops the game's
-- title card and a demo of the game playing itself, with TOUCH TO PLAY along the bottom,
-- all of it silent (Austen: no sound at all until someone taps). A tap, click or key
-- starts the real game under Pine Arcade's exit guard: the X in the top-right corner
-- leaves it, and so does nobody touching it for a while (attract.idle seconds, with a
-- countdown first). Then the cabinet goes back to attract mode.
--
-- Settings (set NAME VALUE in the shell):
--   attract.idle   seconds without input before a game goes back to attract (90)
--   attract.demo   seconds of demo between title cards (45)
--   attract.title  seconds the title card shows (8)
local harness=require('attract.harness')
local exit=require('pinearcade.exit')
local M={}
local STATE='.get.json'
-- Games attract mode knows when no .get.json says otherwise (a copy of the repository).
M.games={
 pineball={title='Pine Ball',entry='pine-ball/ball.lua',description='Baseball against the CPU or a two-player duel'},
 pinelinks={title='Pine Links',entry='pine-links/golf.lua',description='Mini golf: a par 3 with a swing meter'},
 pinelanes={title='Pine Lanes',entry='pine-lanes/bowl.lua',description='Ten-frame bowling for one to four players'},
 pinedungeon={title='Pine Dungeon',entry='pine-dungeon/dungeon.lua',description='First-person dungeon crawler with a map'},
 pineface={title='Pine Face',entry='pine-face/face.lua',description='Smiley tag for four players'},
 pineslots={title='Pine Slots',entry='pineslots.lua',description='Pull the arm and line up the reels'},
 pinejack={title='Pine Jack',entry='pinejack.lua',description='Blackjack against the house'},
 pinebox={title='Pine Shut the Box',entry='pinebox.lua',description='Roll the dice and shut the tiles'},
 race={title='Pine Grand Prix',entry='race.lua',description='Four cars, one winner',monitor=false},
 wordle={title='Daily Wordle',entry='wordle.lua',description="Guess the day's Minecraft word in six tries"},
}
-- Furball games need this much screen for their demo; smaller cabinets show the title card.
M.minimum={pineball={39,19},pinelinks={39,19},pinelanes={39,19},pinedungeon={39,19},pineface={39,19}}
local function readJSON(path)
 if not fs.exists(path) then return nil end
 local f=fs.open(path,'r'); local v=textutils.unserializeJSON(f.readAll()); f.close(); return v
end
-- The game named name as installed in dir: {name, title, entry, description, monitor}.
function M.item(dir,name)
 local state=readJSON(fs.combine(dir,STATE))
 local p=state and state.catalog and state.catalog[name] or M.games[name]
 if not p then return nil end
 return {name=name,title=p.title,entry=p.entry,description=p.description,monitor=p.monitor}
end
local function setting(name,default)
 if settings and settings.get then local v=tonumber(settings.get(name)); if v then return v end end
 return default
end
local function log(text)
 local ok=pcall(function()
  local f=fs.open('/attract.log','a'); if not f then return end
  f.writeLine(os.date and os.date('!%Y-%m-%d %H:%M:%S') or ''); f.writeLine(tostring(text)); f.close()
 end)
 return ok
end
-- opts: dir (install folder), game (name), target, args (as given), clock(), pull(),
--   launch(item, gameArgs) (default: shell.run the entry), idle, demo, title (seconds)
function M.run(opts)
 local dir=opts.dir or ''
 local name=opts.game
 if not name or name=='' then
  print('Usage: attract <game> [--terminal | --monitor NAME]')
  print('Games: pineball pinelinks pinelanes pinedungeon pineface pineslots pinejack pinebox race wordle')
  return
 end
 local item=assert(M.item(dir,name),'No game called '..name..' here. Install it first (get '..name..').')
 local t=opts.target
 local args=opts.args or {}
 local clock=opts.clock or function() return os.epoch('utc')/1000 end
 local pull=opts.pull or os.pullEventRaw
 local monitorName
 for i,a in ipairs(args) do if a=='--monitor' then monitorName=args[i+1] end end
 if not monitorName and peripheral.getName then local ok,n=pcall(peripheral.getName,t); if ok then monitorName=n end end
 local idle=opts.idle or setting('attract.idle',90)
 local demoSecs=opts.demo or setting('attract.demo',45)
 local titleSecs=opts.title or setting('attract.title',8)
 local found,spec=pcall(require,'attract.demos.'..name)
 if not found or type(spec)~='table' then spec=nil end
 local launch=opts.launch or function(it,gameArgs)
  local path='/'..fs.combine(dir,it.entry)
  if not fs.exists(path) then return false,'NOT INSTALLED' end
  return shell.run(path,table.unpack(gameArgs))
 end
 local palette=require('casino.palette')
 local restore=require('derby.palette').save(t)
 local function fits()
  local m=M.minimum[name]; if not m then return true end
  local w,h=t.getSize(); return w>=m[1] and h>=m[2]
 end
 -- Title card until a player arrives or its time is up: 'play', 'done' or 'stop'.
 local function titleCard()
  palette.apply(t)
  t.setBackgroundColor(colors.black); t.clear()
  local card=require('attract.title').new(t,item)
  local stop=clock()+titleSecs
  local timer=os.startTimer(0)
  while true do
   local ev=table.pack(pull())
   if ev[1]=='terminate' then return 'stop' end
   if harness.isPlayer(ev,monitorName,spec and spec.redstone) then return 'play' end
   if ev[1]=='timer' and ev[2]==timer then
    local now=clock()
    if now>=stop and spec and fits() then return 'done' end
    card:draw(now)
    timer=os.startTimer(.1)
   elseif ev[1]=='monitor_resize' or ev[1]=='term_resize' then card=require('attract.title').new(t,item) end
  end
 end
 local function play()
  restore()
  t.setBackgroundColor(colors.black); t.setTextColor(colors.white); t.clear(); t.setCursorPos(1,1)
  local gameArgs={}
  if item.monitor~=false then
   for i,a in ipairs(args) do
    if a=='--terminal' then gameArgs[#gameArgs+1]=a
    elseif a=='--monitor' then gameArgs[#gameArgs+1]=a; gameArgs[#gameArgs+1]=args[i+1] end
   end
  end
  local ok,problem=exit.run(function() return launch(item,gameArgs) end,
   {title=item.title,monitor=monitorName~=nil and item.monitor~=false,idle=idle,clock=clock})
  if not ok and not problem then
   -- A crash: leave what it printed up for a few seconds (or until a tap), then carry on.
   local w,h=term.getSize()
   term.setCursorPos(1,h); term.setBackgroundColor(colors.yellow); term.setTextColor(colors.black)
   term.write(('BACK TO THE TITLE IN A MOMENT'..(' '):rep(w)):sub(1,w))
   local timer=os.startTimer(8)
   repeat local e,a=pull() until (e=='timer' and a==timer) or e=='key' or e=='mouse_click' or e=='monitor_touch' or e=='terminate'
  end
 end
 local broken=false
 local ok,err=pcall(function()
  while true do
   local r=titleCard()
   if r=='done' and not broken then
    restore()
    local why
    r,why=harness.demo(spec,{target=t,seconds=demoSecs,monitorName=monitorName,clock=clock,pull=pull,
     ctx={dir=dir,title=item.title}})
    if why then broken=true; log('Demo for '..name..' stopped: '..tostring(why)) end
   end
   if r=='stop' then return end
   if r=='play' then play() end
  end
 end)
 restore()
 t.setBackgroundColor(colors.black); t.setTextColor(colors.white); t.clear(); t.setCursorPos(1,1)
 if not ok then error(err,0) end
end
return M
