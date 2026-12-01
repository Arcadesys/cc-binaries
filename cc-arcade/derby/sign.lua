-- Signed house messages (protocol pine-casino-v2).
--
-- Every computer in the house is paired with the house bank once and both keep a shared
-- secret, the station key. Each request is signed with it, so a computer someone plugs
-- into the casino cable can't pretend to be a cabinet. Each message also carries seq, a
-- number that only goes up, so an old message copied off the cable can't be sent again.
--
-- The request travels as a JSON string and the signature covers that exact string, so
-- nothing depends on both ends turning a table into text the same way.
local sha256=require('derby.sha256')
local M={protocol='pine-casino-v2',window=120000} -- seq must be within 2 minutes of now

local function bytes(hex) return (hex:gsub('..',function(h) return string.char(tonumber(h,16)) end)) end
local function xorByte(a,b)
 local r,bit=0,1
 for _=1,8 do
  local x,y=a%2,b%2
  if x~=y then r=r+bit end
  a=(a-x)/2; b=(b-y)/2; bit=bit*2
 end
 return r
end
local pads={} -- key -> inner and outer pad strings, worked out once per key
local function padsFor(key)
 local p=pads[key]; if p then return p end
 local k=#key>64 and bytes(sha256.hex(key)) or key
 local inner,outer={},{}
 for i=1,64 do
  local b=k:byte(i) or 0
  inner[i]=string.char(xorByte(b,0x36)); outer[i]=string.char(xorByte(b,0x5c))
 end
 p={table.concat(inner),table.concat(outer)}; pads[key]=p; return p
end
-- HMAC-SHA256 as 64 hex characters.
function M.hmac(key,message)
 assert(type(key)=='string' and #key>0,'Signing key required')
 local p=padsFor(key)
 return sha256.hex(p[2]..bytes(sha256.hex(p[1]..message)))
end
-- Comparing signatures character by character is fine here: nobody can time it.
function M.same(a,b) return type(a)=='string' and type(b)=='string' and #a==#b and a==b end
function M.validKey(k) return type(k)=='string' and #k==32 and k:match('^[0-9a-f]+$')~=nil end
function M.newKey()
 local out={}
 for i=1,32 do out[i]=string.format('%x',math.random(0,15)) end
 return table.concat(out)
end

-- What a station signs: who it is, the seq and the exact request text.
local function requestText(station,seq,body) return 'req:'..tostring(station)..':'..string.format('%d',seq)..':'..body end
local function replyText(seq,body) return 'rep:'..string.format('%d',seq)..':'..body end

function M.request(key,station,seq,request)
 local body=textutils.serializeJSON(request)
 return {v=2,station=station,seq=seq,body=body,sig=M.hmac(key,requestText(station,seq,body))}
end
-- Returns the request table, or nil and why it was refused.
function M.openRequest(key,envelope)
 if type(envelope)~='table' or envelope.v~=2 or type(envelope.body)~='string' or #envelope.body>16000 then return nil,'Bad message' end
 if type(envelope.seq)~='number' or envelope.seq%1~=0 then return nil,'Bad message' end
 if not M.same(envelope.sig,M.hmac(key,requestText(envelope.station,envelope.seq,envelope.body))) then return nil,'Bad signature' end
 local ok,q=pcall(textutils.unserializeJSON,envelope.body)
 if not ok or type(q)~='table' then return nil,'Bad message' end
 return q
end
-- Race pictures (snapshot) are large and only shown on screen, so they go unsigned:
-- hashing them on every frame would stall the house bank. Every money reply is signed.
function M.reply(key,seq,result,unsigned)
 local body=textutils.serializeJSON(result)
 return {v=2,seq=seq,body=body,sig=not unsigned and M.hmac(key,replyText(seq,body)) or nil}
end
function M.openReply(key,envelope,seq,allowUnsigned)
 if type(envelope)~='table' or envelope.v~=2 or envelope.seq~=seq or type(envelope.body)~='string' then return nil end
 if envelope.sig==nil and not allowUnsigned then return nil end
 if envelope.sig~=nil and not M.same(envelope.sig,M.hmac(key,replyText(seq,envelope.body))) then return nil end
 local ok,r=pcall(textutils.unserializeJSON,envelope.body)
 if ok and type(r)=='table' then return r end
end

-- Card proof: the station reads the card's key, turns it into the same fingerprint the
-- house bank already stores (card.hash), and signs this message's station and seq with
-- it. The key and the fingerprint never cross the cable.
function M.cardProof(cardHash,station,seq,account)
 return M.hmac(cardHash,'card:'..tostring(station)..':'..string.format('%d',seq)..':'..tostring(account))
end

local function xorHex(a,b)
 local out={}
 for i=1,#a do out[i]=string.format('%x',xorByte(tonumber(a:sub(i,i),16),tonumber(b:sub(i,i),16))) end
 return table.concat(out)
end
-- A new card's fingerprint (create, bindCard) is hidden the same way, with a pad made
-- from the station key and this message's seq, so it never crosses the cable readable.
local function padHex(key,seq,length)
 local out,n='',0
 while #out<length do n=n+1; out=out..M.hmac(key,'box:'..string.format('%d',seq)..':'..n) end
 return out:sub(1,length)
end
function M.box(key,seq,hex) return xorHex(hex,padHex(key,seq,#hex)) end
M.unbox=M.box

-- Pairing. The station makes a key and shows a 6-digit code; the operator types the
-- code at the house bank. The key crosses the cable once, hidden with a pad made from
-- the code, and a check value lets the bank know it typed the right code.
local function pad(code,station,nonce)
 return sha256.hex('pine-pair:'..tostring(code)..':'..tostring(station)..':'..tostring(nonce)):sub(1,32)
end
function M.newCode() return string.format('%06d',math.random(0,999999)) end
function M.pairOffer(key,code,station,role,nonce)
 return {pair='offer',v=2,station=station,role=role,nonce=nonce,box=xorHex(key,pad(code,station,nonce)),
  check=M.hmac(key,'pair:'..tostring(station)..':'..tostring(role)..':'..tostring(nonce))}
end
-- Returns the station key when code is the code that station is showing.
function M.openOffer(offer,code)
 if type(offer)~='table' or type(offer.box)~='string' or #offer.box~=32 or not offer.box:match('^[0-9a-f]+$') then return nil end
 local key=xorHex(offer.box,pad(code,offer.station,offer.nonce))
 if M.same(offer.check,M.hmac(key,'pair:'..tostring(offer.station)..':'..tostring(offer.role)..':'..tostring(offer.nonce))) then return key end
end
function M.pairDone(key,station,nonce)
 return {pair='done',v=2,station=station,nonce=nonce,sig=M.hmac(key,'paired:'..tostring(station)..':'..tostring(nonce))}
end
function M.checkDone(key,msg,station,nonce)
 return type(msg)=='table' and msg.pair=='done' and msg.nonce==nonce and M.same(msg.sig,M.hmac(key,'paired:'..tostring(station)..':'..tostring(nonce)))
end
return M
