-- Pine Tube checks, run with plain Lua from the pinetube folder:
--   python3 tests/make_fixture.py FIXTURE        (converts three made-up clips)
--   lua5.4 tests/run.lua FIXTURE [SHOTS_DIR]
-- With SHOTS_DIR it also writes screen dumps; turn them into pictures with
--   python3 ../cc-arcade/tools/screens/png.py SHOTS_DIR
-- Uses a pretend monitor and a pretend converter that serves the FIXTURE files, so
-- nothing here needs Minecraft or a network. Frame rate in Minecraft is not checked.
package.path='./?.lua;../storage-vault/?.lua;'..package.path
local fixture=assert(arg[1],'usage: lua5.4 tests/run.lua FIXTURE [SHOTS_DIR]')
local out=arg[2]
local count=0
local function check(v,msg) count=count+1; assert(v,msg) end
local function eq(a,b,msg) check(a==b,(msg or '')..': expected '..tostring(b)..', got '..tostring(a)) end
colors={}
for i,name in ipairs({'white','orange','magenta','lightBlue','yellow','lime','pink','gray','lightGray','cyan','purple','blue','brown','green','red','black'}) do colors[name]=math.tointeger(2^(i-1)) end
keys=setmetatable({},{__index=function(t,k) rawset(t,k,k); return k end})
local screen=dofile('../cc-arcade/tools/screens/screen.lua')
local views=require('views')
local tube=require('tube')

local function read(path) local f=assert(io.open(path,'rb')); local s=f:read('a'); f:close(); return s end

