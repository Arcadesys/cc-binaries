local M={path='/house-config.json'}
function M.read()
 if not fs.exists(M.path) then return nil end
 local f=assert(fs.open(M.path,'r')); local c=textutils.unserializeJSON(f.readAll()); f.close(); return c
end
function M.write(c)
 local f=assert(fs.open(M.path,'w')); f.write(textutils.serializeJSON(c)); f.close()
end
-- Every wired modem on this computer (cable side or full block), so nobody types a
-- modem name. A wireless modem is never used: the casino is one wired network.
function M.wiredModems()
 local out={}
 for _,name in ipairs(peripheral.getNames and peripheral.getNames() or {}) do
  local m=peripheral.wrap(name)
  if m and type(m.isWireless)=='function' and not m.isWireless() and type(m.transmit)=='function' then out[#out+1]=name end
 end
 return out
end
-- Opens rednet on the wired modem(s). A saved name that is gone or wrong is ignored:
-- any wired modem attached reaches the same network.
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
-- drawer) and the two chests players use. The house bank never touches items.
-- Each one needs a wired modem on it, switched on (right-click it: it turns red).
local function contents(p)
 if type(p.list)~='function' then return 'bridge' end
 local ok,items=pcall(p.list)
 if not ok or type(items)~='table' then return '?' end
 local iron,other=0,0
 for _,it in pairs(items) do
  if it.name=='minecraft:iron_ingot' then iron=iron+it.count else other=other+it.count end
 end
 if iron==0 and other==0 then return 'empty' end
 local s={}
 if iron>0 then s[#s+1]=iron..' iron' end
 if other>0 then s[#s+1]=other..' other' end
 return table.concat(s,', ')
end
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
  if not best then return nil,'No RS Bridge and no iron in any chest' end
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
-- Auto first; the questions only when the network is unclear.
function M.setupCashier(c)
 local ok,why=M.findCashier(c)
 if ok then
  print('Storage: '..c.storage)
  if c.intake==c.payout then print('Players use: '..c.intake..' (in and out)')
  else print('Iron in:  '..c.intake); print('Iron out: '..c.payout) end
  return c
 end
 print('Could not set up storage by itself: '..why)
 return M.askCashier(c)
end
function M.askCashier(c,ask)
 -- Shows what is on the network, numbered, with what is inside each one, so the
 -- chests can be told apart: type a number or a name.
 local found={}
 for _,n in ipairs(peripheral.getNames()) do
  local p=peripheral.wrap(n)
  if p and (type(p.pushItems)=='function' or type(p.exportItem)=='function' or type(p.exportItemToPeripheral)=='function') then found[#found+1]=n end
 end
 table.sort(found)
 if #found>0 then
  print('Storage on the network:')
  for i,n in ipairs(found) do print(' '..i..'  '..n..'  ('..contents(peripheral.wrap(n))..')') end
 else
  print('No chests found. Put a wired modem on each chest and drawer and right-click it.')
 end
 ask=ask or function(label)
  write(label..': '); local a=read() or ''
  return found[tonumber(a)] or a
 end
 c.storage=ask('House storage (drawer, chest or RS/ME Bridge)')
 c.intake=ask('Intake chest (players put iron in)')
 c.payout=ask('Payout chest (players take iron out; Enter = same box)')
 if c.payout=='' then c.payout=c.intake end
 assert(c.storage~=c.intake and c.storage~=c.payout,'Storage must differ from the player chests')
 local function has(p,m) return type(p[m])=='function' end
 local st=assert(peripheral.wrap(c.storage),'Not found: '..c.storage)
 assert((has(st,'list') and has(st,'pushItems')) or has(st,'exportItem') or has(st,'exportItemToPeripheral'),'Not storage: '..c.storage)
 for _,name in ipairs({c.intake,c.payout}) do
  local p=assert(peripheral.wrap(name),'Not found: '..name); assert(has(p,'list') and has(p,'pushItems'),'Not a chest: '..name)
 end
 return c
end
function M.setup(role,modem,host)
 assert(role=='host' or role=='station' or role=='display' or role=='cashier','Role: host, station, display or cashier')
 assert(not M.read(),'Configuration exists; back up and remove /house-config.json to reconfigure')
 -- The modem name is optional: network() finds any wired modem by itself.
 local c={role=role,modem=modem}
 M.network(c)
 if role=='host' then
  -- The bank keeps data only. Computers on the cable join it by themselves.
  c.clients={}; c.keys={}
  c.enabled=false; c.acceptV1=false
  c.currency=require('derby.currency').iron()
 else
  -- The bank advertises itself and computers find it by name, so the ID here is optional.
  c.host=tonumber(host)
  if role=='cashier' then M.setupCashier(c) end
 end
 M.write(c); print('Saved '..M.path..'. Run house '..role)
end
return M
