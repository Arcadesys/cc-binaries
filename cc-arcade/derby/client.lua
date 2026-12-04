local config=require('derby.config')
local store=require('derby.store')
local M={protocol='pine-derby-house-v1'}
-- Finds the bank by its advertised name, anywhere on the cable. A miss waits 10 s.
local lastMiss
function M.find(c,fresh)
 if c.host and not fresh then return c.host end
 if not rednet.lookup then return c.host end
 local now=os.epoch('utc')
 if lastMiss and now-lastMiss<10000 then return c.host end
 local ok,id=pcall(rednet.lookup,require('derby.sign').protocol,c.bankName or 'house-bank')
 if ok and type(id)=='number' then
  if c.host and c.host~=id then c.stationKey=nil end
  c.host=id; lastMiss=nil; return id
 end
 lastMiss=now; return c.host
end
-- Joins the bank: makes a key and hands it over, no code (one casino network).
function M.join(c)
 local sign=require('derby.sign')
 if not M.find(c) then return false end
 local key,me=sign.newKey(),os.getComputerID()
 local nonce=tostring(os.epoch('utc'))..':'..tostring(math.random(1,999999))
 rednet.send(c.host,sign.autoOffer(key,me,c.role or 'station',nonce),sign.protocol)
 local timer=os.startTimer(2)
 while true do
  local e,a,b,p=os.pullEvent()
  if e=='timer' and a==timer then return false end
  if e=='rednet_message' and a==c.host and p==sign.protocol and sign.checkDone(key,b,me,nonce) then
   os.cancelTimer(timer); c.stationKey=key
   if fs.exists(config.path) then pcall(config.write,c) end
   return true
  end
 end
end
function M.new(c)
 c=c or config.read(); config.network(c)
 local db=store.open('/house-client/state',{counter=0,bindings={},rounds={}})
 local state=db:get(); local api={config=c}
 function api:localState() return store.copy(state) end
 function api:saveLocal(s) db:save(s); state=s end
 local sign=require('derby.sign')
 local me=os.getComputerID()
 local lastSeq=0
 -- seq is the clock in milliseconds, so it keeps going up after a restart too.
 local function nextSeq()
  lastSeq=math.max(os.epoch('utc'),lastSeq+1); return lastSeq
 end
 local function send(q)
  local key=sign.validKey(c.stationKey) and c.stationKey
  local seq,token,msg,proto=nextSeq(),nil,nil,sign.protocol
  if key then msg=sign.request(key,me,seq,q)
  else proto=M.protocol; token=me..':'..seq..':'..math.random(1,999999); msg={token=token,request=q} end
  rednet.send(c.host,msg,proto)
  local timer=os.startTimer(2)
  while true do
   local e,a,b,p=os.pullEvent()
   if e=='timer' and a==timer then return {ok=false,error='House offline; request retained for retry',offline=true} end
   if e=='rednet_message' and a==c.host and p==proto and type(b)=='table' then
    local r
    if not key then r=b.token==token and type(b.result)=='table' and b.result
    elseif b.seq==seq then
     -- The bank lost this key (reset): join again. A badly signed reply is ignored.
     if b.pair=='unknown' then c.stationKey=nil; r={ok=false,offline=true,join=true}
     else r=sign.openReply(key,b,seq,type(q)=='table' and q.op=='snapshot') end
    end
    if r then os.cancelTimer(timer); return r end
   elseif api.onEvent then
    -- Not ours: hand it on. Waiting here would otherwise swallow the race wall's
    -- voice clip downloads (http_success) and speaker events.
    api.onEvent(e,a,b,p)
   end
  end
 end
 -- Signed with this computer's key. No key yet: the bank says join, and it joins by
 -- itself. No answer: the bank may be on another computer now, so look it up once.
 local function transport(q)
  local r
  for _=1,3 do
   if not M.find(c) then return {ok=false,error='No house bank on the network',offline=true} end
   if r and r.join and not M.join(c) then return {ok=false,error='House bank did not answer',offline=true} end
   r=send(q)
   if r.offline and not r.join then
    local was=c.host; M.find(c,true); if c.host==was then return r end
    r.join=true
   elseif not r.join then return r end
  end
  return r
 end
 function api:read(q) return transport(q) end
 local function deliver(q)
  local r=transport(q)
  -- A transfer reply is an answer too: the cashier now moves the items.
  if not r.offline and (not r.pending or r.transfer) then state.pending=nil; state.last={request=q,result=r}; db:save(state) end
  if r.pending then return {ok=false,error='Cashier transfer pending reconciliation',pending=true} end
  return r
 end
 function api:retry()
  if not state.pending then return state.last and state.last.result or {ok=false,error='No pending request'} end
  return deliver(state.pending)
 end
 function api:mutate(q)
  if state.pending then return {ok=false,error='Unacknowledged request: press R to retry before another action',pending=true} end
  state.counter=state.counter+1; q.id=tostring(os.getComputerID())..':'..state.counter
  state.pending=store.copy(q); db:save(state)
  return deliver(q)
 end
 return api
end
return M
