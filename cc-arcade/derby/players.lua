-- Players. There are no cards any more: each player picks a five letter word (like
-- Wordle) when they first sign up. The word is their name at every table and their
-- account at the house bank. It is not a secret: this is a private server, and any
-- casino screen can list every player so you just tap your own name.
--
-- Who is playing on this computer is kept in /casino-player.json, so it carries from
-- game to game on a cabinet. Nobody stays signed in for ever: after IDLE without a
-- bet, a cash in or a cash out, the next person sees "WHO ARE YOU?" again.
local M={path='/casino-player.json',IDLE=180000}
M.LETTERS=5

-- 'CRANE' -> 'crane' (the account), or nil and why not.
function M.account(word)
 if type(word)~='string' then return nil,'TYPE A FIVE LETTER WORD' end
 if #word~=M.LETTERS or not word:match('^%a+$') then return nil,'TYPE A FIVE LETTER WORD' end
 return word:lower()
end
function M.name(word) return tostring(word):upper() end
-- A mascot id: short lowercase letters ('fox'). The list itself is casino/mascots.lua.
function M.validMascot(id) return type(id)=='string' and #id>=1 and #id<=12 and id:match('^%l+$')~=nil end

local function now() return os.epoch('utc') end
local function read()
 if not (fs and fs.exists(M.path)) then return nil end
 local ok,v=pcall(function()
  local f=fs.open(M.path,'r'); local text=f.readAll(); f.close()
  return textutils.unserializeJSON(text)
 end)
 if ok and type(v)=='table' and type(v.account)=='string' then return v end
end
local function write(v)
 pcall(function() local f=fs.open(M.path,'w'); f.write(textutils.serializeJSON(v)); f.close() end)
end

-- The player signed in here: {account=, name=, mascot=} or nil.
function M.current()
 local v=read(); if not v then return nil end
 if type(v.at)~='number' or now()-v.at>M.IDLE then M.signOut(); return nil end
 return {account=v.account,name=v.name or M.name(v.account),mascot=v.mascot}
end
function M.signIn(p)
 write({account=p.account,name=p.name or M.name(p.account),mascot=p.mascot,at=now()})
 return M.current()
end
-- Something happened (a bet, a cash in): restart the idle clock.
function M.touch()
 local v=read(); if v then v.at=now(); write(v) end
end
function M.setMascot(id)
 local v=read(); if v then v.mascot=id; write(v) end
end
function M.signOut() if fs and fs.exists(M.path) then pcall(fs.delete,M.path) end end

-- How this computer signs people in: 'list' (tap your name, the default) or 'word'
-- (type your word; nobody's name is shown). Set it with `house players list|word`.
function M.mode()
 local ok,c=pcall(function() return require('derby.config').read() end)
 if ok and type(c)=='table' and c.signIn=='word' then return 'word' end
 return 'list'
end

-- The house bank as a player directory for casino/signin.lua: list(), register(word,
-- mascot), find(word), mascot(account,id). client is derby/client.lua (or the
-- practice table, which answers the same calls).
function M.directory(client)
 local d={}
 function d.list()
  local r=client:read({op='players'})
  if not (r and r.ok) then return nil,(r and r.error) or 'HOUSE OFFLINE' end
  return r.players
 end
 function d.find(word)
  local id=M.account(word); if not id then return nil end
  local r=client:read({op='lookup',account=id})
  if r and r.ok then return {account=id,name=r.name,mascot=r.mascot} end
 end
 function d.register(word,mascot)
  local id,why=M.account(word); if not id then return nil,why end
  local r=client:mutate({op='register',word=word,mascot=mascot})
  if not (r and r.ok) then return nil,(r and r.error) or 'HOUSE OFFLINE' end
  return {account=r.account,name=r.name,mascot=r.mascot}
 end
 function d.mascot(account,id)
  local r=client:mutate({op='mascot',account=account,mascot=id})
  return r and r.ok,(r and r.error)
 end
 return d
end
return M
