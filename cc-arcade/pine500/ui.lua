-- Everything on screen that isn't the 3D picture: the dashboard, banners, lobby, results
-- and buttons. Made to be read at a glance with low vision: big block letters, dark on
-- light or white on dark, and always a word or a number as well as a colour.
local world=require('pine500.world')
local bigtext=require('casino.bigtext')
local scene=require('derby.scene')
local M={}
local C=colors
M.carBg={C.red,C.lightBlue,C.lime,C.yellow}
M.carFg={C.white,C.black,C.black,C.black}
M.ordinal={'1ST','2ND','3RD','4TH'}
M.cameras={'BEHIND','DRIVER','ABOVE'}
M.minW,M.minH=39,19
local function put(t,x,y,s,fg,bg,width)
 local w,h=t.getSize()
 if y<1 or y>h or x>w then return end
 s=tostring(s); width=math.max(0,math.min(width or #s,w-x+1)); s=s:sub(1,width)
 t.setCursorPos(x,y); t.setTextColor(fg); t.setBackgroundColor(bg)
 t.write(s..(' '):rep(width-#s))
end
local function clean(s) return (tostring(s):upper():gsub('.',function(ch) return bigtext.glyphs[ch] and ch or ' ' end)) end
-- Block letters when they fit in width, else plain text on the first row. Returns the
-- columns used.
local function big(t,x,y,s,fg,bg,width)
 local text=clean(s); local bw=bigtext.width(text)
 if bw<=width then bigtext.draw(t,x,y,text,fg,bg); return bw,true end
 put(t,x,y,s,fg,bg,math.min(#s,width)); return math.min(#s,width),false
end
-- Giant letters when they fit, else block letters.
local function loud(t,x,y,s,fg,bg,width)
 local text=clean(s)
 if bigtext.giantWidth(text)<=width then bigtext.giant(t,x,y,text,fg) else big(t,x,y,text,fg,bg,width) end
end
local function band(t,x,y,w,rows,bg) for r=y,y+rows-1 do put(t,x,r,'',C.white,bg,w) end end
-- A band across the picture with big words in it, and a plain line under it.
local function banner(t,box,y,text,fg,bg,note)
 band(t,box.x,y,box.w,2,bg)
 local bw=bigtext.width(clean(text))
 if bw>box.w-2 then put(t,box.x+math.max(0,math.floor((box.w-#text)/2)),y,text,fg,bg)
 else bigtext.draw(t,box.x+math.floor((box.w-bw)/2),y,clean(text),fg,bg) end
 if note then
  put(t,box.x,y+2,'',C.white,C.black,box.w)
  put(t,box.x+math.max(0,math.floor((box.w-#note)/2)),y+2,note,C.white,C.black)
 end
end
local function buttonsFor(v,w)
 if v.watch then return {} end
 if v.overlay then return {{'resume','RESUME','go',2},{'camera','VIEW','plain',1},{'assist','STEER HELP','plain',2},{'quit','QUIT','stop',1}} end
 if v.phase=='play' then
  return {{'left','< LEFT','plain',2},{'gas',(v.auto or v.state and v.state.easy) and 'GAS ON' or 'GAS','go',2},{'brake','BRAKE','stop',2},{'right','RIGHT >','plain',2},{'menu','MENU','plain',1}}
 end
 local host=v.role=='host'
 if v.phase=='lobby' or v.phase=='over' then
  if host then
   local narrow=w<48
   return {{'start',v.phase=='over' and not narrow and 'RACE AGAIN' or 'START','go',narrow and 1 or 2},{'level',v.easy and 'EASY' or 'HARD','plain',1},{'course','TRACK','plain',1},
    {'laps','LAPS','plain',1},{'help','HELP','plain',1},{'quit','QUIT','stop',1}}
  end
  return {{'help','HELP','plain',1},{'quit','QUIT','stop',1}}
 end
 if v.phase=='lost' then return {{'retry','RETRY','go',2},{'quit','QUIT','stop',1}} end
 return {{'quit','QUIT','stop',1}}
end
function M.layout(w,h,v)
 local out={buttons={},w=w,h=h}
 if w<M.minW or h<M.minH then
  out.small=true; if v.watch then return out end
  out.buttons[1]={id='quit',label='QUIT',tone='stop',x=1,y=h,w=w,h=1}
  return out
 end
 out.big=w>=80 and h>=30
 -- A wall of monitors gets letters that can be read from across the room.
 out.huge=v.watch and w>=120 and h>=50
 local bh=v.watch and 0 or out.big and 4 or 2
 local list=buttonsFor(v,w); local units=0
 for _,b in ipairs(list) do units=units+b[4] end
 local free,x,used=w-(#list-1),1,0
 for i,b in ipairs(list) do
  used=used+b[4]
  local x2=i==#list and w or math.floor(free*used/units+.5)+(i-1)
  out.buttons[i]={id=b[1],label=b[2],tone=b[3],x=x,y=h-bh+1,w=x2-x+1,h=bh}
  x=x2+2
 end
 local driving=v.phase=='play' and v.state and not v.overlay
 local text=v.overlay=='help' or v.phase=='over' or not v.watch and not v.state and v.phase~='lobby'
 if driving and v.watch then
  out.driving=true
  out.caption=out.huge and 12 or 2
  out.scene={x=1,y=3,w=w,h=h-2-out.caption}
  -- Touching the picture asks for the next camera.
  out.buttons[1]={id='camera',zone=true,x=1,y=1,w=w,h=h}
 elseif driving then
  out.driving=true
  out.scene={x=1,y=3,w=w,h=h-bh-3}
  -- The picture is a touch pad too: left side, right side, and gas in the middle.
  local s,third=out.scene,math.floor(w/3)
  out.buttons[#out.buttons+1]={id='left',zone=true,x=1,y=s.y,w=third,h=s.h}
  out.buttons[#out.buttons+1]={id='right',zone=true,x=w-third+1,y=s.y,w=third,h=s.h}
  out.buttons[#out.buttons+1]={id='gas',zone=true,x=third+1,y=s.y,w=w-2*third,h=s.h}
 elseif not text and not v.overlay then
  out.lobby=true
  out.info=out.huge and 21 or out.big and 11 or 4
  out.scene={x=1,y=3,w=w,h=h-bh-2-out.info}
 end
 return out
end
local TONES={go={C.black,C.yellow},plain={C.black,C.white},stop={C.white,C.red}}
local function drawButtons(t,L)
 if not L.buttons[1] or L.buttons[1].id=='camera' and L.buttons[1].zone then return end
 band(t,1,L.buttons[1].y,L.w,L.h-L.buttons[1].y+1,C.black)
 for _,b in ipairs(L.buttons) do
  if not b.zone then
   local fg,bg=TONES[b.tone][1],TONES[b.tone][2]
   band(t,b.x,b.y,b.w,b.h,bg)
   local bw=b.h>=4 and bigtext.width(clean(b.label))
   if bw and bw<=b.w-2 then bigtext.draw(t,b.x+math.floor((b.w-bw)/2),b.y+1,clean(b.label),fg,bg)
   else put(t,b.x+math.max(0,math.floor((b.w-#b.label)/2)),b.y+math.floor((b.h-1)/2),b.label,fg,bg,math.min(#b.label,b.w)) end
  end
 end
end
local function name(v,i)
 if i==v.mySeat then return 'YOU' end
 local kind=(v.kinds or ''):sub(i,i)
 if kind=='B' or kind=='' then return v.watch and 'CAR '..i or 'BOT' end
 return v.names and v.names[i] or 'P'..i
end
M.name=name
-- What the middle of the screen should shout: text, letters, band, small note.
function M.shout(v,L)
 local s=v.state; local me=s.cars[v.mySeat or 1]
 if s.phase=='grid' then return tostring(math.max(1,math.ceil(s.count/10))),C.black,C.yellow,s.easy and 'JUST STEER: A AND D' or 'HOLD THE GAS: W OR UP' end
 if me.fin then
  return me.fin==1 and 'YOU WIN' or 'FINISHED '..M.ordinal[me.fin],C.black,me.fin==1 and C.yellow or C.white
 end
 if me.state=='wreck' then return 'CRASH',C.white,C.red,'NEW CAR IN '..math.max(1,math.ceil((world.TOW-me.t)/10)) end
 if me.state=='spin' or me.state=='recover' then return 'SPIN OUT',C.black,C.white end
 if s.tick<world.COUNT+12 then return 'GO',C.black,C.lime end
 if math.abs(world.wrap(me.a-me.road))>2 and world.speed(me)>4 then return 'WRONG WAY',C.white,C.red end
 local d,side=world.hazard(s,v.mySeat or 1)
 if d then return 'CRASH '..side,C.black,C.yellow,L.big and 'YELLOW FLAG: SLOW DOWN' or nil end -- on a small screen the note would hide it
 if me.shield>0 then return 'BACK IN THE RACE',C.black,C.white end
 if v.lapAt and s.tick-v.lapAt<15 then return me.lap==s.laps and 'LAST LAP' or 'LAP '..me.lap,C.black,C.white end
end
local function dashboard(t,v,L)
 local w=L.w; local s=v.state; local me=s.cars[v.mySeat or 1]
 local X=w>=60 and L.h>=24 and 6 or 4 -- the exit X lives in the corner
 band(t,1,1,w,2,C.black)
 local place=M.ordinal[me.place] or '?'
 band(t,1,1,8,2,M.carBg[v.mySeat or 1])
 big(t,2,1,place,M.carFg[v.mySeat or 1],M.carBg[v.mySeat or 1],7)
 local lap='LAP '..math.min(me.lap,s.laps)..'/'..s.laps
 local lw=big(t,10,1,lap,C.white,C.black,w-10-X-8)
 local mph=tostring(math.floor(math.abs(world.speed(me))*world.MPH+.5))
 local long=mph..' MPH'
 if 10+lw+2+bigtext.width(long)+X>w then long=mph end
 big(t,w-X-bigtext.width(long),1,long,C.yellow,C.black,16)
 -- Damage: a word, a number and a bar.
 local y=L.scene.y+L.scene.h
 local label=s.easy and ' EASY' or ' DAMAGE '..math.floor(me.dmg+.5)..'% '
 put(t,1,y,label,C.white,C.black,14)
 local room=w-14-(me.draft and 13 or 0)
 local fill=math.floor(room*me.dmg/100+.5)
 put(t,15,y,'',C.white,s.easy and C.black or C.gray,room); if fill>0 then put(t,15,y,'',C.white,C.red,fill) end
 if me.draft then put(t,w-12,y,' SLIPSTREAM ',C.black,C.yellow,13) end
 -- Who is where: everyone on a big screen, else the car ahead, you, and the car behind.
 local order={}; for i,p in ipairs(s.cars) do order[p.place]=i end
 local from,to=1,#order
 if not L.big then from=math.max(1,math.min(me.place-1,#order-2)); to=math.min(#order,from+2) end
 local function short(i) return name(v,i)=='BOT' and '' or ' '..clean(name(v,i)):sub(1,5) end
 for k=from,to do
  local i=order[k]
  if i then
   local row=L.scene.y+(L.big and (k-from)*3+1 or k-from)
   if L.big then
    local text=M.ordinal[k]..short(i); local bw=bigtext.width(text)
    band(t,1,row-1,bw+3,4,C.black) -- a black edge, so a blue row doesn't run into the sky
    band(t,1,row,bw+2,2,M.carBg[i]); bigtext.draw(t,2,row,text,M.carFg[i],M.carBg[i])
   else
    put(t,1,row,' '..M.ordinal[k]..' ',M.carFg[i],M.carBg[i])
    put(t,6,row,' '..name(v,i)..' ',i==v.mySeat and C.black or C.white,i==v.mySeat and C.white or C.black)
   end
  end
 end
 local text,fg,bg,note=M.shout(v,L)
 if text then
  local giant=L.big and #text==1
  if giant then
   local x=math.floor((w-bigtext.giantWidth(text))/2)
   band(t,x-3,L.scene.y+2,bigtext.giantWidth(text)+8,12,bg); bigtext.giant(t,x+1,L.scene.y+3,text,fg)
  else
   -- Clear of the list on the left.
   local x=L.big and 26 or 16
   banner(t,{x=x,w=w-x+1},L.scene.y+(L.big and 2 or 0),text,fg,bg,note)
  end
 end
 -- The next bend, before you reach it: a word and an arrow, on the side it goes.
 local bend=s.phase=='race' and me.state=='drive' and not me.fin and not text and world.bend(me)
 if bend then
  local left=bend=='LEFT'; local say=left and '< LEFT' or 'RIGHT >'
  local from=L.big and 26 or 16
  local gw=bigtext.giantWidth(say)
  if L.big and gw+8<=w-from then
   local x=left and from or w-gw-7
   band(t,x,L.scene.y,gw+8,12,C.white); bigtext.giant(t,x+4,L.scene.y+1,say,C.black)
  else
   local bw=bigtext.width(say)+4; local x=left and from or w-bw+1
   band(t,x,L.scene.y,bw,2,C.white); bigtext.draw(t,x+2,L.scene.y,say,C.black,C.white)
  end
 end
 -- The spotter: a car right beside you.
 local l,r=world.beside(v.cars or s.cars,v.mySeat or 1)
 if s.phase=='race' and me.state=='drive' and me.shield==0 then
  local my=L.scene.y+math.floor(L.scene.h*.6)
  if L.big then
   if l then band(t,1,my,bigtext.width('< CAR')+3,4,C.white); bigtext.draw(t,2,my+1,'< CAR',C.black,C.white) end
   if r then local x=w-bigtext.width('CAR >')-2; band(t,x,my,w-x+1,4,C.white); bigtext.draw(t,x+1,my+1,'CAR >',C.black,C.white) end
   return
  end
  if l then band(t,1,my,10,2,C.white); put(t,1,my,' < CAR',C.black,C.white,10); put(t,1,my+1,'   LEFT',C.black,C.white,10) end
  if r then band(t,w-9,my,10,2,C.white); put(t,w-9,my,'   CAR >',C.black,C.white,10); put(t,w-9,my+1,'  RIGHT',C.black,C.white,10) end
 end
end
-- What a spectator screen shouts: the same kind of thing as M.shout, about everybody.
function M.tvShout(v)
 local s,shot=v.state,v.tv
 if s.phase=='grid' then return tostring(math.max(1,math.ceil(s.count/10))),C.black,C.yellow end
 local first; for i,p in ipairs(s.cars) do if p.place==1 then first=i end end
 local lead=s.cars[first]
 if lead.fin and shot.name=='finish' then return name(v,first)..' WINS',C.black,C.yellow end
 if shot.name=='crash' then return 'CRASH',C.white,C.red end
 if shot.name=='spin' then return 'SPIN',C.black,C.yellow end
 if s.tick<world.COUNT+12 then return 'GO',C.black,C.lime end
 if not lead.fin and lead.lap==s.laps and lead.dist%scene.length<110 then return 'LAST LAP',C.black,C.white end
 if shot.ledAt and s.tick-shot.ledAt<30 and not lead.fin and shot.name~='finish' then return name(v,shot.lead)..' LEADS',C.black,C.yellow end
end
-- The spectator screen over the picture: laps, everybody's place, and whose car this is.
local function broadcast(t,v,L)
 local w=L.w; local s=v.state; local shot=v.tv
 local order={}; for i,p in ipairs(s.cars) do order[p.place]=i end
 local lead=s.cars[order[1]]
 band(t,1,1,w,2,C.black)
 local lap='LAP '..math.min(lead.lap,s.laps)..'/'..s.laps
 local lw=big(t,2,1,lap,C.white,C.black,w-8)
 local course=world.courses[s.course].name
 if lw+bigtext.width(course)+10<w then big(t,w-bigtext.width(course)-6,1,course,C.yellow,C.black,w) end
 -- On black, so no row's colour runs into the sky behind it.
 if L.big then local wide=0; for i=1,#order do wide=math.max(wide,bigtext.width('1ST '..clean(name(v,i)))) end; band(t,1,L.scene.y,wide+3,#order*3+1,C.black) end
 for k,i in ipairs(order) do
  local who=name(v,i)
  if L.big then
   local row=L.scene.y+(k-1)*3+1; local text=M.ordinal[k]..' '..clean(who); local bw=bigtext.width(text)
   band(t,1,row,bw+2,2,M.carBg[i]); bigtext.draw(t,2,row,text,M.carFg[i],M.carBg[i])
  else put(t,1,L.scene.y+k-1,' '..M.ordinal[k]..' '..who..' ',M.carFg[i],M.carBg[i],14) end
 end
 -- The caption: this car's place and name, in its own colours.
 local i=shot.car; local p=s.cars[i]; local y=L.scene.y+L.scene.h
 local fg,bg=M.carFg[i],M.carBg[i]
 local text,extra
 if shot.overhead then text,extra,fg,bg='WHOLE TRACK','',C.white,C.black
 else
  text=(M.ordinal[p.place] or '')..' '..clean(name(v,i))
  if shot.name=='battle' and shot.other then extra='VS '..clean(name(v,shot.other))
  elseif p.state=='wreck' then extra='CRASHED'
  elseif p.state=='spin' then extra='SPUN'
  else extra=math.floor(math.abs(world.speed(p))*world.MPH+.5)..' MPH' end
 end
 band(t,1,y,w,L.caption,bg)
 local tall=L.huge and bigtext.giantWidth(text)
 if tall and tall<=w-4 then
  bigtext.giant(t,3,y+1,text,fg)
  if tall+bigtext.giantWidth(extra)+12<=w then bigtext.giant(t,w-bigtext.giantWidth(extra)-2,y+1,extra,fg) end
 else
  local used=big(t,2,y,text,fg,bg,w-2)
  if used+bigtext.width(extra)+5<=w then big(t,w-bigtext.width(extra),y,extra,fg,bg,w) end
 end
 local words,wfg,wbg=M.tvShout(v)
 if words then
  words=clean(words)
  local x=L.big and 28 or 16
  local gw=L.huge and bigtext.giantWidth(words) or L.big and #words==1 and bigtext.giantWidth(words)
  if gw and gw+4<=w-x then
   local gx=x+math.floor((w-x-gw)/2)
   band(t,gx-3,L.scene.y+2,gw+6,12,wbg); bigtext.giant(t,gx,L.scene.y+3,words,wfg)
  else banner(t,{x=x,w=w-x+1},L.scene.y+(L.big and 2 or 0),words,wfg,wbg) end
 end
end
local function title(t,L)
 band(t,1,1,L.w,2,C.yellow)
 bigtext.draw(t,2,1,'PINE 500',C.black,C.yellow)
end
local function lobby(t,v,L)
 title(t,L)
 local y=L.scene.y+L.scene.h
 band(t,1,y,L.w,L.info,C.black)
 local course=world.courses[v.course or 1]
 local head=course.name..'  '..(v.laps or world.laps[1])..' LAPS'..(v.easy~=nil and (v.easy and '  EASY' or '  HARD') or '')
 local step=1
 if L.big then big(t,2,y,head,C.white,C.black,L.w-2); step=2
 else put(t,2,y,head,C.white,C.black,L.w-2) end
 y=y+step
 local message=v.message or ''
 if v.watch then
  message=v.phase=='lobby' and 'SPECTATOR SCREEN. The race starts soon.' or v.online==false and 'Put a modem on this computer.'
   or 'No race yet. Open Pine 500 to race.'
  if v.phase~='lobby' then
   if L.huge then
    loud(t,3,y+2,v.online==false and 'NEEDS A MODEM' or 'NO RACE YET',C.yellow,C.black,L.w-3)
    big(t,3,y+14,v.online==false and 'PUT A WIRELESS MODEM ON THIS COMPUTER' or 'OPEN PINE 500 ON A COMPUTER TO RACE',C.white,C.black,L.w-3)
   elseif L.big then
    big(t,2,y+1,v.online==false and 'THIS SCREEN NEEDS A MODEM' or 'NO RACE YET',C.yellow,C.black,L.w-2)
    big(t,2,y+4,v.online==false and 'THEN IT FINDS THE RACE' or 'OPEN PINE 500 TO RACE',C.white,C.black,L.w-2)
   else put(t,2,y+1,'SPECTATOR SCREEN',C.white,C.black,L.w-2); put(t,2,y+2,message,C.yellow,C.black,L.w-2) end
   return
  end
 end
 local cell=math.floor(L.w/2)
 for i=1,world.SEATS do
  local x,row=1+(i-1)%2*cell,y+math.floor((i-1)/2)*(L.big and 3 or 1)+(L.big and 1 or 0)
  local text=i..' '..name(v,i)
  if L.big then band(t,x,row,cell-1,2,M.carBg[i]); big(t,x+1,row,text,M.carFg[i],M.carBg[i],cell-3)
  else put(t,x,row,' '..text,M.carFg[i],M.carBg[i],cell-1) end
 end
 if L.huge then loud(t,3,y+8,'RACE STARTS SOON',C.yellow,C.black,L.w-3)
 elseif L.big then big(t,2,y+7,v.watch and 'THE RACE STARTS SOON' or message,C.yellow,C.black,L.w-2) else put(t,2,y+2,message,C.yellow,C.black,L.w-2) end
end
local function results(t,v,L)
 title(t,L)
 local s=v.state; local order={}
 for i,p in ipairs(s.cars) do order[p.place]=i end
 if L.huge and L.h>=5+#order*12 then
  -- A wall of monitors: every place in giant letters.
  for k,i in ipairs(order) do
   local y=4+(k-1)*12; local fg,bg=M.carFg[i],M.carBg[i]
   band(t,1,y,L.w,11,bg)
   local text=M.ordinal[k]..' '..clean(name(v,i)); loud(t,3,y+1,text,fg,bg,L.w-26)
   local n=s.cars[i].crashes; local note=n==1 and '1 CRASH' or n..' CRASHES'
   big(t,L.w-bigtext.width(note)-1,y+4,note,fg,bg,24)
  end
  big(t,3,4+#order*12,'THE NEXT RACE STARTS SOON',C.yellow,C.black,L.w-3)
  return
 end
 local win=order[1]
 local text=win and (name(v,win)=='YOU' and 'YOU WIN' or (v.watch and '' or 'CAR '..win..' ')..name(v,win)..' WINS') or 'RACE OVER'
 band(t,1,4,L.w,2,M.carBg[win or 1]); big(t,2,4,text,M.carFg[win or 1],M.carBg[win or 1],L.w-2)
 for k,i in ipairs(order) do
  local p=s.cars[i]
  local crashes=p.crashes==1 and '1 CRASH' or p.crashes..' CRASHES'
  if L.big then
   local y=7+(k-1)*3
   band(t,1,y,12,2,M.carBg[i]); big(t,2,y,M.ordinal[k]..' '..i,M.carFg[i],M.carBg[i],11)
   big(t,15,y,name(v,i),C.white,C.black,34); big(t,52,y,crashes,C.white,C.black,L.w-52)
  else
   local y=6+k
   put(t,1,y,(' %s  %d '):format(M.ordinal[k],i),M.carFg[i],M.carBg[i],9)
   put(t,11,y,('%-9s %s'):format(name(v,i),crashes),i==v.mySeat and C.black or C.white,i==v.mySeat and C.white or C.black,L.w-10)
  end
 end
 local message=v.message~='' and v.message or (v.role=='host' and 'ENTER or RACE AGAIN for another.' or v.watch and 'The next race starts soon.' or 'Waiting for the host to start another.')
 if L.big then big(t,2,26,message,C.yellow,C.black,L.w-2) else put(t,2,14,message,C.yellow,C.black,L.w-2) end
end
local HELP={ -- ten lines: more would lose the big letters on a 100 x 40 screen
 'EASY: the car does the gas and brakes.',
 'A D or < >   steer (or tap the sides)',
 'W or UP      gas (or tap GAS: it stays on)',
 'S or SPACE   brake',
 'V  view      T  steering help on or off',
 'P  menu      BACKSPACE  quit',
 'HARD: a hard hit wrecks the car.',
 'YELLOW FLAG: a crash ahead, and which side.',
 'Host: ENTER start, E easy or hard,',
 '      M track, L laps.',
}
function M.draw(t,v,L)
 if L.small then
  t.setBackgroundColor(C.black); t.clear()
  put(t,1,1,'PINE 500',C.black,C.yellow,L.w); put(t,1,3,'Needs 39 x 19',C.white,C.black,L.w); put(t,1,4,'or a bigger screen.',C.white,C.black,L.w)
  drawButtons(t,L); return
 end
 if L.driving and v.watch then broadcast(t,v,L)
 elseif L.driving then dashboard(t,v,L)
 elseif L.lobby then lobby(t,v,L)
 else
  t.setBackgroundColor(C.black); t.clear()
  if v.overlay=='help' then
   title(t,L)
   -- Block letters when the screen has room for them.
   local tall=L.big and L.h>=#HELP*3+8
   for i,line in ipairs(HELP) do
    if tall then big(t,2,1+i*3,line,C.white,C.black,L.w-2) else put(t,2,3+i,line,C.white,C.black,L.w-2) end
   end
  elseif v.overlay then
   title(t,L)
   big(t,2,5,'MENU',C.white,C.black,L.w)
   local step=L.w>=60 and 3 or 2
   for k,line in ipairs({{'THE RACE KEEPS GOING',C.yellow},{'VIEW: '..M.cameras[v.camera or 1],C.white},{'STEER HELP: '..((v.assist or v.state and v.state.easy) and 'ON' or 'OFF'),C.white}}) do
    big(t,2,5+k*step,line[1],line[2],C.black,L.w-2)
   end
  elseif v.phase=='over' and v.state then results(t,v,L)
  else title(t,L); put(t,2,6,v.message or '',C.white,C.black,L.w-2)
   if v.phase=='finding' then put(t,2,8,'None? Then this computer hosts it.',C.lightGray,C.black,L.w-2) end
  end
 end
 drawButtons(t,L)
end
return M
