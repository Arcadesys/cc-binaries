-- Test mode: a pretend house card with pretend credits, shared by every game.
-- Execute with: python3 cc-arcade/tools/test_contracts.py --suite tests/test_mode.lua
local platform=require('tests.support.platform').new()
fs=platform.fs; textutils=platform.textutils
local count=0
local function check(v,msg) count=count+1; assert(v,msg) end
local function eq(a,b,msg) check(a==b,(msg or '')..': expected '..tostring(b)..', got '..tostring(a)) end
local test=require('casino.testmode')
check(not test.active(),'Off by default')
local app=require('casino.app')
eq(app.wallet({},'pinejack','PINE JACK').mode,'exhibition','No house, no test mode: practice meter')
test.on(20); check(test.active(),'house test on'); eq(test.read().balance,20,'Starts with the chosen credits')
local w=app.wallet({},'pinejack','PINE JACK')
eq(w.mode,'test','Casino games use the pretend card'); eq(w:session().name,'TEST CARD','Pretend card name')
local round=assert(w:begin(5)); eq(w:session().balance,15,'Bet comes off')
w:increase(round,5); eq(w:session().balance,10,'Double down comes off')
w:settle(round,25); eq(w:session().balance,35,'Winnings paid')
local pay=require('casino.coin').new('pineball',{config={read=function() return {role='station'} end}})
local ok,msg=pay(); check(ok,'Arcade game paid from the pretend card'); check(msg:find('BALANCE 34'),'Shows balance: '..msg)
eq(app.wallet({},'pineslots','PINE SLOTS'):session().balance,34,'Credits carry between games')
test.on(0); ok,msg=pay(); check(not ok and msg:find('NOT ENOUGH'),'Empty pretend card refused')
eq(app.wallet({'--demo'},'pinejack','PINE JACK').mode,'exhibition','--demo still wins')
test.off(); check(not test.active(),'house test off')
print('PASS test mode ('..count..' checks)')
