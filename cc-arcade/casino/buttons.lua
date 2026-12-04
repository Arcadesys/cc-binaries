-- Big touch buttons along the bottom of a casino game, like a video poker or video
-- blackjack machine. Each button is a solid block of colour with an icon, a word and
-- the word on its own (number keys still pick them), so it reads from across the room and never relies on colour alone.
-- Buttons that can't be used right now are left out, not greyed out. The top-right
-- corner stays free for the arcade's X exit button.
--
-- options: list of {name=, label=, icon=?, tone=?}. An option with an empty label is a
-- gap. hit() returns the option's own index, so number keys and touches agree.
local bigtext=require('casino.bigtext')
local M={}
-- Text and background for each tone; every pair is light-on-dark or dark-on-light.
M.tones={
 go={colors.black,colors.lime},       -- deal, spin, roll, start
 money={colors.black,colors.yellow},  -- bets
 plain={colors.black,colors.white},   -- stand, take, back
 special={colors.black,colors.lightBlue}, -- double, split
 stop={colors.white,colors.red},      -- cash out, cancel
}
-- Default icon and tone by option name. Icons are plain characters so every
-- monitor can draw them.
M.kinds={
 deal={'>>','go'},spin={'>>','go'},roll={'::','go'},start={'>>','go'},ante={'$','go'},hit={'+','go'},
 stand={'=','plain'},take={'v','plain'},back={'<','plain'},retry={'@','plain'},mascot={'*','plain'},
 bet={'$','money'},max={'$$','money'},more={'+','plain'},fewer={'-','plain'},
 prev={'<','plain'},next={'>','plain'},prevMascot={'<','plain'},nextMascot={'>','plain'},mascotReady={'OK','go'},
 double={'x2','special'},split={'<>','special'},
 cash={'^','stop'},cancel={'X','stop'},quit={'X','stop'},
}
-- The controller: when a game shows on a monitor, the computer's own screen (pad) holds
-- its buttons in huge letters and the monitor shows only the game (casino/app.lua sets
-- pad). popup: Pine Jack also pops its buttons up beside the cards on the monitor.
M.pad=nil; M.popup=false; M.info={}
-- Rows the button panel takes: 3 on small screens, 5 when there's room, none on a monitor
-- whose buttons are on the pad.
function M.rows(h) if M.pad then return 0 end if h>=30 then return 5 end return 3 end
local function visible(options)
 local list={}
 for i,o in ipairs(options or {}) do if o and o.label and o.label~='' then list[#list+1]={index=i,option=o} end end
 return list
end
-- Rectangles for the visible options, evenly across the width with a gap between.
function M.layout(w,h,options)
 local list=visible(options); local n=#list
 local rows=M.rows(h); local out={}
 if n==0 then return out end
 local gap=n>1 and 1 or 0
 local width=math.max(1,math.floor((w-gap*(n-1))/n))
 local extra=w-(width*n+gap*(n-1))
 local x=1
 for k,item in ipairs(list) do
  local bw=width+(k<=extra and 1 or 0)
  out[#out+1]={index=item.index,option=item.option,x1=x,x2=x+bw-1,y1=h-rows+1,y2=h}
  x=x+bw+gap
 end
 return out
end
-- Rectangles for n buttons in a box: one column for up to three, then 2 x 2, 2 x 3, 3 x 3,
-- then four columns.
function M.grid(x1,y1,x2,y2,list)
 local n=#list; local out={}
 if n==0 then return out end
 local cols=n<=3 and 1 or n<=6 and 2 or n<=9 and 3 or 4
 local rows=math.ceil(n/cols)
 local bw=math.floor((x2-x1+1-(cols-1))/cols); local bh=math.floor((y2-y1+1-(rows-1))/rows)
 for k,item in ipairs(list) do
  local c,r=(k-1)%cols,math.floor((k-1)/cols)
  local a=x1+c*(bw+1); local b=y1+r*(bh+1)
  out[k]={index=item.index,option=item.option,x1=a,x2=c==cols-1 and x2 or a+bw-1,y1=b,y2=r==rows-1 and y2 or b+bh-1}
 end
 return out
end
function M.padLayout(options)
 local w,h=M.pad.getSize(); return M.grid(1,3,w,h,visible(options))
end
-- Pine Jack's pop-up: a small stack of buttons right of the player's cards, above the
-- dealer and player lines. Each button is four rows (one on small monitors) with a
-- black edge round them all so they stand out on the felt.
function M.popupBox(w,h,options)
 local list=visible(options); local bh=h>=30 and 4 or 1
 local width=8
 for _,item in ipairs(list) do width=math.max(width,(bh>1 and bigtext.width(item.option.label) or #item.option.label)+4) end
 local height=#list*(bh+1)+1
 local x1=math.min(math.floor(w*.6),w-width); local y1=math.max(2,math.min(math.floor(h*.62-height/2),h-3-height))
 return x1,y1,x1+width-1,y1+height-1,bh
end
function M.popupLayout(w,h,options)
 local x1,y1,x2,_,bh=M.popupBox(w,h,options); local out={}
 for k,item in ipairs(visible(options)) do
  local y=y1+1+(k-1)*(bh+1)
  out[k]={index=item.index,option=item.option,x1=x1+1,x2=x2-1,y1=y,y2=y+bh-1,small=true}
 end
 return out
end
local function inside(list,x,y)
 for _,r in ipairs(list) do if x>=r.x1 and x<=r.x2 and y>=r.y1 and y<=r.y2 then return r.index end end
end
-- The option index under a touch or click, or nil. e is the event: with a pad, clicks
-- on the computer's screen use the pad and monitor touches only reach Jack's pop-up.
function M.hit(w,h,options,x,y,e)
 if M.pad and e then
  if e=='mouse_click' then return inside(M.padLayout(options),x,y) end
  if M.popup then return inside(M.popupLayout(w,h,options),x,y) end
  return
 end
 for _,r in ipairs(M.layout(w,h,options)) do
  if x>=r.x1 and x<=r.x2 and y>=r.y1 and y<=r.y2 then return r.index end
 end
end
local function centre(t,x1,x2,y,text,fg,bg)
 local width=x2-x1+1; text=text:sub(1,width)
 local lp=math.floor((width-#text)/2)
 t.setCursorPos(x1,y); t.setTextColor(fg); t.setBackgroundColor(bg)
 t.write(string.rep(' ',lp)..text..string.rep(' ',width-lp-#text))
end
-- Huge text: bigtext's 3 x 5 letters with each dot a block of scale columns by one row,
-- five rows tall. Width in columns.
function M.hugeWidth(text,scale) if not bigtext.width(text) then return nil end return (#text*4-1)*scale end
function M.huge(t,x,y,text,fg,bg,scale)
 for row=1,5 do
  t.setCursorPos(x,y+row-1)
  for i=1,#text do
   local g=bigtext.glyphs[text:sub(i,i)][row]
   for k=1,3 do t.setBackgroundColor(g:sub(k,k)=='#' and fg or bg); t.write(string.rep(' ',scale)) end
   if i<#text then t.setBackgroundColor(bg); t.write(string.rep(' ',scale)) end
  end
 end
end
-- One button filling r with the biggest label that fits, the icon above and any note
-- (o.note, such as BET 10) below. o.colors={text,background} overrides the tone.
function M.face(t,r,o,pressed)
 local kind=M.kinds[o.name] or {}
 local tone=M.tones[o.tone or kind[2] or 'plain'] or M.tones.plain
 local fg,bg=tone[1],tone[2]
 if o.colors then fg,bg=o.colors[1],o.colors[2] end
 if pressed and pressed[o.name] then fg,bg=bg,colors.gray end
 local width,height=r.x2-r.x1+1,r.y2-r.y1+1
 for y=r.y1,r.y2 do centre(t,r.x1,r.x2,y,'',fg,bg) end
 local extra=(o.note and 1 or 0)
 for _,scale in ipairs(r.small and {} or {2,1}) do
  local hw=M.hugeWidth(o.label,scale)
  if hw and hw<=width-2 and height>=5+extra then
   local y=r.y1+math.floor((height-5-extra)/2)
   M.huge(t,r.x1+math.floor((width-hw)/2),y,o.label,fg,bg,scale)
   if o.note then centre(t,r.x1,r.x2,y+5,o.note,fg,bg) end
   return
  end
 end
 local big=bigtext.width(o.label)
 local lines=1+extra+((height>=4+extra and not r.small) and 1 or 0)
 local y=r.y1+math.floor((height-(big and big<=width-2 and 2 or 1)-lines+1)/2)
 if lines>1+extra then centre(t,r.x1,r.x2,y,o.icon or kind[1] or '',fg,bg); y=y+1 end
 if big and big<=width-2 then bigtext.draw(t,r.x1+math.floor((width-big)/2),y,o.label,fg,bg); y=y+2
 else centre(t,r.x1,r.x2,y,o.label,fg,bg); y=y+1 end
 if o.note then centre(t,r.x1,r.x2,y,o.note,fg,bg) end
end
-- The pad: the game's name and the player's credits on top, the game's message under
-- them (M.info, set by title() and status()), then the buttons as big as they fit.
function M.drawPad(options,pressed)
 local t=M.pad; local w=t.getSize()
 t.setBackgroundColor(colors.black); t.clear()
 local i=M.info
 t.setCursorPos(1,1); t.setBackgroundColor(colors.blue); t.setTextColor(colors.yellow)
 t.write((' '..(i.title or '')..string.rep(' ',w)):sub(1,w))
 if i.right then t.setCursorPos(math.max(1,w-M.exitWidth(w,19)-#i.right),1); t.setTextColor(colors.white); t.write(i.right) end
 centre(t,1,w,2,i.message or '',i.highlight and colors.black or colors.yellow,i.highlight and colors.yellow or colors.black)
 for _,r in ipairs(M.padLayout(options)) do M.face(t,r,r.option,pressed) end
end
-- What the game is saying, for the top of the pad.
function M.status(message,highlight) M.info.message=message; M.info.highlight=highlight end
-- pressed: optional {name=true} to show a button as held down.
function M.draw(t,options,pressed)
 if M.pad and t~=M.pad then
  M.drawPad(options,pressed)
  if M.popup and #visible(options)>0 then
   local w,h=t.getSize(); local x1,y1,x2,y2=M.popupBox(w,h,options)
   for y=y1,y2 do centre(t,x1,x2,y,'',colors.black,colors.black) end
   for _,r in ipairs(M.popupLayout(w,h,options)) do M.face(t,r,r.option,pressed) end
  end
  return
 end
 local w,h=t.getSize()
 local rows=M.rows(h)
 t.setBackgroundColor(colors.black)
 for y=h-rows+1,h do t.setCursorPos(1,y); t.clearLine() end
 for _,r in ipairs(M.layout(w,h,options)) do
  local o=r.option; local kind=M.kinds[o.name] or {}
  local tone=M.tones[o.tone or kind[2] or 'plain'] or M.tones.plain
  local fg,bg=tone[1],tone[2]
  if pressed and pressed[o.name] then fg,bg=bg,colors.gray end
  local icon=o.icon or kind[1] or ''
  -- Number keys still work, but the buttons no longer print them: these are touch
  -- screens first, and the hint was clutter beside the word.
  local hint=''
  local width=r.x2-r.x1+1
  local big=rows>=5 and bigtext.width(o.label)
  if big and big<=width-2 then
   -- Large monitor: icon, the label in big letters, then the key hint.
   local lines={icon,'','',hint,''}
   for i,text in ipairs(lines) do centre(t,r.x1,r.x2,r.y1+i-1,text,fg,bg) end
   bigtext.draw(t,r.x1+math.floor((width-big)/2),r.y1+1,o.label,fg,bg)
  else
   local lines
   if rows>=5 then lines={'',icon,o.label,hint,''}
   else lines={icon,o.label,hint} end
   for i,text in ipairs(lines) do centre(t,r.x1,r.x2,r.y1+i-1,text,fg,bg) end
  end
 end
end
-- The option a key picks: number keys pick that button; Space and Enter pick a lone
-- button, otherwise the middle one (index 2) as the old CENTER button did.
local NUMBERS={'one','two','three','four','five','six'}
function M.key(code,options)
 local list=visible(options)
 for i,name in ipairs(NUMBERS) do if keys[name]==code then return options and options[i] and options[i].label~='' and i or nil end end
 if code==keys.space or code==keys.enter then
  if #list==1 then return list[1].index end
  return 2
 end
end
-- Columns the arcade's X exit button and its touch margin take in the top-right corner
-- (see pinearcade/exit.lua), so the title bar keeps its text clear of them.
function M.exitWidth(w,h) if w>=60 and h>=24 then return 7 end return 5 end
-- Title bar: the game name on the left, credits and bet on the right, in large-contrast
-- yellow and white on blue.
function M.title(t,title,right)
 M.info.title,M.info.right=title,right
 local w,h=t.getSize()
 t.setCursorPos(1,1); t.setBackgroundColor(colors.blue); t.setTextColor(colors.yellow)
 t.write((' '..title..string.rep(' ',w)):sub(1,w))
 local x=w-M.exitWidth(w,h)-#right
 if x>#title+2 then t.setCursorPos(x,1); t.setTextColor(colors.white); t.write(right) end
end
return M
