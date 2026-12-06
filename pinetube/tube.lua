-- Pine Tube: play a YouTube video on a monitor, redrawn as a 3D scene with Pine3D,
-- with the sound on every attached speaker. Like YouCube, but the picture lives in a
-- 3D set: a cinema, a drive-in, a landscape, a spinning TV.
--
-- Videos are .tube files made at home from the requests list (tools/make_tube.py) and
-- dragged onto the computer. Optional: a live converter (server/pinetube_server.py)
-- plays links straight away. See README.md.
--
--   tube list                              the videos on this computer
--   tube 3   or   tube Cat plays piano      play one by number or title
--   tube ask https://youtu.be/XXXXXXXXXXX  save a request for the owner
--   tube requests  (tube requests clear)   the saved requests
--   tube add FILE|LINK                     add a .tube file (drag-and-drop works too)
--   tube remove 3                          delete a video
--   tube server http://192.168.1.20:8460   use a live converter for links
--   tube --view landscape LINK             start on one view (theater, drivein,
--                                          landscape, cube, big, screen; or 1 to 6).
--                                          Default: screen, the plain full picture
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
-- the one before, 1 to 6 pick one, Q stop.
local views=require('views')
local M={}
M.prebuffer=2      -- seconds of picture to have before starting
M.ahead=6          -- seconds of picture to keep fetched ahead
M.nameTime=3       -- seconds a view's name shows when it changes
M.titleTime=5      -- seconds the video's title shows at the start
M.audioChunk=6000  -- DFPWM bytes per request: one second at 48 kHz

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
-- FULL SCREEN (a flat view): the frame drawn straight onto the monitor, no Pine3D.
local function flatView(t)
 local api={}
 local cache,rows
 function api:load(view)
  rows=nil
  if t.setPaletteColor then t.setPaletteColor(colors.black,0x000000) end
  t.setBackgroundColor(colors.black); t.clear()
 end
 function api:paint(fr)
  local w,h=t.getSize()
  rows,cache=views.cells(fr,api.w,api.h,w,h,colors,cache)
 end
 function api:draw()
  if not rows then return end
  for y,r in ipairs(rows) do t.setCursorPos(1,y); t.blit(r[1],r[2],r[3]) end
  rows=nil   -- drawn; the next frame paints anew
 end
 return api
end

function M.newView(t,pine)
 local flat=flatView(t)
 local api={}
 local w,h=t.getSize()
 local old=term.redirect(t)
 local frame=pine and pine.newFrame(1,1,w,h)
 term.redirect(old)
 if frame then frame:setBackgroundColor(colors.black); frame:setFoV(70) end
 local st,objects,models,current
 local function look(eye,target)
  local dx,dz=target[1]-eye[1],target[3]-eye[3]
  frame:setCamera({x=eye[1],y=eye[2],z=eye[3],rotX=-90,rotY=math.deg(math.atan2(dz,dx)),
   rotZ=math.deg(math.atan2(target[2]-eye[2],math.sqrt(dx*dx+dz*dz)))})
 end
 function api:load(view,vw,vh)
  current=view
  if view.flat then flat.w,flat.h=vw,vh; return flat:load(view) end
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
 function api:paint(fr) if current.flat then return flat:paint(fr) end views.paint(st,models,fr,colors) end
 function api:draw(time)
  if current.flat then return flat:draw() end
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

-- Sound made at a lower rate (24, 16 or 12 kHz) is stretched back to the 48 kHz a
-- speaker plays, smoothly from one sample to the next. Returns samples -> samples.
function M.stretcher(rate)
 local k=math.floor(48000/((rate or 0)>0 and rate or 48000)+.5)
 if k<=1 then return function(s) return s end end
 local prev=0
 return function(s)
  local out,n={},0
  for i=1,#s do
   local v=s[i]
   for j=1,k do n=n+1; out[n]=math.floor(prev+(v-prev)*j/k) end
   prev=v
  end
  return out
 end
end

