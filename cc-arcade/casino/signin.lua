-- "WHO ARE YOU?" The casino's sign-in screen, used by every game, the betting kiosk
-- and the cashier. There are no cards: each player has a five letter word (like
-- Wordle) that is both their name and their account at the house bank.
--
--   list mode (the default): every player is a big tile with their mascot and name,
--     A to Z, a few to a page. Tap yours, then PLAY. NEW PLAYER signs someone up.
--   word mode (`house players word`): nobody's name is shown; type your word.
--
-- Everything is big and high contrast: names in big letters, white on dark grey,
-- mascots as solid blocks, and every step has words on its buttons (never colour
-- alone). Keyboards work too: type letters, Enter, Backspace, number keys for buttons.
--
-- signin.new(t, directory, opts) is the screen as an object (draw, touch, char, key)
-- for tests and screenshots; signin.run(t, directory, opts) shows it until someone
-- is chosen and returns {account=, name=, mascot=}, or nil when they back out or walk
-- away. directory is derby/players.lua directory(): list, find, register, mascot, and
-- optionally signIn(player) (the practice table keeps its sign-in in memory).
-- opts: mode ('list'|'word'), title, cancel (show BACK on the first screen, default
-- true), timeout seconds (default 60).
local bigtext=require('casino.bigtext')
local buttons=require('casino.buttons')
local mascots=require('casino.mascots')
local players=require('derby.players')
local M={}
M.KEYS={'QWERTYUIOP','ASDFGHJKL','ZXCVBNM'}

local function put(t,x,y,text,fg,bg) t.setCursorPos(x,y); t.setTextColor(fg); t.setBackgroundColor(bg); t.write(text) end
local function box(t,x1,y1,x2,y2,bg) for y=y1,y2 do put(t,x1,y,string.rep(' ',math.max(0,x2-x1+1)),colors.white,bg) end end
local function clean(text)
 return (tostring(text):upper():gsub('.',function(ch) return bigtext.glyphs[ch] and ch or ' ' end))
