-- The touch betting kiosk under the race wall. Three taps: pick a car, pick a stake,
-- confirm. Everything is big: car tiles fill the screen, each with its number, name and
-- what it pays, so colour is never the only cue. Number keys work too.
--
-- Who is betting is the signed-in player (derby/players.lua): SIGN IN shows "WHO ARE
-- YOU?" (casino/signin.lua), the kiosk shows that player's mascot and name in big
-- letters, every ticket is placed on their account, and a winning ticket is paid to
-- their balance by the house. A different player mid-bet starts over for them.
--
-- options (all optional, for tests and screenshots): card() -> {account=} or nil,
-- directory (players.directory, default: the house), clock() -> seconds, sfx,
-- practice (true: the practice table), ignoreMonitor (only the terminal is ours).
local ui=require('derby.ui')
local sim=require('derby.sim')
local buttons=require('casino.buttons')
local bigtext=require('casino.bigtext')
local mascots=require('casino.mascots')
local M={}
-- Time left to bet: 45S under a minute, 3:59 above. Before the first bet there is
-- no clock yet.
local function timeLeft(n,waiting) if waiting then return 'NO RUSH' end n=n or 0; if n<60 then return n..'S' end return ('%d:%02d'):format(math.floor(n/60),n%60) end
M.stakes={5,10,20}
M.carColors={colors.red,colors.lightBlue,colors.lime,colors.yellow}
M.carText={colors.white,colors.black,colors.black,colors.black}
M.ordinal={'1ST','2ND','3RD','4TH'}

local function clean(text) return (tostring(text):upper():gsub('.',function(ch) return bigtext.glyphs[ch] and ch or ' ' end)) end
local function put(t,x,y,text,fg,bg) t.setCursorPos(x,y); t.setTextColor(fg); t.setBackgroundColor(bg); t.write(text) end
local function fill(t,y1,y2,bg) local w=t.getSize(); for y=y1,y2 do put(t,1,y,string.rep(' ',w),colors.white,bg) end end
-- Big letters when they fit, else plain text. Returns rows used.
local function say(t,x,y,text,fg,bg,width,big)
 text=clean(text)
 local bw=big and bigtext.width(text)
 if bw and bw<=width then bigtext.draw(t,x,y,text,fg,bg); return 2 end
 put(t,x,y,text:sub(1,math.max(0,width)),fg,bg); return 1
