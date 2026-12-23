-- Sessions over rednet protocol pine-500-v2. There is only ever one game: the first
-- computer to open Pine 500 claims host, and every one after it finds that game and joins.
-- The host owns the only world and steps it; players send held-key masks and draw the
-- host's snapshots. Seat 1 is always the host.
--
-- Finding the game: a player broadcasts {t="find"} and the host answers {t="here"}. The
-- host also broadcasts "here" every few seconds. If two computers claim host at once,
-- the one with the higher ID hands its players over ({t="moved"}) and joins the other,
-- so they end up in one game. If the host goes away, its players look again and one of
-- them claims host.
--
-- A spectator screen (opts.watch) finds the game the same way but sends {t="watch"}: it
-- gets every snapshot, takes no car, and never becomes the host.
-- (The same way of finding the game as Pine Face, computercraft_scripts/pine-face/lib/net.lua.)
-- `rn` is the rednet API (or a test double) and `now` returns milliseconds.
local world=require("pine500.world")
local bot=require("pine500.bot")
local net={PROTOCOL="pine-500-v2",TIMEOUT=3000,KEEPALIVE=500,FIND_WAIT=1500,FIND_EVERY=500,
  HERE_EVERY=2000,FULL_RETRY=3000}
local function myId() return os.getComputerID and os.getComputerID() or 0 end
local function openModems(rn,find)
  local any=false
  if not rn then return false end
  find("modem",function(name)
    if not rn.isOpen(name) then pcall(rn.open,name) end
    any=any or rn.isOpen(name)
  end)
  return any
end
net.openModems=openModems
local function defaultFind(kind,fn) if peripheral then peripheral.find(kind,fn) end end

local Host={};Host.__index=Host
-- opts: rn, now, find, name, seed, solo, id (this computer's ID), course and laps (which
-- of world.courses and world.laps)
function net.host(opts)
  opts=opts or {}
  local self=setmetatable({rn=opts.rn,now=opts.now or function() return os.epoch("utc") end,
    phase="lobby",seed=opts.seed or 1,seats={},watchers={},message="",role="host",mySeat=1,
    id=opts.id or myId(),course=opts.course or 1,laps=opts.laps or 1,easy=not opts.hard},Host)
  self.seats[1]={kind="H",name=opts.name or "HOST",isLocal=true}
  for i=2,world.SEATS do self.seats[i]={kind="B",name="BOT"} end
  if not opts.solo and self.rn and openModems(self.rn,opts.find or defaultFind) then
    self.online=true
    self:here()
  end
  self.message=self.online and "You are the host. Others just open Pine 500 to join."
    or "No modem: you vs 3 bots. Press START."
  return self
end
-- "Here is the game": answers a find (to one computer) or tells everyone (no id).
function Host:here(to)
  if not self.online then return end
  local humans=0
  for _,s in ipairs(self.seats) do if s.kind~="B" then humans=humans+1 end end
  local msg={t="here",name=self.seats[1].name,ph=self.phase,p=humans}
  if to then self.rn.send(to,msg,net.PROTOCOL) else pcall(self.rn.broadcast,msg,net.PROTOCOL) end
  self.lastHere=self.now()
end
function Host:names()
  local n,k={},{}
  for i,s in ipairs(self.seats) do n[i]=s.name;k[i]=s.kind end
  return n,table.concat(k)
