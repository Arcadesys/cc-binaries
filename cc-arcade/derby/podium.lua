-- The podium: how the last race finished, and who bet on whom with what they won or
-- lost. The race wall shows it after the finish; `race podium` shows it on a screen of
-- its own. The bets come from the house (each ticket is on a player card's account),
-- by the name on the account. Words and numbers carry everything, so colour is never
-- the only cue: WON 26 / LOST 10, and each car by its number as well as its colour.
local bigtext=require('casino.bigtext')
local sim=require('derby.sim')
local M={}
M.carColors={colors.red,colors.lightBlue,colors.lime,colors.yellow}
M.carText={colors.white,colors.black,colors.black,colors.black}
M.ordinal={'1ST','2ND','3RD','4TH'}

local function clean(text) return (tostring(text):upper():gsub('.',function(ch) return bigtext.glyphs[ch] and ch or ' ' end)) end
local function put(t,x,y,text,fg,bg) t.setCursorPos(x,y); t.setTextColor(fg); t.setBackgroundColor(bg); t.write(text) end
local function rect(t,x1,y1,x2,y2,bg)
 if x2<x1 then return end
 for y=y1,y2 do put(t,x1,y,string.rep(' ',x2-x1+1),colors.white,bg) end
end
-- Text centred between x1 and x2, big letters when they fit. Returns rows used.
local function centred(t,x1,x2,y,text,fg,bg,big)
 text=clean(text); local width=x2-x1+1
 local bw=big and bigtext.width(text)
 if bw and bw<=width then bigtext.draw(t,x1+math.floor((width-bw)/2),y,text,fg,bg); return 2 end
 text=text:sub(1,width)
 put(t,x1+math.max(0,math.floor((width-#text)/2)),y,text,fg,bg); return 1
end
-- Text at x, at most width columns, big when it fits. Returns columns used.
local function at(t,x,y,text,fg,bg,width,big)
 text=clean(text)
 local bw=big and bigtext.width(text)
 if bw and bw<=width then bigtext.draw(t,x,y,text,fg,bg); return bw end
 text=text:sub(1,math.max(0,width)); put(t,x,y,text,fg,bg); return #text
end

-- Giant letters (each font pixel a 2 x 2 block): 6 wide, 10 tall, 8 apart. For a big
-- wall, so names read from across the room.
local function giantWidth(text)
 for ch in text:gmatch('.') do if not bigtext.glyphs[ch] then return nil end end
 return #text*8-2
end
local function giant(t,x,y,text,fg)
 local px=x
 for ch in text:gmatch('.') do
  for row,bits in ipairs(bigtext.glyphs[ch]) do
   for col=1,#bits do
    if bits:sub(col,col)=='#' then
     for dy=0,1 do t.setCursorPos(px+(col-1)*2,y+(row-1)*2+dy); t.setBackgroundColor(fg); t.write('  ') end
    end
   end
  end
  px=px+8
 end
end
-- Giant if it fits in width, else big, else plain. Returns columns used.
local function huge(t,x,y,text,fg,bg,width,rows)
 text=clean(text)
 local gw=rows>=10 and giantWidth(text)
 if gw and gw<=width then giant(t,x,y,text,fg); return gw end
 return at(t,x,y+math.floor((rows-2)/2),text,fg,bg,width,true)
end

-- One line per bet: who, which car and stake, and how it came out.
function M.lines(p)
 local out={}
 for _,b in ipairs(p and p.bets or {}) do
  local net=(b.paid or 0)-(b.stake or 0)
  out[#out+1]={name=tostring(b.name or 'PLAYER'),horse=b.horse,bet='CAR '..tostring(b.horse)..' BET '..tostring(b.stake),
   result=net>0 and ('WON '..net) or net<0 and ('LOST '..-net) or 'EVEN',won=net>0}
 end
 return out
end

-- Draws the podium on t from row top down. p: the snapshot's podium.
function M.draw(t,p,top)
 local w,h=t.getSize(); top=top or 1
 local big=w>=100 and h>=40
 rect(t,1,top,w,h,colors.black)
 if not p or not p.order or not p.order[1] then
  centred(t,1,w,top+2,'NO RACE RESULT YET',colors.yellow,colors.black,big); return
 end
 local y=top+(big and 1 or 0)
 y=y+centred(t,1,w,y,'PODIUM',colors.yellow,colors.black,big)+1
 -- Three steps: 2nd on the left, 1st in the middle and tallest, 3rd on the right.
 local heights=big and {12,9,7} or {5,4,3}
 local gap=2
 local each=math.floor((w-gap*4)/3)
 local xs={gap*2+each+1,gap+1,gap*3+each*2+1} -- 1st, 2nd, 3rd
 local base=y+heights[1]-1
 for place=1,3 do
  local car=p.order[place]
  if car then
   local x1=xs[place]; local x2=x1+each-1
   local y1=base-heights[place]+1
   local fg,bg=M.carText[car],M.carColors[car]
   rect(t,x1,y1,x2,base,bg)
   local ry=y1+(big and 1 or 0)
   ry=ry+centred(t,x1,x2,ry,M.ordinal[place],fg,bg,big)
   if big then ry=ry+1 end
   centred(t,x1,x2,ry,car..' '..sim.cars[car].name,fg,bg,big)
  end
 end
 y=base+1
 if p.order[4] then
  local car=p.order[4]
  y=y+centred(t,1,w,y,'4TH: '..car..' '..sim.cars[car].name,colors.lightGray,colors.black,false)
 end
 y=y+1
 -- Who bet on whom.
 local lines=M.lines(p)
 if #lines==0 then centred(t,1,w,y,'NO BETS THIS RACE',colors.white,colors.black,big); return end
 if y+(big and 1 or 0)>h then return end
 y=y+centred(t,1,w,y,'WHO BET ON WHOM',colors.yellow,colors.black,big)+(big and 1 or 0)
 -- On a big wall, giant letters when every player fits that way.
 local giantRows=big and #lines*11<=h-y+1 and w>=150
 local rowH=giantRows and 11 or big and 3 or 1
 local nameW=giantRows and 60 or math.floor(w*.36)
 local resultW=giantRows and 62 or big and 22 or 10
 local betX=nameW+3
 for k,l in ipairs(lines) do
  if y+(big and 1 or 0)>h then break end
  local bg=k%2==1 and colors.gray or colors.black
  rect(t,1,y,w,y+rowH-1-(giantRows and 1 or 0),bg)
  local ty=y+(big and math.floor((rowH-2)/2) or 0)
  if giantRows then huge(t,2,y,l.name,colors.white,bg,nameW-1,10)
  else at(t,2,ty,l.name,colors.white,bg,nameW-1,big) end
  -- The car's colour as a chip, with its number on it.
  local chip=big and 4 or 3
  local c=l.horse and M.carColors[l.horse] or colors.white
  rect(t,betX,y,betX+chip-1,y+rowH-1-(giantRows and 1 or 0),c)
  local num=tostring(l.horse or '?'); local nfg=l.horse and M.carText[l.horse] or colors.black
  if big then at(t,betX+1,y+math.floor((rowH-2)/2),num,nfg,c,chip-1,true)
  else put(t,betX+1,y,num,nfg,c) end
  at(t,betX+chip+1,ty,l.bet,colors.white,bg,w-betX-chip-resultW-3,big)
  if giantRows then
   local gw=giantWidth(clean(l.result))
   huge(t,w-gw,y,l.result,l.won and colors.lime or colors.yellow,bg,gw,10)
  else
   local rw=math.min(resultW,(big and bigtext.width(clean(l.result)) or #l.result))
   at(t,w-rw,ty,l.result,l.won and colors.lime or colors.yellow,bg,rw,big)
  end
  y=y+rowH
 end
 if p.more and y<=h then centred(t,1,w,y,'AND '..p.more..' MORE',colors.lightGray,colors.black,false) end
end

-- A screen that only shows the last podium. Reads the house once a second.
function M.run(client,t)
 if t.setTextScale then t.setTextScale(.5) end
 local timer=os.startTimer(0)
 while true do
  local e,a=os.pullEvent()
  if e=='timer' and a==timer then
   local v=client:read({op='snapshot'}) or {}
   require('derby.palette').apply(t)
   t.setBackgroundColor(colors.black); t.clear()
   local w=t.getSize()
   put(t,1,1,(' PINE GRAND PRIX | LAST RACE'..(v.podium and ' | '..tostring(v.podium.id):upper() or '')..string.rep(' ',w)):sub(1,w),colors.yellow,colors.blue)
   if v.ok then M.draw(t,v.podium,2) else centred(t,1,w,3,'HOUSE OFFLINE',colors.yellow,colors.black,true) end
   timer=os.startTimer(1)
  elseif e=='key' and (a==keys.q or a==keys.backspace) then return end
 end
end
return M
