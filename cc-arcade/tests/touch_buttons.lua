-- Phase 3: the shared touch buttons (casino/buttons.lua) and each casino game's screen.
-- Execute with: python3 cc-arcade/tools/test_contracts.py --suite tests/touch_buttons.lua
-- Pretend monitors only; real monitor touches still need a check in Minecraft.
local count=0
local function check(v,msg) count=count+1; assert(v,msg) end
local function eq(a,b,msg) check(a==b,(msg or '')..': expected '..tostring(b)..', got '..tostring(a)) end
colors=colors or {}
for i,name in ipairs({'white','orange','magenta','lightBlue','yellow','lime','pink','gray','lightGray','cyan','purple','blue','brown','green','red','black'}) do colors[name]=colors[name] or math.tointeger(2^(i-1)) end
keys=keys or setmetatable({},{__index=function(t,k) rawset(t,k,k); return k end})
local buttons=dofile('casino/buttons.lua')
local screen=dofile('tools/screens/screen.lua')

-- Layout: buttons fill the width with one-column gaps, and gaps keep option numbers.
local four={{name='hit',label='HIT'},{name='stand',label='STAND'},{name='double',label='DOUBLE'},{name='split',label='SPLIT'}}
local r=buttons.layout(51,19,four)
eq(#r,4,'Four buttons'); eq(r[1].x1,1,'First starts at the left edge'); eq(r[4].x2,51,'Last ends at the right edge')
for i=2,4 do eq(r[i].x1,r[i-1].x2+2,'One-column gap before button '..i) end
eq(r[1].y1,17,'Three rows on a 19-row screen'); eq(r[1].y2,19,'Buttons reach the bottom row')
eq(buttons.rows(19),3,'Small screen panel'); eq(buttons.rows(40),5,'Big screen panel')
local gapped={{name='',label=''},{name='roll',label='ROLL'},{name='',label=''}}
r=buttons.layout(51,19,gapped)
eq(#r,1,'Gaps are not drawn'); eq(r[1].index,2,'The lone button keeps its option number'); eq(r[1].x2-r[1].x1+1,51,'A lone button is full width')

-- Touch: anywhere inside a button picks it; gaps and the table above pick nothing.
eq(buttons.hit(51,19,four,1,17),1,'Top-left corner of HIT'); eq(buttons.hit(51,19,four,51,19),4,'Bottom-right corner of SPLIT')
local between=buttons.layout(51,19,four)[1].x2+1
eq(buttons.hit(51,19,four,between,18),nil,'Gap between buttons'); eq(buttons.hit(51,19,four,10,16),nil,'Above the panel')
eq(buttons.hit(51,19,gapped,3,18),2,'Touching the full-width ROLL picks option 2')

-- Keys: numbers match the hints; Space picks a lone button, else the middle one.
eq(buttons.key(keys.four,four),4,'4 picks SPLIT'); eq(buttons.key(keys.five,four),nil,'No fifth button')
eq(buttons.key(keys.one,gapped),nil,'A gap has no key'); eq(buttons.key(keys.space,gapped),2,'Space rolls')
eq(buttons.key(keys.enter,{{name='retry',label='RETRY'}}),1,'Enter picks a lone RETRY')
eq(buttons.key(keys.space,four),2,'Space picks the middle button when there is a choice')

-- Drawing: each button is one solid colour block, words never rely on colour alone.
local t=screen.new(51,19)
buttons.draw(t,four)
local function row(y) local s=''; for x=1,51 do s=s..t.char(x,y) end return s end
check(row(18):find('HIT') and row(18):find('STAND') and row(18):find('DOUBLE') and row(18):find('SPLIT'),'Every label is written: '..row(18))
check(not row(19):find('%['),'Touch screens first: no number key hints on the buttons: '..row(19))
local bg=t.bg(1,17); for y=17,19 do for x=1,buttons.layout(51,19,four)[1].x2 do eq(t.bg(x,y),bg,'HIT is one solid block') end end
check(t.bg(1,17)~=t.bg(51,17),'Neighbouring kinds of button differ in colour as well as words')
t=screen.new(51,19); buttons.draw(t,gapped)
check(not row(19):find('%['),'A lone button shows no number hint')

-- Title bar keeps the exit X's corner clear (pinearcade/exit.lua).
local exit=dofile('pinearcade/exit.lua')
for _,size in ipairs({{51,19},{39,19},{80,40}}) do
 t=screen.new(size[1],size[2])
 buttons.title(t,'PINE JACK','CREDITS 100  BET 2')
 local box=exit.box(size[1],size[2])
 for x=box.x1-1,size[1] do eq(t.char(x,1),' ','Exit corner clear at column '..x..' on '..size[1]..' wide') end
end

-- The controller: a game on a monitor puts its buttons on the computer's own screen.
local pad=screen.new(51,19)
buttons.pad=pad
eq(buttons.rows(40),0,'No button bar on a monitor whose buttons are on the pad')
local mon=screen.new(82,40)
buttons.title(mon,'PINE JACK','CREDITS 98  BET 2'); buttons.status('16',false)
buttons.draw(mon,four)
local function padRow(y) local s=''; for x=1,51 do s=s..pad.char(x,y) end return s end
check(padRow(1):find('PINE JACK') and padRow(1):find('CREDITS 98'),'Pad title shows the game and credits: '..padRow(1))
check(padRow(2):find('16'),'Pad shows what the game is saying: '..padRow(2))
local box=exit.box(51,19)
for x=box.x1-1,51 do eq(pad.char(x,1),' ','Exit corner clear on the pad at column '..x) end
local pr=buttons.padLayout(four)
eq(#pr,4,'Four pad buttons'); eq(pr[1].y1,3,'Pad buttons start under the title and message'); eq(pr[4].y2,19,'Pad buttons reach the bottom')
for _,q in ipairs(pr) do check(q.y2-q.y1+1>=5,'Pad buttons are tall enough for huge letters') end
check(pad.bg(pr[1].x1,pr[1].y1)~=pad.bg(pr[2].x1,pr[2].y1),'HIT and STAND differ in colour as well as words')
-- HIT in huge letters: the letter H's left stroke runs five rows.
local hx; for x=pr[1].x1,pr[1].x2 do if pad.bg(x,pr[1].y1+2)~=pad.bg(pr[1].x1,pr[1].y1) then hx=x; break end end
check(hx,'HIT is drawn in block letters')
local tall=0; for y=pr[1].y1,pr[1].y2 do if pad.bg(hx,y)~=pad.bg(pr[1].x1,pr[1].y1) then tall=tall+1 end end
eq(tall,5,'Huge letters are five rows tall')
eq(buttons.hit(82,40,four,pr[2].x1+1,pr[2].y1+1,'mouse_click'),2,'A click on the pad picks STAND')
eq(buttons.hit(82,40,four,40,38,'monitor_touch'),nil,'The monitor has no buttons to touch')
eq(buttons.hit(82,40,four,pr[1].x1,2,'mouse_click'),nil,'The message row is not a button')
-- Pine Jack's pop-up: beside the cards on the monitor, the same buttons.
buttons.popup=true
mon=screen.new(82,40); buttons.draw(mon,four)
local pl=buttons.popupLayout(82,40,four)
eq(#pl,4,'Four pop-up buttons')
check(pl[1].x1>=math.floor(82*.6),'Pop-up sits right of the cards')
check(pl[4].y2<=40-3,'Pop-up stays above the dealer and player lines')
eq(buttons.hit(82,40,four,pl[3].x1+1,pl[3].y1+1,'monitor_touch'),3,'Touching DOUBLE in the pop-up picks it')
eq(buttons.hit(82,40,four,pl[3].x1+1,pl[3].y1+1,'mouse_click'),nil,'A click at those cells on the pad is a different place')
local x1,y1=buttons.popupBox(82,40,four)
eq(mon.bg(x1,y1),'f','Pop-up has a black edge')
local text=''; for y=pl[2].y1,pl[2].y2 do for x=pl[2].x1,pl[2].x2 do text=text..mon.char(x,y) end end
check(#text:gsub('%s','')>0,'STAND is written in the pop-up')
buttons.popup=false; buttons.pad=nil
eq(buttons.rows(40),5,'Without a pad the bar is back')

-- Every casino game draws the panel on a real-size screen without errors. The shots
-- come from tools/screens/shoot.lua, run here in a temporary folder.
local dir=os.tmpname(); os.remove(dir); os.execute('mkdir -p '..dir)
local lua=arg and arg[-1] or 'lua'
for _,size in ipairs({{51,19},{39,19},{80,40}}) do
 local ok=os.execute(('%s tools/screens/shoot.lua %s %d %d > /dev/null'):format(lua,dir,size[1],size[2]))
 check(ok==true or ok==0,'Screens render at '..size[1]..' x '..size[2])
 for _,name in ipairs({'pinejack-2-decide','pineslots-1-ready','pinebox-3-roll','pinebox-free-2-roll'}) do
  local f=io.open(dir..'/'..name..'.json'); check(f,name..' written at '..size[1]..' x '..size[2])
  local text=f:read('a'); f:close()
  check(text:find('"w":'..size[1]),name..' has the right width')
 end
end
-- With the controller (PAD=1) the games draw the monitor and the computer's screen.
local ok=os.execute(('PAD=1 %s tools/screens/shoot.lua %s 82 40 > /dev/null'):format(lua,dir))
check(ok==true or ok==0,'Screens render with the controller')
for _,name in ipairs({'pinejack-2-decide-pad','pineslots-1-ready-pad','pinebox-3-roll-pad','pineroulette-2-bets-pad'}) do
 local f=io.open(dir..'/'..name..'.json'); check(f,name..' written'); f:close()
end
os.execute('rm -rf '..dir)
print('PASS touch buttons ('..count..' checks; pretend monitors, not real Minecraft)')
