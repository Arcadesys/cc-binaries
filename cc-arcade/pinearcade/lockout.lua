-- Pine Arcade lockout: some players may not use a Pine Arcade computer's own screen.
-- While one of them stands within reach of the computer (seen by an Advanced Peripherals
-- Player Detector beside it or on its network), its screen shows MESSAGE instead of the
-- menu or game, and its keyboard, mouse and Ctrl+T do nothing. Monitors keep playing.
-- Without a Player Detector the computer cannot tell who is there, so nothing changes.
--
-- Settings (set NAME VALUE at the computer):
--   pinearcade.blocked       players, comma separated (default: mythricuir)
--   pinearcade.block_range   how near counts as at the computer, in blocks (default 5)
--
-- lockout.run(main[, opts]) runs main() under the lockout and returns what it returns.
local M={}
M.MESSAGE='This is an AI-enhanced experience and has been disabled for your account.'
M.PLAYERS={'mythricuir'}
M.RANGE=5 -- a player opens a computer from about 4.5 blocks away
M.EVERY=.5 -- seconds between looks
-- Input from the computer itself (a monitor touch is monitor_touch, so it still reaches the game).
local INPUT={key=true,key_up=true,char=true,paste=true,mouse_click=true,mouse_up=true,
 mouse_drag=true,mouse_scroll=true,terminate=true}
M.INPUT=INPUT

local function setting(name)
 if settings and settings.get then return settings.get(name) end
end

-- The blocked players: the pinearcade.blocked setting, or M.PLAYERS.
function M.players()
 local s=setting('pinearcade.blocked')
 local out={}
 if type(s)=='table' then
  for _,n in ipairs(s) do out[#out+1]=tostring(n) end
 elseif type(s)=='string' then
  for n in s:gmatch('[^,%s]+') do out[#out+1]=n end
 else
  for _,n in ipairs(M.PLAYERS) do out[#out+1]=n end
 end
 return out
end

function M.range()
 local r=tonumber(setting('pinearcade.block_range'))
 return r and r>0 and r or M.RANGE
end

-- Advanced Peripherals calls it playerDetector; some versions say player_detector.
function M.detector()
 if not peripheral then return nil end
 return peripheral.find('playerDetector') or peripheral.find('player_detector')
end

-- The first blocked player within range of the detector, or nil.
function M.nearby(det,names,range)
 local ok,list=pcall(det.getPlayersInRange,range)
 if not ok or type(list)~='table' then return nil end
 local wanted={}
 for _,n in ipairs(names) do wanted[n:lower()]=n end
 for _,p in ipairs(list) do
  local name=type(p)=='table' and (p.name or p.username) or p
  if type(name)=='string' and wanted[name:lower()] then return name end
 end
 return nil
end

-- Split text into lines no wider than width.
function M.wrap(text,width)
 local lines,line={},''
 for word in text:gmatch('%S+') do
  if line=='' then line=word
  elseif #line+1+#word<=width then line=line..' '..word
  else lines[#lines+1]=line; line=word end
 end
 if line~='' then lines[#lines+1]=line end
 return lines
end

-- The message, white on black, centred.
function M.draw(t,message)
 local w,h=t.getSize()
 t.setBackgroundColor(colors.black); t.setTextColor(colors.white); t.clear()
 if t.setCursorBlink then t.setCursorBlink(false) end
 local lines=M.wrap(message or M.MESSAGE,math.max(1,w-2))
 local top=math.max(1,math.floor((h-#lines)/2)+1)
 for i,l in ipairs(lines) do
  t.setCursorPos(math.max(1,math.floor((w-#l)/2)+1),top+i-1)
  t.write(l)
 end
end

-- opts (for tests): detector, players, range, native, window(parent,x,y,w,h,visible),
-- pull, startTimer, cancelTimer, redirect, current.
function M.run(main,opts)
 opts=opts or {}
 local det=opts.detector or M.detector()
 local names=opts.players or M.players()
 -- One lockout per computer (programs share _G): a game the menu opens is already under it.
 if not det or #names==0 or _G.pineArcadeLockout then return main() end
 local range=opts.range or M.range()
 local native=opts.native or term.native()
 local redirect=opts.redirect or term.redirect
 local current=opts.current or term.current
 local pull=opts.pull or os.pullEventRaw
 local startTimer=opts.startTimer or os.startTimer
 local cancelTimer=opts.cancelTimer or os.cancelTimer
 local makeWindow=opts.window or window.create
 local before=current()
 -- The program draws into a window over the computer's screen, so the screen can show the
 -- message and then give the game back exactly as it was.
 -- (A program already drawing elsewhere keeps that; the screen just shows the message.)
 local mine=before==native
 local win
 if mine then
  local w,h=native.getSize()
  win=makeWindow(native,1,1,w,h,true)
  redirect(win)
 end
 local blocked=false
 local function look()
  local now=M.nearby(det,names,range)~=nil
  if now and not blocked then
   blocked=true
   if win then win.setVisible(false) end
   M.draw(native)
  elseif blocked and not now then
   blocked=false
   if mine then win.setVisible(true); win.redraw()
   else native.setBackgroundColor(colors.black); native.clear() end
  end
 end
 _G.pineArcadeLockout=true
 look()
 local timer=startTimer(M.EVERY)
 local co=coroutine.create(main)
 local results
 local ok,err=pcall(function()
  local args={n=0}
  while true do
   local r=table.pack(coroutine.resume(co,table.unpack(args,1,args.n)))
   if not r[1] then error(r[2],0) end
   if coroutine.status(co)=='dead' then results=r; return end
   local filter=r[2]
   while true do
    local ev=table.pack(pull())
    local e=ev[1]
    if e=='timer' and ev[2]==timer then
     look(); timer=startTimer(M.EVERY)
    else
     if e=='term_resize' then
      local nw,nh=native.getSize()
      if win then win.reposition(1,1,nw,nh) end
      if blocked then M.draw(native) end
     end
     if not (blocked and INPUT[e]) and (filter==nil or filter==e or e=='terminate') then
      args=ev; break
     end
    end
   end
  end
 end)
 _G.pineArcadeLockout=nil
 pcall(cancelTimer,timer)
 if mine then redirect(before) end
 if blocked then native.setBackgroundColor(colors.black); native.clear(); native.setCursorPos(1,1) end
 if not ok then error(err,0) end
 return table.unpack(results,2,results.n)
end
return M
