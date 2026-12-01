-- Arcade prizes: a good game pays iron (credits the cashier turns into iron) back.
-- Execute with: python3 cc-arcade/tools/test_contracts.py --suite tests/arcade_prizes.lua
local platform=require('tests.support.platform').new()
fs=platform.fs; textutils=platform.textutils
bit32=bit32 or load('return {bxor=function(a,b) return a~b end}')()
colors=colors or setmetatable({},{__index=function() return 1 end})
local day=20000
os.epoch=function() return day*86400000+5 end
local count=0
local function check(v,msg) count=count+1; assert(v,msg) end
local function eq(a,b,msg) check(a==b,(msg or '')..': expected '..tostring(b)..', got '..tostring(a)) end

local prizes=require('casino.prizes')
-- The default table.
eq(prizes.amount('pinelanes',119),0,'Lanes under 120 pays nothing')
eq(prizes.amount('pinelanes',120),1,'Lanes 120')
eq(prizes.amount('pinelanes',210),4,'Lanes 200+')
eq(prizes.amount('pinelanes',300),25,'Perfect game')
eq(prizes.amount('pinelinks',-1),0,'Bogey pays nothing')
eq(prizes.amount('pinelinks',0),1,'Par gets the credit back')
eq(prizes.amount('pinelinks',2),10,'Hole in one on a par 3')
eq(prizes.amount('pineball',2.5),1,'Ball 2.5 runs an inning')
eq(prizes.amount('pinedungeon',1),3,'Escaping the dungeon')
eq(prizes.amount('pineface',1),2,'Winning Face')
eq(prizes.amount('wordle',4),5,'Wordle in two')
eq(prizes.amount('wordle',0),0,'Wordle on the last guess')
eq(prizes.amount('nosuchgame',99),0,'Unknown games pay nothing')
eq(prizes.amount('pinelanes',0/0),0,'Bad values pay nothing')
eq(prizes.maximum('pinelanes'),25,'Largest lanes prize')
check(#prizes.describe('pinelanes')==5,'Help lines')
-- Everything expected to cost 1 and pay back less than it takes, on average, is the
-- operator's call; the table must at least never pay on a losing value.
for game in pairs(prizes.games) do eq(prizes.amount(game,-1000),0,game..' pays nothing for a terrible game') end
-- Overrides from /casino-prizes.json.
local f=fs.open('/casino-prizes.json','w'); f.write('{"pinelanes":[[100,2]],"wordle":[],"pineball":"broken"}'); f.close()
eq(prizes.amount('pinelanes',150),2,'Override steps'); eq(prizes.amount('pinelanes',99),0,'Override threshold')
eq(prizes.amount('wordle',5),0,'Empty list turns prizes off')
eq(prizes.amount('pineball',5),4,'Broken override keeps the defaults')
fs.delete('/casino-prizes.json')

-- Paying: a fake house that records rounds.
local coin=require('casino.coin')
local rounds={}
local credits={
 beginRound=function(game,stake,maximum,path) local r={game=game,stake=stake,maximum=maximum,path=path}; rounds[#rounds+1]=r; return r end,
 settleRound=function(r,amount) r.paid=amount; return 50 end,
}
local station={read=function() return {role='station'} end}
local card={account='house-7',path='disk'}
local off={active=function() return false end}
local award=coin.prizer('pinelanes',{credits=credits,config=station,testmode=off,card=function() return card end})
local iron,msg=award(205)
eq(iron,4,'Paid 4 iron'); check(msg:find('YOU WON 4 IRON'),'Says it in iron: '..tostring(msg))
eq(rounds[1].stake,0,'A prize takes no stake'); eq(rounds[1].maximum,4,'Reserves only the prize'); eq(rounds[1].paid,4,'Settled at the prize')
eq(rounds[1].game,'pinelanes-prize','Ledger shows it as a prize')
iron,msg=award(50); eq(iron,0,'No prize for a low score'); check(msg==nil,'Nothing to say'); eq(#rounds,1,'No round opened')
-- No card in the drive.
local none=coin.prizer('pinelanes',{credits=credits,config=station,testmode=off,card=function() return nil end})
iron,msg=none(300); eq(iron,0,'No card, no prize'); check(msg:find('INSERT YOUR HOUSE CARD'),'Says to insert the card')
-- Free play pays nothing.
local free=coin.prizer('pinelanes',{credits=credits,config={read=function() return nil end},testmode=off,card=function() return card end})
iron,msg=free(300); eq(iron,0,'Free play pays nothing'); check(msg==nil,'Free play stays quiet')
-- Test mode pays the pretend card.
local test=require('casino.testmode'); test.on(10)
local pretend=coin.prizer('pineface',{credits=credits,config=station,card=function() return card end})
iron,msg=pretend(1); eq(iron,2,'Test mode prize'); eq(test.read().balance,12,'Pretend card topped up'); check(msg:find('PRETEND'),'Says pretend')
test.off()
-- Wordle: once a day per card on this computer.
local word=coin.prizer('wordle',{credits=credits,config=station,testmode=off,card=function() return card end})
iron=word(4); eq(iron,5,'First solve pays')
iron,msg=word(4); eq(iron,0,'Same day, same card: no second prize'); check(msg:find('TOMORROW'),'Says come back tomorrow')
card={account='house-8',path='disk'}
iron=word(3); eq(iron,3,'Another card still gets its prize')
day=day+1; card={account='house-7',path='disk'}
iron=word(4); eq(iron,5,'Next day pays again')

-- The games call options.prize with their number when they end.
local basePath=package.path
local function load(folder,prize)
 for name in pairs(package.loaded) do if name:match('^lib%.') then package.loaded[name]=nil end end
 package.path='../computercraft_scripts/'..folder..'/?.lua;'..basePath
 local App=require('lib.app')
 local net={send=function() end,broadcast=function() end,open=function() end,isOpen=function() return true end,lookup=function() end,host=function() end}
 return App.new({prize=prize,sound={play=function() end,tick=function() end},rednet=net,find=function() end,now=function() return 0 end,solo=true})
end
local got
local function spy(value) got=value; return 3,'YOU WON 3 IRON! CASH IT AT THE CASHIER' end
-- Pine Ball: runs per inning at the final out.
do
 local app=load('pine-ball',spy); app:newGame()
 app.state.status='final'; app.state.inning=3; app.state.score={light=5,dark=4}
 got=nil; app:afterEvent()
 eq(got,3,'Ball reports runs per inning'); check(app.message:find('YOU WON 3 IRON'),'Ball shows the prize')
end
-- Pine Lanes: the best score once the match is complete.
do
 local app=load('pine-lanes',spy)
 local rules=require('lib.rules')
 local strikes={}; for i=1,9 do strikes[i]={10} end; strikes[10]={10,10,10}
 app.match.players[1].rolls=strikes
 app.match.complete=true; app.phase='RESULT'
 got=nil; app:action('continue')
 eq(got,300,'Lanes reports the best score'); check(app.message:find('YOU WON'),'Lanes shows the prize')
end
-- Pine Links, Dungeon and Face share App:award.
for _,folder in ipairs({'pine-links','pine-dungeon','pine-face'}) do
 local app=load(folder,spy)
 got=nil; local said=app:award(1)
 eq(got,1,folder..' passes its value'); check(said and said:find('IRON'),folder..' returns the message')
 local quiet=load(folder,nil); check(quiet:award(1)==nil,folder..' without prizes says nothing')
end
-- A prize that errors never breaks the game.
do
 local app=load('pine-links',function() error('network down') end)
 check(app:award(1)==nil,'A failing payout is ignored')
end
print('PASS arcade prizes ('..count..' checks)')