---------------------------------------------------------------- video files
-- A .tube file, made at home by tools/make_tube.py from the requests list:
--   PINETUBE 1\n
--   W H FPS FRAMES AUDIO_BYTES [AUDIO_RATE]\n      (no AUDIO_RATE: 48000)
--   title\n
--   FRAMES frames back to back (same packing as the converter), then the DFPWM sound
M.dir='/pinetube/videos'                 -- where videos live
M.requestsFile='/pinetube/requests.txt'  -- links people asked for, one a line

-- Returns info, video bytes, sound bytes; or nil and why.
function M.parseTube(data)
 local tag,head,title,pos=data:match('^(PINETUBE 1)\n([^\n]*)\n([^\n]*)\n()')
 if not tag then return nil,'not a Pine Tube video' end
 local w,h,fps,n,ab,rate=head:match('^(%d+) (%d+) (%d+) (%d+) (%d+) ?(%d*)$')
 if not w then return nil,'not a Pine Tube video' end
 w,h,fps,n,ab=tonumber(w),tonumber(h),tonumber(fps),tonumber(n),tonumber(ab)
 rate=tonumber(rate) or 48000
 local fb=views.frameBytes(w,h)
 local video=data:sub(pos,pos+n*fb-1)
 if #video<n*fb then return nil,'the video file is cut short' end
 local sound=data:sub(pos+n*fb,pos+n*fb+ab-1)
 return {id='file',status='ready',title=title,w=w,h=h,fps=fps,frames=n,frame_bytes=fb,
  palette=#views.VIDEO,audio_bytes=#sound,audio_rate=rate,done=true},video,sound
end

function M.readTube(path)
 local f=fs.open(path,'rb')
 if not f then error('Cannot open '..path,0) end
 local data=f.readAll() or ''; f.close()
 local info,video,sound=M.parseTube(data)
 if not info then error(path..': '..video,0) end
 return info,video,sound
end

-- Just the title, without reading the whole file.
function M.tubeTitle(path)
 local f=fs.open(path,'rb')
 if not f then return nil end
 local head=f.read(400) or ''; f.close()
 if type(head)=='number' then return nil end
 return head:match('^PINETUBE 1\n[^\n]*\n([^\n]*)\n')
end

-- .tube files dragged onto the computer land in its current folder: move them in.
function M.collect()
 local seen={}
 for _,d in ipairs({'/','/pinetube',shell and shell.dir and ('/'..shell.dir()) or '/'}) do
  if not seen[d] and fs.isDir(d) then
   seen[d]=true
   for _,n in ipairs(fs.list(d)) do
    local p=fs.combine(d,n)
    if n:match('%.tube$') and not fs.isDir(p) then
     fs.makeDir(M.dir)
     local to=fs.combine(M.dir,n)
     if fs.exists(to) then fs.delete(to) end
     fs.move(p,to)
    end
   end
  end
 end
end

-- The videos on this computer, A to Z: {path=,title=}.
function M.videos()
 M.collect()
 local list={}
 if fs.isDir(M.dir) then
  for _,n in ipairs(fs.list(M.dir)) do
   if n:match('%.tube$') then
    local p=fs.combine(M.dir,n)
    list[#list+1]={path=p,title=M.tubeTitle(p) or n:gsub('%.tube$','')}
   end
  end
 end
 table.sort(list,function(a,b) return a.title:lower()<b.title:lower() end)
 return list
end

-- A video by number, file name or title (any case). Returns its path or nil.
function M.findVideo(q)
 local list=M.videos()
 q=q:lower()
 local n=tonumber(q)
 if n and list[n] then return list[n].path end
 for _,v in ipairs(list) do
  if v.title:lower()==q or fs.getName(v.path):lower()==q or fs.getName(v.path):lower()==q..'.tube' then return v.path end
 end
end

function M.requests()
 local list={}
 local f=fs.exists(M.requestsFile) and fs.open(M.requestsFile,'r')
 if f then
  for line in (f.readAll() or ''):gmatch('[^\n]+') do list[#list+1]=line end
  f.close()
 end
 return list
end

-- Save a request. Returns true, or false if it was already asked for.
function M.addRequest(q)
 q=q:gsub('[\r\n]',' ')
 for _,r in ipairs(M.requests()) do if r==q then return false end end
 local f=fs.open(M.requestsFile,'a')
 f.write(q..'\n'); f.close()
 return true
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
 local viewIndex=opts.view or select(2,views.find('screen'))
 local every=opts.every or 0
 local speakers=opts.quiet and {} or (opts.speakers or {})
 local view=M.newView(t,opts.pine)

 local ok,err=pcall(function()
  -- 1. Ask the converter to start, and wait for a couple of seconds of picture.
  local info=opts.info
  local video,sound           -- a video file (opts.file): all of it, already here
  if opts.file then info,video,sound=M.readTube(opts.file) end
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
  local stretch=M.stretcher(info.audio_rate)
  local pending={}            -- url -> 'frames' | 'audio' | 'info'
  local got                   -- handles a body that arrived (set below)
  local function request(kind,url)
   if video then
    -- From the file: cut out what was asked for, no network.
    local from=tonumber(url:match('from=(%d+)')) or 0
    if kind=='frames' then
     local n=tonumber(url:match('count=(%d+)')) or 1
     return got(kind,video:sub(from*fb+1,(from+n)*fb))
    elseif kind=='audio' then
     return got(kind,(sound or ''):sub(from+1,from+M.audioChunk*4))
    end
    return
   end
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
  got=function(kind,body)
   if kind=='frames' then
    local n=math.floor(#body/fb)
    for i=0,n-1 do frames[nextFrame+i]=body:sub(i*fb+1,(i+1)*fb) end
    nextFrame=nextFrame+n
    if nextFrame>known then known=nextFrame end
   elseif kind=='audio' then
    if #body>0 then
     audioPos=audioPos+#body
     if decoder then
      -- Whole seconds at most: a speaker takes 128K samples a call.
      local s=stretch(decoder(body))
      for i=1,#s,48000 do
       local part={}
       for j=i,math.min(#s,i+47999) do part[j-i+1]=s[j] end
       audio[#audio+1]=part
      end
      feed()
     end
    elseif done then audioDone=true end
   else
    local i=decodeJSON(body) or {}
    known=i.frames or known; done=i.done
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
    if shown>=0 and loaded.flat then
     view:draw(now-start)   -- just the picture: no title or view name on top
    elseif shown>=0 then
     view:draw(now-start)
     if now-start<M.titleTime and info.title then M.title(t,info.title,colors.lightGray,true) end
     if now-shownAt<M.nameTime then M.title(t,loaded.name,colors.lightGray) end
    end
    timer=os.startTimer(.05)
   elseif e=='http_success' and pending[a] then
    local kind=pending[a]; pending[a]=nil
    local body=b.readAll() or ''; b.close()
    got(kind,body)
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
 if not opts.file then
  opts.server=opts.server or settings.get('pinetube.server')
  if not opts.server then printError('No video called that here, and no converter set.'); print('  tube ask LINK   asks for it'); return false end
 end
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

-- Theater mode: a computer that only shows videos. Lists the videos on it: a number
-- plays one. Anything else typed is saved as a request (or, with a converter set,
-- played live). Ctrl+T leaves. With pinetube.autoplay set, loops that video.
function M.theater(opts,monitorName,scale)
 local function play(q,extra)
  local o={}
  for k,v in pairs(opts) do o[k]=v end
  for k,v in pairs(extra or {}) do o[k]=v end
  local file=not o.query and ((q:match('%.tube$') and fs.exists(q)) and q or M.findVideo(q))
  if file then o.file=file else o.query=q end
  return M.launch(o,monitorName,scale)
 end
 local auto=settings.get('pinetube.autoplay')
 if auto and auto~='' then
  while true do
   if not play(auto,{loop=true}) then sleep(10) end
  end
 end
 while true do
  term.setBackgroundColor(colors.black); term.clear(); term.setCursorPos(1,1)
  local mon=M.findMonitor(monitorName,scale or .5)
  if mon then
   mon.setBackgroundColor(colors.black); mon.clear()
   pcall(M.title,mon,'PINE TUBE',colors.lightGray,true)
  end
  local list=M.videos()
  term.setTextColor(colors.yellow); print('PINE TUBE THEATER'); term.setTextColor(colors.white)
  print('What should we watch?')
  local th=19
  if term.getSize then local _,h=term.getSize(); th=h or th end
  if #list==0 then term.setTextColor(colors.lightGray); print('No videos yet.') end
  for i=1,math.min(#list,math.max(1,th-8)) do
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
  if n and list[n] then
   if not play(list[n].path) then print('Press Enter to go on.'); read() end
  elseif n then
   term.setTextColor(colors.orange); print('No video number '..q..'.'); term.setTextColor(colors.white)
   print('Press Enter to go on.'); read()
  elseif q~='' then
   if settings.get('pinetube.server') then
    if not play(q,{query=q}) then print('Press Enter to go on.'); read() end
   else
    local new=M.addRequest(q)
    term.setTextColor(colors.lime)
    print(new and 'Saved your request.' or 'Already asked for.')
    term.setTextColor(colors.white)
    print('New videos show up here now and then.')
    print('Press Enter to go on.'); read()
   end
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
  if not words[2] then print('Converter: '..tostring(settings.get('pinetube.server'))); return end
  settings.set('pinetube.server',words[2]); settings.save()
  print('Pine Tube will use the converter at '..words[2]); return
 end
 if words[1]=='views' or #words==0 then
  for n,v in ipairs(views.list) do print(n..'. '..v.id..'  '..v.name) end
  print('Usage: tube <number or title> [--view NAME] [--loop]')
  print('tube list, tube ask LINK, tube requests, tube add FILE')
  return
 end
 if words[1]=='list' or words[1]=='videos' then
  local list=M.videos()
  if #list==0 then print('No videos yet. Drag a .tube file onto this computer.') end
  for n,v in ipairs(list) do print(n..'. '..v.title) end
  return
 end
 if words[1]=='ask' then
  if not words[2] then print('tube ask <YouTube link>'); return end
  print(M.addRequest(table.concat(words,' ',2)) and 'Saved your request.' or 'Already asked for.')
  return
 end
 if words[1]=='requests' then
  if words[2]=='clear' then
   if fs.exists(M.requestsFile) then fs.delete(M.requestsFile) end
   print('Requests cleared.'); return
  end
  local list=M.requests()
  if #list==0 then print('No requests.') end
  for _,r in ipairs(list) do print(r) end
  if #list>0 then print('File: '..M.requestsFile); print('To copy it off: pastebin put '..M.requestsFile) end
  return
 end
 if words[1]=='add' then
  local src=words[2]
  if not src then print('tube add <file or link to a .tube file>'); return end
  local data
  if src:match('^https?://') then
   local r,err=http.get(src,nil,true)
   if not r then printError('Could not download it: '..tostring(err)); return end
   data=r.readAll(); r.close()
  else
   local f=fs.open(shell.resolve(src),'rb')
   if not f then printError('No file '..src); return end
   data=f.readAll(); f.close()
  end
  local info,why=M.parseTube(data or '')
  if not info then printError(why); return end
  local name=(src:match('([^/]+)$') or 'video'):gsub('%?.*$',''):gsub('%.tube$','')..'.tube'
  fs.makeDir(M.dir)
  local f=fs.open(fs.combine(M.dir,name),'wb'); f.write(data); f.close()
  if not src:match('^https?://') and shell.resolve(src)~=fs.combine(M.dir,name) then fs.delete(shell.resolve(src)) end
  print(('Added: %s (%d seconds)'):format(info.title,math.floor(info.frames/info.fps)))
  return
 end
 if words[1]=='remove' then
  local path=words[2] and M.findVideo(table.concat(words,' ',2))
  if not path then print('tube remove <number or title>'); return end
  fs.delete(path); print('Removed.'); return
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
 local q=table.concat(words,' ')
 opts.file=M.findVideo(q)
 if not opts.file then opts.query=q end
 M.launch(opts,monitorName,scale)
end

if ... ~= 'tube' and shell then main({...}) end
return M
