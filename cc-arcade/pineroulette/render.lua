-- Pine Roulette screen: 3D wheel left, board right, buttons below. Colour is
-- always also said in words ("13 ODD", BET 10, WON 12).
local pine=require('derby.vendor.Pine3D')
local scene=require('pineroulette.scene')
local rules=require('pineroulette.rules')
local mesh=require('casino.mesh')
local buttons=require('casino.buttons')
local bigtext=require('casino.bigtext')
local M={}
M.minW,M.minH=39,19
-- Tile text and background, light-on-dark or dark-on-light.
M.tileTones={
 low={colors.black,colors.white},mid={colors.black,colors.white},high={colors.black,colors.white},
 zero={colors.white,colors.green},
 -- EVEN and ODD wear the wheel's colours: even numbers are black, odd ones red.
 even={colors.white,colors.gray},odd={colors.white,colors.red},
}
local function big(h) return h>=30 end
-- Where everything goes on a w x h screen.
function M.layout(w,h)
 local L={w=w,h=h}
 L.top=2
 L.bottom=h-buttons.rows(h)-1          -- a blank row keeps tiles off the buttons
 L.left=math.floor(w*.4)
 L.messageRows=big(h) and 8 or 4
 L.frameH=L.bottom-L.top+1-L.messageRows
 L.message=L.top+L.frameH
 -- Board: two columns, three rows, with a gap between rows.
 local x1=L.left+2
 local rows=L.bottom-L.top+1
 local th=math.max(2,math.floor((rows-2)/3))
 local gaps=math.min(2,rows-3*th)
 local tw=math.floor((w-x1+1-1)/2)
 L.tiles={}
 local y=L.top
 for row=0,2 do
  for col=0,1 do
   local i=row*2+col+1
   local a=x1+col*(tw+1)
   L.tiles[i]={x1=a,x2=col==1 and w or a+tw-1,y1=y,y2=y+th-1,bet=rules.bets[i]}
  end
  y=y+th+(row<gaps and 1 or 0)
 end
 return L
end
-- The bet under a touch, or nil.
function M.hit(w,h,x,y)
 for _,r in ipairs(M.layout(w,h).tiles) do
  if x>=r.x1 and x<=r.x2 and y>=r.y1 and y<=r.y2 then return r.bet.name end
 end
end
local function fill(t,x1,x2,y,bg)
 if x2<x1 then return end
 t.setCursorPos(x1,y); t.setBackgroundColor(bg); t.write(string.rep(' ',x2-x1+1))