end
function Host:send(id,msg) if self.online then self.rn.send(id,msg,net.PROTOCOL) end end
-- Everyone who follows the race from here: players and spectator screens.
function Host:remotes()
  local out={}
  for i,s in ipairs(self.seats) do if s.kind=="R" then out[#out+1]={seat=i,id=s.id} end end
  for id in pairs(self.watchers) do out[#out+1]={id=id} end
  return out
end
function Host:lobbyMsg()
  local n,k=self:names()
  return {t="lobby",n=n,k=k,ph=self.phase,co=self.course,l=self.laps,z=self.easy}
end
function Host:announce(msg)
  for _,r in ipairs(self:remotes()) do self:send(r.id,msg) end
end
local function seatFor(self,id)
  for i,s in ipairs(self.seats) do if s.id==id then return i,s end end
end
function Host:handle(sender,msg,protocol)
  if protocol~=net.PROTOCOL or type(msg)~="table" then return false end
  local now=self.now()
  if msg.t=="find" then self:here(sender);return true end
  if msg.t=="here" then
    -- Another computer is hosting too. Outside a match, the higher ID gives way.
    if sender==self.id then return false end
    if self.phase~="play" and sender<self.id then self.yieldTo=sender;return "yield" end
    self:here(sender) -- make sure the other one hears us and gives way
    return true
  end
  if msg.t=="watch" then
    local new=not self.watchers[sender]
    self.watchers[sender]=now
    if new then
      self:send(sender,{t="watching"});self:send(sender,self:lobbyMsg())
      if self.phase=="lobby" then self.message="A spectator screen is watching." end
    end
    return true
  end
  if msg.t=="leave" and self.watchers[sender] then self.watchers[sender]=nil;return true end
  if msg.t=="join" then
    self.watchers[sender]=nil
    local seat,s=seatFor(self,sender)
    -- A computer that dropped gets its old seat back (seatFor matches the kept id);
    -- otherwise take a bot seat, preferring one nobody has dropped from.
    for pass=1,2 do
      for i,v in ipairs(self.seats) do
        if not seat and v.kind=="B" and (pass==2 or not v.id) then seat,s=i,v end
      end
    end
    if not seat then self:send(sender,{t="full"});return true end
    s.kind="R";s.id=sender;s.name=tostring(msg.name or ("PC"..sender)):sub(1,8);s.mask=0;s.last=now
    s.bot=nil
    self.message=s.name.." joined as P"..seat.."."
    self:send(sender,{t="seat",seat=seat})
    self:announce(self:lobbyMsg())
    if self.phase~="lobby" then self:send(sender,{t="start"}) end
    return true
  end
  local seat,s=seatFor(self,sender)
  if not seat or s.kind~="R" then return false end
  s.last=now
  if msg.t=="in" then
    s.mask=math.max(0,math.min(31,math.floor(tonumber(msg.mask) or 0)))
  elseif msg.t=="leave" then self:drop(seat,s.name.." left; a bot takes P"..seat..".") end
  return true
end
function Host:drop(seat,message)
  local s=self.seats[seat]
  s.kind="B";s.mask=0;s.name="BOT";s.bot=nil -- keep s.id so that computer can rejoin
  self.message=message
  self:announce(self:lobbyMsg())
end
function Host:checkTimeouts()
  local now=self.now()
  for i,s in ipairs(self.seats) do
    if s.kind=="R" and now-s.last>net.TIMEOUT then self:drop(i,"P"..i.." timed out; a bot takes over.") end
  end
  for id,last in pairs(self.watchers) do if now-last>net.TIMEOUT then self.watchers[id]=nil end end
end
-- Pick the next course or race length (lobby or results screen only).
function Host:choose(what)
  if self.phase=="play" then return false end
  if what=="course" then self.course=self.course%#world.courses+1
  elseif what=="level" then self.easy=not self.easy
  else self.laps=self.laps%#world.laps+1 end
  self.message=world.courses[self.course].name..", "..world.laps[self.laps].." laps, "..(self.easy and "easy." or "hard.")
  self.snap=nil;self.state=nil -- the last race's cars don't belong on another course
  if self.phase=="over" then self.phase="lobby" end
  self:announce(self:lobbyMsg())
  return true
end
function Host:start()
  self.seed=self.seed+1
  self.state=world.new(self.seed,self.course,world.laps[self.laps],world.SEATS,self.easy)
  for i,s in ipairs(self.seats) do s.bot=nil;s.mask=0 end
  self.phase="play";self.message=""
  self:announce(self:lobbyMsg())
  self:announce({t="start"})
  self:broadcastSnap()
end
function Host:broadcastSnap()
  self.snap=world.snapshot(self.state)
  for _,r in ipairs(self:remotes()) do self:send(r.id,{t="snap",s=self.snap}) end
end
-- One fixed tick. localMask is the host keyboard's held keys.
function Host:tick(localMask)
  self:checkTimeouts()
  if self.online and self.now()-(self.lastHere or 0)>=net.HERE_EVERY then self:here() end
  if self.phase~="play" then
    -- Keep clients from timing out while nobody is playing.
    local now=self.now()
    if now-(self.lastLobby or 0)>=1000 then
      self.lastLobby=now
      self:announce(self:lobbyMsg())
      if self.snap then for _,r in ipairs(self:remotes()) do self:send(r.id,{t="snap",s=self.snap}) end end
    end
    return false
  end
  local inputs,humans={},{}
  for i,s in ipairs(self.seats) do humans[i]=s.kind~="B" end
  self.state.humans=humans
  for i,s in ipairs(self.seats) do
    if s.kind~="B" then self.state.cars[i].pace=nil end
    if s.isLocal then inputs[i]=localMask or 0
    elseif s.kind=="R" then
      inputs[i]=s.mask or 0
    else
      s.bot=s.bot or bot.new(self.seed*10+i)
      inputs[i]=s.bot:input(self.state,i,humans)
    end
  end
  world.step(self.state,inputs)
  self.stateAt=self.now()
  if self.state.phase=="over" then self.phase="over" end
  self:broadcastSnap()
  return true
end
function Host:view()
  local n,k=self:names()
  return {role="host",phase=self.phase,state=self.state,mySeat=1,names=n,kinds=k,
    message=self.message,online=self.online,course=self.course,laps=world.laps[self.laps],easy=self.easy,stateAt=self.stateAt}
end
function Host:close()
  if self.online then self:announce({t="end"}) end
end
-- Give way to the game on computer `to`: our players move there with us.
function Host:handOver(to)
  if self.online then self:announce({t="moved",to=to}) end
  self.online=false
end

local Client={};Client.__index=Client
-- opts: rn, now, find, name, hostId (join only that computer), claim (become host when
-- no game is found), watch (a spectator screen), id
function net.client(opts)
  opts=opts or {}
  local self=setmetatable({rn=opts.rn,now=opts.now or function() return os.epoch("utc") end,
    name=opts.name or "PLAYER",hostId=opts.hostId,fixedHost=opts.hostId,claim=opts.claim and not opts.watch,watch=opts.watch,
    id=opts.id or myId(),phase="finding",role="client",mask=0,
    lastSent=0,lastHeard=0,message="Looking for a Pine 500 game..."},Client)
  self.online=self.rn and openModems(self.rn,opts.find or defaultFind)
  if not self.online then self.phase="lost";self.message="No modem attached." end
  return self
end
local function sendJoin(self)
  self.phase="joining";self.lastHeard=self.now();self.lastJoin=self.lastHeard
  self.message="Joining the game on #"..self.hostId.."..."
  self.rn.send(self.hostId,{t=self.watch and "watch" or "join",name=self.name},net.PROTOCOL)
end
-- Start looking for the game (or join the given host). Returns false with no modem.
function Client:join(message)
  if not self.online then return false end
  self.hostId=self.fixedHost
  if self.hostId then sendJoin(self);return true end
  self.phase="finding";self.findStart=self.now();self.lastFind=self.findStart
  self.message=message or "Looking for a Pine 500 game..."
  pcall(self.rn.broadcast,{t="find"},net.PROTOCOL)
  return true
end
-- Join the game on computer id straight away (no search).
function Client:joinHost(id)
  if not self.online then return false end
  self.hostId=id;sendJoin(self);return true
end
function Client:handle(sender,msg,protocol)
  if protocol~=net.PROTOCOL or type(msg)~="table" then return false end
  if msg.t=="here" and self.phase=="finding" and (not self.fixedHost or sender==self.fixedHost) then
    self.hostId=sender;sendJoin(self);return true
  end
  if sender~=self.hostId then return false end
  self.lastHeard=self.now()
  if msg.t=="seat" then self.mySeat=msg.seat;if self.phase=="joining" or self.phase=="waiting" then self.phase="lobby" end
    self.message="You are P"..msg.seat..". Waiting for the host to start."
  elseif msg.t=="watching" then if self.phase=="joining" then self.phase="lobby" end
  elseif msg.t=="lobby" then
    self.names=msg.n;self.kinds=msg.k
    if world.courses[msg.co] then self.course=msg.co end
    if world.laps[msg.l] then self.laps=msg.l end
    self.easy=msg.z
    if msg.ph=="lobby" and (self.phase=="over" or self.phase=="play") then self.phase="lobby";self.state=nil end
  elseif msg.t=="full" then self.phase="waiting";self.message="The game is full. You join when a seat opens."
  elseif msg.t=="start" then self.phase="play";self.message=""
  elseif msg.t=="end" then self.mySeat=nil;self:join("The host left. Looking for the game...")
  elseif msg.t=="moved" and tonumber(msg.to) then
    self.hostId=tonumber(msg.to);self.fixedHost=self.fixedHost and self.hostId;self.mySeat=nil;sendJoin(self)
  elseif msg.t=="snap" and type(msg.s)=="table" then
    if self.phase=="waiting" or self.phase=="joining" then return true end
    if not world.courses[msg.s.co] then return true end
    self.snap=msg.s;self.state=world.fromSnapshot(msg.s);self.course=msg.s.co
    -- Messages arrive a little early or late; a steadier clock keeps the picture smooth.
    local late=self.now()-msg.s.i*100
    if not self.clock or math.abs(late-self.clock)>300 then self.clock=late else self.clock=self.clock+(late-self.clock)*.15 end
    self.stateAt=msg.s.i*100+self.clock
    self.phase=msg.s.ph=="over" and "over" or "play"
    return "snap"
  end
  return true
end
-- Send the held-key mask when it changes, and a keepalive otherwise. Returns "claim"
-- when no game answered and this computer should become the host.
function Client:tick(mask)
  if not self.online or self.phase=="lost" then return false end
  local now=self.now()
  if self.phase=="finding" then
    if now-self.lastFind>=net.FIND_EVERY then
      self.lastFind=now;pcall(self.rn.broadcast,{t="find"},net.PROTOCOL)
    end
    if self.claim and now-self.findStart>=net.FIND_WAIT then return "claim" end
    return false
  end
  if self.phase=="waiting" then
    if now-self.lastJoin>=net.FULL_RETRY then
      self.lastJoin=now;self.rn.send(self.hostId,{t="join",name=self.name},net.PROTOCOL)
    end
    if now-self.lastHeard>net.TIMEOUT+net.FULL_RETRY then self:join("Lost the game. Looking again...");return true end
    return false
  end
  if now-self.lastHeard>net.TIMEOUT then
    self.mySeat=nil;self:join("Lost the host. Looking for the game...");return true
  end
  if mask~=self.mask or now-self.lastSent>=net.KEEPALIVE then
    self.mask=mask;self.lastSent=now
    self.rn.send(self.hostId,self.watch and {t="watch"} or {t="in",mask=mask},net.PROTOCOL)
  end
  return false
end
function Client:view()
  return {role="client",watch=self.watch,phase=self.phase,state=self.state,mySeat=self.mySeat,names=self.names or {},
    kinds=self.kinds or "",message=self.message,online=self.online,hostId=self.hostId,
    course=self.course or 1,laps=world.laps[self.laps or 1],easy=self.easy,stateAt=self.stateAt}
end
function Client:close()
  if self.online and self.hostId and self.phase~="lost" and self.phase~="finding" then
    pcall(self.rn.send,self.hostId,{t="leave"},net.PROTOCOL)
  end
end
return net
