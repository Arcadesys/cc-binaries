-- The house bank's records: what each player won and lost.
--
-- Two places, so every save stays small:
--  * Saved state (the balances file): each account's lifetime totals and its last 10
--    games. This is what the cashier shows, and it is kept forever.
--  * Daily record files in /house-bank/records: one line per finished game, refund,
--    deposit or cash-out. Only added to, never rewritten. Old days are deleted after
--    30 days, or sooner if they would fill the computer's disk.
--
-- The ledger adds each finished item to state.journal. The service takes them out
-- with drain() just before it saves, stamps the time, updates the last-10 lists and
-- then writes the lines to today's file.
local M={dir='/house-bank/records',keepDays=30,budget=300000,recent=10,
 keepClosed=7*86400000,refundAfter=600000}

-- Day number (days since 1970) to YYYY-MM-DD, without os.date.
function M.date(ms)
 local z=math.floor(ms/86400000)+719468
 local era=math.floor(z/146097)
 local doe=z-era*146097
 local yoe=math.floor((doe-math.floor(doe/1460)+math.floor(doe/36524)-math.floor(doe/146096))/365)
 local y=yoe+era*400
 local doy=doe-(365*yoe+math.floor(yoe/4)-math.floor(yoe/100))
 local mp=math.floor((5*doy+2)/153)
 local d=doy-math.floor((153*mp+2)/5)+1
 local m=mp<10 and mp+3 or mp-9
 if m<=2 then y=y+1 end
 return string.format('%04d-%02d-%02d',y,m,d)
end

-- Takes the journal out of state s (changed in place). Returns the file lines to write.
function M.drain(s,now)
 local list=s.journal
 s.journal=nil
 if type(list)~='table' or #list==0 then return {} end
 local lines={}
 for _,rec in ipairs(list) do
  rec.at=now
  local a=rec.account and s.accounts[rec.account]
  if a then
   if a.totals then a.totals.last=now end
   if rec.kind~='deposit' and rec.kind~='redeem' then
    a.recent=a.recent or {}
    table.insert(a.recent,1,{at=now,kind=rec.kind,game=rec.game,stake=rec.stake,paid=rec.paid,detail=rec.detail})
    while #a.recent>M.recent do table.remove(a.recent) end
   end
  end
  lines[#lines+1]=textutils.serializeJSON(rec)
 end
 return lines
end

local function files()
 if not fs.exists(M.dir) then return {} end
 local out={}
 for _,name in ipairs(fs.list(M.dir)) do if name:match('^%d%d%d%d%-%d%d%-%d%d%.log$') then out[#out+1]=name end end
 table.sort(out); return out
end
-- Appends lines to today's file. A full disk loses lines, never balances.
function M.write(lines,now)
 if #lines==0 then return true end
 return pcall(function()
  fs.makeDir(M.dir)
  local f=assert(fs.open(M.dir..'/'..M.date(now)..'.log','a'))
  for _,line in ipairs(lines) do f.write(line..'\n') end
  f.close()
 end)
end
-- Deletes days older than keepDays, then the oldest days until under budget bytes.
function M.pruneFiles(now)
 local oldest=M.date(now-M.keepDays*86400000)
 local list=files(); local total=0; local sizes={}
 for i,name in ipairs(list) do sizes[i]=fs.getSize(M.dir..'/'..name); total=total+sizes[i] end
 for i,name in ipairs(list) do
  if i<#list and (name<oldest..'.log' or total>M.budget) then
   fs.delete(M.dir..'/'..name); total=total-sizes[i]
  end
 end
end

-- Housekeeping on state s (changed in place), run every few seconds by the host.
-- Stamps when each round opened and each closed item finished, forgets closed
-- rounds and receipts older than keepClosed, and returns the IDs of open arcade
-- rounds stuck for longer than refundAfter.
function M.housekeep(s,now)
 local stuck={}
 for id,r in pairs(s.rounds or {}) do
  if r.status=='open' then
   r.openedAt=r.openedAt or now
   if r.game~='derby' and now-r.openedAt>M.refundAfter then stuck[#stuck+1]=id end
  else
   r.closedAt=r.closedAt or now
   if now-r.closedAt>M.keepClosed then s.rounds[id]=nil end
  end
 end
 for id,t in pairs(s.transactions or {}) do
  if not (s.pending and s.pending[id]) then
   t.at=t.at or now
   if now-t.at>M.keepClosed then s.transactions[id]=nil end
  end
 end
 for id,t in pairs(s.ticketReceipts or {}) do
  local round=t.ticket and t.ticket.round
  if not (round and s.rounds[round]) and not (s.race and s.race.id==t.race) then s.ticketReceipts[id]=nil end
 end
 table.sort(stuck)
 return stuck
end

-- Once, on a bank that kept rounds before records existed: lifetime totals from
-- the settled rounds it still has.
function M.migrate(s)
 if s.recordsVersion then return false end
 for _,r in pairs(s.rounds or {}) do
  local a=r.status=='settled' and s.accounts[r.account]
  if a then
   local t=a.totals or {games=0,bet=0,won=0,net=0,biggest=0}
   if r.stake>0 then t.games=t.games+1 end
   t.bet=t.bet+r.stake; t.won=t.won+(r.paid or 0); t.net=t.won-t.bet
   if (r.paid or 0)-r.stake>t.biggest then t.biggest=(r.paid or 0)-r.stake end
   a.totals=t
  end
 end
 s.recordsVersion=1
 return true
end

-- What the cashier shows: lifetime totals and the last 10 games.
function M.history(s,account)
 local a=s.accounts[account]
 if not a then return {ok=false,error='Unknown account'} end
 local t=a.totals or {}
 return {ok=true,account=account,name=a.name,balance=a.balance,
  totals={games=t.games or 0,bet=t.bet or 0,won=t.won or 0,net=t.net or 0,biggest=t.biggest or 0,last=t.last},
  recent=a.recent or {}}
end
return M
