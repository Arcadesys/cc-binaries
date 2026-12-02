-- Pine Roulette: the wheel, the payouts and house edge, the house reservation, and whole
-- spins through the real game loop on a pretend touch monitor.
-- Execute with: python3 cc-arcade/tools/test_contracts.py --suite tests/roulette.lua
-- Pure Lua; real monitor touches still need a check in Minecraft.
local count=0
local function check(v,msg) count=count+1; assert(v,msg) end
local function eq(a,b,msg) check(a==b,(msg or '')..': expected '..tostring(b)..', got '..tostring(a)) end
package.path='./?.lua;'..package.path
colors=colors or {}
for i,name in ipairs({'white','orange','magenta','lightBlue','yellow','lime','pink','gray','lightGray','cyan','purple','blue','brown','green','red','black'}) do colors[name]=colors[name] or math.tointeger(2^(i-1)) end
keys=keys or setmetatable({},{__index=function(t,k) rawset(t,k,k); return k end})
local screen=dofile('tools/screens/screen.lua')
window=window or {create=function(parent,x,y,w,h) return screen.window(parent,x,y,w,h) end}
-- Just enough of a CC computer for Pine3D to draw on the pretend monitor.
bit32=bit32 or assert(load([[local M={}; local function u(n) return math.floor(n)%4294967296 end
 function M.band(a,b) return u(a)&u(b) end
 function M.bor(a,b) return u(a)|u(b) end
 function M.bxor(a,b) return u(a)~u(b) end
 function M.bnot(a) return (~u(a))&0xffffffff end
 function M.btest(a,b) return M.band(a,b)~=0 end
 function M.rshift(a,b) if b>=32 then return 0 end return u(a)>>b end
 function M.lshift(a,b) if b>=32 then return 0 end return (u(a)<<b)&0xffffffff end
 return M]]))()
local current
term=term or {current=function() return current end,redirect=function(t) local old=current; current=t; return old end,
 getSize=function() return current.getSize() end}
local rules=require('pineroulette.rules')

