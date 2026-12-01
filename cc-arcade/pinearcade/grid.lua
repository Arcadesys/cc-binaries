-- Pine Arcade's game grid: 4 or 6 game tiles to a page, each looping a short clip of the
-- game being played, with its name underneath. Tall < and > buttons on the sides turn the
-- page; the X in the top-right corner leaves. Light text on dark, the name of every tile
-- in words, nothing told by colour alone.
local clips=require('pinearcade.clips')
local exit=require('pinearcade.exit')
local M={}
local HEX='0123456789abcdef'
local function blitColor(c) local i=0; while c>1 do c=c/2; i=i+1 end return HEX:sub(i+1,i+1) end
local function fill(t,x,y,w,h,bg)
 local s=(' '):rep(w); local b=blitColor(bg):rep(w)
 for row=y,y+h-1 do t.setCursorPos(x,row); t.blit(s,b,b) end
end
local function text(t,x,y,w,s,fg,bg,center)
 if w<=0 then return end
 if #s>w then s=s:sub(1,w) end
 local pad=center and math.floor((w-#s)/2) or 0
 s=((' '):rep(pad)..s..(' '):rep(w)):sub(1,w)
 t.setCursorPos(x,y); t.blit(s,blitColor(fg):rep(w),blitColor(bg):rep(w))
end
-- Rows the TOUCH A GAME band takes at the bottom.
function M.bandRows(w,h)
 if h>=30 and w>=40 then return 3 end
 return 1
end
-- Where everything goes on a w x h screen.
function M.layout(w,h)
 local L={w=w,h=h}
 local box=exit.box(w,h)
 L.header=math.max(box.y2,h>=24 and 3 or 1)
 L.band=M.bandRows(w,h)
 L.arrow=w>=80 and 7 or w>=40 and 4 or 3
 local x1,x2=L.arrow+2,w-L.arrow-1
 local y1,y2=L.header+2,h-L.band-1
 if h<16 then y1=L.header+1; y2=h-L.band end
 L.cols=(x2-x1+1)>=3*18+2 and 3 or 2
 L.rows=(y2-y1+1)>=2*5+1 and 2 or 1
 L.perPage=L.cols*L.rows
 local tw=math.floor((x2-x1+1-(L.cols-1))/L.cols)
 local th=math.floor((y2-y1+1-(L.rows-1))/L.rows)
 -- Centre the grid in the space between the arrows.
 local gx=x1+math.floor(((x2-x1+1)-(tw*L.cols+L.cols-1))/2)
 local gy=y1+math.floor(((y2-y1+1)-(th*L.rows+L.rows-1))/2)
 L.tiles={}
 for r=1,L.rows do for c=1,L.cols do
  L.tiles[#L.tiles+1]={x=gx+(c-1)*(tw+1),y=gy+(r-1)*(th+1),w=tw,h=th}
 end end
 L.left={x=1,y=L.header+1,w=L.arrow,h=h-L.band-L.header}
 L.right={x=w-L.arrow+1,y=L.header+1,w=L.arrow,h=h-L.band-L.header}
 return L
end
-- What a touch at x, y means: 'EXIT', 'LEFT', 'RIGHT', the number of a tile on the page,
-- or nil.
function M.hit(L,x,y)
 if exit.hit(L.w,L.h,x,y) then return 'EXIT' end
 local function inside(r) return x>=r.x and x<r.x+r.w and y>=r.y and y<r.y+r.h end
 if inside(L.left) then return 'LEFT' end
 if inside(L.right) then return 'RIGHT' end
 for i,r in ipairs(L.tiles) do
  -- A touch in the gap beside a tile still counts for it.
  if x>=r.x-1 and x<=r.x+r.w and y>=r.y-1 and y<=r.y+r.h then return i end
 end
end
-- A tall arrow button: a solid white triangle pointing the way the page turns, on dark grey.
local function arrow(t,r,dir)
 fill(t,r.x,r.y,r.w,r.h,colors.gray)
 local inner=math.max(1,r.w-2)
 local reach=math.max(1,math.min(math.floor(r.h/2)-1,inner*2))
 local mid=r.y+math.floor((r.h-1)/2)
 for y=mid-reach,mid+reach do
  local d=math.abs(y-mid)
  local width=math.max(1,math.floor(inner*(reach-d)/reach+.5))
  -- Pointing left, the rows line up on the right and the widest reaches the left edge.
  local x=dir<0 and r.x+1+inner-width or r.x+1
  fill(t,x,y,width,1,colors.white)
 end
end
local function startup(t,r,item)
 fill(t,r.x,r.y,r.w,r.h-1,colors.blue)
 local lines={'CHOOSE WHAT','STARTS WHEN','THIS COMPUTER','TURNS ON'}
 local top=r.y+math.max(0,math.floor((r.h-1-#lines)/2))
 for i,s in ipairs(lines) do if top+i-1<r.y+r.h-1 then text(t,r.x,top+i-1,r.w,s,colors.white,colors.blue,true) end end
end
-- One tile: the clip (or a plain panel), then the name on a yellow bar. The tile with the
-- keyboard's focus has its name between arrows and on white.
-- Words wrapped to lines of at most w characters.
local function wrap(s,w)
 local lines,line={},''
 for word in (s or ''):gmatch('%S+') do
  if line=='' then line=word elseif #line+1+#word<=w then line=line..' '..word else lines[#lines+1]=line; line=word end
 end
 if line~='' then lines[#lines+1]=line end
 return lines
end
-- One tile: the clip across the top at its own shape (or a plain panel), what the game is
-- in the rows left under it, then the name on a yellow bar. The tile with the keyboard's
-- focus has its name between arrows and on white.
local function tile(t,r,item,frame,focused)
 local area=r.h-1
 if area>=1 then
  local clip=item.clip
  if clip then
   local rows=math.max(1,math.min(area,math.ceil(r.w*2*clip.h/clip.w/3)))
   -- Too little room under the clip for words: centre the clip instead.
   local top=r.y
   if area-rows<3 then top=r.y+math.floor((area-rows)/2) end
   fill(t,r.x,r.y,r.w,area,colors.black)
   for i,row in ipairs(clips.frame(clip,r.w,rows,frame)) do t.setCursorPos(r.x,top+i-1); t.blit(row[1],row[2],row[3]) end
   if area-rows>=3 then
    local lines=wrap(item.description,r.w-2)
    local y=r.y+rows+1
    for _,line in ipairs(lines) do
     if y>r.y+area-1 then break end
     text(t,r.x,y,r.w,line,colors.white,colors.black,true); y=y+1
    end
   end
  elseif item.name=='boot' then startup(t,r,item)
  else fill(t,r.x,r.y,r.w,area,colors.gray) end
 end
 local name=(item.title or item.name):upper()
 if focused then name='> '..name..' <' end
 text(t,r.x,r.y+r.h-1,r.w,name,colors.black,focused and colors.white or colors.yellow,true)
end
-- Draw the page. s: {items, page, pages, focus (number on the page, or nil), frame, band}
function M.draw(t,L,s)
 t.setBackgroundColor(colors.black); t.clear()
 -- Header: the arcade's name and the page.
 local pageText=('PAGE %d OF %d'):format(s.page,s.pages)
 local box=exit.box(L.w,L.h)
 local room=box.x1-2
 local big=L.header>=3 and require('casino.bigtext')
 local title='PINE ARCADE'
 if big and big.width(title)+#pageText+2<=room then
  big.draw(t,2,1,title,colors.yellow,colors.black)
  text(t,room-#pageText+1,2,#pageText,pageText,colors.white,colors.black)
 else
  text(t,2,1,room-1,title,colors.yellow,colors.black)
  if #title+#pageText+3<=room then text(t,room-#pageText+1,1,#pageText,pageText,colors.white,colors.black) end
 end
 exit.stamp(t)
 arrow(t,L.left,-1); arrow(t,L.right,1)
 local first=(s.page-1)*L.perPage
 for i,r in ipairs(L.tiles) do
  local item=s.items[first+i]
  if item then tile(t,r,item,s.frame+(i-1)*7,s.focus==i) end
 end
 -- The band along the bottom: dark text on the lightest colour.
 local by=L.h-L.band+1
 fill(t,1,by,L.w,L.band,colors.white)
 local band=s.band or 'TOUCH A GAME TO SEE IT PLAY'
 local bt=L.band>=3 and require('casino.bigtext')
 if bt and bt.width(band)<=L.w then bt.draw(t,math.floor((L.w-bt.width(band))/2)+1,by+1,band,colors.black,colors.white)
 else text(t,1,by+math.floor((L.band-1)/2),L.w,band,colors.black,colors.white,true) end
end
return M
