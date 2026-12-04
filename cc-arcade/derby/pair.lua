-- house pair: joins the house bank again now, with a new key. Never needed: every
-- cabinet, kiosk, race wall and cashier finds the bank and joins by itself.
local config=require('derby.config')
local M={}
function M.run(c,t)
 c=c or config.read(); t=t or term.current()
 assert(c and c.role and c.role~='host','Set this computer up as a house cabinet, kiosk, wall or cashier first')
 config.network(c)
 local client=require('derby.client')
 t.setBackgroundColor(colors.black); t.clear(); t.setCursorPos(2,2); t.setTextColor(colors.white); t.write('Looking for the house bank...')
 c.stationKey=nil
 client.find(c,true)
 local ok=c.host and client.join(c)
 config.write(c)
 t.setCursorPos(2,4)
 if ok then t.setTextColor(colors.lime); t.write('Joined the house bank (computer '..c.host..').')
 else t.setTextColor(colors.red); t.write(c.host and 'The house bank did not answer.' or 'No house bank on the network.') end
 t.setTextColor(colors.white)
 return ok and true or false
end
return M
