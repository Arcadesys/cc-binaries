-- Player records at the house bank: lifetime totals, last 10 games, daily record
-- files, stuck-round refunds and forgetting old receipts.
-- Execute with: python3 cc-arcade/tools/test_contracts.py --suite tests/ledger_records.lua
local Hub=require('tests.support.hub')
local count=0
local function check(v,msg) count=count+1; assert(v,msg) end
local function eq(a,b,msg) check(a==b,(msg or '')..': expected '..tostring(b)..', got '..tostring(a)) end
local DAY=86400

-- Dates without os.date.
local records=dofile('derby/records.lua')
eq(records.date(0),'1970-01-01','day zero')
eq(records.date(1796083200000),'2026-12-01','a known day')
eq(records.date(951782400000),'2000-02-29','leap day')

local h=Hub.new()
h.now=1796083200 -- 2026-12-01 00:00 UTC
-- A bank from before records, with one settled round it still remembers.
do
 local st=h:state()
 st.rounds.old={account='house-1',stake=4,maximum=10,status='settled',paid=10,game='slots',owner='3'}
 h.host.require('derby.store').open('/house-bank/state',{}):save(st)
 h:restartHost()
end
local function ticks(n) for _=1,n do h:timeout(h.host) end end
local function account() return h:state().accounts['house-1'] end
local function file(name)
 local f=h.host.env.fs.open('/house-bank/records/'..name,'r'); if not f then return nil end
 local t=f.readAll(); f.close(); return t
end

-- First tick works out totals from the old round.
ticks(1)
local t=account().totals
check(t and t.games==1 and t.bet==4 and t.won==10 and t.net==6,'Totals rebuilt from old rounds')

-- A game with a detail line.
local station=h:client(3)
local r=h:call(station,'mutate',{op='reserve',account='house-1',game='jack',round='j1',stake=5,maximum=20})
check(r.ok,'reserve')
r=h:call(station,'mutate',{op='settle',account='house-1',round='j1',amount=12,detail='21 vs 19'})
check(r.ok,'settle')
t=account().totals
eq(t.games,2,'games'); eq(t.bet,9,'bet'); eq(t.won,22,'won'); eq(t.net,13,'net'); eq(t.biggest,7,'best win')
local recent=account().recent
check(recent and recent[1].game=='jack' and recent[1].paid==12 and recent[1].detail=='21 vs 19','Last game listed first')
local log=file('2026-12-01.log')
check(log and log:find('"21 vs 19"',1,true) and log:find('"kind":"round"',1,true),'Record line written to today\'s file')

-- A prize (no stake) is listed but is not a game played.
r=h:call(station,'mutate',{op='reserve',account='house-1',game='ball',round='p1',stake=0,maximum=3})
r=h:call(station,'mutate',{op='settle',account='house-1',round='p1',amount=3})
eq(account().totals.games,2,'Prize is not a game'); eq(account().totals.won,25,'Prize counts as won')
eq(account().recent[1].kind,'prize','Prize kind')

-- Detail must be short.
r=h:call(station,'mutate',{op='reserve',account='house-1',game='jack',round='j2',stake=1,maximum=2})
r=h:call(station,'mutate',{op='settle',account='house-1',round='j2',amount=0,detail=string.rep('x',60)})
check(not r.ok,'Long detail refused')
r=h:call(station,'mutate',{op='settle',account='house-1',round='j2',amount=0,detail='bust'})
check(r.ok,'Short detail fine')
eq(account().recent[1].detail,'bust','loss listed')

-- History at the counter.
local cashier=h:client(2)
r=h:call(cashier,'read',{op='history',account='house-1'})
check(r.ok and r.totals.games==3 and #r.recent==3 and r.recent[1].detail=='bust','History op returns totals and recent games')
eq(r.balance,account().balance,'History shows the balance')

-- Only 10 recent games are kept.
for i=1,12 do
 h:call(station,'mutate',{op='reserve',account='house-1',game='slots',round='s'..i,stake=1,maximum=2})
 h:call(station,'mutate',{op='settle',account='house-1',round='s'..i,amount=2})
end
eq(#account().recent,10,'Last 10 only'); eq(account().totals.games,15,'All games counted')

-- A round nobody finishes is refunded after 10 minutes.
local before=account().balance
r=h:call(station,'mutate',{op='reserve',account='house-1',game='box',round='stuck',stake=10,maximum=40})
eq(account().balance,before-10,'Stake held')
ticks(100) -- stamps when it opened
check(h:state().rounds.stuck.status=='open','Still open after a short wait')
h.now=h.now+9*60; ticks(100)
check(h:state().rounds.stuck.status=='open','Still open at 9 minutes')
h.now=h.now+2*60; ticks(100)
eq(h:state().rounds.stuck.status,'refunded','Refunded after 10 minutes')
eq(account().balance,before,'Stake back')
eq(account().recent[1].kind,'refund','Refund listed')
check(file('2026-12-01.log'):find('auto: no reply',1,true),'Refund recorded with its reason')
-- The cabinet's late settle is refused, not paid twice.
r=h:call(station,'mutate',{op='settle',account='house-1',round='stuck',amount=40})
check(not r.ok,'Late settle refused'); eq(account().balance,before,'No double payment')

-- Old closed rounds and receipts are forgotten after 7 days; totals stay.
local games=account().totals.games
h.now=h.now+8*DAY; ticks(100) -- stamps anything unstamped
h.now=h.now+8*DAY; ticks(100)
local st=h:state(); local left=0
for _,round in pairs(st.rounds) do if round.status~='open' then left=left+1 end end
eq(left,0,'Closed rounds forgotten'); check(next(st.transactions)==nil,'Old receipts forgotten')
eq(account().totals.games,games,'Totals kept')
eq(#account().recent,10,'Recent games kept')

-- Record files: older than 30 days go, and the oldest go first when over budget.
local rec=h.host.require('derby.records')
local now=h.now*1000
for d=40,0,-1 do rec.write({string.rep('x',100)},now-d*DAY*1000) end
rec.pruneFiles(now)
check(not file(rec.date(now-40*DAY*1000)..'.log'),'40-day-old file deleted')
check(file(rec.date(now-29*DAY*1000)..'.log'),'29-day-old file kept')
rec.budget=500; rec.pruneFiles(now)
local kept=0
for _,name in ipairs(h.host.env.fs.list('/house-bank/records')) do kept=kept+1 end
check(kept>=1 and kept<=5,'Budget keeps only the newest days ('..kept..')')
check(file(rec.date(now)..'.log'),'Today always kept')

print('PASS ledger records ('..count..' checks)')
