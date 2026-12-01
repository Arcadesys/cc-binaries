-- Runs one game's demo for attract mode: the game plays itself on the screen while a
-- TOUCH TO PLAY band stays on top. The demo is silent and leaves no trace:
--  * speakers are hidden from it (Austen: attract mode makes no sound until someone taps),
--  * files it opens to write go nowhere, and it can't delete, move or copy files,
--  * real input never reaches it: a tap, click or key ends the demo instead.
-- Those swaps are made only while the demo itself is running, and put back at once.
--
-- A demo spec (attract/demos/<game>.lua) is a table:
--   run(ctx)        plays the game on ctx.target until the demo is stopped
--   bot(ctx, now)   optional: events to feed the game this tenth of a second (a list of
--                   {'key', keys.up} style tables); the game sees them as real input
--   redstone        true when a redstone change (a pull arm) counts as a player
local exit=require('pinearcade.exit')
local M={}
M.BANNER='TOUCH TO PLAY'
local noop=function() end
-- Events that mean a person is here.
function M.isPlayer(ev,monitorName,redstone)
 local e=ev[1]
 if e=='monitor_touch' then return monitorName==nil or ev[2]==monitorName end
 if e=='mouse_click' or e=='key' or e=='char' or e=='paste' then return true end
 if e=='redstone' then return redstone==true end
 return false
end
local function isType(name,kind)
 if peripheral.hasType then return peripheral.hasType(name,kind) end
 return peripheral.getType(name)==kind
