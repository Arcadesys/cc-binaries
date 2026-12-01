-- Casino cabinet wallet: live play with a card, PRACTICE without one or when the
-- house is offline. Practice never calls the house.
-- Execute with: python3 cc-arcade/tools/test_contracts.py --suite tests/practice_play.lua
local count=0
local function check(v,msg) count=count+1; assert(v,msg) end
local function eq(a,b,msg) check(a==b,(msg or '')..': expected '..tostring(b)..', got '..tostring(a)) end

local clock=0
os.epoch=function() return clock end
disk={eject=function() end}

-- A pretend house: one account, can go offline.
local house={balance=50,offline=false,calls=0}
local credits={}
local function call()
 house.calls=house.calls+1
 if house.offline then error('HOUSE: House offline; request retained for retry',0) end
end
function credits.lock() end
function credits.unlock() end
function credits.getName() call(); return 'Ann' end
function credits.get() call(); return house.balance end
function credits.beginRound(game,stake,maximum)
 house.calls=house.calls+1
 if house.offline then return nil,'HOUSE: House offline; request retained for retry',{} end
 house.balance=house.balance-stake; return {round='r'..house.calls,account='house-1',stake=stake}
end
function credits.settleRound(round,amount) call(); house.balance=house.balance+amount; return house.balance end
function credits.refundRound(round) call(); house.balance=house.balance+round.stake end
function credits.increaseRound() call(); return true end
function credits.retry() return true end
local inserted
local function card() return inserted end

local wallet=dofile('casino/wallet.lua')
local w=wallet.house('slots','PINE SLOTS',credits,card)

-- No card: live, with a hint to tap PRACTICE.
w:refresh()
eq(w.mode,'live','Starts live'); check(w:session()==nil,'No session without a card')
eq(w.problem,'INSERT YOUR HOUSE CARD, OR TAP PRACTICE','Hint mentions practice')

-- Practice: free meter, never calls the house.
local calls=house.calls
check(w:practice(),'Practice starts')
eq(w.mode,'exhibition','Practice uses the free meter'); check(w.title:find('PRACTICE'),'Title says PRACTICE')
eq(w:session().balance,100,'Fresh practice meter')
local r=w:begin(10,50); check(r and r.practice,'Practice round')
check(w:settle(r,30),'Practice settle')
eq(w:session().balance,120,'Practice winnings on the meter')
eq(house.calls,calls,'Practice never called the house'); eq(house.balance,50,'House balance untouched')

-- A card goes in mid-round: the round still settles in practice, then play goes live.
r=w:begin(5,10)
inserted={path='/disk',drive='drive_0',account='house-1'}
w:refresh()
eq(w.mode,'exhibition','Stays in practice while a practice round is open')
w:settle(r,0)
check(w:refresh(),'Refresh reports the switch')
eq(w.mode,'live','Card in, round done: live'); eq(w:session().balance,50,'Live balance from the house')
check(not w:practice(),'No practice while a working card is in')
check(w.problem==nil,'No problem shown with a working card')

-- Live round goes to the house.
r=w:begin(5,20); check(r and not r.practice,'Live round'); eq(house.balance,45,'Stake at the house')
w:settle(r,15); eq(house.balance,60,'Payout at the house')

-- House offline: the card can't be read, so HOUSE OFFLINE and practice is offered.
w:cashout(); inserted=nil; w:refresh()
house.offline=true
inserted={path='/disk',drive='drive_0',account='house-1'}
w:refresh()
check(w:session()==nil,'No live session while offline')
eq(w.problem,'HOUSE OFFLINE: TAP PRACTICE TO PLAY FOR FUN','Offline message')
check(w:practice(),'Practice allowed while offline')
r=w:begin(5,10); check(r and r.practice,'Practice works offline'); w:settle(r,5)

-- Practice ends after 3 minutes idle.
clock=clock+wallet.IDLE+1
check(w:session()==nil,'Idle practice ends'); eq(w.mode,'live','Back to live')

-- A cashier computer stays live only (no practice method on a live wallet).
check(wallet.live('slots','X',credits,card).practice==nil,'Live wallet has no practice')

print('PASS practice play ('..count..' checks)')
