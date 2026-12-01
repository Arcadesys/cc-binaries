-- The attract reel: while nobody plays, a cabinet shows one game after another, each as a
-- title card then a demo of the game playing itself, TOUCH TO PLAY along the bottom. It is
-- silent (Austen: no sound at all until someone taps). A tap, click or key ends it.
-- Used by attract mode for one game (attract/app.lua, a reel of one) and by the Pine
-- Arcade menu for every installed game (pinearcade/app.lua).
local harness=require('attract.harness')
local M={}
-- Furball games need this much screen for their demo; smaller screens show the title card.
M.minimum={pineball={39,19},pinelinks={39,19},pinelanes={39,19},pinedungeon={39,19},pineface={39,19}}
-- The demo spec for a game, or nil when it has none.
function M.spec(name)
 local found,spec=pcall(require,'attract.demos.'..name)
 if found and type(spec)=='table' and spec.run then return spec end
 return nil
end
local function fits(t,name)
 local m=M.minimum[name]; if not m then return true end
 local w,h=t.getSize(); return w>=m[1] and h>=m[2]
end
local function log(text)
 pcall(function()
  local f=fs.open('/attract.log','a'); if not f then return end
  f.writeLine(os.date and os.date('!%Y-%m-%d %H:%M:%S') or ''); f.writeLine(tostring(text)); f.close()
 end)
end
-- The title card for item until a player arrives or seconds pass: 'play', 'done' or 'stop'.
-- opts: target, clock(), pull(), monitorName, seconds, redstone
function M.card(item,opts)
 local t=opts.target
 require('casino.palette').apply(t)
 t.setBackgroundColor(colors.black); t.clear()
 local card=require('attract.title').new(t,item)
 local stop=opts.clock()+(opts.seconds or 8)
 local timer=os.startTimer(0)
 while true do
  local ev=table.pack(opts.pull())
  if ev[1]=='terminate' then return 'stop' end
  if harness.isPlayer(ev,opts.monitorName,opts.redstone) then return 'play' end
  if ev[1]=='timer' and ev[2]==timer then
   local now=opts.clock()
   if now>=stop then return 'done' end
   card:draw(now)
   timer=os.startTimer(.1)
  elseif ev[1]=='monitor_resize' or ev[1]=='term_resize' then card=require('attract.title').new(t,item) end
 end
end
-- Loop through items until a player arrives.
-- opts: items ({name, title, description}...), target, dir, monitorName, clock(), pull(),
--   title (seconds per title card, 8), demo (seconds per demo, 45), start (index of the
--   first item, 1), broken (a table to remember demos that crashed, kept between calls),
--   restore() (puts the screen's own palette back before a demo), rounds (stop with
--   'done' after this many games went by untouched; default: never), ctx(item) (extra
--   fields for a demo's ctx)
-- Returns 'play', 'done' or 'stop', and the index of the game that was showing.
function M.loop(opts)
 local items=opts.items
 local t=opts.target
 local clock=opts.clock or function() return os.epoch('utc')/1000 end
 local pull=opts.pull or os.pullEventRaw
 local broken=opts.broken or {}
 if #items==0 then return 'play',1 end
 local i=opts.start or 1
 i=(i-1)%#items+1
 local shown=0
 while true do
  local item=items[i]
  local spec=not broken[item.name] and fits(t,item.name) and M.spec(item.name) or nil
  local r=M.card(item,{target=t,clock=clock,pull=pull,monitorName=opts.monitorName,seconds=opts.title or 8,
   redstone=spec and spec.redstone})
  if r=='done' and spec then
   if opts.restore then opts.restore() end
   local why
   local ctx={dir=opts.dir or '',title=item.title}
   for k,v in pairs(opts.ctx and opts.ctx(item) or {}) do ctx[k]=v end
   r,why=harness.demo(spec,{target=t,seconds=opts.demo or 45,monitorName=opts.monitorName,clock=clock,pull=pull,ctx=ctx})
   if why then broken[item.name]=true; log('Demo for '..item.name..' stopped: '..tostring(why)) end
  end
  if r=='play' or r=='stop' then return r,i end
  shown=shown+1
  if opts.rounds and shown>=opts.rounds then return 'done',i end
  -- One game with no demo: its title card simply shows again.
  i=i%#items+1
 end
end
return M
