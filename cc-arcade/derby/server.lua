local config=require('derby.config')
local store=require('derby.store')
local house=require('derby.house')
local service=require('derby.service')
local ledger=require('derby.ledger')
local ui=require('derby.ui')
local sign=require('derby.sign')
local M={name='house-bank'}
-- Returns the name the bank answers to, or nil and why not.
function M.advertise(c)
 if not rednet.host then return nil,'rednet.host unavailable' end
 local name=c.bankName or M.name
 local ok,err=pcall(rednet.host,sign.protocol,name)
 if ok then return name end
 return nil,tostring(err)
end
function M.run(c)
 config.network(c)
 local initial=house.new(require('derby.odds')); initial.paused=true
 local fresh=not fs.exists('/house-bank/state.0') and not fs.exists('/house-bank/state.1')
 local db=store.open('/house-bank/state',initial)
 -- A brand-new bank starts on the configured currency (iron for the casino) with no
 -- items counted yet: the cashier's F counts its storage. An existing bank keeps its
 -- saved state; apply a new policy to it with M.
 if fresh and c.currency then
  local ok,migrated=pcall(ledger.changeCurrency,db:get(),c.currency,{})
  if ok then db:changeCurrency(migrated) end
 end
 local host=service.new(db,c)
 -- Advertise on the wired network so cabinets, kiosks and the cashier find the bank
 -- by name instead of by computer ID, and join it by themselves.
 local advertised,whyNot=M.advertise(c)
 -- Signed protocol state. Station keys live in this computer's /house-config.json.
 c.keys=c.keys or {}; c.clients=c.clients or {}
 local lastSeq,offers,refused={}, {}, 0
 local function pairedCounts()
  local paired,total=0,0
  for id in pairs(c.clients) do total=total+1; if sign.validKey(c.keys[id]) then paired=paired+1 end end
  return paired,total
 end
 local function saveConfig() if config.write then pcall(config.write,c) end end
 -- Handles one signed message. Anything that fails a check is dropped without a reply.
 local function signed(from,b)
  if b.pair=='offer' then
   if b.station==from and (b.role=='station' or b.role=='display' or b.role=='cashier') and type(b.nonce)=='string' then
    -- One casino network: any computer on the cable joins by itself, no code typed.
    local key=b.auto and sign.openOffer(b,sign.autoCode)
    if key then
     local id=tostring(from); local new=not c.keys[id]
     c.keys[id]=key; c.clients[id]=b.role; lastSeq[id]=nil; saveConfig()
     rednet.send(from,sign.pairDone(key,from,b.nonce),sign.protocol)
     return new and ('Computer '..from..' joined as '..b.role) or nil
    end
    offers[tostring(from)..':'..b.nonce]={offer=b,at=os.epoch('utc'),id=tostring(from)}
    return 'Computer '..from..' wants to pair. Press K, type its code.'
   end
   return
  end
  local id=tostring(from); local key=c.keys[id]; local role=c.clients[id]
  if b.station~=from then refused=refused+1; return end
  -- No key for this computer (the bank was reset or moved): tell it to join again.
  if not sign.validKey(key) or not role then
   refused=refused+1; rednet.send(from,{pair='unknown',seq=b.seq},sign.protocol); return
  end
  local q=sign.openRequest(key,b)
  if not q or b.seq<=(lastSeq[id] or 0) or math.abs(b.seq-os.epoch('utc'))>sign.window then refused=refused+1; return end
  lastSeq[id]=b.seq
  local result=host:request(q,role,from,{seq=b.seq,station=from})
  rednet.send(from,sign.reply(key,b.seq,result,q.op=='snapshot'),sign.protocol)
 end
 -- The operator typed the code a station is showing: find the offer it opens.
 local function pair(code)
  local now=os.epoch('utc')
  for k,o in pairs(offers) do
   if now-o.at>300000 then offers[k]=nil
   else
    local key=sign.openOffer(o.offer,code)
    if key then
     c.keys[o.id]=key; c.clients[o.id]=o.offer.role; lastSeq[o.id]=nil; saveConfig()
     for other,p in pairs(offers) do if p.id==o.id then offers[other]=nil end end
     rednet.send(tonumber(o.id),sign.pairDone(key,tonumber(o.id),o.offer.nonce),sign.protocol)
     return {ok=true,message='Paired computer '..o.id..' as '..o.offer.role}
    end
   end
  end
  return {ok=false,error='No computer is showing that code. Start pairing on it first.'}
 end
 local t=term.current(); local message=advertised and 'P: open the casino. Count iron with F at the cashier.' or ('Not on the network: '..tostring(whyNot))
 local function draw()
  local s=host:state(); ui.clear(t,'HOUSE BANK | ID '..os.getComputerID()..' | '..(advertised and ('ON NETWORK AS '..advertised) or 'NOT ADVERTISED'))
  ui.line(t,3,' Backing: '..s.bank..' credits (counted at cashier) | Free: '..ledger.available(s))
  ui.line(t,5,' '..(s.paused and 'PAUSED' or 'RUNNING')..' | '..(s.race and s.race.id..' '..s.race.phase or 'Awaiting first race'))
  ui.line(t,7,' [P] Pause/start  [C] Cancel race')
  ui.line(t,9,' Data only: the cashier moves items  [M] Currency config')
  ui.line(t,11,' [R] Reconcile transfer  [U] Refund interrupted game')
  local paired,total=pairedCounts()
  ui.line(t,12,' Joined: '..paired..' computers'..(refused>0 and (' | '..refused..' refused') or ''))
  local y=13
  for id,p in pairs(s.pending) do ui.line(t,y,' PENDING '..id..' '..p.kind..' '..tostring(p.requestedItems or p.amount)); y=y+1 end
  for id,r in pairs(s.rounds) do if r.status=='open' and r.game~='derby' then ui.line(t,y,' OPEN '..id..' '..r.game); y=y+1 end end
  local _,h=t.getSize(); ui.line(t,h-1,message,colors.yellow); ui.line(t,h,' [Q] Stop host (all clients go offline)')
 end
 local timer=os.startTimer(.1); draw()
 while true do
  local e,a,b,p=os.pullEvent()
  if e=='timer' and a==timer then
   host:tick(os.epoch('utc')%2147483646); timer=os.startTimer(.1); draw()
  elseif e=='rednet_message' and p==sign.protocol and type(b)=='table' then
   local note=signed(a,b)
   if note then message=note; draw() end
  elseif e=='rednet_message' and p=='pine-derby-house-v1' and type(b)=='table' and type(b.token)=='string' then
   -- The old protocol trusts the sender's ID, which anyone on the cable can fake. A
   -- paired computer never uses it, so its ID is refused here.
   local id=tostring(a); local role=c.clients[id]; local result
   if sign.validKey(c.keys[id]) then result={ok=false,error='This computer is paired; update its software'}
   elseif c.acceptV1==false then result={ok=false,error='Old protocol is off. Pair this computer at the house bank'}
   else result=role and host:request(b.request,role,a) or {ok=false,error='Computer not registered at house host'} end
   rednet.send(a,{token=b.token,result=result},p)
  elseif e=='key' then
   local result
   if a==keys.q then return
   elseif a==keys.p then result=host:operator('pause')
   elseif a==keys.c then result=host:operator('cancel')
   elseif a==keys.m then result=host:operator('currency')
   elseif a==keys.f then result=host:operator('fund')
   elseif a==keys.k then
    t.setCursorPos(1,15); t.clearLine(); write('Code shown on the computer: '); result=pair((read() or ''):gsub('%s',''))
    if result.ok then message=result.message; draw(); result=nil end
   elseif a==keys.o then
    local paired,total=pairedCounts()
    if c.acceptV1~=false and paired<total then result={ok=false,error='Pair all '..total..' computers first ('..paired..' done)'}
    else c.acceptV1=c.acceptV1==false; saveConfig(); result={ok=true} end
   elseif a==keys.r or a==keys.u then
    t.setCursorPos(1,15); t.clearLine(); write(a==keys.r and 'Transaction ID: ' or 'Round ID: '); local id=read()
    if a==keys.r then write('Verified items actually moved: '); result=host:operator('reconcile',id,tonumber(read()))
    else result=host:operator('refund',id) end
   end
   if result then message=result.ok and 'Saved and verified' or result.error; draw() end
  end
 end
end
return M
