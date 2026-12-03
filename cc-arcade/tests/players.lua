-- Players instead of cards: a five letter word is each player's name and account, the
-- "WHO ARE YOU?" screen lists everyone A to Z (or asks for the word), NEW PLAYER signs
-- a word up with a mascot, and the sign-in on a computer ends after a while idle.
-- Execute with: python3 cc-arcade/tools/test_contracts.py --suite tests/players.lua
-- Pretend screens and the practice table's real ledger; no Minecraft.
local count=0
local function check(v,msg) count=count+1; assert(v,msg) end
local function eq(a,b,msg) check(a==b,(msg or '')..': expected '..tostring(b)..', got '..tostring(a)) end
package.path='./?.lua;'..package.path
colors=colors or {}
for i,name in ipairs({'white','orange','magenta','lightBlue','yellow','lime','pink','gray','lightGray','cyan','purple','blue','brown','green','red','black'}) do colors[name]=colors[name] or math.tointeger(2^(i-1)) end
keys=keys or {one=2,two=3,three=4,four=5,backspace=14,enter=28,space=57,n=49,q=16,r=19}
local screen=dofile('tools/screens/screen.lua')
local players=require('derby.players')
local signin=require('casino.signin')
local practice=require('derby.practice')

-- Words.
eq(players.account('Crane'),'crane','Any case, one account'); eq(players.name('crane'),'CRANE','Shown in capitals')
check(not players.account('cran'),'Four letters is too short'); check(not players.account('cranes'),'Six is too long')
check(not players.account('cr4ne'),'Letters only'); check(not players.account(nil),'Nothing is not a word')

-- The practice table's directory: the same ledger calls as the house bank.
local clock=0
local tbl=practice.new({clock=function() return clock end,seed=3})
local seat=practice.seat(tbl)
local dir=seat.directory
local function screenFor(w,h) return screen.new(w,h) end

