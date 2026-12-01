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

-- Every casino game draws the panel on a real-size screen without errors. The shots
-- come from tools/screens/shoot.lua, run here in a temporary folder.
local dir=os.tmpname(); os.remove(dir); os.execute('mkdir -p '..dir)
local lua=arg and arg[-1] or 'lua'
for _,size in ipairs({{51,19},{39,19},{80,40}}) do
 local ok=os.execute(('%s tools/screens/shoot.lua %s %d %d > /dev/null'):format(lua,dir,size[1],size[2]))
 check(ok==true or ok==0,'Screens render at '..size[1]..' x '..size[2])
 for _,name in ipairs({'pinejack-2-decide','pineslots-1-ready','pinebox-3-roll'}) do
  local f=io.open(dir..'/'..name..'.json'); check(f,name..' written at '..size[1]..' x '..size[2])
  local text=f:read('a'); f:close()
  check(text:find('"w":'..size[1]),name..' has the right width')
 end
end
os.execute('rm -rf '..dir)
print('PASS touch buttons ('..count..' checks; pretend monitors, not real Minecraft)')
