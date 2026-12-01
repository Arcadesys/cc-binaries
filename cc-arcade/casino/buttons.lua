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
-- Rows the button panel takes: 3 on small screens, 5 when there's room.
function M.rows(h) if h>=30 then return 5 end return 3 end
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
-- The option index under a touch or click, or nil.
function M.hit(w,h,options,x,y)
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
-- pressed: optional {name=true} to show a button as held down.
function M.draw(t,options,pressed)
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
 local w,h=t.getSize()
 t.setCursorPos(1,1); t.setBackgroundColor(colors.blue); t.setTextColor(colors.yellow)
 t.write((' '..title..string.rep(' ',w)):sub(1,w))
 local x=w-M.exitWidth(w,h)-#right
 if x>#title+2 then t.setCursorPos(x,1); t.setTextColor(colors.white); t.write(right) end
end
return M
