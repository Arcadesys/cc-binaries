-- Pay to play for the arcade (non-gambling) games: each new game costs M.price credits
-- from the signed-in player (derby/players.lua). Nobody signed in? pay() shows "WHO ARE
-- YOU?" first (casino/signin.lua). The house keeps the credit. A computer that is not
-- set up as a house station stays free to play, as do copies of a game installed
-- without the arcade.
--
-- coin.new(game [, opts]) returns pay(). pay() returns true when the game may start,
-- or false and a short message to show the player.
local M={price=1}
-- Money calls wait on the house over Rednet and drop other events while they wait.
-- Keep the game alive by putting back its timers, its own network messages and
-- anything else that isn't a press made while the payment was going through.
local DROP={key=true,key_up=true,char=true,mouse_click=true,mouse_up=true,mouse_drag=true,mouse_scroll=true,monitor_touch=true,paste=true}
local HOUSE='pine-derby-house-v1'
function M.keepEvents(fn)
 local raw=os.pullEvent; local seen={}
 os.pullEvent=function(filter)
  local e=table.pack(raw(filter))
  seen[#seen+1]=e
  return table.unpack(e,1,e.n)
 end
 local result=table.pack(pcall(fn))
 os.pullEvent=raw
 for _,e in ipairs(seen) do
  local house=e[1]=='rednet_message' and e[4]==HOUSE
  if not DROP[e[1]] and not house then os.queueEvent(table.unpack(e,1,e.n)) end
 end
 if not result[1] then error(result[2],0) end
 return table.unpack(result,2,result.n)
end
function M.new(game,opts)
 opts=opts or {}
 local test=opts.testmode or require('casino.testmode')
 if test.active() then return function() return test.pay(M.price) end end
 local config=opts.config or require('derby.config')
 if not config.read() then return function() return true,'FREE PLAY' end end
 local credits=opts.credits or require('credits')
 local path=opts.path
 return function()
  -- Nobody signed in on this cabinet: ask who is playing before taking a credit.
  if opts.signIn~=false and type(credits.client)=='function' and not (opts.card or require('derby.ui').card)() then
   local ok,p=pcall(function()
    return require('casino.signin').run(M.screen(),require('derby.players').directory(credits.client()),{title='PINE ARCADE'})
   end)
   if not (ok and p) then return false,'SIGN IN TO PLAY: '..M.price..' CREDIT PER GAME' end
  end
  return M.keepEvents(function()
   -- Finish any payment the house never acknowledged before taking another.
   pcall(credits.retry)
   local round,err=credits.beginRound(game,M.price,M.price,path)
   if not round then
    err=tostring(err or ''):gsub('^HOUSE: ','')
    if err:find('Sign in') or err=='' then return false,'SIGN IN TO PLAY: '..M.price..' CREDIT PER GAME' end
    if err:find('Not enough') then return false,'NOT ENOUGH CREDITS: VISIT THE CASHIER' end
    return false,err
   end
   -- The credit stays with the house: settle the round at zero. If the reply is lost
   -- the stake is already taken, so the game still starts and retry finishes it later.
   local ok,balance=pcall(credits.settleRound,round,0)
   if ok then return true,'PAID '..M.price..' CREDIT. BALANCE '..tostring(balance) end
   return true,'PAID '..M.price..' CREDIT'
  end)
 end
end
-- Prizes: coin.prizer(game [, opts]) returns award(value). Call it once when a game
-- ends, with the number casino/prizes.lua measures for that game. It pays the prize
-- in credits to the signed-in player (the cashier turns each credit into an iron
-- ingot) and returns iron, message. Free-play computers pay nothing and say nothing.
-- Wordle's prize is once a day per player on each computer (the word repeats all day).
M.paidPath='/casino-prizes-paid.json'
local function readPaid()
 local ok,v=pcall(function()
  if not fs.exists(M.paidPath) then return nil end
  local f=fs.open(M.paidPath,'r'); local text=f.readAll(); f.close()
  return textutils.unserializeJSON(text)
 end)
 return ok and type(v)=='table' and v or {}
end
local function writePaid(v) pcall(function() local f=fs.open(M.paidPath,'w'); f.write(textutils.serializeJSON(v)); f.close() end) end
local function today() return math.floor(os.epoch('utc')/86400000) end
function M.prizer(game,opts)
 opts=opts or {}
 local prizes=opts.prizes or require('casino.prizes')
 local test=opts.testmode or require('casino.testmode')
 local config=opts.config or require('derby.config')
 local function said(n) return ('YOU WON %d IRON! CASH IT AT THE CASHIER'):format(n) end
 return function(value)
  local iron=prizes.amount(game,value)
  if iron<=0 then return 0 end
  if test.active() then
   local v=test.read(); v.balance=v.balance+iron; test.save(v)
   return iron,'TEST MODE: WON '..iron..' PRETEND IRON'
  end
  if not config.read() then return 0 end
  local credits=opts.credits or require('credits')
  local card=(opts.card or require('derby.ui').card)()
  if not (card and card.account) then return 0,'SIGN IN TO COLLECT '..iron..' IRON' end
  local paid=readPaid()
  if prizes.daily(game) then
   paid[game]=paid[game] or {}
   if paid[game][card.account]==today() then return 0,'TODAY\'S PRIZE IS ALREADY PAID. COME BACK TOMORROW' end
  end
  return M.keepEvents(function()
   local round,err=credits.beginRound(game..'-prize',0,iron,card.path)
   if not round then return 0,'PRIZE NOT PAID: '..tostring(err or ''):gsub('^HOUSE: ','') end
   local ok=pcall(credits.settleRound,round,iron)
   if prizes.daily(game) then paid[game][card.account]=today(); writePaid(paid) end
   -- A lost reply is finished by credits.retry before the next game.
   return iron,said(iron)..(ok and '' or ' (CONFIRMING)')
  end)
 end
end
-- A full-screen message for a game that can't start: big, yellow on black, on the
-- first colour monitor (or this computer). Waits for a key or touch, or 10 seconds.
-- The screen a cabinet plays on: the first colour monitor, else this computer.
function M.screen()
 local t=term.current()
 pcall(function() local m=peripheral.find('monitor',function(_,mon) return mon.isColor() end); if m then t=m end end)
 if t.setTextScale then pcall(t.setTextScale,1) end
 return t
end
function M.notice(message)
 local t=M.screen()
 t.setBackgroundColor(colors.black); t.clear()
 local w,h=t.getSize()
 local lines={}
 for word in tostring(message):gmatch('%S+') do
  if #lines==0 or #lines[#lines]+#word+1>w-2 then lines[#lines+1]=word else lines[#lines]=lines[#lines]..' '..word end
 end
 lines[#lines+1]=''; lines[#lines+1]='TOUCH OR PRESS A KEY'
 local top=math.max(1,math.floor((h-#lines)/2)+1)
 for i,line in ipairs(lines) do
  t.setCursorPos(math.max(1,math.floor((w-#line)/2)+1),top+i-1)
  t.setTextColor(i<=#lines-2 and colors.yellow or colors.white); t.write(line)
 end
 local timer=os.startTimer(10)
 while true do
  local e,a=os.pullEvent()
  if e=='key' or e=='monitor_touch' or e=='mouse_click' or (e=='timer' and a==timer) then break end
 end
 t.setBackgroundColor(colors.black); t.clear(); t.setCursorPos(1,1)
end
return M
