-- House cards. A card is a floppy disk holding house-card.json: the account name and a
-- long random secret key. The host keeps only a hash of the key plus the disk's own ID
-- (the number Minecraft gives the floppy), so a card is accepted only when both match.
-- A hand-written card naming someone else's account has no key, and copying the file
-- onto another floppy changes the disk ID.
local sha256=require('derby.sha256')
local M={file='house-card.json'}
local function cardPath(path) return path..'/'..M.file end
-- Returns {account=, key=} from a mounted disk, or nil.
function M.read(path)
 if type(path)~='string' or not fs.exists(cardPath(path)) then return nil end
 local f=fs.open(cardPath(path),'r'); if not f then return nil end
 local ok,v=pcall(textutils.unserializeJSON,f.readAll()); f.close()
 if not ok or type(v)~='table' then return nil end
 return {account=type(v.account)=='string' and v.account or nil,key=type(v.key)=='string' and v.key or nil}
end
function M.write(path,data)
 local f=assert(fs.open(cardPath(path),'w'))
 f.write(textutils.serializeJSON({account=data.account,key=data.key})); f.close()
end
-- 32 hex characters (128 bits) from the computer's random source.
function M.newKey()
 local out={}
 for i=1,32 do out[i]=string.format('%x',math.random(0,15)) end
 return table.concat(out)
end
local hashes={} -- the same card is hashed once per run
function M.hash(key)
 if not hashes[key] then hashes[key]=sha256.hex('pine-house-card:'..key) end
 return hashes[key]
end
function M.validHash(h) return type(h)=='string' and #h==64 and h:match('^[0-9a-f]+$')~=nil end
function M.validDisk(id) return type(id)=='number' and id==id and id>=0 and id%1==0 end
-- Credentials are kept in this computer's memory only (never written to its disk), so a
-- round can still look up a balance after its card is pulled. A card in a drive always
-- wins over the memory, so a forged card naming a remembered account is still refused.
local remembered={}
function M.credential(account)
 if type(account)~='string' then return nil end
 local found
 pcall(function()
  for _,name in ipairs(peripheral.getNames()) do
   if peripheral.getType(name)=='drive' then
    local path=disk.getMountPath(name)
    local c=path and M.read(path)
    if c and c.account==account then found={key=c.key,disk=disk.getID(name)}; return end
   end
  end
 end)
 if found then
  if found.key then remembered[account]=found end
  return found
 end
 return remembered[account]
end
return M
