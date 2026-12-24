-- Pine Arcade: the menu of the games get.lua installed beside it.
-- It opens on a grid of game tiles, 4 or 6 to a page, each looping a short clip of the game
-- being played (attract/clips). The page turns by itself every 5 seconds; the tall < and >
-- buttons turn it by hand. Touching a tile opens that game's attract mode (its title card
-- and a demo of it playing itself); touching again starts the game. Everything is silent
-- until someone touches the screen (Austen). The STARTUP tile opens the carousel, where a
-- game's card makes it what this computer boots into. Cabinet buttons and keys work too:
-- LEFT and RIGHT move the highlight from tile to tile, CENTER opens it.
-- Boot changes go through `get boot`, so the installer's saved state stays the truth.
local render=require('pinearcade.render')
local exit=require('pinearcade.exit')
local grid=require('pinearcade.grid')
local clips=require('pinearcade.clips')
local M={}
local STATE='.get.json'
local function readJSON(path)
 if not fs.exists(path) then return nil end
 local f=fs.open(path,'r'); local v=textutils.unserializeJSON(f.readAll()); f.close(); return v
end
-- Installed games in install order, then the STARTUP tile.
function M.items(state)
 local list={}
 for _,n in ipairs(state.programs or {}) do
  local p=state.catalog[n]
  if n=='wordle' then n='pinewords' end -- its name before 2026-12-24
  if p and p.kind=='game' then list[#list+1]={name=n,title=p.title,entry=p.entry,description=p.description,monitor=p.monitor} end
 end
 list[#list+1]={name='boot',title='Startup',description='Choose what this computer runs when it turns on'}
 return list
end
local KEYS_BACK={[keys.backspace]=true}
-- Menu sounds: {seconds after the cue, instrument, volume, pitch}. A game launch is a single
-- chord because the menu stops listening while the game has the screen.
local CUES={
 welcome={{0,'harp',1,12},{.12,'harp',1,16},{.24,'harp',1,19},{.36,'harp',1,24}},
 left={{0,'hat',.5,14}},
 right={{0,'hat',.5,20}},
 choose={{0,'pling',.8,16},{.08,'pling',.8,21}},
 back={{0,'hat',.5,8}},
 launch={{0,'bell',1,12},{0,'bell',1,19},{0,'basedrum',1,10}},
 bootOn={{0,'chime',1,19},{.1,'chime',1,24}},
 bootOff={{0,'chime',.8,14},{.1,'chime',.8,9}},
 denied={{0,'bass',1,6},{.12,'bass',1,3}},
}
M.cues=CUES
local function setting(name,default)
 if settings and settings.get then local v=tonumber(settings.get(name)); if v then return v end end
 return default
end
-- What the grid, the carousel and a game launch share.
-- opts: dir (install folder holding .get.json), target, args (as given to pinearcade),
-- clock(), pull() (os.pullEventRaw), button(event,p1), launch(item,args) -> ok[, problem],
-- pause(item) (waits after a game stops, so its error can be read), setBoot(name|'off') ->
-- ok, sound (casino.sound's play(at,instrument,volume,pitch) and tick(now), timed by
-- clock()), attract(item, ctx) -> 'play'|'done'|'stop' (a game's attract mode; default
-- attract.reel), idle (seconds without input before a game, the carousel or a page of the
-- grid gives up: pinearcade.idle, 60), page (seconds a page shows: pinearcade.page, 5)
local function setup(opts)
 local c={opts=opts}
 c.dir=opts.dir
 c.state=readJSON(fs.combine(c.dir,STATE))
 assert(c.state and c.state.catalog,'Pine Arcade lists what get.lua installed in '..c.dir..'. Install with: get all')
 c.items=M.items(c.state)
 c.t=opts.target
 c.args=opts.args or {}
 c.clock=opts.clock or function() return os.epoch('utc')/1000 end
 c.pull=opts.pull or os.pullEventRaw
 c.button=opts.button or require('input').getButton
 for i,a in ipairs(c.args) do if a=='--monitor' then c.monitorName=c.args[i+1] end end
 if not c.monitorName and peripheral.getName then local ok,name=pcall(peripheral.getName,c.t); if ok then c.monitorName=name end end
 c.idle=opts.idle or setting('pinearcade.idle',60)
 c.gameIdle=opts.gameIdle or setting('attract.idle',90)
 c.page=opts.page or setting('pinearcade.page',5)
 c.launch=opts.launch or function(item,gameArgs)
  local path='/'..fs.combine(c.dir,item.entry)
  if not fs.exists(path) then return false,'NOT INSTALLED, RUN GET UPDATE' end
  return shell.run(path,table.unpack(gameArgs))
 end
 c.pause=opts.pause or function()
  -- Whatever the game printed is still on screen; hold it until a key, click or touch.
  local w,h=term.getSize()
  term.setCursorPos(1,h); term.setBackgroundColor(colors.yellow); term.setTextColor(colors.black)
  term.write(('PRESS A KEY OR TAP TO GO BACK'..(' '):rep(w)):sub(1,w))
  repeat local e=c.pull() until e=='key' or e=='mouse_click' or e=='monitor_touch' or e=='terminate'
 end
 c.setBoot=opts.setBoot or function(name)
  -- get.lua prints as it works; keep that off the menu.
  local hidden=window.create(term.current(),1,1,51,19,false)
  local old=term.redirect(hidden)
  local ok=shell.run('/'..fs.combine(c.dir,'get.lua'),'boot',name,'--dir','/'..fs.combine(c.dir,''))
  term.redirect(old)
  return ok
 end
 c.sound=opts.sound or require('casino.sound')()
 function c.cue(name)
  local at=c.clock()
  for _,n in ipairs(CUES[name]) do c.sound:play(at+n[1],n[2],n[3],n[4]) end
  c.sound:tick(at)
 end
 c.palette=require('casino.palette')
 c.restore=require('derby.palette').save(c.t)
 return c
end
-- Play it under the exit guard: an X in its top-right corner (and Ctrl+T) always brings the
-- player back, whatever the game does with its input, and so does nobody touching it for
-- c.gameIdle seconds. Returns what exit.run does.
local function playGame(c,it)
 local t=c.t
 c.restore()
 t.setBackgroundColor(colors.black); t.setTextColor(colors.white); t.clear(); t.setCursorPos(1,1)
 -- The screen chosen for the menu carries over to games that take the same options.
 local gameArgs={}
 if it.monitor~=false then
  for i,a in ipairs(c.args) do
   if a=='--terminal' then gameArgs[#gameArgs+1]=a
   elseif a=='--monitor' then gameArgs[#gameArgs+1]=a; gameArgs[#gameArgs+1]=c.args[i+1] end
  end
 end
 c.cue('launch')
 local idle=c.gameIdle>0 and c.gameIdle or nil
 local ok,problem=exit.run(function() return c.launch(it,gameArgs) end,
  {title=it.title,monitor=c.monitorName~=nil and it.monitor~=false,idle=idle,clock=idle and c.clock})
 -- A crash keeps its output up until a key or touch, so it can be read.
 if not ok and not problem then c.pause(it) end
 return ok,problem
end
-- The carousel: every game on a pedestal, each with a card to play it or make it start at
-- boot, and the STARTUP tile. Returns 'back' (the X, or nobody there for c.idle seconds) or
-- 'stop' (Ctrl+T).
local function carousel(c,start)
 local t,state,items,clock=c.t,c.state,c.items,c.clock
 local cue,say=c.cue
 c.palette.apply(t)
 local view=render.new(t,items)
 local n=#items
 local index=start or 1 -- unbounded, so the carousel always turns the short way
 local pos,zoom,spin=index-1,0,0
 local mode='browse'
 local flash,flashUntil
 local function selected() return (index-1)%n+1 end
 local function item() return items[selected()] end
 local function bootTitle()
  local b=state.boot
  if not b then return nil end
  if state.catalog[b] and state.catalog[b].kind=='launcher' then return 'THIS MENU' end
  return state.catalog[b] and state.catalog[b].title:upper() or b
 end
 local function launcher()
  for name,p in pairs(state.catalog) do if p.kind=='launcher' then return name end end
  return 'off'
 end
 function say(text) flash=text; flashUntil=clock()+3 end
 local function options()
  local it=item()
  if mode=='browse' then
   if it.name=='boot' then return {{label='CHOOSE WHAT STARTS AT BOOT',press='CENTER',tone='boot'}} end
   return {{label='PLAY '..it.title:upper(),press='PLAY',tone='go',weight=3},{label='STARTUP',press='CENTER',tone='plain'}}
  end
  if it.name=='boot' then return {{label='BACK',press='LEFT'},{label='MENU AT BOOT',press='CENTER',tone='boot',weight=2},{label='NOTHING',press='RIGHT',tone='off'}} end
  return {{label='BACK',press='LEFT'},{label='PLAY',press='CENTER',tone='go',weight=2},{label=state.boot==it.name and 'MENU AT BOOT' or 'START AT BOOT',press='RIGHT',tone='boot'}}
 end
 local function status()
  if flash and clock()<flashUntil then return flash,true end
  local b=bootTitle()
  return b and 'STARTS AT BOOT: '..b or 'NOTHING STARTS AT BOOT',false
 end
 local function draw()
  local it=item()
  local text,hi=status()
  view:draw({angle=pos*2*math.pi/n,selected=selected(),spin=spin,zoom=zoom,bob=mode=='card' and math.sin(clock()*3)*.08 or 0,
   boot=state.boot,title=it.title:upper(),subtitle=it.description,status=text,highlight=hi,options=options(),counter=selected()..'/'..n,
   tabs=mode=='browse'})
 end
 local function changeBoot(name)
  if c.setBoot(name) then
   state=readJSON(fs.combine(c.dir,STATE)) or state; c.state=state
   local b=bootTitle()
   say(b and b..' NOW STARTS AT BOOT' or 'NOTHING STARTS AT BOOT NOW')
   cue(b and 'bootOn' or 'bootOff')
  else say('COULD NOT CHANGE THE STARTUP'); cue('denied') end
 end
 local function play(it)
  local ok,problem=playGame(c,it)
  c.palette.apply(t); t.setBackgroundColor(colors.black); t.clear()
  mode='browse'
  if ok=='left' then say('LEFT '..it.title:upper())
  elseif ok=='idle' then say(it.title:upper()..' WAS LEFT IDLE')
  elseif problem then say(it.title:upper()..' '..problem)
  elseif not ok then say(it.title:upper()..' STOPPED') end
 end
 local function press(b)
  local it=item()
  if mode=='browse' then
   if b=='LEFT' then index=index-1; spin=0; cue('left')
   elseif b=='RIGHT' then index=index+1; spin=0; cue('right')
   elseif b=='CENTER' then mode='card'; cue('choose')
   elseif b=='PLAY' then if it.name=='boot' then mode='card'; cue('choose') else play(it) end end
  elseif b=='LEFT' then mode='browse'; cue('back')
  elseif it.name=='boot' then
   changeBoot(b=='CENTER' and launcher() or 'off')
  elseif b=='CENTER' then play(it)
  else changeBoot(state.boot==it.name and launcher() or it.name) end
 end
 local function pointer(x,y)
  local w,h=t.getSize()
  if exit.hit(w,h,x,y) then return 'EXIT' end
  if y>h-render.barRows(h) then
   for _,r in ipairs(render.buttons(w,h,options())) do if x>=r.x1-1 and x<=r.x2+1 then return r.option.press end end
  elseif mode=='browse' and y>1 and y<=1+render.sceneRows(h) then
   return x<=w/3 and 'LEFT' or x>w*2/3 and 'RIGHT' or 'CENTER'
  end
 end
 local last=clock()
 local lastInput=clock()
 local timer=os.startTimer(.05)
 while true do
  local e,p1,p2,p3=c.pull()
  if e=='terminate' then return 'stop' end
  if exit.INPUT[e] then lastInput=clock() end
  local b
  if e=='timer' and p1==timer then
   local now=clock(); local dt=math.min(.2,now-last); last=now
   if c.idle>0 and now-lastInput>=c.idle then return 'back' end
   pos=pos+(index-1-pos)*math.min(1,dt*9)
   if math.abs(index-1-pos)<.002 then pos=index-1 end
   zoom=zoom+((mode=='card' and 1 or 0)-zoom)*math.min(1,dt*8)
   spin=spin+dt*(mode=='card' and 2 or .8)
   c.sound:tick(now)
   draw()
   timer=os.startTimer(.05)
  elseif e=='key' and KEYS_BACK[p1] and mode=='card' then b='LEFT'
  elseif e=='mouse_click' and not c.monitorName then b=pointer(p2,p3)
  elseif e=='monitor_touch' and p1==c.monitorName then b=pointer(p2,p3)
  elseif e=='key' or e=='char' or e=='redstone' then b=c.button(e,p1) end
  if b=='EXIT' then return 'back' end
  if b then
   press(b); draw()
   -- A game takes the screen and its own timers; start ours again afterwards.
   timer=os.startTimer(.05); last=clock(); lastInput=clock()
  end
 end
end
-- The carousel on its own (what the STARTUP tile opens), for tests: same opts as M.run.
function M.carousel(opts)
 local c=setup(opts)
 local ok,err=pcall(carousel,c,1)
 c.restore()
 c.t.setBackgroundColor(colors.black); c.t.setTextColor(colors.white); c.t.clear(); c.t.setCursorPos(1,1)
 if not ok then error(err,0) end
end
-- A game's attract mode, once round: its title card, then its demo. 'play' when touched.
local function attract(c,it)
 if c.opts.attract then return c.opts.attract(it,c) end
 local found,reel=pcall(require,'attract.reel')
 if not found then return 'play' end
 c.broken=c.broken or {}
 return (reel.loop({items={it},rounds=1,target=c.t,dir=c.dir,monitorName=c.monitorName,clock=c.clock,pull=c.pull,
  title=setting('attract.title',6),demo=setting('attract.demo',30),broken=c.broken,restore=c.restore,ctx=c.opts.demoCtx}))
end
function M.run(opts)
 local c=setup(opts)
 local t,items,clock=c.t,c.items,c.clock
 for _,it in ipairs(items) do if it.name~='boot' then it.clip=clips.load(c.dir,it.name) end end
 local L,pages
 local function layout()
  L=grid.layout(t.getSize())
  pages=math.max(1,math.ceil(#items/L.perPage))
 end
 layout()
 local page=1
 local focus -- the item the keys and cabinet buttons have reached, when someone used them
 local turnAt=clock()+c.page
 local lastInput=-math.huge
 local here=false -- someone has touched it since it last went quiet
 local greeted=false
 local found,voice=pcall(require,'casino.voice')
 local host
 -- The casino host greets the first person to touch the grid (if the arcade has a speaker).
 local function greet()
  if greeted then return end
  greeted=true
  c.cue('welcome')
  if host==nil then
   host=found and type(voice)=='table' and voice.host and select(2,pcall(voice.host)) or false
   if type(host)~='table' then host=false end
  end
  if host then pcall(host.say,host,'arcade/welcome') end
 end
 local frame=-1
 local function draw()
  local onPage=focus and math.ceil(focus/L.perPage)==page and focus-(page-1)*L.perPage or nil
  grid.draw(t,L,{items=items,page=page,pages=pages,focus=onPage,frame=frame})
 end
 local function fresh()
  c.palette.apply(t); t.setBackgroundColor(colors.black); t.clear()
  layout(); page=math.min(page,pages)
  turnAt=clock()+c.page; frame=-1
 end
 local function turn(by)
  page=(page-1+by)%pages+1
  turnAt=clock()+c.page
  if focus then focus=(page-1)*L.perPage+1 end
 end
 -- Open an item: a game's attract mode (and the game when touched), or the carousel.
 local function open(it)
  if it.name=='boot' then
   c.cue('choose')
   local r=carousel(c,#items)
   return r
  end
  local r=attract(c,it)
  if r=='play' then playGame(c,it) end
  return r
 end
 c.palette.apply(t)
 local timer=os.startTimer(0)
 local ok,err=pcall(function()
  while true do
   local e,p1,p2,p3=c.pull()
   if e=='terminate' then return end
   if host then pcall(host.event,host,e,p1,p2,p3) end
   local now=clock()
   local b
   if e=='timer' and p1==timer then
    if here and c.idle>0 and now-lastInput>=c.idle then here=false; greeted=false; focus=nil end
    if now>=turnAt then turn(1) frame=-1 end
    local f=math.floor(now/.5)
    if f~=frame then frame=f; draw() end
    c.sound:tick(now); if host then pcall(host.tick,host) end
    timer=os.startTimer(.1)
   elseif e=='monitor_resize' or e=='term_resize' then fresh(); draw()
   elseif e=='mouse_click' and not c.monitorName then b=grid.hit(L,p2,p3)
   elseif e=='monitor_touch' and p1==c.monitorName then b=grid.hit(L,p2,p3)
   elseif e=='key' or e=='char' or e=='redstone' then
    local k=c.button(e,p1)
    if k then b='KEY_'..k end
   end
   if b then
    here=true; lastInput=now
    if b=='EXIT' then return end
    local it
    if type(b)=='number' then it=items[(page-1)*L.perPage+b]
    elseif b=='LEFT' or b=='RIGHT' then greet(); c.cue(b=='LEFT' and 'left' or 'right'); turn(b=='LEFT' and -1 or 1)
    elseif b=='KEY_LEFT' or b=='KEY_RIGHT' then
     greet()
     local by=b=='KEY_LEFT' and -1 or 1
     focus=focus and (focus-1+by)%#items+1 or (page-1)*L.perPage+1
     page=math.ceil(focus/L.perPage); turnAt=clock()+c.page
     c.cue(by<0 and 'left' or 'right')
    elseif b=='KEY_CENTER' then
     if focus then it=items[focus] else greet(); focus=(page-1)*L.perPage+1 end
    end
    if it then
     local r=open(it)
     if r=='stop' then return end
     lastInput=clock()
     fresh()
    end
    frame=-1
    timer=os.startTimer(0)
   end
  end
 end)
 c.restore()
 t.setBackgroundColor(colors.black); t.setTextColor(colors.white); t.clear(); t.setCursorPos(1,1)
 if not ok then error(err,0) end
end
return M
