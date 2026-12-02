local M={path='/house-config.json'}
function M.read()
 if not fs.exists(M.path) then return nil end
 local f=assert(fs.open(M.path,'r')); local c=textutils.unserializeJSON(f.readAll()); f.close(); return c
end
function M.write(c)
 local f=assert(fs.open(M.path,'w')); f.write(textutils.serializeJSON(c)); f.close()
end
function M.network(c)
 assert(c and c.modem,'Run house setup first')
 local modem=assert(peripheral.wrap(c.modem),'Configured modem missing')
 assert(modem.isWireless and not modem.isWireless(),'Use the house wired modem')
 rednet.open(c.modem)
end
-- The cashier's own items: a storage connection (RS Bridge, ME Bridge or a chest) and
-- the two chests players use. The house bank never touches items.
function M.askCashier(c,ask)
 -- Shows what is on the network, numbered: type a number or a name.
 local found={}
 for _,n in ipairs(peripheral.getNames()) do
  local p=peripheral.wrap(n)
  if p and (type(p.pushItems)=='function' or type(p.exportItem)=='function' or type(p.exportItemToPeripheral)=='function') then found[#found+1]=n end
 end
 table.sort(found)
 if #found>0 then
  print('Storage on the network:')
  for i,n in ipairs(found) do print(' '..i..'  '..n) end
 end
 ask=ask or function(label)
  write(label..': '); local a=read() or ''
  return found[tonumber(a)] or a
 end
 c.storage=ask('House storage (RS Bridge, ME Bridge or chest name)')
 c.intake=ask('Intake chest (players put iron in)')
 c.payout=ask('Payout chest (players take iron out)')
 assert(c.storage~=c.intake and c.storage~=c.payout and c.intake~=c.payout,'Storage, intake and payout must be different')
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
 local c={role=role,modem=modem or (write('Wired modem name: ') and read())}
 M.network(c)
 if role=='host' then
  -- The bank keeps data only. Computers join it by pairing (K on the bank).
  c.clients={}; c.keys={}
  c.enabled=false; c.acceptV1=false
  c.currency=require('derby.currency').iron()
 else
  -- The bank advertises itself: pairing finds it by name and saves its ID, so the ID
  -- here is optional.
  c.host=tonumber(host)
  if role=='cashier' then M.askCashier(c) end
 end
 M.write(c); print('Saved '..M.path..'. Run house '..role)
end
return M
