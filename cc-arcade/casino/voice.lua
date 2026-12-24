-- The casino host: one voice for every program. Clips are short, crunchy DFPWM files
-- (6,000 bytes a second). They are not in the installer: each computer fetches a clip
-- over HTTP the first time it needs it and keeps it on disk if there is room.
--
--   local host=require('casino.voice').new()
--   host:preload({'race/go','race/final'})   -- optional: fetch early
--   host:say('race/go')                       -- queue a line (never sleeps)
--   host:event(os.pullEvent())                -- pass every event through
--   host:tick()                               -- call once per frame
--
-- Most lines have several takes (race/go.dfpwm, race/go-2.dfpwm, ...); casino/voicetakes.lua
-- says how many. Each time a line is said the host picks a take at random, never the same
-- one twice in a row, and fetches the next pick early so it is ready.
--
-- Turn the host off on one computer: set casino.voice false (settings.set + save).
-- Serve clips from somewhere else: set casino.voice_url to a folder URL ending in /.
local M={}
-- A computer that follows main (the installer's channel) needs main's clips.
local function branch()
 local ok,early=pcall(function()
  if not fs.exists('/.install.json') then return false end
  local f=fs.open('/.install.json','r'); local text=f.readAll(); f.close()
  return textutils.unserializeJSON(text).channel~='release'
 end)
 return ok and early and 'main' or 'release'
end
M.base='https://raw.githubusercontent.com/Arcadesys/cc-binaries/'..branch()..'/cc-arcade/voice/host/'
M.dir='/.voice'
M.CHUNK=6000      -- bytes decoded per speaker buffer: one second of audio
M.WAIT=4000       -- ms a line may wait for its download before it is dropped
M.QUEUE=2         -- lines waiting behind the one playing; older chatter is dropped
M.KEEP=96*1024    -- leave this much disk free when caching clips

local function clock() return os.epoch('utc') end
local okTakes,TAKES=pcall(function() return require('casino.voicetakes') end)
if not okTakes or type(TAKES)~='table' then TAKES={} end
local function setting(name,default)
 if settings and settings.get then local v=settings.get(name); if v~=nil then return v end end
 return default
end

function M.new(opts)
 opts=opts or {}
 local self={
  base=opts.base or setting('casino.voice_url',M.base), dir=opts.dir or M.dir,
  volume=opts.volume or 1, clock=opts.clock or clock,
  clips={}, pending={}, queue={}, current=nil, said={},
  takes=opts.takes or TAKES, random=opts.random or math.random, last={}, nexts={},
 }
 self.speakers=opts.speakers or (peripheral and peripheral.find and {peripheral.find('speaker')}) or {}
 self.http=opts.http or http
 local ok,dfpwm=pcall(require,'cc.audio.dfpwm')
 self.dfpwm=opts.dfpwm or (ok and dfpwm or nil)
 self.on=opts.on
 if self.on==nil then self.on=setting('casino.voice',true)~=false end
 if #self.speakers==0 or not self.dfpwm then self.on=false end

 local function path(name) return fs.combine(self.dir,name..'.dfpwm') end

 -- Start fetching a clip unless it is already here, on disk, or on its way.
 function self:load(name)
  if not self.on or self.clips[name]~=nil then return end
  local p=path(name)
  if fs.exists(p) then
   local f=fs.open(p,'rb'); if f then self.clips[name]=f.readAll(); f.close(); return end
  end
  local url=self.base..name..'.dfpwm'
  for _,n in pairs(self.pending) do if n==name then return end end
  if not self.http then self.clips[name]=false; return end
  self.pending[url]=name
  local ok=pcall(self.http.request,{url=url,binary=true})
  if not ok then self.pending[url]=nil; self.clips[name]=false end
 end
 -- Pick a take of a line: its file name, e.g. 'race/go' or 'race/go-3'.
 local function pick(name)
  local n=tonumber(self.takes[name]) or 1
  if n<=1 then return name end
  local k=self.random(n)
  if k==self.last[name] then k=k%n+1 end
  self.last[name]=k
  return k==1 and name or name..'-'..k
 end
 -- Have the next take of a line on its way before anyone asks for it.
 local function ready(name)
  if not self.nexts[name] then self.nexts[name]=pick(name) end
  self:load(self.nexts[name])
 end
 function self:preload(names) if not self.on then return end; for _,n in ipairs(names) do ready(n) end end

 local function keep(name,data)
  self.clips[name]=data
  local p=path(name)
  local ok,free=pcall(fs.getFreeSpace,'/')
  if ok and free and free>#data+M.KEEP then
   pcall(fs.makeDir,fs.getDir(p))
   local f=fs.open(p,'wb'); if f then f.write(data); f.close() end
  end
 end

 local function stop()
  for _,s in ipairs(self.speakers) do pcall(s.stop) end
  self.current=nil
 end

 -- Queue a line. opts.now: cut off whatever is playing (a winner beats a lead change).
 -- opts.once: say it only once per program run.
 function self:say(name,o)
  o=o or {}
  if not self.on then return false end
  if o.once then if self.said[name] then return false end; self.said[name]=true end
  for _,q in ipairs(self.queue) do if q.name==name and not o.now then return true end end
  local file=self.nexts[name] or pick(name); self.nexts[name]=nil
  self:load(file)
  -- A take that won't download falls back to the first take.
  if self.clips[file]==false and file~=name then file=name; self:load(file) end
  if self.clips[file]==false then return false end
  if o.now then stop(); self.queue={} end
  self.queue[#self.queue+1]={name=name,file=file,at=self.clock()}
  while #self.queue>M.QUEUE+(self.current and 0 or 1) do table.remove(self.queue,1) end
  self:tick()
  return true
 end
 function self:busy() return self.current~=nil or #self.queue>0 end
 function self:quiet() stop(); self.queue={} end

 -- Feed the speakers. Never blocks: when a speaker's buffer is full we return and
 -- carry on at its speaker_audio_empty event or the next frame.
 function self:tick()
  if not self.on then return end
  while true do
   if not self.current then
    local item=self.queue[1]
    if not item then return end
    local file=item.file or item.name
    local data=self.clips[file]
    if data==false and file~=item.name then
     -- That take won't download: fall back to the first take.
     item.file=item.name; file=item.name; self:load(file); data=self.clips[file]
    end
    if data==false or (data==nil and self.clock()-item.at>M.WAIT) then table.remove(self.queue,1)
    elseif data==nil then self:load(file); return
    else
     table.remove(self.queue,1)
     self.current={data=data,pos=1,decoder=self.dfpwm.make_decoder(),file=file,name=item.name}
    end
   else
    local c=self.current
    if not c.buffer then
     if c.pos>#c.data then
      self.current=nil
      -- Finished: free the memory (the disk copy stays) and line up the next take.
      if (tonumber(self.takes[c.name]) or 1)>1 then
       local queued=false
       for _,q in ipairs(self.queue) do if q.file==c.file then queued=true end end
       if self.nexts[c.name]~=c.file and not queued then self.clips[c.file]=nil end
       ready(c.name)
      end
     else
      c.buffer=c.decoder(c.data:sub(c.pos,c.pos+M.CHUNK-1)); c.pos=c.pos+M.CHUNK; c.done={}
     end
    end
    if self.current and c.buffer then
     local all=true
     for i,s in ipairs(self.speakers) do
      if not c.done[i] then
       local ok,accepted=pcall(s.playAudio,c.buffer,self.volume)
       if not ok or accepted then c.done[i]=true else all=false end
      end
     end
     if not all then return end
     c.buffer=nil
    end
   end
  end
 end

 -- Pass every event here; it ignores the ones that aren't its own.
 function self:event(e,a,b)
  if e=='http_success' and self.pending[a] then
   local name=self.pending[a]; self.pending[a]=nil
   local data=b.readAll(); b.close()
   keep(name,data or ''); self:tick(); return true
  elseif e=='http_failure' and self.pending[a] then
   self.clips[self.pending[a]]=false; self.pending[a]=nil; self:tick(); return true
  elseif e=='speaker_audio_empty' then self:tick()
  end
  return false
 end
 return self
end

-- One host per computer, shared by every program that runs on it.
local shared
function M.host() shared=shared or M.new(); return shared end
return M