-- Views: unique ids, find by name and number, 13 picture colours + 3 for the set.
eq(#views.VIDEO,13,'Thirteen picture colours')
local used={}
for _,n in ipairs(views.VIDEO) do check(colors[n] and not used[n],'Picture colour '..n); used[n]=true end
for _,n in ipairs(views.HOUSE) do check(not used[n],'House colour is not a picture colour: '..n) end
check(not used.black,'Black stays black')
for i,v in ipairs(views.list) do
 eq(select(2,views.find(v.id)),i,'Find view '..v.id); eq(select(2,views.find(tostring(i))),i,'Find view by number')
 for n in pairs(v.house) do check(n=='gray' or n=='lightGray','House colours only use gray and lightGray: '..v.id) end
end

-- Decoding a frame: palette then two pixels per byte.
do
 local s=string.char(0,0,0, 255,0,0)..string.rep('\0',33)..string.char(0x01,0x10,0x11)
 local f=views.decode(s,3,2)
 eq(f.pal[1],0,'Colour 0'); eq(f.pal[2],0xFF0000,'Colour 1')
 eq(table.concat(f.px,','),'0,1,1,0,1,1','Pixels unpacked high half first')
 eq(views.frameBytes(32,18),39+288,'Frame size 32x18')
end

-- URL encoding keeps searches safe.
eq(tube.urlencode('never gonna & co'),'never%20gonna%20%26%20co','URL encoding')
eq(tube.json('{"id": "ab12", "status": "ready", "title": "Hi, there", "w": 32, "done": true, "error": null}').title,'Hi, there','JSON title with comma')

-- Each view builds; the picture grid has two triangles per square; painting a frame
-- sets every square's colour to one of the 13 picture colours.
local clip=read(fixture..'/mandel/video.bin')
local fb=views.frameBytes(32,18)
local frame=views.decode(clip:sub(1,fb),32,18)
for _,v in ipairs(views.list) do if not v.flat then
 local st=v.build(colors,32,18)
 check(#st.screens>0,v.id..' has a picture')
 local models={}
 local tris=0
 for _,o in ipairs(st.objects) do tris=tris+#o.model end
 check(tris<2400,v.id..' stays under 2400 triangles ('..tris..')')
 for k,g in ipairs(st.screens) do
  -- Pine3D's own copy: an array per triangle with the colour in field 11.
  local m={}
  for i,p in ipairs(g.model) do m[i]={p.x1,p.y1,p.z1,p.x2,p.y2,p.z2,p.x3,p.y3,p.z3,p.forceRender,p.c,p.outlineColor} end
  models[k]=m
  eq(#g.model-g.first+1>=g.cols*g.rows*2,true,v.id..' grid triangles')
 end
 views.paint(st,models,frame,colors)
 for k,g in ipairs(st.screens) do
  for i=g.first,g.first+g.cols*g.rows*2-1 do
   local c=models[k][i][11]
   local ok=false
   for _,n in ipairs(views.VIDEO) do if colors[n]==c then ok=true end end
   check(ok,v.id..' square has a picture colour')
  end
  if g.height then
   local hi=0
   for i=g.first,g.first+g.cols*g.rows*2-1 do hi=math.max(hi,models[k][i][2],models[k][i][5],models[k][i][8]) end
   check(hi>1,'Landscape has hills ('..hi..')')
  end
 end
 for _,time in ipairs({0,1.5,37,600}) do
  local eye,target=v.step(st,time,1.35)
  for k=1,3 do check(eye[k]==eye[k],v.id..' camera is a number') end
  check(eye[1]~=target[1] or eye[3]~=target[3],v.id..' camera looks somewhere')
 end
end end

-- Play a clip on a pretend monitor, with a pretend converter and speaker.
local function play(name,w,h,shots,opts)
 local dir=fixture..'/'..name
 local video,sound=read(dir..'/video.bin'),read(dir..'/audio.dfpwm')
 local info=tube.json(read(dir..'/info.json'))
 local mon=screen.new(w,h)
 local now=0
 local events={}
 local requests={frames=0,audio=0}
 term={current=function() return mon end,redirect=function(x) local o=term._c or mon; term._c=x; return o end,getSize=function() return mon.getSize() end}
 window={create=function(parent,x,y,ww,hh) return screen.window(parent,x,y,ww,hh) end}
 os.startTimer=function() return 1 end
 os.pullEvent=function() return coroutine.yield() end
 http={request=function(req)
  local url=req.url
  local kind=url:match('/(%a+)%?')
  local from=tonumber(url:match('from=(%d+)'))
  local body
  if kind=='frames' then
   local n=tonumber(url:match('count=(%d+)'))
   body=video:sub(from*info.frame_bytes+1,(from+n)*info.frame_bytes)
  elseif kind=='audio' then body=sound:sub(from+1,from+tonumber(url:match('len=(%d+)')))
  else body=read(dir..'/info.json') end
  requests[kind]=(requests[kind] or 0)+1
  events[#events+1]={'http_success',url,{readAll=function() return body end,close=function() end}}
 end}
 local played=0
 local speaker={playAudio=function(s) played=played+#s; return true end,stop=function() end}
 package.loaded['cc.audio.dfpwm']={make_decoder=function() return function(b) local t={} for i=1,#b*8 do t[i]=0 end return t end end}
 package.loaded['vendor.Pine3D']=nil; package.loaded['vendor.betterblittle']=nil
 local pine=require('vendor.Pine3D')
 local before=mon.dump():match('"palette":{.-}')
 local o={target=mon,pine=pine,clock=function() return now end,info=info,server='http://test:8460',speakers={speaker}}
 for k,v in pairs(opts or {}) do o[k]=v end
 local co=coroutine.create(function() return tube.play(o) end)
 local function send(...)
  local ok,err=coroutine.resume(co,...); assert(ok,err)
  while #events>0 and coroutine.status(co)~='dead' do
   local e=table.remove(events,1)
   ok,err=coroutine.resume(co,table.unpack(e)); assert(ok,err)
  end
 end
 send()
 for _,st in ipairs(shots) do
  if st.event then send(table.unpack(st.event)) end
  while now<st.at and coroutine.status(co)~='dead' do now=now+.1; send('timer',1) end
  if st.check then st.check(mon) end
  if out and st.name then
   local file=assert(io.open(('%s/tube-%s-%s.json'):format(out,name,st.name),'w')); file:write(mon.dump()); file:close()
  end
 end
 if coroutine.status(co)~='dead' then send('key',keys.q) end
 eq(coroutine.status(co),'dead','Q stops '..name)
 eq(mon.dump():match('"palette":{.-}'),before,'Palette put back after '..name)
 return requests,played
end

local function lit(mon,w,h)
 local n=0
 for y=1,h do for x=1,w do if mon.bg(x,y)~='f' or mon.char(x,y)~=' ' then n=n+1 end end end
 return n
end
local W,H=164,81
-- One clip through every view (tap to change), with pictures of each.
local shots={}
for i,v in ipairs(views.list) do
 local at=(i-1)*1.1
 shots[#shots+1]={at=at+.05,event=i>1 and {'monitor_touch','right',1,1} or nil}
 shots[#shots+1]={at=at+1,name=v.id,check=function(m) check(lit(m,W,H)>W*H/8,v.id..' draws a picture') end}
end
local req,played=play('mandel',W,H,shots,{view=1})
check(req.frames>=2,'Frames come in several requests ('..req.frames..')')
check(req.audio>=2 and played>0,'Sound is fetched and played')
-- The same view on other clips, and the title showing at the start.
play('sunset',W,H,{{at=.6,name='title'},{at=6.5,name='theater'}},{view=1})
play('sunset',W,H,{{at=6.5,name='landscape'}},{view=3})
play('bars',W,H,{{at=6.5,name='drivein'}},{view=2})
play('bars',W,H,{{at=6.5,name='big'}},{view=5})
play('sunset',W,H,{{at=6.9,name='cube'}},{view=4})
-- FULL SCREEN is where a video starts: the picture straight on the monitor, the right
-- shape (black bars above and below on this wide monitor), no title over it.
do
 local fullCheck=function(m)
  local top,mid=0,0
  for x=1,W do if m.bg(x,1)~='f' or m.char(x,1)~=' ' then top=top+1 end end
  for x=1,W do if m.bg(x,41)~='f' or m.char(x,41)~=' ' then mid=mid+1 end end
  check(top==0,'Full screen: black bar at the top ('..top..' lit)')
  check(mid>W*3/4,'Full screen: the picture fills the width ('..mid..' of '..W..')')
 end
 play('sunset',W,H,{{at=.6,name='screen-start',check=fullCheck},{at=6.5,name='screen',check=fullCheck}},{})
 -- Every block shows the frame's own colours: compare with the decoded frame.
 local clip=read(fixture..'/bars/video.bin')
 local fb=views.frameBytes(32,18)
 local fr=views.decode(clip:sub(1,fb),32,18)
 local rows=views.cells(fr,32,18,64,18*2/3*2,colors)
 eq(#rows,24,'Full screen rows')
 eq(#rows[1][1],64,'Full screen row width')
 local hex='0123456789abcdef'
 local ok=true
 for y=0,17 do for x=0,31 do
  -- 64x24 cells are 128x72 block-pixels: each video pixel is 4x4 blocks, so the
  -- cell under its middle is one colour, that pixel's.
  local cx,cy=x*2+1,math.floor((y*4+1)/3)+1
  local want=colors[views.VIDEO[fr.px[y*32+x+1]+1]]
  local k=0 while want>1 do want=want/2 k=k+1 end
  local got=rows[cy][3]:sub(cx+1,cx+1)
  if rows[cy][1]:sub(cx+1,cx+1)==' ' and got~=hex:sub(k+1,k+1) then ok=false end
 end end
 check(ok,'Full screen: each pixel keeps its colour')
end
-- The end: stops on its own, or loops with opts.loop.
play('bars',W,H,{{at=11}},{})
play('bars',57,24,{{at=12,name='small-loop',check=function(m) check(lit(m,57,24)>50,'Still playing after the end with loop') end}},{loop=true,view=5})

-- Video files (.tube): made at home by tools/make_tube.py, played with no network.
local function tubeOf(name,title,withSound)
 local dir=fixture..'/'..name
 local video,sound=read(dir..'/video.bin'),read(dir..'/audio.dfpwm')
 local info=tube.json(read(dir..'/info.json'))
 if not withSound then sound='' end
 return ('PINETUBE 1\n%d %d %d %d %d\n%s\n'):format(info.w,info.h,info.fps,info.frames,#sound,title)..video..sound,info
end
-- A pretend disk: fs with files in a table.
local disk={}
fs={
 exists=function(p) p=('/'..p):gsub('//+','/'); if disk[p] then return true end for k in pairs(disk) do if k:sub(1,#p+1)==p..'/' then return true end end return p=='/' end,
 isDir=function(p) p=('/'..p):gsub('//+','/'); if p=='/' then return true end for k in pairs(disk) do if k:sub(1,#p+1)==p..'/' then return true end end return false end,
 list=function(p) p=('/'..p..'/'):gsub('//+','/'); local seen,out={},{} for k in pairs(disk) do if k:sub(1,#p)==p then local n=k:sub(#p+1):match('^[^/]+') if n and not seen[n] then seen[n]=true out[#out+1]=n end end end table.sort(out) return out end,
 combine=function(a,b) return (('/'..a..'/'..b):gsub('//+','/')) end,
 getName=function(p) return p:match('[^/]+$') or '' end,
 makeDir=function() end,
 delete=function(p) p=('/'..p):gsub('//+','/'); disk[p]=nil end,
 move=function(a,b) a=('/'..a):gsub('//+','/'); b=('/'..b):gsub('//+','/'); disk[b]=disk[a]; disk[a]=nil end,
 open=function(p,mode)
  p=('/'..p):gsub('//+','/')
  if mode:sub(1,1)=='r' then
   local d=disk[p]; if not d then return nil end
   local pos=1
   return {readAll=function() return d end,read=function(n) local s=d:sub(pos,pos+n-1); pos=pos+n; return s end,close=function() end}
  end
  if mode:sub(1,1)=='w' then disk[p]='' end
  return {write=function(s) disk[p]=(disk[p] or '')..s end,close=function() end}
 end,
}

do
 local data,info=tubeOf('mandel','Mandel zoom',true)
 local i,v,snd=tube.parseTube(data)
 eq(i.title,'Mandel zoom','A .tube file has its title')
 eq(i.frames,info.frames,'... all its frames'); eq(#v,info.frames*info.frame_bytes,'... the picture bytes')
 check(#snd>0 and i.audio_bytes==#snd,'... and its sound')
 check(not tube.parseTube('hello'),'Other files are refused')
 check(not tube.parseTube(data:sub(1,500)),'A file cut short is refused')
 disk['/pinetube/videos/mandel.tube']=data
 local req,played=play('mandel',W,H,{{at=4,name='file',check=function(m) check(lit(m,W,H)>W*H/8,'A video file draws a picture') end}},{file='/pinetube/videos/mandel.tube',info=false})
 eq(req.frames+req.audio,0,'A video file needs no network')
 check(played>0,'A video file plays its sound')
 local quietData=tubeOf('bars','Bars, no sound',false)
 disk['/pinetube/videos/bars.tube']=quietData
 local _,played2=play('bars',W,H,{{at=11}},{file='/pinetube/videos/bars.tube',info=false})
 eq(played2,0,'A video file without sound plays silent')
 check(tube.findVideo('2')=='/pinetube/videos/mandel.tube','Videos go A to Z: 2 is Mandel zoom')
 check(tube.findVideo('MANDEL ZOOM')=='/pinetube/videos/mandel.tube','Find a video by title')
 check(tube.findVideo('bars')=='/pinetube/videos/bars.tube','Find a video by file name')
end

-- Theater mode (what the installer's THEATER role starts): lists the videos, a number
-- plays one, anything else is saved as a request. With autoplay set it loops one.
do
 local store={}
 local saved={settings=_G.settings,term=_G.term,read=_G.read,write=_G.write,print=_G.print,peripheral=_G.peripheral,sleep=_G.sleep}
 settings={get=function(k) return store[k] end,set=function(k,v) store[k]=v end,unset=function(k) store[k]=nil end,save=function() end}
 term={setBackgroundColor=function() end,setTextColor=function() end,clear=function() end,setCursorPos=function() end}
 local lines={}
 write=function() end; print=function(s) lines[#lines+1]=tostring(s) end
 peripheral={getNames=function() return {} end}
 sleep=function() end
 -- A video dropped onto the computer lands in its root folder.
 disk['/sunset.tube']=tubeOf('sunset','A sunset',false)
 local answers={'1','https://youtu.be/cat','','https://youtu.be/cat','','3','99',''}
 _G.read=function()
  local a=table.remove(answers,1)
  if a==nil then error('Terminated',0) end
  return a
 end
 local launched={}
 local realLaunch=tube.launch
 tube.launch=function(o) launched[#launched+1]=o.file or o.query; return true end
 local ok,err=pcall(tube.theater,{},nil,nil)
 eq(err,'Terminated','Theater mode runs until Ctrl+T')
 check(disk['/sunset.tube']==nil and disk['/pinetube/videos/sunset.tube'],'A dropped video moves into the videos folder')
 local said=table.concat(lines,'|')
 check(said:find('A sunset',1,true) and said:find('Mandel zoom',1,true),'Lists the videos: '..said)
 eq(launched[1],'/pinetube/videos/sunset.tube','1 plays the first video (A sunset)')
 eq(launched[2],'/pinetube/videos/mandel.tube','3 plays the third (Mandel zoom)')
 eq(#launched,2,'A link or an unknown number plays nothing')
 eq(disk['/pinetube/requests.txt'],'https://youtu.be/cat\n','A link is saved once as a request')
 check(said:find('Saved your request',1,true) and said:find('Already asked for',1,true),'Says it saved it, then that it was already asked')
 eq(#tube.requests(),1,'One request in the list')
 -- With a live converter set, a link plays straight away.
 store['pinetube.server']='http://10.0.0.5:8460'
 launched={}; answers={'https://youtu.be/dog'}
 pcall(tube.theater,{},nil,nil)
 eq(launched[1],'https://youtu.be/dog','With a converter, a link plays live')
 store['pinetube.server']=nil
 -- Autoplay: a title on this computer loops from the file.
 store['pinetube.autoplay']='a sunset'
 local loops=0
 tube.launch=function(o)
  loops=loops+1
  eq(o.file,'/pinetube/videos/sunset.tube','Autoplay plays the saved video'); check(o.loop,'Autoplay loops')
  if loops==2 then error('Terminated',0) end
  return true
 end
 eq(select(2,pcall(tube.theater,{},nil,nil)),'Terminated','Autoplay runs until Ctrl+T')
 tube.launch=realLaunch
 for k,v in pairs(saved) do _G[k]=v end
end
print(('Pine Tube: %d checks passed'):format(count))
