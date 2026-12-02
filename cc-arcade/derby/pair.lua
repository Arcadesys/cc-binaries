-- house pair: pairs this computer with the house bank so its messages are signed.
-- It shows a 6-digit code. At the house bank, press K and type that code.
local config=require('derby.config')
local sign=require('derby.sign')
local M={}
local function show(t,code,line,color)
 t.setBackgroundColor(colors.black); t.clear()
 t.setTextColor(colors.white); t.setCursorPos(2,2); t.write('PAIR WITH THE HOUSE BANK')
 local ok,big=pcall(require,'casino.bigtext')
 local text=code:sub(1,3)..' '..code:sub(4)
 if ok and big.width(text) then big.draw(t,2,4,text,colors.yellow,colors.black)
 else t.setTextColor(colors.yellow); t.setCursorPos(2,5); t.write(text) end
 t.setTextColor(colors.white)
 t.setCursorPos(2,8); t.write('At the house bank: press K,')
 t.setCursorPos(2,9); t.write('then type the code above.')
 t.setTextColor(color or colors.lightGray); t.setCursorPos(2,11); t.write(line or 'Waiting... Q stops.')
end
-- Returns true once the house bank confirms. Waits up to five minutes.
function M.run(c,t)
 c=c or config.read(); t=t or term.current()
 assert(c and c.role and c.role~='host','Set this computer up as a house cabinet, kiosk, wall or cashier first')
 config.network(c)
 -- Find the bank by the name it advertises (a saved ID is the fallback). Pairing saves
 -- its ID, so later a computer pretending to be the bank gets nothing sent to it. A fake
 -- that answers the lookup now can't finish pairing: it doesn't know the code.
 t.setBackgroundColor(colors.black); t.clear(); t.setCursorPos(2,2); t.setTextColor(colors.white); t.write('Looking for the house bank...')
 local saved=c.host; c.host=nil
 if not require('derby.client').find(c) then c.host=saved end
 assert(c.host,'No house bank found on the network. Start the house bank first.')
 local key,code=sign.newKey(),sign.newCode()
 local nonce=tostring(os.epoch('utc'))..':'..tostring(math.random(1,999999))
 local me=os.getComputerID()
 local offer=sign.pairOffer(key,code,me,c.role,nonce)
 local deadline=os.epoch('utc')+300000
 show(t,code)
 rednet.send(c.host,offer,sign.protocol)
 local timer=os.startTimer(2)
 while true do
  local e,a,b,p=os.pullEvent()
  if e=='timer' and a==timer then
   if os.epoch('utc')>deadline then show(t,code,'Timed out. Run house pair again.',colors.red); return false end
   rednet.send(c.host,offer,sign.protocol); timer=os.startTimer(2)
  elseif e=='rednet_message' and a==c.host and p==sign.protocol and sign.checkDone(key,b,me,nonce) then
   os.cancelTimer(timer); c.stationKey=key; config.write(c)
   show(t,code,'Paired. Messages are signed now.',colors.lime)
   return true
  elseif e=='char' and (a=='q' or a=='Q') then
   os.cancelTimer(timer); show(t,code,'Stopped. Not paired.',colors.orange); return false
  end
 end
end
return M
