local M={path='/house-config.json'}
function M.read()
 if not fs.exists(M.path) then return nil end
 local f=assert(fs.open(M.path,'r')); local c=textutils.unserializeJSON(f.readAll()); f.close(); return c
end
function M.write(c)
 local f=assert(fs.open(M.path,'w')); f.write(textutils.serializeJSON(c)); f.close()
end
-- Wired modems on this computer (never wireless): nobody types a modem name.
function M.wiredModems()
 local out={}
 for _,name in ipairs(peripheral.getNames and peripheral.getNames() or {}) do
  local m=peripheral.wrap(name)
  if m and type(m.isWireless)=='function' and not m.isWireless() and type(m.transmit)=='function' then out[#out+1]=name end
 end
 return out
end
-- Opens rednet on every wired modem; a wrong saved name is ignored.
function M.network(c)
 assert(c,'Run house setup first')
 local saved=c.modem and peripheral.wrap(c.modem)
 local opened=false
 if saved and type(saved.isWireless)=='function' and not saved.isWireless() then pcall(rednet.open,c.modem); opened=true end
 for _,name in ipairs(M.wiredModems()) do
  if pcall(rednet.open,name) then if not opened then c.modem=name end; opened=true end
 end
 assert(opened,'No wired modem on this computer. Put one on any side and connect it to the casino cable.')
end
-- The cashier's own items: a storage connection (RS Bridge, ME Bridge, a chest or a
-- drawer) and the drawers or chests players use. The house bank never touches items.
-- Drawers touching the computer need nothing else; farther ones need a wired modem.
-- Finds the cashier's items with no questions. Storage: an RS or ME Bridge, else the
-- chest/drawer holding the most iron. Then the one or two other chests, bins or
-- drawers players use: one box is both intake and payout; with two, a Mekanism bin
-- (or the first by name) is the intake. Anything less clear returns nil and a reason.
local SIDE={top=true,bottom=true,left=true,right=true,front=true,back=true}
local function isBridge(p) return type(p.exportItem)=='function' or type(p.exportItemToPeripheral)=='function' end
local function ironIn(p)
 local ok,items=pcall(p.list); local n=0
 if ok and type(items)=='table' then for _,it in pairs(items) do if it.name=='minecraft:iron_ingot' then n=n+it.count end end end
 return n
end
function M.findCashier(c,names,wrap)
 names=names or peripheral.getNames(); wrap=wrap or peripheral.wrap
 local bridges,boxes={},{}
 for _,n in ipairs(names) do
  local p=wrap(n)
  if p and isBridge(p) then bridges[#bridges+1]=n
  elseif p and type(p.pushItems)=='function' and type(p.list)=='function' then boxes[#boxes+1]=n end
 end
 table.sort(bridges); table.sort(boxes)
 local storage
 if #bridges>1 then return nil,'More than one RS/ME Bridge on the network' end
 if #bridges==1 then
  storage=bridges[1]
  -- A bridge reaches boxes by their network name; one touching the computer only
  -- has a side name, which the bridge would read as its own side.
  local named={}; for _,n in ipairs(boxes) do if not SIDE[n] then named[#named+1]=n end end
  if #named<#boxes and #named==0 then return nil,'Put a wired modem on the bin or chest (the bridge cannot reach it)' end
  boxes=named
 else
  local best,most=nil,0
  for _,n in ipairs(boxes) do local k=ironIn(wrap(n)); if k>most then best,most=n,k end end
  if not best then
   -- Drawers on the computer's sides, nothing else: the house keeps its iron in the
   -- pay-in drawer and pays out from it.
   if #boxes<1 or #boxes>2 then return nil,'Put a drawer on each side of the computer' end
   c.storage,c.intake,c.payout=boxes[1],boxes[1],boxes[2] or boxes[1]
   return c
  end
  storage=best
  local rest={}; for _,n in ipairs(boxes) do if n~=best then rest[#rest+1]=n end end
  boxes=rest
 end
 if #boxes==0 then return nil,'No bin or chest for players found' end
 if #boxes>2 then return nil,'Too many chests on the network to guess ('..#boxes..')' end
 local intake,payout=boxes[1],boxes[2] or boxes[1]
 if #boxes==2 and boxes[2]:find('bin') and not boxes[1]:find('bin') then intake,payout=boxes[2],boxes[1] end
 c.storage,c.intake,c.payout=storage,intake,payout
 return c
end
-- Where a box is, as the player standing at the screen sees it.
local WHERE={left='YOUR RIGHT',right='YOUR LEFT',top='ON TOP',bottom='BELOW',back='BEHIND'}
function M.where(n) return WHERE[n] or tostring(n) end
-- Swaps pay-in and pay-out (the house iron goes with pay-in).
function M.swapCashier(c)
 if c.storage==c.intake then c.storage=c.payout end
 c.intake,c.payout=c.payout,c.intake
end
-- No questions: finds everything, or says what to change and stops.
function M.setupCashier(c)
 local ok,why=M.findCashier(c)
 if not ok then error('Cashier: '..why..', then run house cashier again.',0) end
 return c
end
function M.setup(role,modem,host)
 assert(role=='host' or role=='station' or role=='display' or role=='cashier','Role: host, station, display or cashier')
 assert(not M.read(),'Configuration exists; back up and remove /house-config.json to reconfigure')
 local c={role=role,modem=modem}
 M.network(c)
 if role=='host' then
  c.clients={}; c.keys={}
  c.enabled=false; c.acceptV1=false
  c.currency=require('derby.currency').iron()
 else
  c.host=tonumber(host)
  if role=='cashier' then M.setupCashier(c) end
 end
 M.write(c); print('Saved '..M.path..'. Run house '..role)
end
return M