-- The wheel: 16 pockets 0 to 15, each once; 0 green, odd numbers red, even black, and the
-- colours alternate all the way round.
eq(#rules.wheel,16,'Sixteen pockets')
local seen={}; for _,n in ipairs(rules.wheel) do check(n>=0 and n<=15 and not seen[n],'Pocket '..n..' once'); seen[n]=true end
eq(rules.wheel[1],0,'Wheel starts at 0'); eq(rules.colour(0),'GREEN','0 is green')
local reds,blacks=0,0
for n=1,15 do if rules.colour(n)=='RED' then reds=reds+1; eq(n%2,1,'Red is odd') else eq(rules.colour(n),'BLACK','Not red is black'); eq(n%2,0,'Black is even'); blacks=blacks+1 end end
eq(reds,8,'Eight red (odd)'); eq(blacks,7,'Seven black (even)')
for i=2,15 do check(rules.colour(rules.wheel[i])~=rules.colour(rules.wheel[i+1]),'Colours alternate at slot '..i) end
eq(rules.describe(13),'13 ODD','Result in words'); eq(rules.describe(0),'0 GREEN','Zero in words'); eq(rules.describe(4),'4 EVEN','Even')

-- The eight bets Austen asked for, and how many pockets each covers.
-- No RED or BLACK bet: colour goes with odd and even, so it would be the same bet (Austen).
local covers={low=5,mid=5,high=5,zero=1,even=7,odd=8}
eq(#rules.bets,6,'Six bets')
for _,bet in ipairs(rules.bets) do
 local c=0; for n=0,15 do if bet.covers(n) then c=c+1 end end
 eq(c,covers[bet.name],bet.label..' covers')
 if bet.name~='zero' then check(not bet.covers(0),'0 loses '..bet.label) end
 -- Every bet favours the house, but not by more than 10%.
 local e=rules.edge(bet)
 check(e>0 and e<=.1001,('%s house edge %.4f'):format(bet.label,e))
 -- Chips are fives, so every win is whole credits.
 for _,chip in ipairs(rules.chips) do eq((chip*bet.pays[1])%bet.pays[2],0,bet.label..' pays whole credits on '..chip) end
end
eq(rules.odds(rules.byName.zero),'14 TO 1','Zero odds text')
eq(rules.back(rules.byName.zero,5,0),75,'0 pays 14 to 1'); eq(rules.back(rules.byName.zero,5,1),0,'0 loses on 1')
eq(rules.back(rules.byName.mid,10,7),30,'6-10 pays 2 to 1'); eq(rules.back(rules.byName.mid,10,11),0,'6-10 loses on 11')
eq(rules.back(rules.byName.odd,10,13),18,'ODD pays 4 to 5'); eq(rules.back(rules.byName.odd,10,0),0,'ODD loses on 0')
eq(rules.back(rules.byName.even,25,2),55,'EVEN pays 6 to 5'); eq(rules.back(rules.byName.even,5,14),11,'EVEN pays 6 to 5 on 5')
eq(rules.back(rules.byName.odd,10,15),18,'ODD pays 4 to 5'); eq(rules.back(rules.byName.even,10,0),0,'0 is not even')

-- The reservation is the best pocket for the board.
local stakes={odd=10,high=5,zero=5}
eq(rules.staked(stakes),20,'Staked')
eq(rules.maximum(stakes),75,'0 is the best pocket here')
eq((rules.payout(stakes,13)),33,'13 pays ODD and 11-15')
eq(rules.maximum({even=10,odd=10}),22,'Even and odd: the even side')

-- Whole spins through the real event loop.
local game=require('pineroulette.game')
local render=require('pineroulette.render')
local wallets=require('casino.wallet')
local function spy()
 local w=wallets.exhibition('PINE ROULETTE'); local calls={}
 local b,s=w.begin,w.settle
 w.begin=function(self,stake,max) calls[#calls+1]={op='begin',stake=stake,max=max}; return b(self,stake,max) end
 w.settle=function(self,r,amount) calls[#calls+1]={op='settle',amount=amount}; return s(self,r,amount) end
 return w,calls
end
local function table_(w,results,W,H)
 local now=0; local mon=screen.new(W or 51,H or 19); term.redirect(mon)
 local opts={target=mon,wallet=w,clock=function() return now end,sound={play=function() end,tick=function() end},
  voice={say=function() end,tick=function() end,event=function() end},
  random=function(lo,hi) if lo==0 and hi==15 then return table.remove(results,1) end return lo end}
 local co=coroutine.create(function() game.run(opts) end)
 local oldPull,oldTimer,oldEpoch=os.pullEvent,os.startTimer,os.epoch
 os.pullEvent=function() return coroutine.yield() end; os.startTimer=function() return 1 end; os.epoch=function() return 0 end
 local api={mon=mon}
 local function send(...) local ok,err=coroutine.resume(co,...); assert(ok,err) end
 function api.wait(s) for _=1,math.floor(s*20+.5) do now=now+.05; send('timer',1) end end
 function api.tap(name)
  for _,r in ipairs(render.layout(mon.getSize()).tiles) do
   if r.bet.name==name then send('monitor_touch','top',r.x1+1,r.y1+1); api.wait(.1); return end
  end
  error('no tile '..name)
 end
 function api.button(label)
  local w,h=mon.getSize()
  for y=h-2,h do for x=1,w do
   local line=mon.getLine(y)
   local a=line:find(label,1,true)
   if a then send('monitor_touch','top',a,y); api.wait(.1); return end
  end end
  error('no button '..label)
 end
 function api.key(k) send('key',k); api.wait(.1) end
 function api.done()
  send('key',keys.q)
  os.pullEvent,os.startTimer,os.epoch=oldPull,oldTimer,oldEpoch
  return coroutine.status(co)
 end
 function api.screen() local out={}; for y=1,select(2,mon.getSize()) do out[y]=mon.getLine(y) end return table.concat(out,'\n') end
 send(); api.wait(.5)
 return api
end
-- Chips on ODD twice, 11-15 and 0, then 13 comes up: ODD and 11-15 win, 0 loses.
local w,calls=spy()
local g=table_(w,{13,0,0})
check(g.screen():find('INSERT',1,true)==nil,'Practice meter needs no card')
g.tap('odd'); g.tap('odd'); g.tap('high'); g.tap('zero')
check(g.screen():find('BET 10',1,true),'ODD tile shows BET 10')
g.button('SPIN'); g.wait(6.5)
eq(calls[1].op,'begin','SPIN begins a round'); eq(calls[1].stake,20,'Stake is the whole board'); eq(calls[1].max,75,'Reserves the best pocket')
eq(calls[2].amount,33,'Settles ODD 18 + 11-15 15'); eq(w:session().balance,113,'Balance after the spin')
local s=g.screen()
check(s:find('13 ODD',1,true),'Result in words'); check(s:find('YOU WIN 13',1,true),'Net win shown')
check(s:find('WON 8',1,true) and s:find('WON 10',1,true) and s:find('LOST 5',1,true),'Tiles say WON and LOST')
-- Bets stay for the next spin; 0 hits: only the 0 bet pays.
g.button('SPIN'); g.wait(6.5)
eq(calls[3].stake,20,'Same bets again'); eq(calls[4].amount,75,'0 pays 14 to 1'); eq(w:session().balance,168,'Zero balance')
check(g.screen():find('0 GREEN',1,true),'Zero result')
-- CLEAR takes the chips back; SPIN is not offered on an empty board.
g.button('CLEAR')
check(not g.screen():find('SPIN',1,true),'No SPIN with no bets')
-- The chip button steps 5, 10, 20...
g.button('CHIP 5'); g.tap('even'); check(g.screen():find('BET 10',1,true),'10 chip')
-- A losing spin: 0 against EVEN.
g.button('SPIN'); g.wait(6.5)
eq(calls[#calls].amount,0,'0 loses EVEN'); eq(w:session().balance,158,'Lost 10')
check(g.screen():find('NO WIN',1,true),'Says NO WIN')
eq(g.done(),'dead','Q leaves between spins')

-- The table limit: chips stop at the casino's maxBet (64 by default).
w,calls=spy(); g=table_(w,{1})
g.button('CHIP 5'); g.button('CHIP 10'); g.button('CHIP 20') -- now 25
g.tap('odd'); g.tap('odd'); g.tap('even')
check(g.screen():find('TABLE LIMIT 64',1,true),'Table limit message')
check(g.screen():find('BET 50',1,true),'Third chip refused')
g.done()

-- House offline at settlement: the table holds on RETRY until it pays.
w,calls=spy(); local failures=1
local settle=w.settle; w.settle=function(self,r,a) if failures>0 then failures=failures-1; return false,'offline' end return settle(self,r,a) end
local retried=0; w.retry=function() retried=retried+1; settle(w,{},15); return true end
g=table_(w,{2})
g.tap('low'); g.button('SPIN'); g.wait(6.5)
check(g.screen():find('PAYOUT PENDING',1,true),'Holds for the house')
g.button('RETRY'); eq(retried,1,'Retry pressed once'); eq(w:session().balance,110,'Paid once')
g.done()

-- Big monitor: the same board, tiles in big letters.
w=spy(); g=table_(w,{5},100,40)
g.tap('odd'); g.key(keys.space); g.wait(6.5) -- big letters: the label is drawn in blocks
eq(w:session().balance,104,'ODD pays 4 to 5 on a big monitor')
g.done()
-- Too small a screen says so instead of drawing.
local tiny=screen.new(30,12); term.redirect(tiny); render.new(tiny):draw({})
check(tiny.getLine(2):find('39 x 19',1,true),'Small screen message')
print('PASS '..count..' Pine Roulette assertions')
