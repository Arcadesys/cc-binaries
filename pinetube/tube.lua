-- Pine Tube: play a YouTube video on a monitor, redrawn as a 3D scene with Pine3D,
-- with the sound on every attached speaker. Like YouCube, but the picture lives in a
-- 3D set: a cinema, a drive-in, a landscape, a spinning TV.
--
-- It needs the Pine Tube converter (server/pinetube_server.py) running on a computer
-- with ffmpeg and yt-dlp: the RetroMachine Pi (server/setup-pi.sh), reached through
-- its Vercel front door (vercel/) unless told otherwise. See README.md.
--
--   tube server http://192.168.1.20:8460   use another converter
--   tube server default                    back to the house Pi
--   tube never gonna give you up           search YouTube and play the first hit
--   tube https://youtu.be/XXXXXXXXXXX      play a link
--   tube --view landscape LINK             start on one view (theater, drivein,
--                                          landscape, cube, big; or 1 to 5)
--   tube --res 48x27 LINK                  more picture squares (slower to draw)
--   tube --fps 8 LINK                      frames a second asked of the converter
--   tube --loop LINK                       play again forever
--   tube --every 30 LINK                   change view every 30 s (0 = never, default)
--   tube --monitor monitor_3 LINK          pick the monitor (default: the biggest)
--   tube --chunky LINK                     bigger pixels: about 4 times less drawing
--   tube --quiet LINK                      no sound
--   tube views                             list the views
--   tube theater                           theater mode: ask what to watch, play
--                                          it, ask again (what the installer's
--                                          THEATER role starts). With the setting
--                                          pinetube.autoplay set it plays that on
--                                          a loop instead
--   tube autoplay LINK                     theater mode loops LINK (off: ask again)
--
-- Tap the monitor for the next view. On the computer: Right or Space next view, Left
-- the one before, 1 to 5 pick one, Q stop.
local views=require('views')
local M={}
M.prebuffer=2      -- seconds of picture to have before starting
M.ahead=6          -- seconds of picture to keep fetched ahead
M.nameTime=3       -- seconds a view's name shows when it changes
M.titleTime=5      -- seconds the video's title shows at the start
M.audioChunk=6000  -- DFPWM bytes per request: one second at 48 kHz
M.DEFAULT='https://pinetube.vercel.app'  -- front door (vercel/) to the RetroMachine Pi

-- The converter to use: the pinetube.server setting, or the house Pi.
function M.server()
 local s=settings.get('pinetube.server')
 if s==nil or s=='' or s=='default' then return M.DEFAULT end
 return s
end

---------------------------------------------------------------- text
local function bigtext() return require('bigtext') end
local function clean(text)
 local g=bigtext().glyphs
 return (text:upper():gsub('.',function(ch) return g[ch] and ch or ' ' end):gsub('%s+',' '))