-- 1. WHO ARE YOU? lists players A to Z; tap your name, then PLAY.
local t=screenFor(51,19)
local s=signin.new(t,dir,{mode='list'})
s:draw()
eq(s.screen,'list','Starts on the list'); eq(#s.list,3,'Three players'); eq(s.list[1].name,'ALPHA','A first')
local grid=signin.grid(51,19)
check(#grid>=4,'At least four big tiles on a small screen')
s:touch(grid[2].x1+3,grid[2].y1+2); eq(s.screen,'hello','Tapping a name asks to confirm'); eq(s.chosen.name,'BRAVO','Tapped BRAVO')
s:choose(1); eq(s.screen,'list','NOT ME goes back to the list')
s:touch(grid[1].x1+3,grid[1].y1+2); s:draw(); s:choose(3)
check(s.done,'PLAY finishes'); eq(s.player.account,'alpha','ALPHA plays'); eq(seat.card().account,'alpha','The kiosk sees ALPHA signed in')

-- 2. NEW PLAYER: type a word (Wordle style), pick a mascot, and you are in.
s=signin.new(t,dir,{mode='list'})
s:choose(2); eq(s.screen,'new','NEW PLAYER asks for a word')
for ch in ('zebras'):gmatch('.') do s:char(ch) end
eq(s.word,'ZEBRA','Five letters at most, in capitals'); s:draw()
s:key(keys.backspace); eq(s.word,'ZEBR','Backspace deletes'); s:char('a')
-- The on-screen keyboard types too.
s:choose(2); local kb=s:keyboard(); local A
for _,k in ipairs(kb) do if k.ch=='A' then A=k end end
s:touch(A.x1,A.y1); eq(s.word,'ZEBRA','Touch keyboard types A')
s:key(keys.enter); eq(s.screen,'mascot','Then pick a mascot'); s:draw()
local tiles=s:mascotTiles(); eq(#tiles,8,'Eight mascots')
local _,h=t.getSize()
for _,m in ipairs(tiles) do check(m.y2<=h-3,'Every mascot fits above the buttons') end
local otter; for _,m in ipairs(tiles) do if m.id=='otter' then otter=m end end
s:touch(otter.x1+1,otter.y1+1); eq(s.screen,'hello','Signed up'); eq(s.chosen.name,'ZEBRA','As ZEBRA'); eq(s.chosen.mascot,'otter','With the otter')
s:choose(3); check(s.done and s.player.account=='zebra','ZEBRA plays')
eq(tbl:read({op='lookup',account='zebra'}).mascot,'otter','The bank keeps the mascot')

-- 3. A word can only be taken once; short words are refused before asking the bank.
s=signin.new(t,dir,{mode='list'}); s:choose(2)
for ch in ('alpha'):gmatch('.') do s:char(ch) end
s:key(keys.enter); eq(s.screen,'new','Taken word stays on the keyboard'); check(s.message:find('TAKEN'),'Says it is taken')
s:key(keys.backspace); s:key(keys.enter); check(s.message:find('FIVE'),'Says five letters')
s:choose(1); eq(s.screen,'list','BACK returns to the list')

-- 4. Change your mascot from the hello screen; every game shows the new one.
s=signin.new(t,dir,{mode='list'})
s:touch(grid[1].x1+3,grid[1].y1+2); s:choose(2); eq(s.screen,'mascot','MASCOT opens the picker'); s:draw()
local bear; for _,m in ipairs(s:mascotTiles()) do if m.id=='bear' then bear=m end end
s:touch(bear.x1+1,bear.y1+1); eq(s.screen,'hello','Back to hello'); check(s.message:find('SAVED'),'Says saved')
eq(tbl:read({op='lookup',account='alpha'}).mascot,'bear','New mascot at the bank')

-- 5. Paging: a few big tiles a page, MORE > for the rest.
for _,word in ipairs({'apple','berry','cider','donut','eagle','fable','grape','hazel'}) do dir.register(word,'fox') end
s=signin.new(t,dir,{mode='list'}); s:draw()
local per=#grid
check(#s.list>per,'More players than one page')
eq(s:options()[3].name,'next','MORE > when there are more'); s:choose(3); eq(s.page,2,'Page 2')
eq(s:options()[1].name,'prev','< BACK on page 2'); s:choose(1); eq(s.page,1,'Back to page 1')
eq(s:options()[1].name,'quit','EXIT on page 1'); s:choose(1); check(s.done and not s.player,'EXIT signs nobody in')
-- Big monitors: bigger tiles, still a short page.
local big=signin.grid(82,40); check(#big>=6 and #big<=12,'Big monitor shows a short page ('..#big..')')
for _,r in ipairs(big) do check(r.y2<=40-5,'Big tiles stay above the buttons') end

-- 6. Word mode: nobody's name is shown; type your word.
s=signin.new(t,dir,{mode='word'}); s:draw()
eq(s.screen,'type','Word mode asks for the word')
for ch in ('bravo'):gmatch('.') do s:char(ch) end
s:key(keys.enter); eq(s.screen,'hello','Known word'); eq(s.chosen.account,'bravo','Is BRAVO')
s:choose(1); eq(s.screen,'type','NOT ME goes back to typing')
for ch in ('quack'):gmatch('.') do s:char(ch) end
s:key(keys.enter); eq(s.screen,'unknown','Unknown word'); s:draw()
s:choose(2); eq(s.screen,'mascot','NEW PLAYER from there'); s:touch(otter.x1+1,otter.y1+1)
eq(s.chosen.account,'quack','Signed up QUACK')

-- 7. Big screens draw every step.
for _,size in ipairs({{82,40},{39,19}}) do
 local bt=screenFor(size[1],size[2]); local bs=signin.new(bt,dir,{mode='list'})
 bs:draw(); bs:choose(2); bs:char('a'); bs:draw(); bs:choose(1)
 local bg=signin.grid(size[1],size[2]); bs:touch(bg[1].x1+2,bg[1].y1+2); bs:draw(); bs:choose(2); bs:draw()
 check(true,'Drew at '..size[1]..'x'..size[2])
end

-- 8. Sign-in on a computer lasts while you play, and ends after IDLE without play.
local files,now={},0
fs={exists=function(p) return files[p]~=nil end,delete=function(p) files[p]=nil end,
 open=function(p,mode)
  if mode=='w' then local buf={}; return {write=function(x) buf[#buf+1]=x end,close=function() files[p]=table.concat(buf) end} end
  return {readAll=function() return files[p] end,close=function() end}
 end}
local store={}
textutils={serializeJSON=function(v) store[#store+1]=v; return tostring(#store) end,unserializeJSON=function(x) return store[tonumber(x)] end}
os.epoch=function() return now end
check(not players.current(),'Nobody at first')
players.signIn({account='crane',name='CRANE',mascot='fox'})
eq(players.current().name,'CRANE','Signed in'); eq(players.current().mascot,'fox','With mascot')
now=players.IDLE-1000; players.touch()
now=now+players.IDLE-1000; eq(players.current() and players.current().account,'crane','Playing keeps you signed in')
now=now+players.IDLE+1; check(not players.current(),'Walking away signs you out')
players.signIn({account='crane'}); players.signOut(); check(not players.current(),'SIGN OUT')
local ui=require('derby.ui'); players.signIn({account='robin',name='ROBIN'})
eq(ui.card().account,'robin','Games see the player as their card'); eq(ui.card().path,'player','One seat per computer')
fs,textutils=nil,nil

print('PASS players and WHO ARE YOU? ('..count..' checks)')
