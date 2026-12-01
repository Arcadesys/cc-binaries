-- Pay to play for the arcade (non-gambling) games: each new game costs M.price credits
-- from the house card in the drive. The house keeps the credit. A computer that is not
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
  return M.keepEvents(function()
   -- Finish any payment the house never acknowledged before taking another.
   pcall(credits.retry)
   local round,err=credits.beginRound(game,M.price,M.price,path)
   if not round then
    err=tostring(err or ''):gsub('^HOUSE: ','')
    if err:find('Insert') or err=='' then return false,'INSERT HOUSE CARD: '..M.price..' CREDIT PER GAME' end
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
-- A full-screen message for a game that can't start: big, yellow on black, on the
-- first colour monitor (or this computer). Waits for a key or touch, or 10 seconds.
function M.notice(message)
 local t=term.current()
 pcall(function() local m=peripheral.find('monitor',function(_,mon) return mon.isColor() end); if m then t=m end end)
 if t.setTextScale then pcall(t.setTextScale,1) end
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
