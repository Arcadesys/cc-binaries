-- The casino host's voice (casino/voice.lua) and the race announcer (derby/announcer.lua).
-- Execute with: python3 cc-arcade/tools/test_contracts.py --suite tests/casino_voice.lua
-- Fake speakers, HTTP and DFPWM decoder; no network or Minecraft needed.
local count=0
local function check(v,msg) count=count+1; assert(v,msg) end
local function eq(a,b,msg) check(a==b,(msg or '')..': expected '..tostring(b)..', got '..tostring(a)) end
package.path='./?.lua;'..package.path

-- A tiny in-memory disk.
local files={}
fs={combine=function(a,b) return (a..'/'..b):gsub('//+','/') end,
 getDir=function(p) return p:match('^(.*)/[^/]*$') or '' end,
 exists=function(p) return files[p]~=nil end, makeDir=function() end,
 getFreeSpace=function() return 10^6 end,
 open=function(p,mode)
  if mode:sub(1,1)=='r' then local d=files[p]; if not d then return nil end
   return {readAll=function() return d end,close=function() end} end
  local buf={}; return {write=function(x) buf[#buf+1]=x end,close=function() files[p]=table.concat(buf) end}
 end}

local voice=require('casino.voice')
local function rig(opts)
 opts=opts or {}
 local now=0
 local r={requests={},played={},stops=0,full=false}
 r.http={request=function(t) r.requests[#r.requests+1]=t.url end}
 r.speaker={playAudio=function(buf,vol) if r.full then return false end; r.played[#r.played+1]=#buf; return true end,
  stop=function() r.stops=r.stops+1 end}
 r.dfpwm={make_decoder=function() return function(s) local t={}; for i=1,#s*8 do t[i]=0 end; return t end end}
 r.host=voice.new({speakers={r.speaker},http=r.http,dfpwm=r.dfpwm,on=true,dir='/v',base='http://x/',clock=function() return now end,
  takes=opts.takes or {},random=opts.random})
 function r.advance(ms) now=now+ms end
 function r.deliver(url,data) return r.host:event('http_success',url,{readAll=function() return data end,close=function() end}) end
 return r
end

-- Off with no speaker, and saying anything is harmless.
local quiet=voice.new({speakers={},http={request=function() error('no fetch without a speaker') end}})
check(not quiet.on,'No speaker: host stays off')
check(quiet:say('race/go')==false,'Off host says nothing'); quiet:tick(); quiet:event('speaker_audio_empty')

-- First use fetches the clip, plays it when it arrives, and caches it on disk.
local r=rig()
check(r.host:say('race/go'),'Line queued')
eq(#r.requests,1,'One download'); eq(r.requests[1],'http://x/race/go.dfpwm','Clip URL')
r.host:say('race/go'); eq(#r.requests,1,'No duplicate download while one is on its way')
eq(#r.played,0,'Nothing plays before the clip arrives')
check(r.deliver('http://x/race/go.dfpwm',string.rep('a',15000)),'Download handled')
eq(#r.played,3,'15000 bytes play as three 1-second chunks')
eq(r.played[1],48000,'A chunk is one second at 48 kHz')
check(files['/v/race/go.dfpwm'],'Clip cached on disk')
check(not r.host:event('http_success','http://elsewhere/',{}),'Other downloads are left alone')

-- Next program run: the cached clip plays with no download.
local r2=rig(); r2.host:say('race/go')
eq(#r2.requests,0,'Cached clip needs no download'); check(#r2.played>0,'Cached clip plays at once')

-- A full speaker never blocks: the rest waits for speaker_audio_empty.
files={}
r=rig(); r.full=true
r.host:say('host/win'); r.deliver('http://x/host/win.dfpwm',string.rep('b',12000))
eq(#r.played,0,'Full speaker: nothing accepted yet'); check(r.host:busy(),'Still talking')
r.full=false; r.host:event('speaker_audio_empty','speaker')
eq(#r.played,2,'Speaker empty: the line carries on'); check(not r.host:busy(),'Done')

-- A missing clip is skipped, and a slow one is dropped instead of playing late.
r=rig(); r.host:say('nope'); r.host:event('http_failure','http://x/nope.dfpwm')
check(not r.host:busy(),'Missing clip skipped'); check(r.host:say('nope')==false,'Known-missing clip refused')
r=rig(); r.host:say('slow'); r.advance(voice.WAIT+1); r.host:tick()
check(not r.host:busy(),'A line that waited too long is dropped')

-- A big moment cuts in; old chatter is dropped rather than piling up.
r=rig(); r.full=true
for _,n in ipairs({'a','b','c','d','e'}) do r.host:say(n) end
check(#r.host.queue<=voice.QUEUE+1,'Queue stays short: '..#r.host.queue)
r.host:say('race/win1',{now=true}); eq(r.stops,1,'Cut-in stops the speaker'); eq(#r.host.queue,1,'Only the cut-in is left')

-- Settings can turn the host off on one computer.
settings={get=function(k) if k=='casino.voice' then return false end end}
check(not voice.new({speakers={{}},dfpwm=r.dfpwm,http=r.http}).on,'casino.voice=false turns the host off')
settings=nil

-- Several takes: a random one each time, never the same twice running, next one fetched early.
files={}
local rolls={1,1,3,2,2}
r=rig({takes={['host/win']=3},random=function(n) eq(n,3,'Rolls over all takes'); return table.remove(rolls,1) or 1 end})
r.host:preload({'host/win'})
eq(r.requests[1],'http://x/host/win.dfpwm','Preload fetches the first pick')
r.deliver(r.requests[1],string.rep('w',6000))
r.host:say('host/win'); eq(#r.played,1,'Preloaded take plays at once')
eq(r.requests[2],'http://x/host/win-2.dfpwm','Same roll again moves on: no repeat take')
r.deliver(r.requests[2],string.rep('w',6000))
r.host:say('host/win'); eq(#r.played,2,'Next take was ready')
eq(r.requests[3],'http://x/host/win-3.dfpwm','Third pick fetched early')
check(r.host.clips['host/win']==nil,'Finished takes are freed from memory')
check(files['/v/host/win-2.dfpwm'],'Each take is cached on disk')
-- A take that fails to download falls back to take 1.
files={}
r=rig({takes={['host/lose']=2},random=function() return 2 end})
r.host:say('host/lose'); r.host:event('http_failure','http://x/host/lose-2.dfpwm')
eq(r.requests[#r.requests],'http://x/host/lose.dfpwm','Missing take falls back to take 1')
r.deliver('http://x/host/lose.dfpwm',string.rep('l',6000)); r.host:say('host/lose')
check(#r.played>0,'Fallback take plays')
files={}

-- The announcer calls a whole demo race.
local sim=require('derby.sim')
local announcer=require('derby.announcer')
local totalLeads=0
for seed=1,40 do
 local said={}
 local fake={busyUntil=0,t=0}
 function fake:preload() end
 function fake:busy() return self.t<self.busyUntil end
 function fake:say(name,o) said[#said+1]=name; self.busyUntil=self.t+2000; return true end
 local a=announcer.new(fake)
 local race=sim.new(seed); local t=0
 local function hear(phase) fake.t=t; a:hear({phase=phase,positions=sim.positions(race),order=race.order},t) end
 for _=1,50 do t=t+100; hear('OPEN') end
 for _=1,30 do t=t+100; hear('LOCKED') end
 while #race.order<sim.count do sim.step(race); t=t+100; hear('RUNNING') end
 for _=1,20 do t=t+100; hear('RESULT') end
 eq(said[1],'race/open','Seed '..seed..' opens betting')
 eq(said[2],'race/closed','Closes betting'); eq(said[3],'race/go','Starts')
 local wins,leads=0,0
 for i,n in ipairs(said) do
  if n:match('^race/win') then wins=wins+1 end
  if n:match('^race/lead') then leads=leads+1; check(said[i-1]~=n,'Never calls the same leader twice in a row') end
  check(n:match('^race/%a+%d?$'),'Known line '..n)
  -- In the race, only lead changes: no final-lap or photo-finish calls.
  if i>3 and i<#said then check(n:match('^race/lead%d$'),'Only lead changes mid-race: '..n) end
 end
 totalLeads=totalLeads+leads
 eq(wins,1,'One winner call')
 eq(said[#said],'race/win'..race.order[1],'Calls the right winner last')
 check(leads<=12,'Lead calls stay spaced out: '..leads)
end
check(totalLeads>=40,'Lead changes still get called: '..totalLeads..' over 40 races')
-- Every line the announcer uses is in the script.
local script=io.open('voice/lines.json'):read('a')
for _,n in ipairs(announcer.LINES) do check(script:find('"'..n..'"',1,true),'Scripted: '..n) end
-- Every scripted line has its clip, and every clip a game asks for is scripted.
for n in script:gmatch('"(%a+/%w+)":') do local f=io.open('voice/host/'..n..'.dfpwm','rb'); check(f,'Clip for '..n); if f then check(#f:read('a')>1000,'Clip has audio: '..n); f:close() end end
-- Every take the host knows about is there, with no gaps.
local takes=dofile('casino/voicetakes.lua'); local nt=0
for n,k in pairs(takes) do for i=1,k do nt=nt+1
 local f=io.open('voice/host/'..n..(i==1 and '' or '-'..i)..'.dfpwm','rb'); check(f,'Take '..i..' of '..n); if f then f:close() end end end
for n in script:gmatch('"(%a+/%w+)":') do check(takes[n],'Takes listed for '..n) end
check(nt>=100,'At least five takes a line: '..nt)
for _,game in ipairs({'pineslots/machine.lua','pinejack/game.lua','pinebox/game.lua'}) do
 local src=io.open(game):read('a'); local n=0
 for line in src:gmatch("host:say%(%s*'([^']+)'") do n=n+1; check(script:find('"'..line..'"',1,true),game..' line is scripted: '..line) end
 for a,b in src:gmatch("'(%a+/%a+)' or '(%a+/%a+)'") do check(script:find('"'..a..'"',1,true) and script:find('"'..b..'"',1,true),game..' lines are scripted') ; n=n+1 end
 check(n>0,game..' uses the host')
end
-- Every host line a Pine prototype asks for is scripted.
for _,game in ipairs({'ball','links','lanes','dungeon','face'}) do
 local f=io.open('../computercraft_scripts/pine-'..game..'/lib/sound.lua')
 if f then
  local src=f:read('a'); f:close()
  local block=src:match('local VOICE = (%b{})'); check(block,'pine-'..game..' has host lines')
  for line in (block or ''):gmatch('"(%a+/%a+)"') do check(script:find('"'..line..'"',1,true),'pine-'..game..' line is scripted: '..line) end
 end
end

-- Joining mid-race is quiet until something new happens.
local said={}
local fake={}; function fake:preload() end; function fake:busy() return false end; function fake:say(n) said[#said+1]=n end
local a=announcer.new(fake); local race=sim.new(7); for _=1,120 do sim.step(race) end
a:hear({phase='RUNNING',positions=sim.positions(race),order=race.order},0)
eq(#said,0,'Mid-race join says nothing at first')
print('PASS casino voice ('..count..' checks)')
