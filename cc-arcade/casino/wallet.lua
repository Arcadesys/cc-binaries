-- Where credits come from, shared by the Pine3D casino games. Live play uses the house:
-- the signed-in player (derby/players.lua) names an account, each round reserves its
-- stake and largest possible return, then settles. w:signIn(t) shows "WHO ARE YOU?"
-- (casino/signin.lua); w.busy is true while it is up, so the game must not draw.
-- Exhibition play (the Arcade install, or any computer not in the house) is free play:
-- a local practice meter that never touches the house and tops itself back up to 100
-- whenever it runs low, so nobody is ever told to visit a cashier.
local M={}
local STARTING=100
M.TOPUP=50 -- below this the free-play meter refills (the largest Jack bet is 50)
function M.exhibition(name)
 local w={mode='exhibition',title=(name or 'PINE CASINO')..' | FREE PLAY'}
 local s={name='PRACTICE',balance=STARTING}
 function w:refresh() return false end
 local open=0 -- rounds begun and not yet settled: never top up mid-round
 function w:session() if open==0 and s.balance<M.TOPUP then s.balance=STARTING end; return s end
 function w:begin(stake)
  if s.balance<stake then return nil,'Not enough credits' end
  s.balance=s.balance-stake; open=open+1; return {stake=stake}
 end
 function w:increase(round,stake)
  if s.balance<stake then return false,'Not enough credits' end
  s.balance=s.balance-stake; round.stake=round.stake+stake; return true
 end
 function w:settle(_,amount) s.balance=s.balance+amount; open=math.max(0,open-1); return true,s.balance end
 function w:refund(round) s.balance=s.balance+round.stake; open=math.max(0,open-1); return true end
 function w:retry() return true end
 function w:cashout() local had=s.balance; s.balance=STARTING; open=0; return had end
 return w
end
-- game: ledger game id; name: title; credits: the arcade credits module;
-- card: returns the signed-in player, if any (derby/ui.card).
function M.live(game,name,credits,card)
 credits=credits or require('credits')
 card=card or require('derby.ui').card
 local w={mode='live',title=name or 'PINE CASINO'}
 local current,waiting
 local function same(a,b) return a and b and a.path==b.path and a.account==b.account end
 -- Re-reads the drive. Returns true when the inserted card changed.
 function w:refresh()
  local c=card()
  if same(c,current) or (not c and not current) then return false end
  if current then credits.unlock(current.path) end
  current=nil; w.problem=nil
  if c and c.account then
   local ok,err=pcall(function()
    credits.lock(c.path); c.name=credits.getName(c.path) or 'PLAYER'; c.balance=credits.get(c.path)
   end)
   if ok then current=c else credits.unlock(c.path); w.problem=tostring(err):gsub('^HOUSE: ','') end
  end
  return true
 end
 -- "WHO ARE YOU?" on t. Returns true when someone signed in.
 function w:signIn(t)
  w.busy=true
  local ok,p=pcall(function()
   return require('casino.signin').run(t,require('derby.players').directory(credits.client()),{title=w.title})
  end)
  w.busy=false
  w:refresh()
  if not ok then w.problem=tostring(p); return false end
  return p~=nil
 end
 function w:session() return current end
 function w:begin(stake,maximum)
  if not current then return nil,'Sign in first' end
  local round,err,context=credits.beginRound(game,stake,maximum,current.path)
  if not round then waiting=context and context.request; return nil,err,context end
  waiting=nil
  current.balance=current.balance-stake
  return round
 end
 -- Raise the stake mid-round (double down, split); maximum covers the new best case.
 function w:increase(round,stake,maximum)
  local ok,err,context=credits.increaseRound(round,stake,maximum)
  if not ok then
   waiting=context and context.request or {op='increase',account=round.account,round=round.round,stake=stake,maximum=maximum}
   return false,err,context
  end
  waiting=nil
  if current and current.account==round.account then current.balance=current.balance-stake end
  return true
 end
 -- Settles even if the card was pulled mid-spin: the round names its own account.
 function w:settle(round,amount)
  local ok,balance=pcall(credits.settleRound,round,amount)
  if not ok then waiting={op='settle',round=round.round,account=round.account,amount=amount}; return false,tostring(balance) end
  waiting=nil
  if current and current.account==round.account then current.balance=balance end
  return true,balance
 end
 -- Hands a round's whole stake back (a cancelled table).
 function w:refund(round)
  local ok,err=pcall(credits.refundRound,round)
  if not ok then waiting={op='refund',round=round.round,account=round.account}; return false,tostring(err) end
  waiting=nil
  if current and current.account==round.account then current.balance=current.balance+round.stake end
  return true
 end
 function w:retry()
  local ok,r,account,context=credits.retry()
  local request=context and context.request
  local matches=true
  if waiting then
   matches=request~=nil
   for key,value in pairs(waiting) do if not request or request[key]~=value then matches=false end end
  end
  context=context or {}; context.matches=matches
  -- The durable request identifies this receipt's account, including retries
  -- after a restart. The card currently in the drive may belong to someone else.
  if current and current.account==account then
   if context.balance~=nil then current.balance=context.balance
   elseif ok and r and r.balance then current.balance=r.balance end
  end
  -- Its balance is valid for its own account, but a recovered increase is not
  -- acknowledgement of a later blocked settlement. Keep that wait unresolved.
  if not matches then return false,'Recovered a different operation; cashier review is required',context end
  if ok or (context.status and context.status~='open' and not context.pending) then waiting=nil end
  return ok,r,context
 end
 -- Signs the player out. The balance stays on the account for the cashier or another game.
 function w:cashout()
  local c=current; if not c then return nil end
  credits.unlock(c.path); current=nil
  require('derby.players').signOut()
  return c.balance
 end
 return w