end
-- A quiet stand-in for casino.sound and the casino host.
M.silent={play=noop,tick=noop,event=noop,stop=noop}
M.quiet={say=noop,event=noop,tick=noop,preload=noop,stop=noop,on=false}
local nullFile={write=noop,writeLine=noop,flush=noop,close=noop,seek=function() return 0 end}
-- Returns swap(on): hide speakers and file changes while on.
function M.sandbox()
 local real={open=fs.open,delete=fs.delete,move=fs.move,copy=fs.copy,makeDir=fs.makeDir,
  find=peripheral.find,wrap=peripheral.wrap,getNames=peripheral.getNames,isPresent=peripheral.isPresent}
 local fake={
  open=function(path,mode)
   if type(mode)=='string' and (mode:find('w',1,true) or mode:find('a',1,true)) then return nullFile end
   return real.open(path,mode)
  end,
  delete=noop,move=noop,copy=noop,makeDir=noop,
  find=function(kind,filter) if kind=='speaker' then return end return real.find(kind,filter) end,
  wrap=function(name) if name and isType(name,'speaker') then return nil end return real.wrap(name) end,
  getNames=function()
   local out={}
   for _,n in ipairs(real.getNames()) do if not isType(n,'speaker') then out[#out+1]=n end end
   return out
  end,
  isPresent=function(name) if name and real.isPresent(name) and isType(name,'speaker') then return false end return real.isPresent(name) end,
 }
 return function(on)
  local set=on and fake or real
  fs.open,fs.delete,fs.move,fs.copy,fs.makeDir=set.open,set.delete,set.move,set.copy,set.makeDir
  peripheral.find,peripheral.wrap,peripheral.getNames,peripheral.isPresent=set.find,set.wrap,set.getNames,set.isPresent
 end
end
-- Rows the band takes: 1 on small screens, 3 when there's room, 4 (big letters) on big ones.
function M.bandRows(w,h)
 if h>=30 and w>=40 then return 4 end
 if h>=24 then return 3 end
 return 1
end
-- Draw the band on t with the screen's lightest colour behind its darkest, leaving the
-- cursor and colours as they were.
function M.band(t,text,light,dark)
 if not light then light,dark=exit.contrast(t) end
 local w,h=t.getSize()
 local rows=M.bandRows(w,h)
 local cx,cy=t.getCursorPos()
 local fg,bg=t.getTextColor(),t.getBackgroundColor()
 t.setBackgroundColor(light); t.setTextColor(dark)
 local y1=h-rows+1
 local big=rows==4 and require('casino.bigtext')
 local bw=big and big.width(text)
 for y=y1,h do t.setCursorPos(1,y); t.write((' '):rep(w)) end
 if bw and bw<=w then
  big.draw(t,math.floor((w-bw)/2)+1,y1+1,text,dark,light)
 else
  local line=text
  if #line>w then line=line:sub(1,w) end
  t.setCursorPos(math.floor((w-#line)/2)+1,y1+math.floor((rows-1)/2)); t.write(line)
 end
 t.setCursorPos(cx,cy); t.setTextColor(fg); t.setBackgroundColor(bg)
end
-- A stand-in for screen t that puts the band back after any draw that could cover it.
function M.banded(t,text)
 local p={}
 for k,v in pairs(t) do p[k]=v end
 local light,dark=exit.contrast(t)
 local function stamp() M.band(t,text,light,dark) end
 local function low()
  local w,h=t.getSize(); local _,y=t.getCursorPos()
  return y>h-M.bandRows(w,h)
 end
 for _,k in ipairs({'write','blit','clearLine'}) do
  if t[k] then local fn=t[k]; p[k]=function(...) local hit=low(); local r=table.pack(fn(...)); if hit then stamp() end; return table.unpack(r,1,r.n) end end
 end
 for _,k in ipairs({'clear','scroll','setTextScale'}) do
  if t[k] then local fn=t[k]; p[k]=function(...) local r=table.pack(fn(...)); stamp(); return table.unpack(r,1,r.n) end end
 end
 for _,k in ipairs({'setPaletteColor','setPaletteColour'}) do
  if t[k] then local fn=t[k]; p[k]=function(...) fn(...); light,dark=exit.contrast(t); stamp() end end
 end
 p.stamp=stamp
 local mt=getmetatable(t)
 if type(mt)=='table' then setmetatable(p,mt) end
 return p
end
local function savePalette(t)
 if not t.getPaletteColor then return noop end
 local p={}
 for i=0,15 do p[i]={t.getPaletteColor(2^i)} end
 return function() for i=0,15 do t.setPaletteColor(2^i,table.unpack(p[i])) end end
end
-- Run spec's demo on opts.target for opts.seconds.
-- opts: target, seconds, monitorName, banner, clock() (seconds), pull() (os.pullEventRaw),
--   ctx (extra fields for the demo: require for a furball game, title, ...)
-- Returns 'play' (a person touched it), 'done' (time up, or the demo ended), 'stop'
-- (Ctrl+T), and the demo's error when it crashed.
function M.demo(spec,opts)
 local t=opts.target
 local clock=opts.clock or function() return os.epoch('utc')/1000 end
 local pull=opts.pull or os.pullEventRaw
 local screen=M.banded(t,opts.banner or M.BANNER)
 local ctx={target=screen,clock=clock,silent=M.silent,quiet=M.quiet,random=math.random,cleanups={}}
 for k,v in pairs(opts.ctx or {}) do ctx[k]=v end
 function ctx.cleanup(fn) ctx.cleanups[#ctx.cleanups+1]=fn end
 local scale; if t.getTextScale then local ok,v=pcall(t.getTextScale); if ok then scale=v end end
 local restorePalette=savePalette(t)
 local home=term.current()
 local swap=M.sandbox()
 local co=coroutine.create(function() term.redirect(screen); return spec.run(ctx) end)
 local filter,result,problem
 local function resume(...)
  swap(true)
  local r=table.pack(coroutine.resume(co,...))
  swap(false)
  if not r[1] then problem=r[2]; result='done'
  elseif coroutine.status(co)=='dead' then result='done'
  else filter=r[2] end
 end
 local deadline=clock()+(opts.seconds or 60)
 screen.stamp()
 resume()
 local beat=os.startTimer(.1)
 while not result do
  local ev=table.pack(pull())
  if ev[1]=='terminate' then result='stop'
  elseif M.isPlayer(ev,opts.monitorName,spec.redstone) then result='play'
  elseif ev[1]=='timer' and ev[2]==beat then
   local now=clock()
   if now>=deadline then result='done'
   else
    if spec.bot then
     for _,e in ipairs(spec.bot(ctx,now) or {}) do
      if result then break end
      if filter==nil or filter==e[1] then resume(table.unpack(e)) end
     end
    end
    beat=os.startTimer(.1)
   end
  elseif filter==nil or filter==ev[1] then resume(table.unpack(ev,1,ev.n)) end
 end
 for _,fn in ipairs(ctx.cleanups) do pcall(fn) end
 term.redirect(home)
 if scale then pcall(t.setTextScale,scale) end
 pcall(restorePalette)
 t.setBackgroundColor(colors.black); t.setTextColor(colors.white); t.clear(); t.setCursorPos(1,1)
 return result,problem
end
return M
