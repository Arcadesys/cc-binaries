local ui=require('derby.ui')
local currency=require('derby.currency')
local players=require('derby.players')
local M={}
local slots=require('derby.cage').slots
-- Clears the screen and returns put(text,color,small): big letters where they fit, else
-- normal text broken between words. put('') leaves a gap.
local function bigPage(t)
 local big=require('casino.bigtext')
 local w=t.getSize(); t.setBackgroundColor(colors.black); t.clear()
 local y=2
 return function(text,col,small)
  local bw=not small and big.width(text)
  if text=='' then y=y+1
  elseif bw and bw<=w then big.draw(t,math.floor((w-bw)/2)+1,y,text,col,colors.black); y=y+3
  else for _,part in ipairs(require('derby.cage').wrap(text,w-2)) do ui.line(t,y,' '..part,col); y=y+1 end end
 end
end
-- The deposit can't start: say in big words where the items go, and where some were seen.
-- seen comes from till:findDeposit.
function M.whereIron(t,c,name,amount,seen)
 if not ui.usable(t) then return end
 local where=require('derby.config').where
 local put=bigPage(t)
 put('PUT '..amount..' '..name,colors.yellow); put('IN THE BOX',colors.yellow); put(where(c.intake),colors.lime)
 put('Yours in there now: '..seen.intake,colors.white,true)
 if (seen.house or 0)>0 then put('House iron in there: '..seen.house..'. Add yours to it.',colors.orange,true) end
 if seen.wrong then put('It holds '..currency.label(seen.wrong)..'. Only plain '..name..' counts.',colors.orange,true) end
 for i,e in ipairs(seen.elsewhere) do
  if i>2 then break end
  put(e.count..' '..name..' in the box '..where(e.name)..(e.house and ': that is the house\'s own.' or ': move it over.'),colors.orange,true)
 end
 put('',nil); put('Any key or tap: back',colors.white,true)
 repeat local e=os.pullEvent() until e=='key' or e=='monitor_touch' or e=='mouse_click'
end
-- Big words: which drawer takes iron in and which pays out. X swaps them.
function M.sides(t,c)
 local cfg=require('derby.config')
 if not (c and c.intake) or not ui.usable(t) then return end
 local put=bigPage(t)
 if c.intake==c.payout then put('IN AND OUT',colors.lime); put(cfg.where(c.intake),colors.lime)
 else put('PAY IN',colors.lime); put(cfg.where(c.intake),colors.lime); put(''); put('PAY OUT',colors.orange); put(cfg.where(c.payout),colors.orange) end
 if c.intake~=c.payout then put('X: swap in and out',colors.yellow,true); put('Any other key: start',colors.white,true)
 else put('Any key: start',colors.white,true) end
 while true do
  local e,a=os.pullEvent()
  if e=='key' and a==keys.x and c.intake~=c.payout then cfg.swapCashier(c); cfg.write(c); return M.sides(t,c)
  elseif e=='key' or e=='monitor_touch' or e=='mouse_click' then return end
 end
