-- The betting kiosk knows who is betting from their player card: each ticket goes on
-- the card holder's account, the kiosk shows their name, a new card mid-bet starts
-- over, and winnings land on the right player's balance. Uses the practice table
-- (pretend cards, a house on one computer) so it runs with no bank.
-- Execute with: python3 cc-arcade/tools/test_contracts.py --suite tests/race_cards.lua
local count=0
local function check(v,msg) count=count+1; assert(v,msg) end
local function eq(a,b,msg) check(a==b,(msg or '')..': expected '..tostring(b)..', got '..tostring(a)) end
package.path='./?.lua;'..package.path
colors=colors or {}
for i,name in ipairs({'white','orange','magenta','lightBlue','yellow','lime','pink','gray','lightGray','cyan','purple','blue','brown','green','red','black'}) do colors[name]=colors[name] or math.tointeger(2^(i-1)) end
keys=keys or {one=2,two=3,three=4,four=5,backspace=14,enter=28,space=57,n=49,q=16,r=19}

-- A terminal that remembers its text, row by row.
local function screen(w,h)
 local rows,x,y={},1,1
 local t={}
 local function blank() for r=1,h do rows[r]=string.rep(' ',w) end end
 blank()
 function t.getSize() return w,h end
 function t.isColor() return true end
 function t.setCursorPos(a,b) x,y=a,b end
 function t.setTextColor() end
 function t.setBackgroundColor() end
 function t.setPaletteColor() end
 function t.clear() blank() end
 function t.clearLine() if rows[y] then rows[y]=string.rep(' ',w) end end
 function t.write(s)
  s=tostring(s)
  if rows[y] and x<=w then
   local line=rows[y]
   local a=math.max(1,x)
   rows[y]=(line:sub(1,a-1)..s..line:sub(a+#s)):sub(1,w)
  end
  x=x+#s
 end
 function t.blit(s) t.write(s) end
 function t.text() return table.concat(rows,'\n') end
 return t
end

local clock=0
local practice=require('derby.practice')
local house=require('derby.house')
local station=require('derby.station')
local tbl=practice.new({clock=function() return clock end,seed=7})
local slot=practice.cards()
local function run(seconds) clock=clock+seconds*1000; tbl.advance() end
local function balance(account) return tbl:read({op='lookup',account=account}).balance end

-- The kiosk shows whose card is in.
local t=screen(51,19)
local k=station.new(tbl,t,{card=slot.card,practice=slot})
k:refresh(); k:draw()
eq(k.account,'practice-1','Player 1 card is in'); eq(k.name,'GUEST 1','Name comes from the account')
check(t.text():find('PLAYER: GUEST 1',1,true),'Small kiosk prints the player name')
eq(k:options()[1].name,'swap','Practice has a NEXT PLAYER button')

-- Player 1 bets 10 on car 2.
k:pick(2); eq(k.step,'stake','Picked a car')
k:choose(3); eq(k.step,'review','Chose a stake'); eq(k.stake,10,'Stake 10')
k:choose(2); eq(k.status,'TICKET ACCEPTED','Player 1 ticket')
eq(balance('practice-1'),90,'Player 1 paid 10')
eq(tbl.state.race.tickets['practice-1'].horse,2,'Ticket is on player 1')

-- Player 2 starts a bet, then the card is swapped mid-bet: it starts over for player 3.
k:choose(1); eq(k.account,'practice-2','Swapped to player 2'); eq(k.name,'GUEST 2','Shows player 2')
check(k.snapshot.ticket==nil,'Player 2 sees no ticket of player 1')
k:pick(3); k:choose(2); eq(k.step,'review','Player 2 is reviewing a bet')
slot.next(); k:refresh()
eq(k.account,'practice-3','Player 3 card is in'); eq(k.step,'pick','A new card starts over')
eq(balance('practice-2'),100,'Player 2 was not charged')
k:pick(4); k:choose(4); k:choose(2); eq(k.status,'TICKET ACCEPTED','Player 3 ticket')
eq(balance('practice-3'),80,'Player 3 paid 20')
k:pick(1); eq(k.status,'TICKET PLACED','One ticket per player per race')

-- Big kiosk: the name in big letters (two rows tall) under the title.
local big=screen(80,30)
local kb=station.new(tbl,big,{card=slot.card,practice=slot})
kb:refresh(); kb:draw()
local lines={}; for line in big.text():gmatch('[^\n]+') do lines[#lines+1]=line end
check(not lines[3]:find('PLAYER',1,true),'Big kiosk draws the name in big letters, not plain text')
check(lines[3]:match('%S'),'Big kiosk name row is not empty')

-- Run the race to the end: each player is paid by their own ticket.
for _=1,200 do if tbl.state.race.phase=='RESULT' then break end; run(5) end
local race=tbl.state.race
eq(race.phase,'RESULT','The race finished')
local order=race.sim.order
local function expect(account,start)
 local tk=race.tickets[account]
 eq(balance(account),start-tk.stake+house.won(tk,order),account..' paid by its own ticket')
end
expect('practice-1',100); expect('practice-3',100)
eq(balance('practice-2'),100,'No ticket, no change')

-- The kiosk shows the result for the player whose card is in.
slot.index=1; k:refresh(); k:draw()
eq(k.snapshot.ticket.horse,2,'Player 1 sees their own ticket')
local won=order[1]==2
check(t.text():find(won and 'YOU WON' or (order[2]==2 or order[3]==2) and 'PLACE' or 'NOT THIS TIME',1,true),'Result line for player 1')

-- The podium: placings and who bet on whom, by name, with what they won or lost.
local snap=tbl:read({op='snapshot'})
local p=snap.podium
check(p and p.id==race.id,'The snapshot carries this race\'s podium')
eq(#p.bets,2,'Two players bet'); eq(p.order[1],order[1],'Podium has the finishing order')
local byName={}; for _,b in ipairs(p.bets) do byName[b.name]=b end
eq(byName['GUEST 1'].horse,2,'GUEST 1 backed car 2'); eq(byName['GUEST 3'].stake,20,'GUEST 3 bet 20')
check(byName['GUEST 2']==nil,'GUEST 2 placed no bet')
check(p.bets[1].paid-p.bets[1].stake>=p.bets[2].paid-p.bets[2].stake,'Biggest winner first')
local podium=require('derby.podium')
for _,l in ipairs(podium.lines(p)) do
 local b=byName[l.name]; local net=b.paid-b.stake
 eq(l.result,net>0 and ('WON '..net) or net<0 and ('LOST '..-net) or 'EVEN','Result words for '..l.name)
end
local small=screen(51,19); podium.draw(small,p,2)
check(small.text():find('GUEST 1',1,true) and small.text():find('GUEST 3',1,true),'Small podium names both players')
check(small.text():find('WHO BET ON WHOM',1,true),'Small podium has the bets heading')
local wall=screen(164,81); podium.draw(wall,p,2)
check(not wall.text():find('GUEST 1',1,true),'Big wall draws names in big letters')
local empty=screen(51,19); podium.draw(empty,{id='x',order={1,2,3,4},bets={}},2)
check(empty.text():find('NO BETS THIS RACE',1,true),'A race with no bets says so')
-- Many players: the podium keeps the snapshot small.
local many={accounts={}}; local tickets={}
for i=1,20 do many.accounts['a'..i]={name='P'..i}; tickets['a'..i]={horse=1,stake=5,paid=0} end
local mp=house.podium(many,{id='r',tickets=tickets,sim={order={1,2,3,4}}})
eq(#mp.bets,house.podiumSize,'At most podiumSize players'); eq(mp.more,20-house.podiumSize,'Says how many more')

-- Next race: the clock waits for the first bet and pretend players are topped up.
run(house.resultTime/10+5)
eq(tbl.state.race.phase,'OPEN','Next race is open'); check(tbl.state.race.id~=race.id,'A new race')
tbl.state.accounts['practice-1'].balance=3; run(1)
eq(balance('practice-1'),practice.STARTING,'A pretend player who runs low is topped up')
print('race cards: '..count..' checks passed')
