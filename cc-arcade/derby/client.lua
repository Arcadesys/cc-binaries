local config=require('derby.config')
local store=require('derby.store')
local card=require('derby.card')
local M={protocol='pine-derby-house-v1'}
-- Finds the house bank by the name it advertises. Returns its computer ID or nil.
-- A failed lookup waits 10 seconds before the next try (each lookup takes 2 seconds).
local lastMiss
function M.find(c)
 if c.host then return c.host end
 if not rednet.lookup then return nil end
 local now=os.epoch('utc')
 if lastMiss and now-lastMiss<10000 then return nil end
 local ok,id=pcall(rednet.lookup,require('derby.sign').protocol,c.bankName or 'house-bank')
 if ok and type(id)=='number' then c.host=id; lastMiss=nil; return id end
 lastMiss=now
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
 -- A paired computer signs with its station key and proves the card with a value made
 -- from the card's key. An unpaired one still uses the old protocol, which sends the key.
 local function transport(q)
  local paired=sign.validKey(c.stationKey)
  local seq=paired and nextSeq() or nil
  if type(q)=='table' and type(q.account)=='string' and q.card==nil then
   local cred=card.credential(q.account)
   if cred and paired then
    q=store.copy(q)
    q.card={disk=cred.disk,proof=cred.key and sign.cardProof(card.hash(cred.key),me,seq,q.account) or nil}
   elseif cred then q=store.copy(q); q.card={key=cred.key,disk=cred.disk} end
  end
  if paired and type(q)=='table' and type(q.cardHash)=='string' then
   q=store.copy(q); q.cardBox=sign.box(c.stationKey,seq,q.cardHash); q.cardHash=nil
  end
  local protocol,token,message=M.protocol
  if paired then
   protocol=sign.protocol; message=sign.request(c.stationKey,me,seq,q)
  else
   token=tostring(me)..':'..tostring(os.epoch('utc'))..':'..tostring(math.random(1,999999))
   message={token=token,request=q}
  end
  -- The bank's ID is saved when this computer pairs (pairing finds the bank by name).
  -- Until then nothing is sent, so a computer pretending to be the bank learns nothing.
  if not c.host then return {ok=false,error='Not paired: admin menu, PAIR WITH HOUSE BANK',offline=true} end
  rednet.send(c.host,message,protocol)
  local timer=os.startTimer(2)
  while true do
   local e,a,b,p=os.pullEvent()
   if e=='timer' and a==timer then return {ok=false,error='House offline; request retained for retry',offline=true} end
   if e=='rednet_message' and a==c.host and p==protocol and type(b)=='table' then
    if paired and b.seq==seq then
     -- A reply that fails its signature is ignored, as if it never came.
     local r=sign.openReply(c.stationKey,b,seq,type(q)=='table' and q.op=='snapshot')
     if r then os.cancelTimer(timer); return r end
    elseif not paired and b.token==token and type(b.result)=='table' then os.cancelTimer(timer); return b.result end
   end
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