end
-- Big letters centred between x1 and x2 when they fit, else plain text. Rows used.
local function say(t,x1,x2,y,text,fg,bg)
 text=clean(text)
 local bw=bigtext.width(text)
 if bw and bw<=x2-x1+1 then bigtext.draw(t,x1+math.floor((x2-x1+1-bw)/2),y,text,fg,bg); return 2 end
 text=text:sub(1,x2-x1+1)
 put(t,x1+math.floor((x2-x1+1-#text)/2),y,text,fg,bg); return 1
end

-- Tile grid for the player list on a w x h screen.
function M.grid(w,h)
 local big=h>=30
 local top=big and 6 or 4
 local bottom=h-buttons.rows(h)-1
 -- A mascot and a big five-letter name: 7 x 5 mascot on small screens, 14 x 5 and a
 -- roomier tile on big ones. Big screens show 9 to a page, small ones 4.
 local tw,th=big and 26 or 25,big and 7 or 5
 local cols=math.max(1,math.floor((w+1)/(tw+1)))
 local rows=math.max(1,math.floor((bottom-top+2)/(th+1)))
 local left=math.floor((w-(cols*tw+(cols-1)))/2)+1
 local out={}
 for r=1,rows do for c=1,cols do
  local x=left+(c-1)*(tw+1); local y=top+(r-1)*(th+1)
  out[#out+1]={x1=x,y1=y,x2=x+tw-1,y2=y+th-1,cw=big and 2 or 1}
 end end
 return out,top
end

function M.new(t,dir,opts)
 opts=opts or {}
 local s={mode=opts.mode or players.mode(),page=1,word='',message='',list=nil,done=false}
 s.screen=s.mode=='word' and 'type' or 'list'
 local cancel=opts.cancel~=false
 local function load()
  local list,err=dir.list()
  s.list=list; s.error=not list and (err or 'HOUSE OFFLINE') or nil
 end
 if s.screen=='list' then load() end
 local function perPage() local w,h=t.getSize(); return #M.grid(w,h) end
 local function pages() return math.max(1,math.ceil(#(s.list or {})/perPage())) end
 local function finish(p) s.done=true; s.player=p end
 local function go(screen,message) s.screen=screen; s.message=message or '' end

 -- The buttons along the bottom for this step.
 function s:options()
  if s.screen=='list' then
   return {s.page>1 and {name='prev',label='< BACK'} or (cancel and {name='quit',label='EXIT'} or {name='',label=''}),
    {name='new',label='NEW PLAYER',icon='+',tone='go'},
    s.page<pages() and {name='next',label='MORE >'} or {name='',label=''}}
  elseif s.screen=='type' or s.screen=='new' then
   local back=(s.screen=='new' or cancel) and {name='back',label='BACK'} or {name='',label=''}
   return {back,{name='delete',label='DELETE',icon='<-'},{name='ok',label='OK',icon='>>',tone='go'}}
  elseif s.screen=='hello' then
   return {{name='back',label='NOT ME'},{name='mascot',label='MASCOT',icon='*',tone='special'},{name='play',label='PLAY',icon='>>',tone='go'}}
  elseif s.screen=='mascot' then
   return {{name='back',label='BACK'}}
  elseif s.screen=='unknown' then
   return {{name='back',label='TRY AGAIN'},{name='signup',label='NEW PLAYER',icon='+',tone='go'}}
  end
  return {}
 end

 -- Typed a word on the keyboard screen.
 local function submit()
  local id,why=players.account(s.word)
  if not id then s.message=why; return end
  if s.screen=='new' then
   if dir.find(s.word) then s.message='THAT WORD IS TAKEN: PICK ANOTHER'; return end
   s.pending={name=players.name(s.word)}; s.pickFor='new'; go('mascot','PICK YOUR MASCOT')
  else
   local p=dir.find(s.word)
   if p then s.chosen=p; go('hello') else go('unknown') end
  end
 end
 local function pickMascot(id)
  if s.pickFor=='new' then
   local p,err=dir.register(s.pending.name,id)
   if not p then s.word=''; go('new',err); return end
   s.chosen=p; go('hello','WELCOME!')
  else
   local ok,err=dir.mascot(s.chosen.account,id)
   if ok then s.chosen.mascot=id; go('hello','NEW MASCOT SAVED') else go('hello',err or 'MASCOT NOT SAVED') end
  end
 end

 function s:choose(i)
  local o=s:options()[i]; if not o or o.label=='' then return end
  local n=o.name
  if s.screen=='list' then
   if n=='prev' then s.page=math.max(1,s.page-1)
   elseif n=='next' then s.page=math.min(pages(),s.page+1)
   elseif n=='new' then s.word=''; go('new')
   elseif n=='quit' then finish(nil) end
  elseif s.screen=='type' or s.screen=='new' then
   if n=='back' then
    s.word=''
    if s.screen=='new' and s.mode=='list' then load(); go('list') elseif s.screen=='new' then go('type') else finish(nil) end
   elseif n=='delete' then s.word=s.word:sub(1,-2); s.message=''
   elseif n=='ok' then submit() end
  elseif s.screen=='hello' then
   if n=='play' then
    if dir.signIn then dir.signIn(s.chosen) else players.signIn(s.chosen) end
    finish(s.chosen)
   elseif n=='mascot' then s.pickFor='change'; go('mascot','PICK YOUR MASCOT')
   elseif n=='back' then s.chosen=nil; s.word=''; if s.mode=='list' then load(); go('list') else go('type') end end
  elseif s.screen=='mascot' then
   if s.pickFor=='new' then go('new') else go('hello') end
  elseif s.screen=='unknown' then
   if n=='signup' then s.pending={name=players.name(s.word)}; s.pickFor='new'; go('mascot','PICK YOUR MASCOT')
   else s.word=''; go('type') end
  end
 end
 function s:char(ch)
  if (s.screen=='type' or s.screen=='new') and ch:match('^%a$') and #s.word<players.LETTERS then
   s.word=s.word..ch:upper(); s.message=''
  end
 end
 function s:key(code)
  if s.screen=='type' or s.screen=='new' then
   if code==keys.backspace then return s:choose(2) end
   if code==keys.enter then return s:choose(3) end
  end
  if s.screen=='list' and code==keys.enter then return end
  local i=buttons.key(code,s:options()); if i then s:choose(i) end
 end

 -- Where the on-screen keys are: {ch=, x1,y1,x2,y2}.
 function s:keyboard()
  local w,h=t.getSize()
  local big=h>=30
  local top=big and 13 or 8
  local bottom=h-buttons.rows(h)-1
  local kh=math.max(2,math.floor((bottom-top+1-2)/3))
  local kw=math.min(big and 8 or 5,math.floor((w+1)/10)-1)
  local out={}
  for r,row in ipairs(M.KEYS) do
   local width=#row*(kw+1)-1
   local x=math.floor((w-width)/2)+1
   local y=top+(r-1)*(kh+1)
   for c=1,#row do out[#out+1]={ch=row:sub(c,c),x1=x,y1=y,x2=x+kw-1,y2=y+kh-1}; x=x+kw+1 end
  end
  return out
 end
 -- The eight mascots in two rows of four.
 -- The eight mascots in two rows of four.
 function s:mascotTiles()
  local w,h=t.getSize()
  local big=h>=30
  local cw=big and 2 or 1
  local tw,th=big and 16 or 12,big and 8 or 6
  local cols=math.min(4,math.max(1,math.floor((w+1)/(tw+1))))
  local top=big and 6 or 4
  local left=math.floor((w-(cols*tw+(cols-1)))/2)+1
  local out={}
  for i,a in ipairs(mascots.list) do
   local c=(i-1)%cols; local r=math.floor((i-1)/cols)
   local x1,y1=left+c*(tw+1),top+r*(th+1)
   out[i]={id=a.id,name=a.name,x1=x1,y1=y1,x2=x1+tw-1,y2=y1+th-1,cw=cw}
  end
  return out
 end
 function s:touch(x,y)
  local w,h=t.getSize()
  local i=buttons.hit(w,h,s:options(),x,y); if i then return s:choose(i) end
  if s.screen=='list' then
   local list=s.list or {}
   for k,r in ipairs(M.grid(w,h)) do
    local p=list[(s.page-1)*perPage()+k]
    if p and x>=r.x1 and x<=r.x2 and y>=r.y1 and y<=r.y2 then s.chosen=p; go('hello'); return end
   end
  elseif s.screen=='type' or s.screen=='new' then
   for _,k in ipairs(s:keyboard()) do if x>=k.x1 and x<=k.x2 and y>=k.y1 and y<=k.y2 then return s:char(k.ch) end end
  elseif s.screen=='mascot' then
   for _,m in ipairs(s:mascotTiles()) do
    if x>=m.x1 and x<=m.x2 and y>=m.y1 and y<=m.y2 and m.y2<=h-buttons.rows(h) then return pickMascot(m.id) end
   end
  end
 end

 local function heading(text,y)
  local w=t.getSize(); box(t,1,y,w,y+1,colors.black)
  say(t,1,w,y,text,colors.yellow,colors.black)
 end
 function s:draw()
  local w,h=t.getSize()
  local big=h>=30
  require('derby.palette').apply(t)
  t.setBackgroundColor(colors.black); t.clear()
  buttons.title(t,opts.title or 'PINE CASINO','')
  local hy=big and 3 or 2
  if s.screen=='list' then
   heading('WHO ARE YOU?',hy)
   local list=s.list or {}
   if s.error then say(t,1,w,math.floor(h/2)-1,s.error,colors.orange,colors.black)
   elseif #list==0 then
    say(t,1,w,math.floor(h/2)-2,'NO PLAYERS YET',colors.white,colors.black)
    say(t,1,w,math.floor(h/2)+1,'TAP NEW PLAYER',colors.lime,colors.black)
   end
   for k,r in ipairs(M.grid(w,h)) do
    local p=list[(s.page-1)*perPage()+k]
    if p then
     box(t,r.x1,r.y1,r.x2,r.y2,colors.gray)
     local mw=7*r.cw; local my=r.y1+math.floor((r.y2-r.y1+1-5)/2)
     box(t,r.x1,r.y1,r.x1+mw+1,r.y2,colors.black)
     mascots.big(t,p.mascot or mascots.default(p.name),r.x1+1,my,1,colors.black,r.cw)
     say(t,r.x1+mw+2,r.x2,r.y1+math.floor((r.y2-r.y1-1)/2),p.name,colors.white,colors.gray)
    end
   end
   if pages()>1 then put(t,2,h-buttons.rows(h),('PAGE %d OF %d'):format(s.page,pages()),colors.lightGray,colors.black) end
  elseif s.screen=='type' or s.screen=='new' then
   heading(s.screen=='new' and 'NEW PLAYER' or 'TYPE YOUR WORD',hy)
   local sub=s.screen=='new' and 'PICK ANY 5 LETTER WORD. IT IS YOUR NAME.' or 'YOUR 5 LETTER WORD'
   -- Five letter boxes, Wordle style.
   local bw=big and 7 or 5
   local y1,y2=big and 6 or 4,big and 9 or 6
   local x=math.floor((w-(5*bw+4))/2)+1
   for i=1,5 do
    local ch=s.word:sub(i,i)
    box(t,x,y1,x+bw-1,y2,ch~='' and colors.white or colors.gray)
    if ch~='' then bigtext.draw(t,x+math.floor((bw-2)/2),y1+math.floor((y2-y1-1)/2),ch,colors.black,colors.white) end
    x=x+bw+1
   end
   local my=big and 11 or 7
   local text=s.message~='' and s.message or sub
   put(t,math.max(1,math.floor((w-#text)/2)+1),my,text:sub(1,w),s.message~='' and colors.orange or colors.lightGray,colors.black)
   for _,k in ipairs(s:keyboard()) do
    box(t,k.x1,k.y1,k.x2,k.y2,colors.white)
    local kw=k.x2-k.x1+1; local kh=k.y2-k.y1+1
    if kw>=3 and kh>=2 then bigtext.draw(t,k.x1+math.floor((kw-2)/2),k.y1+math.floor((kh-2)/2),k.ch,colors.black,colors.white)
    else put(t,k.x1+math.floor(kw/2),k.y1+math.floor(kh/2),k.ch,colors.black,colors.white) end
   end
  elseif s.screen=='hello' then
   local p=s.chosen
   local scale=big and 2 or 1
   local pw,ph=mascots.plateSize(scale)
   heading(s.message~='' and s.message or ('HI '..p.name..'!'),hy)
   local py=hy+3
   if py+ph-1<=h-buttons.rows(h)-1 then
    mascots.plate(t,p,math.floor((w-pw)/2)+1,py,scale)
   else
    mascots.big(t,p.mascot or mascots.default(p.name),math.floor((w-14)/2)+1,py,1,colors.black)
   end
   local hint=s.message~='' and ('PLAYING AS '..p.name) or 'TAP PLAY TO START'
   put(t,math.max(1,math.floor((w-#hint)/2)+1),h-buttons.rows(h),hint,colors.lime,colors.black)
  elseif s.screen=='mascot' then
   heading('PICK YOUR MASCOT',hy)
   for _,m in ipairs(s:mascotTiles()) do
    if m.y2<=h-buttons.rows(h) then
     local cur=s.chosen and s.chosen.mascot==m.id and s.pickFor~='new'
     box(t,m.x1,m.y1,m.x2,m.y2,cur and colors.yellow or colors.gray)
     mascots.big(t,m.id,m.x1+math.floor((m.x2-m.x1+1-7*m.cw)/2),m.y1+(m.y2-m.y1+1>6 and 1 or 0),1,colors.black,m.cw)
     local label=(cur and '>' or '')..m.name
     put(t,m.x1,m.y2,string.rep(' ',m.x2-m.x1+1),colors.black,colors.white)
     put(t,m.x1+math.floor((m.x2-m.x1+1-#label)/2),m.y2,label,colors.black,colors.white)
    end
   end
  elseif s.screen=='unknown' then
   heading('NO PLAYER '..s.word,hy)
   local lines={'CHECK YOUR WORD AND TRY AGAIN,','OR SIGN UP AS A NEW PLAYER.'}
   for i,l in ipairs(lines) do put(t,math.max(1,math.floor((w-#l)/2)+1),hy+3+i,l,colors.white,colors.black) end
  end
  buttons.draw(t,s:options())
 end
 return s
end

function M.run(t,dir,opts)
 opts=opts or {}
 local restore=require('derby.palette').save(t)
 local s=M.new(t,dir,opts)
 local limit=opts.timeout or 60
 local idle=os.startTimer(limit)
 s:draw()
 while not s.done do
  local e,a,b,c=os.pullEvent()
  local acted=true
  if e=='timer' and a==idle then s.done=true
  elseif e=='monitor_touch' or e=='mouse_click' then
   s:touch(b,c)
  elseif e=='char' then s:char(a)
  elseif e=='key' then s:key(a)
  else acted=false end
  if acted and not s.done then os.cancelTimer(idle); idle=os.startTimer(limit); s:draw() end
 end
 os.cancelTimer(idle)
 restore()
 t.setBackgroundColor(colors.black); t.clear()
 return s.player
end
return M