end
function M.run(client,t,till)
 -- The cashier moves the items itself; the house bank only keeps the numbers.
 local c=client.config
 if c and not c.storage and not till then
  require('derby.config').setupCashier(c); require('derby.config').write(c)
 end
 local function sides() M.sides(t,c) end
 if c and not till then sides() end
 till=till or require('derby.till').new(client,c)
 local amounts={5,10,20,64}; local index=1; local status=''; local review
 local card,balance,anim
 local cage
 local policy,entries,selected=nil,{},1
 local apiVersion
 local reviewItem,reviewUnits,reviewBalance,reviewFrom
 local count,signIn
 local restart -- WHO ARE YOU? used the loop's events: start its timer again
 local function refresh()
  local info=client:read({op='currency'})
  apiVersion=info.ok and info.apiVersion or nil
  policy=info.ok and info.apiVersion==2 and info.policy or nil
  entries={}
  if policy then for id,e in pairs(policy.entries) do if e.depositEnabled or e.redeemEnabled then entries[#entries+1]=id end end; table.sort(entries) end
  if selected>#entries then selected=1 end
  card=ui.card(); balance=nil
  if card and card.account then
   local r=client:read({op='lookup',account=card.account}); balance=r.ok and r.balance or nil; if not r.ok then status=r.error end
  end
 end
 local function draw()
  if not ui.usable(t) then return end
  cage=cage or require('derby.cage').new(t)
  local now=os.epoch('utc')/1000
  local dx,hide=0,false
  if anim then
   local u=(now-anim.t0)/anim.dur
   if u>=1 then anim=nil
   else dx=(anim.op=='deposit' and u or 1-u)*7.5; hide=anim.op=='deposit' and u>.85 end
  end
  local entry=policy and policy.entries[entries[selected]]
  local rate=entry and (currency.label(entry.itemId)..' = '..entry.unitsPerItem..' CREDIT'..(entry.unitsPerItem==1 and '' or 'S')) or nil
  local v={rate=rate,balance=balance,count=review and (review.amount or review.requestedItems) or amounts[index],dx=dx,hidePile=hide,status=status,
   info=(card and ('PLAYER '..tostring(card.name or card.account)) or 'WHO ARE YOU? Press S or tap to sign in')..'  |  Balance: '..tostring(balance or '--')}
  if review then
   if review.op=='exchange' then
    v.prompt=review.direction:upper()..' '..review.requestedItems..' '..currency.label(reviewItem)..'?'
    v.hint=reviewUnits..' credits; balance '..reviewBalance..'  Enter: confirm  Backspace: cancel'
   else v.prompt=review.op:upper()..' '..review.amount..' DIAMONDS?'; v.hint='Enter: confirm  Backspace: cancel' end
   v.options={'CONFIRM','','CANCEL'}
  else
   v.prompt=(entry and (currency.label(entry.itemId)..'  [Up/Down]  ') or '')..'Amount: '..amounts[index]..'  [Left/Right]'
   v.hint='S Sign in  O Out  H History  F Count  X Boxes'
   v.options={'DEPOSIT',tostring(amounts[index]),'WITHDRAW'}
  end
  cage:draw(v)
 end
 -- "WHO ARE YOU?": pick a name or sign up a new player (casino/signin.lua).
 function signIn()
  restart=true
  local ok,p=pcall(require('casino.signin').run,t,players.directory(client),{title='PINE CASINO CASHIER'})
  status=ok and (p and ('Hello '..p.name..'. Pick DEPOSIT or WITHDRAW.') or '') or tostring(p)
  refresh()
 end
 local function choose(op)
  if not ui.usable(t) then return end
  refresh()
  if apiVersion~=1 and apiVersion~=2 then status='Currency policy unavailable; retry when connected'; return end
  if not (card and card.account) then signIn(); return end
  if not balance then status='House bank unavailable; try again'; return end
  if policy then
   local id=entries[selected]; local e=id and policy.entries[id]
   local direction=op=='deposit' and 'deposit' or 'redeem'
   if not e or not e[direction=='deposit' and 'depositEnabled' or 'redeemEnabled'] then status='This item is disabled for '..direction; return end
   local ok,units=pcall(currency.quote,e,amounts[index],policy)
   if not ok then status='Choose fewer items; configured transfer limit exceeded'; return end
   -- Check the items are really there before asking the bank.
   local name=currency.label(e.itemId)
   reviewFrom=nil
   if direction=='deposit' then
    local okFind,from,seen=pcall(till.findDeposit,till,e,amounts[index])
    if not okFind then status=tostring(from); return end
    if not from then
     restart=true; M.whereIron(t,c,name,amounts[index],seen)
     status='Pay-in box: '..require('derby.config').where(c.intake)..'. Then DEPOSIT.'
     return
    end
    reviewFrom=from; status=''
   else
    local okCount,have=pcall(till.storageCount,till,e)
    if not okCount then status=tostring(have); return end
    if have<amounts[index] then status='House storage has only '..have..' '..name..'. Ask the operator.'; return end
   end
   reviewItem=e.itemId; reviewUnits=units; reviewBalance=balance+(direction=='deposit' and reviewUnits or -reviewUnits)
   review={op='exchange',apiVersion=2,account=card.account,direction=direction,entryId=id,
    requestedItems=amounts[index],policyId=policy.policyId,policyRevision=policy.revision}
  else review={op=op,account=card.account,amount=amounts[index]} end
 end
 -- The player's record: lifetime totals and the last 10 games. Any key or tap goes back.
 local function history()
  if not ui.usable(t) then return end
  refresh()
  if not (card and card.account) then status='Sign in first to see your history'; return end
  local r=client:read({op='history',account=card.account})
  if not r.ok then status=r.error; return end
  local w=t.getSize()
  local function signed(n) return (n>0 and '+' or '')..tostring(n) end
  ui.clear(t,'HISTORY: '..tostring(r.name or card.account))
  local tt=r.totals
  ui.line(t,3,' Balance '..tostring(r.balance)..'   Games '..tt.games)
  ui.line(t,4,' Bet '..tt.bet..'   Won '..tt.won)
  ui.line(t,5,' Net '..signed(tt.net)..'   Best win '..signed(tt.biggest),tt.net>=0 and colors.lime or colors.orange)
  ui.line(t,7,' LAST '..#r.recent..(#r.recent==1 and ' GAME' or ' GAMES'),colors.yellow)
  for i,g in ipairs(r.recent) do
   local net=(g.paid or 0)-(g.stake or 0)
   local what=g.kind=='refund' and 'REFUND' or g.kind=='prize' and 'PRIZE' or (net>0 and 'WON' or net<0 and 'LOST' or 'EVEN')
   local game=string.upper(tostring(g.game or '?')):sub(1,8)
   local line=' '..game..string.rep(' ',9-#game)..what..string.rep(' ',7-#what)..signed(net)
   if g.detail and #line+3+#g.detail<=w then line=line..'  '..g.detail end
   ui.line(t,7+i,line,net>0 and colors.lime or (net<0 and colors.orange or colors.white))
  end
  local _,h=t.getSize(); ui.line(t,h,' Any key or tap: back',colors.black,colors.yellow)
  repeat local e=os.pullEvent() until e=='key' or e=='monitor_touch' or e=='mouse_click'
 end
 -- F: count the iron in house storage and tell the bank (it backs the credits).
 -- keep: at start, iron players left in a shared pay-in drawer stays theirs.
 function count(keep)
  local ok,r,stock=pcall(till.count,till,policy,keep)
  if not ok then status=tostring(r); return end
  if r.ok then
   local parts={}; for id,n in pairs(stock) do parts[#parts+1]=n..' '..id end
   status='Counted '..table.concat(parts,', ')..'. Bank backing: '..tostring(r.bank)
  else status=r.error end
 end
 local function confirm()
  if not ui.usable(t) then return end
  if not review then return end
  local current=ui.card()
  if not current or current.account~=review.account then status='Player changed. Transfer not sent.'; review=nil; return end
  local r=till:cash(review,reviewFrom)
  players.touch()
  status=r.ok and ('Transferred '..tostring(r.confirmedItems or r.moved or 0)..' items; balance '..tostring(r.balance)) or r.error
  if r.ok and (r.confirmedItems or r.moved or 1)>0 then anim={op=(review.op=='exchange' and review.direction=='redeem') and 'withdraw' or (review.op=='exchange' and 'deposit' or review.op),t0=os.epoch('utc')/1000,dur=.9} end
  review=nil; refresh()
 end
 refresh()
 -- A transfer left over from before a restart is finished first.
 if till:waiting() then local r=till:retry(); status=r.ok and 'Finished the last transfer' or r.error; refresh()
 elseif policy then count(true) end
 draw(); local timer=os.startTimer(.1); local ticks=0
 while true do
  local e,a,b,c=os.pullEvent()
  if e=='timer' and a==timer then ticks=ticks+1; if ticks%10==0 then refresh() end; timer=os.startTimer(.1)
  elseif e=='key' then
   if a==keys.q then return elseif a==keys.backspace then review=nil
   elseif a==keys.enter then confirm()
   elseif a==keys.r then local r=till:retry(); status=r.ok and 'Request acknowledged; check balance' or r.error; refresh()
   elseif a==keys.f and not review then count()
   elseif not review then
    if policy and #entries>0 and a==keys.up then selected=(selected-2)%#entries+1 elseif policy and #entries>0 and a==keys.down then selected=selected%#entries+1 elseif a==keys.left then index=(index-2)%#amounts+1 elseif a==keys.right then index=index%#amounts+1
    elseif a==keys.s or a==keys.n then signIn()
    elseif a==keys.o then players.signOut(); status='Signed out'; refresh()
    elseif a==keys.x then sides(); restart=true; refresh(); if policy then count(true) end elseif a==keys.h then history() elseif a==keys.d then choose('deposit') elseif a==keys.w then choose('withdraw') end
   end
  elseif e=='monitor_touch' or e=='mouse_click' then
   local w,h=t.getSize()
   -- Nobody signed in: any tap opens WHO ARE YOU?
   if not (card and card.account) and not review then signIn()
   elseif c<=2 and not review then history()
   elseif c>=h-1 then
    local slot; for i,s in ipairs(slots(w)) do if b>=s.x1 and b<=s.x2 then slot=i end end
    if review then if slot==1 then confirm() elseif slot==3 then review=nil end
    elseif slot==1 then choose('deposit') elseif slot==2 then index=index%#amounts+1 elseif slot==3 then choose('withdraw') end
   end
  end
  if restart then restart=false; timer=os.startTimer(.1) end
  draw()
 end
end
return M