end
local function centred(t,y,text,fg,bg,big)
 local w=t.getSize(); text=clean(text)
 local bw=big and bigtext.width(text)
 if bw and bw<=w-2 then bigtext.draw(t,math.floor((w-bw)/2)+1,y,text,fg,bg); return 2 end
 put(t,math.max(1,math.floor((w-#text)/2)+1),y,text:sub(1,w),fg,bg); return 1
end

-- What pays for a car and stake, or nil.
function M.pays(snapshot,car,stake)
 local p=snapshot and snapshot.payouts and snapshot.payouts[car]
 return p and p[tostring(stake)]
end
-- Money back for 2nd and 3rd at a stake: second, third (nil if this house has none).
function M.back(snapshot,stake)
 local b=snapshot and snapshot.places and snapshot.places[tostring(stake)]
 if b then return b[1],b[2] end
end
-- Screen areas for a w x h kiosk.
function M.layout(w,h)
 local big=h>=24 and w>=50
 local panel=buttons.rows(h)
 -- Title bar, the player's mascot and name, then the status line.
 local nameY=2
 local headY=big and 8 or 3
 local top=big and 11 or 4
 return {big=big,panel=panel,top=top,nameY=nameY,headY=headY,bottom=h-panel-1,w=w,h=h}
end
-- The four car tiles while picking: y ranges, top to bottom.
function M.tiles(w,h,reserve)
 local L=M.layout(w,h)
 local area=h-L.top+1-(reserve or 0)
 local each=math.floor(area/4)
 local out={}
 for i=1,4 do
  local y1=L.top+(i-1)*each
  out[i]={car=i,y1=y1,y2=i==4 and h-(reserve or 0) or y1+each-2}
 end
 return out
end
-- One car's tile: a coloured block with the big number, then the name, style and odds.
local function tile(t,y1,y2,car,right,big,picked,sub)
 local w=t.getSize()
 local fg,bg=M.carText[car],M.carColors[car]
 local tag=big and 9 or 5
 fill(t,y1,y2,colors.gray)
 for y=y1,y2 do put(t,1,y,string.rep(' ',tag),fg,bg) end
 local mid=y1+math.max(0,math.floor((y2-y1+1-(big and 2 or 1))/2))
 -- Just the number in big letters: a big '#' reads like an H.
 say(t,math.floor((tag-(big and 2 or 1))/2)+1,mid,tostring(car),fg,bg,tag-1,big)
 local c=sim.cars[car]
 local rw=right and (#clean(right)*(big and 2 or 1)+2) or 0
 local nameRows=say(t,tag+2,mid,c.name,colors.white,colors.gray,w-tag-rw-3,big)
 if y2>=mid+nameRows then put(t,tag+2,mid+nameRows,c.style..(sub and '  '..sub or '')..(picked and '  YOUR PICK' or ''),colors.yellow,colors.gray) end
 if right then say(t,w-rw+1,mid,right,colors.yellow,colors.gray,rw-1,big) end
end

function M.new(client,t,options)
 options=options or {}
 local self={step='pick',car=nil,stake=nil,status='',snapshot={},account=nil,balance=nil,name=nil,practice=options.practice}
 local readCard=options.card or ui.card
 -- Bottom buttons for the current step.
 function self:options()
  if self.step=='stake' then
   local o={{name='back',label='BACK'}}
   for _,s in ipairs(M.stakes) do o[#o+1]={name='bet',label='BET '..s,icon=M.pays(self.snapshot,self.car,s) and ('PAYS '..M.pays(self.snapshot,self.car,s)) or ''} end
   return o
  elseif self.step=='review' then
   return {{name='back',label='BACK'},{name='deal',label='CONFIRM',icon='OK'}}
  end
  -- Signed in: no buttons, so the car tiles stay as big as they can be. Tapping the
  -- name strip switches player; nobody stays signed in once they walk away.
  if self.account then return {} end
  return {{name='signin',label='SIGN IN',icon='WHO ARE YOU?',tone='go'}}
 end
 -- Is a new ticket possible right now? Returns true or a reason.
 function self:canBet()
  local s=self.snapshot
  if not s.ok then return 'HOUSE OFFLINE' end
  if not self.account then return 'TAP SIGN IN' end
  if s.phase~='OPEN' or s.paused then return 'BETS CLOSED' end
  if s.ticket then return 'TICKET PLACED' end
  return true
 end
 function self:refresh()
  local card=readCard()
  local account=card and card.account
  -- A different card (or none): whatever the last player was doing is theirs, not this one's.
  if account~=self.account then self.step='pick'; self.car=nil; self.stake=nil; self.status='' end
  self.account=account
  self.snapshot=client:read({op='snapshot',account=self.account}) or {}
  if self.account then
   local a=client:read({op='lookup',account=self.account}) or {}
   self.balance=a.ok and a.balance or nil
   self.name=a.ok and a.name or nil
   self.mascot=a.ok and a.mascot or (card and card.mascot) or nil
  else self.balance=nil; self.name=nil; self.mascot=nil end
  -- Betting closed or the card came out halfway through: start again.
  if self.step~='pick' and self:canBet()~=true then self.step='pick'; self.car=nil; self.stake=nil end
 end
 -- Rows kept at the bottom of the pick screen: the practice buttons, then your ticket.
 function self:panel(h) return (self.step=='pick' and #self:options()>0) and buttons.rows(h) or 0 end
 function self:reserve(h)
  local big=M.layout(t.getSize()).big
  return self:panel(h)+(self.snapshot.ticket and (big and 3 or 1) or 0)
 end
 function self:pick(car)
  local ok=self:canBet()
  if ok~=true then self.status=ok; return end
  self.car=car; self.step='stake'; self.status=''
 end
 function self:choose(index) -- an index into options()
  local o=self:options()[index]; if not o then return end
  if o.name=='signin' then return self:signIn() end
  if o.name=='back' then
   if self.step=='review' then self.step='stake' else self.step='pick'; self.car=nil end
  elseif self.step=='stake' then
   local stake=M.stakes[index-1]
   if self.balance and self.balance<stake then self.status='NOT ENOUGH CREDITS'; return end
   self.stake=stake; self.step='review'; self.status=''
  elseif self.step=='review' then
   local card=readCard()
   if not card or card.account~=self.account then self.status='PLAYER CHANGED: BET NOT SENT'; self.step='pick'; return end
   local r=client:mutate({op='bet',account=self.account,race=self.snapshot.id,horse=self.car,stake=self.stake}) or {}
   self.status=r.ok and 'TICKET ACCEPTED' or clean(r.error or 'BET FAILED')
   if r.ok and not options.directory then require('derby.players').touch() end
   if options.sfx then options.sfx:ticket(r.ok,(options.clock and options.clock() or 0)*1000) end
   self.step='pick'; self.car=nil; self.stake=nil
   self:refresh()
  end
 end
 -- "WHO ARE YOU?" on this screen. It takes the kiosk's events while it is up.
 function self:signIn()
  local dir=options.directory or require('derby.players').directory(client)
  local ok,p=pcall(require('casino.signin').run,t,dir,{title='PINE GRAND PRIX BETTING'})
  self.restart=true
  self.status=ok and (p and 'GOOD LUCK '..p.name or '') or clean(p)
  self:refresh()
 end
 function self:touch(x,y)
  local w,h=t.getSize()
  -- A tap on the name strip opens WHO ARE YOU? too.
  local L=M.layout(w,h)
  if y>=L.nameY and y<L.headY then return self:signIn() end
  if self.step=='pick' then
   local i=#self:options()>0 and buttons.hit(w,h,self:options(),x,y); if i then return self:choose(i) end
   if self.snapshot.ticket or self:canBet()~=true then return end
   for _,r in ipairs(M.tiles(w,h,self:reserve(h))) do if y>=r.y1 and y<=r.y2 then return self:pick(r.car) end end
  else
   local i=buttons.hit(w,h,self:options(),x,y); if i then self:choose(i) end
  end
 end
 function self:key(code)
  if code==keys.backspace then
   if self.step=='review' then self.step='stake' elseif self.step=='stake' then self.step='pick'; self.car=nil end
   return
  end
  if self.step=='pick' then
   for i,name in ipairs({'one','two','three','four'}) do if code==keys[name] then return self:pick(i) end end
   if code==keys.n then return self:choose(1) end
  else
   local i=buttons.key(code,self:options()); if i then self:choose(i) end
  end
 end
 function self:draw()
  if not ui.usable(t) then return end
  require('derby.palette').apply(t)
  local w,h=t.getSize(); local L=M.layout(w,h); local s=self.snapshot
  t.setBackgroundColor(colors.black); t.clear()
  buttons.title(t,'PINE GRAND PRIX BETTING'..(self.practice and ' | PRACTICE' or ''),self.account and ('CREDITS '..tostring(self.balance or '--')) or 'NOBODY SIGNED IN')
  -- Who is betting: white on blue, the biggest letters that fit, with their mascot on
  -- big kiosks.
  local who=self.account and ('PLAYER: '..tostring(self.name or self.account)) or 'WHO ARE YOU? TAP HERE'
  fill(t,L.nameY,L.headY-1,colors.blue)
  if L.big and self.account then
   mascots.big(t,self.mascot or mascots.default(self.name),2,L.nameY+1,1,colors.blue,2)
   local x=18; local bw=bigtext.width(clean(who))
   if bw and x+bw<=w then bigtext.draw(t,x+math.floor((w-x-bw)/2),L.nameY+2,clean(who),colors.white,colors.blue)
   else put(t,x,L.nameY+2,clean(who):sub(1,w-x),colors.white,colors.blue) end
  else
   centred(t,L.nameY+(L.big and 2 or 0),who,colors.white,colors.blue,L.big)
  end
  -- Status: what you can do now, in the biggest letters that fit.
  local headline
  local can=self:canBet()
  if self.status~='' then headline=self.status
  elseif s.ticket and s.phase=='OPEN' then headline='GOOD LUCK! RACE IN '..timeLeft(s.seconds)
  elseif can==true then headline=(self.step=='pick' and 'PICK A CAR' or self.step=='stake' and 'HOW MUCH?' or 'CHECK YOUR BET')..'  '..timeLeft(s.seconds,s.waiting)
  elseif can=='BETS CLOSED' then headline=s.phase=='RUNNING' and 'RACING: WATCH THE WALL' or s.phase=='RESULT' and 'RESULT' or 'BETS CLOSED'
  else headline=can end
  fill(t,L.headY,L.top-1,colors.black)
  centred(t,L.headY,headline,colors.yellow,colors.black,L.big)
  if self.step=='pick' then self:drawPick(w,h,L) else self:drawBet(w,h,L) end
 end
 function self:drawPick(w,h,L)
  local s=self.snapshot
  local ranks
  if (s.phase=='RUNNING' or s.phase=='RESULT') and s.positions then
   ranks={}; for i=1,4 do ranks[i]=i end
   local done={}; for k,i in ipairs(s.order or {}) do done[i]=k end
   table.sort(ranks,function(a,b)
    if done[a] or done[b] then if done[a] and done[b] then return done[a]<done[b] end return done[a]~=nil end
    return (s.positions[a] or 0)>(s.positions[b] or 0) end)
  end
  local place={}; if ranks then for k,i in ipairs(ranks) do place[i]=k end end
  local ticket=s.ticket
  local panel=self:panel(h)
  local reserve=self:reserve(h)
  for k,r in ipairs(M.tiles(w,h,reserve)) do
   local car=ranks and ranks[k] or r.car
   local right
   local sub
   if ranks then right=M.ordinal[place[car]]
   else local p=M.pays(s,car,5); right=p and ('PAYS '..p) or nil; sub=p and 'BET 5' end
   tile(t,r.y1,r.y2,car,right,L.big,ticket and ticket.horse==car,sub)
  end
  -- Your ticket, over the bottom of the list.
  if ticket then
   local done=s.phase=='RESULT' and s.order and s.order[1]
   local won=done and s.order[1]==ticket.horse
   local at; if done then for k,i in ipairs(s.order) do if i==ticket.horse then at=k end end end
   local back=at==2 and ticket.second or at==3 and ticket.third or 0
   local text=won and ('YOU WON '..ticket.returns..' CREDITS') or
    (done and back>0) and (M.ordinal[at]..' PLACE: '..back..' BACK') or done and 'NOT THIS TIME' or
    ('CAR '..ticket.horse..' BET '..ticket.stake..' PAYS '..ticket.returns)
   won=won or (done and back>0)
   local y=h-panel-(L.big and 2 or 1)+1
   fill(t,h-reserve+1,h-panel,won and colors.lime or colors.white)
   centred(t,y,text,colors.black,won and colors.lime or colors.white,L.big)
  end
  if panel>0 then buttons.draw(t,self:options()) end
 end
 function self:drawBet(w,h,L)
  local s=self.snapshot
  local y=L.top
  local tileH=L.big and 5 or 3
  tile(t,y,y+tileH-1,self.car,nil,L.big,false)
  y=y+tileH+1
  if self.step=='stake' then
   for _,stake in ipairs(M.stakes) do
    if y+(L.big and 1 or 0)>L.bottom then break end
    local p=M.pays(s,self.car,stake)
    y=y+centred(t,y,'BET '..stake..' PAYS '..tostring(p or '--'),colors.white,colors.black,L.big)+(L.big and 1 or 0)
   end
   local second,third=M.back(s,5)
   if second and y<=L.bottom then y=y+centred(t,y,'2ND: HALF BACK  3RD: QUARTER BACK',colors.yellow,colors.black,false)+1 end
   if y<=L.bottom then centred(t,y,'Pays include your stake.',colors.lightGray,colors.black,false) end
  else
   local p=M.pays(s,self.car,self.stake)
   y=y+centred(t,y,'BET '..self.stake..' ON CAR '..self.car,colors.white,colors.black,L.big)+(L.big and 1 or 0)
   if y<=L.bottom then y=y+centred(t,y,'PAYS '..tostring(p or '--')..' IF IT WINS',colors.yellow,colors.black,L.big)+1 end
   local second,third=M.back(s,self.stake)
   if second and y<=L.bottom then y=y+centred(t,y,'2ND GETS '..second..' BACK',colors.yellow,colors.black,L.big)+(L.big and 1 or 0)
    if y<=L.bottom then y=y+centred(t,y,'3RD GETS '..third..' BACK',colors.yellow,colors.black,L.big)+1 end end
   if y<=L.bottom then centred(t,y,'One ticket per race.',colors.lightGray,colors.black,false) end
  end
  buttons.draw(t,self:options())
 end
 return self
end

function M.run(client,t,options)
 options=options or {}
 options.sfx=options.sfx or require('derby.sfx').new()
 local k=M.new(client,t,options)
 local timer=os.startTimer(0)
 local tone=os.startTimer(.1)
 local clearStatus
 k:refresh(); k:draw()
 while true do
  local e,a,b,c=os.pullEvent()
  if e=='timer' and a==timer then
   k:refresh(); timer=os.startTimer(1)
   if k.status~='' then clearStatus=(clearStatus or 0)+1; if clearStatus>=4 then k.status=''; clearStatus=nil end end
  elseif e=='timer' and a==tone then options.sfx:tick(os.epoch('utc')); tone=os.startTimer(.1)
  elseif e=='key' then
   if a==keys.q then return
   elseif a==keys.r then local r=client:retry(); k.status=r.ok and 'REQUEST ACKNOWLEDGED' or clean(r.error or ''); k:refresh()
   else k:key(a); options.sfx:move(os.epoch('utc')) end
  elseif e=='mouse_click' or (e=='monitor_touch' and not options.ignoreMonitor) then k:touch(b,c); options.sfx:move(os.epoch('utc')) end
  -- WHO ARE YOU? used this loop's events: start its timers again.
  if k.restart then k.restart=nil; timer=os.startTimer(0); tone=os.startTimer(.1) end
  k:draw()
 end
end
return M