end
-- A big title in block letters, as big as fits (up to a quarter of the screen tall),
-- on a black band, near the bottom.
function M.titleScale(text,w,h)
 local s=math.floor((w-4)/(#text*4-1))
 return math.max(1,math.min(s,math.floor(h/4/5)))
end
function M.title(t,text,fg,top)
 local w,h=t.getSize()
 text=clean(text)
 -- Too long even at the smallest size: cut it, with a dot to show it goes on.
 local fit=math.floor((w-1)/4)
 if #text>fit then text=text:sub(1,math.max(1,fit-1)):gsub('%s+$','')..'.' end
 local s=M.titleScale(text,w,h)
 local cols=(#text*4-1)*s
 local x0=math.floor((w-cols)/2)+1
 local y0=top and 1+math.max(1,s) or h-5*s-math.max(1,s)
 t.setBackgroundColor(colors.black)
 for y=y0-s,y0+5*s+math.floor(s/2) do
  if y>=1 and y<=h then t.setCursorPos(math.max(1,x0-2*s),y); t.write(string.rep(' ',math.min(w,cols+4*s))) end
 end
 t.setBackgroundColor(fg)
 local g=bigtext().glyphs
 for i=1,#text do
  local gl=g[text:sub(i,i)]
  if gl then
   for py=1,5 do for px=1,3 do
    if gl[py]:sub(px,px)=='#' then
     local x=x0+((i-1)*4+px-1)*s
     for dy=0,s-1 do t.setCursorPos(x,y0+(py-1)*s+dy); t.write(string.rep(' ',s)) end
    end
   end end
  end
 end
end
-- One line of the 2-row font on a black band at row y, cut to fit.
function M.banner(t,text,y,fg)
 local w=t.getSize()
 text=clean(text)
 local fit=math.floor((w*2+1)/4)
 if #text>fit then text=text:sub(1,math.max(1,fit-1)):gsub('%s+$','')..'.' end
 t.setBackgroundColor(colors.black)
 for r=y-1,y+2 do t.setCursorPos(1,r); t.write(string.rep(' ',w)) end
 local cols=bigtext().width(text) or #text
 bigtext().draw(t,math.max(1,math.floor((w-cols)/2)+1),y,text,fg,colors.black)
end
-- A plain message screen (connecting, converting, errors): big words, black background.
function M.message(t,lines,fg)
 t.setBackgroundColor(colors.black); t.clear()
 local _,h=t.getSize()
 local y=math.max(2,math.floor(h/2)-#lines*2+1)
 for i,l in ipairs(lines) do M.banner(t,l,y+(i-1)*4,i==1 and (fg or colors.white) or colors.white) end
end

---------------------------------------------------------------- palette
local NAMES={'white','orange','magenta','lightBlue','yellow','lime','pink','gray','lightGray','cyan','purple','blue','brown','green','red','black'}
function M.savePalette(t)
 local saved={}
 if not t.getPaletteColor then return saved end
 for _,n in ipairs(NAMES) do saved[n]={t.getPaletteColor(colors[n])} end
 return saved
end
function M.restorePalette(t,saved)
 if not t.setPaletteColor then return end
 for _,n in ipairs(NAMES) do if saved[n] then t.setPaletteColor(colors[n],table.unpack(saved[n])) end end
end

---------------------------------------------------------------- 3D view
function M.newView(t,pine)
 local api={}
 local w,h=t.getSize()
 local old=term.redirect(t)
 local frame=pine.newFrame(1,1,w,h)
 term.redirect(old)
 frame:setBackgroundColor(colors.black); frame:setFoV(70)
 local st,objects,models,current
 local function look(eye,target)
  local dx,dz=target[1]-eye[1],target[3]-eye[3]
  frame:setCamera({x=eye[1],y=eye[2],z=eye[3],rotX=-90,rotY=math.deg(math.atan2(dz,dx)),
   rotZ=math.deg(math.atan2(target[2]-eye[2],math.sqrt(dx*dx+dz*dz)))})
 end
 function api:load(view,vw,vh)
  current=view
  st=view.build(colors,vw,vh)
  objects,models={},{}
  local byModel={}
  for i,o in ipairs(st.objects) do objects[i]=frame:newObject(o.model,o.x,o.y,o.z); byModel[o.model]=objects[i] end
  -- Pine3D copies each model into its own form (object field 7); paint into that copy.
  for k,g in ipairs(st.screens) do models[k]=byModel[g.model][7] end
  if t.setPaletteColor then
   for n,hex in pairs(view.house) do t.setPaletteColor(colors[n],hex) end
   t.setPaletteColor(colors.black,0x000000)
  end
 end
 function api:paint(fr) views.paint(st,models,fr,colors) end
 function api:draw(time)
  local ww,hh=t.getSize()
  if ww~=w or hh~=h then w,h=ww,hh; frame:setSize(1,1,w,h) end
  look(current.step(st,time,w*2/(h*3)))
  for i,o in ipairs(st.objects) do
   local p=objects[i]; p:setPos(o.x,o.y,o.z); p:setRot(o.rx,o.ry,o.rz)
  end
  local previous=term.redirect(t)
  frame:drawObjects(objects); frame:drawBuffer()
  term.redirect(previous)
 end
 return api
end

---------------------------------------------------------------- converter link
local function urlencode(s)
 return (s:gsub('[^%w%-%._~]',function(c) return ('%%%02X'):format(c:byte()) end))
end
M.urlencode=urlencode
local function decodeJSON(s)
 if textutils and textutils.unserialiseJSON then return textutils.unserialiseJSON(s) end
 return M.json(s)
end
-- Tiny JSON reader for tests (CC has textutils.unserialiseJSON).
function M.json(s)
 local out={}
 for k,v in s:gmatch('"([%w_]+)":%s*("?[^,}"]*"?)') do
  if v=='true' then out[k]=true elseif v=='false' then out[k]=false
  elseif v=='null' then out[k]=nil
  elseif v:sub(1,1)=='"' then out[k]=v:sub(2,-2)
  else out[k]=tonumber(v) end
 end
 local title=s:match('"title":%s*"(.-)"%s*,%s*"w"'); if title then out.title=title end
 local err=s:match('"error":%s*"(.-)"%s*}'); if err then out.error=err end
 return out
end

-- Blocking GET for the start (CC's http.get). Returns the body or nil, reason.
local function getText(url)
 local r,err=http.get(url)
 if not r then return nil,err end
 local body=r.readAll(); r.close()
 return body
end

-- The converter's approved videos: a list of {url=,title=}, newest first. nil if
-- the converter has no library (an older one, or started with --open).
function M.library(server)
 local ok,body=pcall(getText,server..'/library')
 if not ok or not body then return nil end
 local list={}
 for line in body:gmatch('[^\n]+') do
  local url,title=line:match('^([^\t]+)\t(.*)$')
  if url then table.insert(list,1,{url=url,title=title}) end
 end
 return list
end

-- Ask the converter's owner for a video. Returns 'approved', 'requested' or 'error',
-- and the title (or why not).
function M.request(server,q)
 local ok,body=pcall(getText,server..'/request?q='..urlencode(q))
 if not ok or not body then return 'error','Cannot reach the converter at '..server end
 local status,rest=body:match('^(%a+)\t(.*)$')
 return status or 'error',rest or body
end

---------------------------------------------------------------- player
-- opts:
--   target, pine        monitor and Pine3D
--   server, query       converter address and what to play
--   w, h, fps           picture size and frame rate asked of the converter
--   view                view number to start on; every: seconds between view changes
--   loop                play again at the end; quiet: no sound
--   speakers            list of speaker peripherals
--   clock()             seconds (default real time)
--   info                skip /load and use this info table (tests)
function M.play(opts)
 local t=opts.target
 local clock=opts.clock or function() return os.epoch('utc')/1000 end
 local server=(opts.server or ''):gsub('/+$','')
 local saved=M.savePalette(t)
 local viewIndex=opts.view or 1
 local every=opts.every or 0
 local speakers=opts.quiet and {} or (opts.speakers or {})
 local view=M.newView(t,opts.pine)

 local ok,err=pcall(function()
  -- 1. Ask the converter to start, and wait for a couple of seconds of picture.
  local info=opts.info
  if not info then
   M.message(t,{'PINE TUBE','ASKING THE CONVERTER'},colors.yellow)
   local loadUrl=('%s/load?q=%s&w=%d&h=%d&fps=%d'):format(server,urlencode(opts.query),opts.w or 32,opts.h or 18,opts.fps or 10)
   local waited=clock()
   while true do
    local body,why=getText(loadUrl)
    if not body then error('Cannot reach the converter at '..server..' ('..tostring(why)..')',0) end
    info=decodeJSON(body) or {}
    if info.error or info.status=='error' then error('Converter: '..tostring(info.error),0) end
    if (info.frames or 0)>=M.prebuffer*(info.fps or 10) or info.done then break end
    M.message(t,{'CONVERTING',('%d SECONDS READY'):format(math.floor((info.frames or 0)/(info.fps or 10)))},colors.yellow)
    if clock()-waited>120 then error('The converter is taking too long.',0) end
    local tm=os.startTimer(1)
    repeat local e,a=os.pullEvent() if e=='key' and a==keys.q then return end until e=='timer' and a==tm
   end
   if (info.frames or 0)==0 then error('That video has no picture.',0) end
  end
  local id,fw,fh,fps=info.id,info.w,info.h,info.fps
  local fb=info.frame_bytes or views.frameBytes(fw,fh)
  local ncol=info.palette or #views.VIDEO
  local base=('%s/%%s?id=%s'):format(server,id)

  -- 2. Play: one event loop. Frames and sound arrive by http.request in the background
  -- (one request of each kind at a time), the picture is drawn on a timer.
  local frames,known,done={},info.frames or 0,info.done
  local nextFrame=0           -- first frame not yet asked for
  local audio,audioPos,audioDone={},0,not info.audio_bytes or info.audio_bytes==0 and done
  local decoder=(#speakers>0) and require('cc.audio.dfpwm').make_decoder() or nil
  local pending={}            -- url -> 'frames' | 'audio' | 'info'
  local function request(kind,url)
   for _,k in pairs(pending) do if k==kind then return end end
   pending[url]=kind
   http.request({url=url,binary=true})
  end
  local start=clock()
  local lastInfo=start
  local shown,shownAt=-1,nil
  local loaded
  local function setView(n)
   viewIndex=(n-1)%#views.list+1
   loaded=views.list[viewIndex]
   view:load(loaded,fw,fh)
   shownAt=clock(); shown=-1
  end
  setView(viewIndex)
  local lastChange=clock()

  local function feed()
   if not decoder then return end
   while audio[1] do
    local samples=audio[1]
    for _,s in ipairs(speakers) do if not s.playAudio(samples) then return end end
    table.remove(audio,1)
   end
  end
  local function fetch(now)
   local want=math.floor((now-start)*fps)+M.ahead*fps
   if nextFrame<want and nextFrame<known then
    request('frames',base:format('frames')..('&from=%d&count=%d'):format(nextFrame,math.max(1,math.min(fps*2,want-nextFrame))))
   end
   if decoder and not audioDone and #audio<3 then
    request('audio',base:format('audio')..('&from=%d&len=%d'):format(audioPos,M.audioChunk))
   end
   if not done and nextFrame>=known and now-lastInfo>=1 then lastInfo=now; request('info',base:format('info')) end
  end

  local timer=os.startTimer(0)
  while true do
   local e,a,b=os.pullEvent()
   if e=='timer' and a==timer then
    local now=clock()
    fetch(now)
    if every>0 and now-lastChange>=every then lastChange=now; setView(viewIndex+1) end
    -- The frame for this moment, or the newest one we have before it.
    local n=math.floor((now-start)*fps)
    if done and n>=known then
     if not opts.loop then return end
     start=now; n=0; shown=-1; audioPos=0; audioDone=false; audio={}; nextFrame=0
     frames={}; pending={}
    end
    local pick=n
    while pick>shown and not frames[pick] do pick=pick-1 end
    if pick>shown then
     local fr=views.decode(frames[pick],fw,fh,ncol)
     view:paint(fr)
     shown=pick
     for k in pairs(frames) do if k<pick then frames[k]=nil end end
     if t.setPaletteColor then for i,hex in ipairs(fr.pal) do t.setPaletteColor(colors[views.VIDEO[i]],hex) end end
    end
    if shown>=0 then
     view:draw(now-start)
     if now-start<M.titleTime and info.title then M.title(t,info.title,colors.lightGray,true) end
     if now-shownAt<M.nameTime then M.title(t,loaded.name,colors.lightGray) end
    end
    timer=os.startTimer(.05)
   elseif e=='http_success' and pending[a] then
    local kind=pending[a]; pending[a]=nil
    local body=b.readAll() or ''; b.close()
    if kind=='frames' then
     local got=math.floor(#body/fb)
     for i=0,got-1 do frames[nextFrame+i]=body:sub(i*fb+1,(i+1)*fb) end
     nextFrame=nextFrame+got
     if nextFrame>known then known=nextFrame end
    elseif kind=='audio' then
     if #body>0 then
      audioPos=audioPos+#body
      audio[#audio+1]=decoder(body)
      feed()
     elseif done then audioDone=true end
    else
     local i=decodeJSON(body) or {}
     known=i.frames or known; done=i.done
    end
   elseif e=='http_failure' and pending[a] then pending[a]=nil
   elseif e=='speaker_audio_empty' then feed()
   elseif e=='monitor_touch' or e=='mouse_click' then setView(viewIndex+1); lastChange=clock()
   elseif e=='key' then
    if a==keys.q then return
    elseif a==keys.right or a==keys.space then setView(viewIndex+1); lastChange=clock()
    elseif a==keys.left then setView(viewIndex-1); lastChange=clock()
    end
   elseif e=='char' and tonumber(a) and views.list[tonumber(a)] then setView(tonumber(a)); lastChange=clock()
   end
  end
 end)
 for _,s in ipairs(speakers) do if s.stop then pcall(s.stop) end end
 M.restorePalette(t,saved)
 t.setBackgroundColor(colors.black); t.clear()
 if not ok then error(err,0) end
end

---------------------------------------------------------------- command line
function M.findMonitor(name,scale)
 local best,area
 local function try(n)
  local m=peripheral.wrap(n)
  if m and m.isColor and m.isColor() then
   m.setTextScale(scale); local w,h=m.getSize()
   if not area or w*h>area then best,area=m,w*h end
  end
 end
 if name then try(name)
 else for _,n in ipairs(peripheral.getNames()) do if peripheral.hasType(n,'monitor') then try(n) end end end
 return best
end

-- Play opts.query on the monitor. Returns true if it played, false if not.
function M.launch(opts,monitorName,scale)
 opts.server=opts.server or M.server()
 local mon=M.findMonitor(monitorName,scale or .5)
 if not mon then printError('Pine Tube needs an Advanced Monitor.'); return false end
 opts.target=mon
 opts.speakers={peripheral.find('speaker')}
 opts.pine=require('vendor.Pine3D')
 print('Playing on the monitor. Tap it for the next view.')
 print('Keys: Right/Space next view, Left back, 1-5 pick, Q stop.')
 local ok,err=pcall(M.play,opts)
 if not ok then
  if err=='Terminated' then error(err,0) end
  printError(err)
 end
 return ok
end

-- Theater mode: a computer that only shows videos. Asks what to watch, plays it,
-- then asks again. Ctrl+T leaves. With pinetube.autoplay set, loops that video.
function M.theater(opts,monitorName,scale)
 local auto=settings.get('pinetube.autoplay')
 if auto and auto~='' then
  opts.query=auto; opts.loop=true
  while true do
   if not M.launch(opts,monitorName,scale) then sleep(10) end
  end
 end
 while true do
  term.setBackgroundColor(colors.black); term.clear(); term.setCursorPos(1,1)
  local mon=M.findMonitor(monitorName,scale or .5)
  if mon then
   mon.setBackgroundColor(colors.black); mon.clear()
   pcall(M.title,mon,'PINE TUBE',colors.lightGray,true)
  end
  term.setTextColor(colors.yellow); print('PINE TUBE THEATER'); term.setTextColor(colors.white)
  print('')
  local server=opts.server or M.server()
  local list=M.library(server)
  local function play(q)
   local o={}
   for k,v in pairs(opts) do o[k]=v end
   o.query=q
   if not M.launch(o,monitorName,scale) then print('Press Enter to go on.'); read() end
  end
  if list then
   -- Approved videos only: pick one by number, or ask the owner for a new one.
   print('What should we watch?')
   local th=19
   if term.getSize then local _,h=term.getSize(); th=h or th end
   local rows=math.max(1,th-8)
   if #list==0 then term.setTextColor(colors.lightGray); print('Nothing approved yet.') end
   for i=1,math.min(#list,rows) do
    term.setTextColor(colors.white); write(('%2d '):format(i))
    term.setTextColor(colors.lightGray); print(list[i].title)
   end
   term.setTextColor(colors.yellow)
   print('Type a number to watch.')
   print('Or paste a YouTube link to ask for it.')
   term.setTextColor(colors.white)
   write('> ')
   local q=(read() or ''):gsub('^%s+',''):gsub('%s+$','')
   local n=tonumber(q)
   if n and list[n] then play(list[n].url)
   elseif q~='' then
    local status,title=M.request(server,q)
    if status=='approved' then play(q)
    elseif status=='requested' then
     term.setTextColor(colors.lime); print('Asked for: '..title)
     term.setTextColor(colors.white); print('It shows up here once it is approved.')
     print('Press Enter to go on.'); read()
    else
     term.setTextColor(colors.orange); print(title)
     term.setTextColor(colors.white); print('Press Enter to go on.'); read()
    end
   end
  else
   -- A converter with no approval list plays anything.
   print('What should we watch?')
   term.setTextColor(colors.lightGray); print('A YouTube link or search words, then Enter.'); print('Ctrl+T leaves.'); term.setTextColor(colors.white)
   write('> ')
   local q=(read() or ''):gsub('^%s+',''):gsub('%s+$','')
   if q~='' then play(q) end
  end
 end
end

local function main(args)
 local opts={}
 local words={}
 local monitorName,scale
 local i=1
 while i<=#args do
  local a=args[i]
  if a=='--server' then i=i+1; opts.server=args[i]
  elseif a=='--view' then i=i+1; local _,n=views.find(args[i] or ''); opts.view=n
  elseif a=='--res' then i=i+1; local w,h=(args[i] or ''):match('^(%d+)x(%d+)$'); opts.w,opts.h=tonumber(w),tonumber(h)
  elseif a=='--fps' then i=i+1; opts.fps=tonumber(args[i])
  elseif a=='--every' then i=i+1; opts.every=tonumber(args[i])
  elseif a=='--loop' then opts.loop=true
  elseif a=='--quiet' then opts.quiet=true
  elseif a=='--monitor' then i=i+1; monitorName=args[i]
  elseif a=='--chunky' then scale=1
  else words[#words+1]=a end
  i=i+1
 end
 if words[1]=='server' then
  if not words[2] then print('Converter: '..M.server()); return end
  if words[2]=='default' then
   settings.unset('pinetube.server'); settings.save()
   print('Pine Tube will use the house Pi: '..M.DEFAULT); return
  end
  local a=words[2]
  if not a:find('://',1,true) then a='http://'..a end
  a=a:gsub('/+$','')
  settings.set('pinetube.server',a); settings.save()
  print('Pine Tube will use the converter at '..a); return
 end
 if words[1]=='views' or words[1]=='list' or #words==0 then
  for n,v in ipairs(views.list) do print(n..'. '..v.id..'  '..v.name) end
  print('Usage: tube <YouTube link or search words> [--view NAME] [--loop]')
  print('Converter: '..M.server())
  return
 end
 if words[1]=='autoplay' then
  if not words[2] then print('Autoplay: '..tostring(settings.get('pinetube.autoplay') or 'off')); return end
  if words[2]=='off' then settings.unset('pinetube.autoplay')
  else settings.set('pinetube.autoplay',table.concat(words,' ',2)) end
  settings.save()
  print(words[2]=='off' and 'Theater mode asks what to watch again.' or 'Theater mode now loops that video. Reboot to start it.')
  return
 end
 if words[1]=='theater' then return M.theater(opts,monitorName,scale) end
 opts.query=table.concat(words,' ')
 M.launch(opts,monitorName,scale)
end

if ... ~= 'tube' and shell then main({...}) end
return M