end
local function centre(t,x1,x2,y,text,fg,bg)
 local width=x2-x1+1; if width<1 then return end
 text=tostring(text):sub(1,width)
 local lp=math.floor((width-#text)/2)
 t.setCursorPos(x1,y); t.setTextColor(fg); t.setBackgroundColor(bg)
 t.write(string.rep(' ',lp)..text..string.rep(' ',width-lp-#text))
end
-- Words into lines of at most width characters.
-- A newline always starts a new line.
function M.wrap(text,width)
 local lines={}
 for para in (tostring(text or '')..'\n'):gmatch('([^\n]*)\n') do
  local line=''
  for word in para:gmatch('%S+') do
   if line=='' then line=word elseif #line+1+#word<=width then line=line..' '..word
   else lines[#lines+1]=line; line=word end
  end
  if line~='' then lines[#lines+1]=line end
 end
 return lines
end
-- Under the wheel: the message, in big letters when it fits.
local function message(t,L,text,highlight)
 local fg,bg=colors.yellow,colors.black
 if highlight then fg,bg=colors.black,colors.yellow end
 for r=0,L.messageRows-1 do fill(t,1,L.left,L.message+r,bg) end
 local bigChars=math.floor((2*L.left-1)/4)
 -- The big font has no comma; a line break reads the same.
 local lines=M.wrap(tostring(text or ''):gsub(',',''),bigChars)
 local ok=#lines*2+(#lines-1)<=L.messageRows
 for _,l in ipairs(lines) do if not bigtext.width(l) then ok=false end end
 if big(L.h) and ok then
  local y=L.message+math.floor((L.messageRows-(#lines*3-1))/2)
  for _,l in ipairs(lines) do bigtext.draw(t,math.floor((L.left-bigtext.width(l))/2)+1,y,l,fg,bg); y=y+3 end
  return
 end
 lines=M.wrap(text,L.left)
 local y=L.message+math.max(0,math.floor((L.messageRows-#lines)/2))
 for i,l in ipairs(lines) do if i<=L.messageRows then centre(t,1,L.left,y+i-1,l,fg,bg) end end
end
-- One betting tile: its name, the odds, then the chips on it or, after a spin, WON or LOST.
local function tile(t,r,v)
 local bet=r.bet
 local stake=(v.stakes or {})[bet.name] or 0
 local won=v.wins and v.wins[bet.name]
 local tone=M.tileTones[bet.name]
 local fg,bg=tone[1],tone[2]
 if won then fg,bg=colors.black,colors.lime end
 for y=r.y1,r.y2 do fill(t,r.x1,r.x2,y,bg) end
 local width=r.x2-r.x1+1; local height=r.y2-r.y1+1
 local label=bet.label
 if won then label='>'..label..'<' end
 local odds='PAYS '..rules.odds(bet)
 if #odds>width then odds=rules.odds(bet) end
 -- Name and odds sit in the middle of the tile, above the status row.
 local bw=height>=6 and bigtext.width(label)
 if bw and bw>width-2 then bw=nil end
 local need=(bw and 2 or 1)+1
 local y=r.y1+math.max(0,math.floor((height-1-need)/2))
 if bw then bigtext.draw(t,r.x1+math.floor((width-bw)/2),y,label,fg,bg); y=y+2
 else centre(t,r.x1,r.x2,y,label,fg,bg); y=y+1 end
 if y<r.y2 or (y==r.y2 and stake==0) then centre(t,r.x1,r.x2,y,odds,fg,bg) end
 local status
 if won then status={'WON '..(won-stake),colors.black,colors.yellow}
 elseif v.wins and stake>0 then status={'LOST '..stake,colors.black,colors.lightGray}
 elseif stake>0 then status={'BET '..stake,colors.black,colors.yellow} end
 if status then centre(t,r.x1,r.x2,r.y2,status[1],status[2],status[3]) end
end
-- With the controller (casino/buttons.lua pad), the computer's screen shows the six bets
-- as buttons, then the game's own; the monitor keeps the board to show the chips.
function M.padOptions(v)
 local list={}
 for _,bet in ipairs(rules.bets) do
  local stake=(v.stakes or {})[bet.name] or 0; local won=v.wins and v.wins[bet.name]
  list[#list+1]={name='place:'..bet.name,label=bet.label,colors=won and {colors.black,colors.lime} or M.tileTones[bet.name],
   note=won and ('WON '..(won-stake)) or (v.wins and stake>0) and ('LOST '..stake) or stake>0 and ('BET '..stake) or ('PAYS '..rules.odds(bet))}
 end
 for _,o in ipairs(v.options or {}) do list[#list+1]=o end
 return list
end
function M.new(t)
 assert(t.isColor(),'Pine Roulette requires an advanced colour computer or monitor')
 require('casino.palette').apply(t)
 local w,h=t.getSize()
 local L=M.layout(w,h)
 local old=term.redirect(t)
 local f=pine.newFrame(1,L.top,L.left,math.max(1,L.frameH)); f:setBackgroundColor(colors.black)
 local wheel=f:newObject(scene.wheel(),0,0,0)
 local bowl=f:newObject(scene.bowl(),0,0,0)
 local ball=f:newObject(scene.ball(),0,0,0)
 -- Spinning zooms the wheel to full screen, seen from above (Austen). z: 0 to 1.
 local z,full=0,false
 local function lerp(a,b) return a+(b-a)*z end
 local function place()
  if full then f:setSize(1,L.top,w,h-L.top+1)
  else f:setSize(1,L.top,L.left,math.max(1,L.frameH)); t.setBackgroundColor(colors.black); t.clear() end
 end
 local function aim()
  -- Pull back on tall, narrow panels so the whole wheel stays in view.
  local fw,fh=full and w or L.left,full and h-L.top+1 or math.max(1,L.frameH)
  local aspect=fw*2/(fh*3)
  f:setFoV(aspect<1 and 70 or lerp(55,48))
  mesh.look(f,lerp(-5.2,-1.9),lerp(5.6,11.2),0,lerp(.4,-.35),0,0)
 end
 aim()
 term.redirect(old)
 local api={frame=f}
 -- v: wheel, ball, spinning, stakes, wins, credits, bet, title, message
 function api:draw(v)
  local previous=term.redirect(t)
  local ww,hh=t.getSize()
  if ww~=w or hh~=h then w,h=ww,hh; L=M.layout(w,h); place(); aim() end
  if w<M.minW or h<M.minH then
   t.setBackgroundColor(colors.black); t.clear()
   centre(t,1,w,2,'PINE ROULETTE needs 39 x 19',colors.white,colors.black)
   centre(t,1,w,4,'Use a larger monitor.',colors.white,colors.black)
   term.redirect(previous); return
  end
  -- Ease in over about half a second of frames, and back out for the result.
  local goal=v.spinning and 1 or 0
  if z~=goal then
   z=goal>z and math.min(goal,z+.12) or math.max(goal,z-.12)
   if (z>0)~=full then full=z>0; place() end
   aim()
  end
  wheel:setRot(0,v.wheel or 0,0)
  local b=v.ball or {angle=scene.pointer,radius=(scene.outer+scene.track)/2,y=scene.top+.1}
  ball:setPos(b.radius*math.cos(b.angle),b.y or scene.top+.1,b.radius*math.sin(b.angle))
  f:drawObjects({bowl,wheel,ball}); f:drawBuffer()
  buttons.title(t,v.title or 'PINE ROULETTE',('CREDITS %s  BET %d'):format(tostring(v.credits or '--'),v.bet or 0))
  if full then term.redirect(previous); return end
  -- The column between the wheel and the board, and the row above the buttons.
  for y=L.top,L.bottom+1 do fill(t,L.left+1,L.left+1,y,colors.black) end
  fill(t,L.left+2,w,L.bottom+1,colors.black)
  message(t,L,v.message,v.highlight)
  for y=L.top,L.bottom do fill(t,L.left+2,w,y,colors.black) end
  for _,r in ipairs(L.tiles) do tile(t,r,v) end
  buttons.status((v.message or ''):gsub('\n',' '),v.highlight)
  buttons.draw(t,buttons.pad and M.padOptions(v) or v.options or {})
  term.redirect(previous)
 end
 return api
end
return M
