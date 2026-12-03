-- Test mode: try every game as a pretend player, no house bank or cashier.
-- Turn it on with `house test on [credits]`. The pretend player's credits live in
-- /casino-test.json on this computer, so they carry from game to game. Nothing here
-- touches the house bank; these credits are not real and can't be cashed out.
local M={path='/casino-test.json',STARTING=100}
function M.read()
 if not (fs and fs.exists(M.path)) then return nil end
 local ok,v=pcall(function()
  local f=fs.open(M.path,'r'); local text=f.readAll(); f.close()
  return textutils.unserializeJSON(text)
 end)
 if not ok or type(v)~='table' then v={} end
 if type(v.balance)~='number' or v.balance~=v.balance or v.balance<0 then v.balance=M.STARTING end
 v.balance=math.floor(v.balance)
 return v
end
function M.active() return M.read()~=nil end
function M.save(v) local f=assert(fs.open(M.path,'w')); f.write(textutils.serializeJSON(v)); f.close() end
function M.on(credits) M.save({balance=math.floor(tonumber(credits) or M.STARTING)}) end
function M.off() if fs.exists(M.path) then fs.delete(M.path) end end
local function balance() return (M.read() or {balance=0}).balance end
local function set(n) local v=M.read() or {}; v.balance=n; M.save(v) end
-- One credit per new arcade game, from the pretend player.
function M.pay(price)
 local b=balance()
 if b<price then return false,'TEST MODE: NOT ENOUGH CREDITS. RUN house test on' end
 set(b-price); return true,'TEST MODE: PAID '..price..'. BALANCE '..(b-price)
end
-- The casino wallet, shaped like the live one: a player who is always signed in.
function M.wallet(name)
 local w={mode='test',title=(name or 'PINE CASINO')..' | TEST MODE - PRETEND CREDITS'}
 local s={name='TESTS',account='test-card',mascot='fox',balance=balance()}
 local function sync() s.balance=balance() end
 function w:refresh() sync(); return false end
 function w:session() sync(); return s end
 function w:begin(stake)
  sync(); if s.balance<stake then return nil,'Not enough credits' end
  set(s.balance-stake); sync(); return {stake=stake,account=s.account}
 end
 function w:increase(round,stake)
  sync(); if s.balance<stake then return false,'Not enough credits' end
  set(s.balance-stake); sync(); round.stake=round.stake+stake; return true
 end
 function w:settle(_,amount) set(balance()+amount); sync(); return true,s.balance end
 function w:refund(round) set(balance()+round.stake); sync(); return true end
 function w:retry() return true end
 -- The pretend player stays signed in; their credits stay for the next game.
 function w:cashout() sync(); return s.balance end
 return w
end
return M