end
-- A casino cabinet: live play for the signed-in player, and SIGN IN and PRACTICE
-- buttons when nobody is (or the house is offline). Practice is the free-play meter: it
-- never talks to the house and pays no iron. It ends when someone signs in, or after
-- 3 minutes idle.
-- Each round remembers which side it began on, so a round started in practice always
-- settles in practice.
M.IDLE=180000
function M.house(game,name,credits,card)
 local live=M.live(game,name,credits,card)
 local prac=M.exhibition(name)
 prac.title=(name or 'PINE CASINO')..' | PRACTICE'
 local w={mode='live',title=live.title,practicing=false}
 local open,last=0,0
 local function now() return os.epoch('utc') end
 local function use(on)
  w.practicing=on; w.mode=on and 'exhibition' or 'live'; w.title=on and prac.title or live.title
  if on then prac:cashout() end -- a fresh meter every time
 end
 local function explain()
  local p=live.problem
  if p and tostring(p):lower():find('offline') then w.problem='HOUSE OFFLINE: TAP PRACTICE TO PLAY FOR FUN'
  elseif p then w.problem=p
  elseif not live:session() then w.problem='WHO ARE YOU? TAP SIGN IN, OR PRACTICE'
  else w.problem=nil end
 end
 function w:refresh()
  local changed=live:refresh()
  if w.practicing and live:session() and open==0 then use(false); changed=true end
  explain(); return changed
 end
 function w:session()
  if w.practicing then
   if open==0 and now()-last>M.IDLE then use(false); explain(); return live:session() end
   return prac:session()
  end
  return live:session()
 end
 function w:signIn(t)
  w.busy=true; local ok=live:signIn(t); w.busy=false
  if ok and w.practicing and open==0 then use(false) end
  explain(); return ok
 end
 -- Starts practice. Not while a player is signed in and the house is working.
 function w:practice()
  if live:session() then return false end
  use(true); last=now(); return true
 end
 function w:begin(stake,maximum)
  if w.practicing then
   local r,err=prac:begin(stake,maximum)
   if r then r.practice=true; open=open+1; last=now() end
   return r,err
  end
  local r,err,context=live:begin(stake,maximum)
  if not r and tostring(err or ''):lower():find('offline') then live.problem='House offline'; explain() end
  return r,err,context
 end
 function w:increase(round,stake,maximum)
  if round.practice then last=now(); return prac:increase(round,stake) end
  return live:increase(round,stake,maximum)
 end
 function w:settle(round,amount)
  if round.practice then open=math.max(0,open-1); last=now(); return prac:settle(round,amount) end
  return live:settle(round,amount)
 end
 function w:refund(round)
  if round.practice then open=math.max(0,open-1); return prac:refund(round) end
  return live:refund(round)
 end
 function w:retry() return live:retry() end
 function w:cashout()
  if w.practicing then return prac:cashout() end
  return live:cashout()
 end
 explain()
 return w
end
return M
