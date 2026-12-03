local config=require('derby.config')
local store=require('derby.store')
local M={protocol='pine-derby-house-v1'}
-- Finds the house bank by the name it advertises. Returns its computer ID or nil.
-- There is only ever one casino network, so whatever computer answers to the name is
-- the bank, wherever it sits on the cable. A failed lookup waits 10 seconds before the
-- next try (each lookup takes 2 seconds).
local lastMiss
function M.find(c,fresh)
 if c.host and not fresh then return c.host end
 if not rednet.lookup then return c.host end
 local now=os.epoch('utc')
 if lastMiss and now-lastMiss<10000 then return c.host end
 local ok,id=pcall(rednet.lookup,require('derby.sign').protocol,c.bankName or 'house-bank')
 if ok and type(id)=='number' then
  -- A different computer is the bank now: the old key means nothing to it.
  if c.host and c.host~=id then c.stationKey=nil end
  c.host=id; lastMiss=nil; return id
 end
 lastMiss=now; return c.host
end
-- Joins the house bank on its own: makes a station key and hands it over. No code to
-- type: the bank takes any computer on the casino cable. Returns true once it agrees.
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
  local key=c.stationKey
  local seq=nextSeq()
  rednet.send(c.host,sign.request(key,me,seq,q),sign.protocol)
  local timer=os.startTimer(2)
  while true do
   local e,a,b,p=os.pullEvent()
   if e=='timer' and a==timer then return {ok=false,error='House offline; request retained for retry',offline=true} end
   if e=='rednet_message' and a==c.host and p==sign.protocol and type(b)=='table' then
    if b.pair=='unknown' and b.seq==seq then
     -- The bank has no key for this computer (it was reset): join again.
     os.cancelTimer(timer); c.stationKey=nil; return {ok=false,offline=true,rejoin=true}
    elseif b.seq==seq then
     -- A reply that fails its signature is ignored, as if it never came.
     local r=sign.openReply(key,b,seq,type(q)=='table' and q.op=='snapshot')
     if r then os.cancelTimer(timer); return r end
    end
   end
  end
 end
 -- Every message is signed with this computer's station key. The bank is found by name
 -- and joined automatically the first time, so there is no pairing step.
 local function transport(q)
  for attempt=1,2 do
   if not sign.validKey(c.stationKey) and not M.join(c) then
    return {ok=false,error=c.host and 'House bank did not answer' or 'No house bank on the network',offline=true}
   end
   local r=send(q)
   if not r.offline then return r end
   -- No answer: the bank may have moved to another computer. Look again once.
   if attempt==1 and not r.rejoin then
    local was=c.host; M.find(c,true)
    if c.host==was then return r end
   end
   if attempt==2 then return r end
  end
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
