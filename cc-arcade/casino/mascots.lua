-- Player mascots: pixel heads, seven cells wide by five high. Each player picks one
-- when they sign up (casino/signin.lua) and the house bank keeps it with their name,
-- so the same mascot and name plate follow them to every casino game. Pine Shut the
-- Box seats show them too. draw() is the small framed head; big() and plate() scale a
-- head up for low vision (each cell becomes a solid block, never fine detail).
local M={}

M.list={
 {id='fox',name='FOX',primary=colors.orange,accent=colors.white,sprite={
  'p     p','pp   pp','ppppppp','ppa app',' ppppp ',
 }},
 {id='cat',name='CAT',primary=colors.gray,accent=colors.pink,sprite={
  'pp   pp','ppp ppp','ppppppp','ppk kpp',' ppaap ',
 }},
 {id='bunny',name='BUNNY',primary=colors.lightGray,accent=colors.pink,sprite={
  ' pp pp ',' pp pp ','ppppppp','ppk kpp',' ppaap ',
 }},
 {id='wolf',name='WOLF',primary=colors.lightBlue,accent=colors.white,sprite={
  'pp   pp','ppp ppp','ppppppp','ppk kpp',' ppaap ',
 }},
 {id='raccoon',name='RACCOON',primary=colors.gray,accent=colors.lightGray,sprite={
  'pp   pp','ppppppp','paa aap','pkk kkp',' ppaap ',
 }},
 {id='bear',name='BEAR',primary=colors.brown,accent=colors.orange,sprite={
  'pp   pp','ppppppp','ppppppp','ppk kpp',' ppaap ',
 }},
 {id='deer',name='DEER',primary=colors.brown,accent=colors.white,sprite={
  'p p p p',' pp pp ','ppppppp','ppk kpp',' ppaap ',
 }},
 {id='otter',name='OTTER',primary=colors.brown,accent=colors.lightGray,sprite={
  ' pp pp ','ppppppp','ppppppp','ppk kpp',' ppaap ',
 }},
}

-- By list position (1..8, wraps) or by id ('fox').
function M.get(i)
 if type(i)=='table' then return i end
 if not i then return nil end
 if type(i)=='string' then for _,a in ipairs(M.list) do if a.id==i then return a end end return nil end
 return M.list[(i-1)%#M.list+1]
end
function M.index(id)
 for k,a in ipairs(M.list) do if a.id==id then return k end end
end
-- A mascot for a player with none yet: picked from their name, so it never changes.
function M.default(name)
 local n=0; for ch in tostring(name or ''):gmatch('.') do n=n+ch:byte() end
 return M.list[n%#M.list+1].id
end

local function fill(t,x,y,w,h,bg)
 t.setBackgroundColor(bg)
 for r=0,h-1 do t.setCursorPos(x,y+r); t.write(string.rep(' ',w)) end
end

function M.draw(t,avatar,x,y,ready,phase,label)
 local a=M.get(avatar); if not a then return end
 local w,h=t.getSize()
 if x+8>w or y+6>h then return end
 local bob=ready and ((phase or 0)%2) or 0
 fill(t,x,y,9,7,colors.black)
 t.setTextColor(colors.lightGray); t.setBackgroundColor(colors.black)
 t.setCursorPos(x,y); t.write(('+%s+'):format(string.rep('-',7)))
 for r,row in ipairs(a.sprite) do
  t.setCursorPos(x,y+r)
  t.setBackgroundColor(colors.black); t.write('|')
  for c=1,7 do
   local ch=row:sub(c,c)
   local col=colors.black
   if ch=='p' then col=a.primary elseif ch=='a' then col=a.accent elseif ch=='k' then col=colors.black elseif ch=='w' then col=colors.white end
   t.setBackgroundColor(col); t.write(' ')
  end
  t.setBackgroundColor(colors.black); t.setTextColor(colors.lightGray); t.write('|')
 end
 t.setCursorPos(x,y+6); t.setBackgroundColor(colors.black); t.setTextColor(ready and colors.yellow or colors.lightGray)
 local text=ready and ' READY ' or (' '..tostring(label or a.name):upper()..' ')
 if #text>7 then text=text:sub(1,7) end
 t.write(('|%-7s|'):format(text))
 if ready and bob==1 and y+7<=h then
  t.setCursorPos(x+2,y+6); t.setTextColor(colors.black); t.setBackgroundColor(colors.yellow); t.write(' ROLL ')
 end
end

local function cell(a,ch)
 if ch=='p' then return a.primary elseif ch=='a' then return a.accent elseif ch=='w' then return colors.white end
end
-- A big head: every sprite cell is cw columns (default 2*scale) by scale rows, on bg.
-- Takes 7*cw columns and 5*scale rows.
function M.big(t,avatar,x,y,scale,bg,cw)
 local a=M.get(avatar); if not a then return end
 scale=scale or 1; bg=bg or colors.black; cw=cw or 2*scale
 for r,row in ipairs(a.sprite) do
  for sy=0,scale-1 do
   t.setCursorPos(x,y+(r-1)*scale+sy)
   for c=1,7 do
    t.setBackgroundColor(cell(a,row:sub(c,c)) or (row:sub(c,c)=='k' and colors.black) or bg)
    t.write(string.rep(' ',cw))
   end
  end
 end
end
-- The player's name plate: their mascot head with their name on a white bar under
-- it. Returns the width and height used. scale 1 = 14 x 7.
function M.plateSize(scale) scale=scale or 1; return 14*scale+2,5*scale+3 end
function M.plate(t,player,x,y,scale)
 if not player then return 0,0 end
 local w,h=M.plateSize(scale)
 t.setBackgroundColor(colors.gray)
 for r=0,h-1 do t.setCursorPos(x,y+r); t.write(string.rep(' ',w)) end
 M.big(t,player.mascot or M.default(player.name),x+1,y+1,scale,colors.gray)
 local name=tostring(player.name or ''):upper():sub(1,w)
 t.setCursorPos(x,y+h-1); t.setBackgroundColor(colors.white); t.setTextColor(colors.black)
 local pad=math.floor((w-#name)/2)
 t.write(string.rep(' ',pad)..name..string.rep(' ',w-pad-#name))
 return w,h
end
-- The badge a game shows in its top-left corner while someone plays: their mascot
-- over their name, on dark grey. 9 x 7 on small screens, 16 x 7 on big monitors.
-- player: {name=, mascot=}; nothing is drawn without one. Returns width, height.
function M.badge(t,player,x,y)
 if not (player and player.name) then return 0,0 end
 local w,h=t.getSize()
 local cw=(w>=60 and h>=30) and 2 or 1
 local bw=7*cw+2
 x=x or 1; y=y or 2
 t.setBackgroundColor(colors.gray)
 for r=0,5 do t.setCursorPos(x,y+r); t.write(string.rep(' ',bw)) end
 M.big(t,player.mascot or M.default(player.name),x+1,y,1,colors.gray,cw)
 local name=tostring(player.name):upper():sub(1,bw)
 local pad=math.floor((bw-#name)/2)
 t.setCursorPos(x,y+6); t.setBackgroundColor(colors.white); t.setTextColor(colors.black)
 t.write(string.rep(' ',pad)..name..string.rep(' ',bw-pad-#name))
 return bw,7
end
return M
