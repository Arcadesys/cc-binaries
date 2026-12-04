-- Pine Roulette table loop: a coroutine script, as in pinejack. SPIN reserves the
-- board's maximum with the house and settles once. Bets stay for the next spin.
local rules=require('pineroulette.rules')
local scene=require('pineroulette.scene')
local renderer=require('pineroulette.render')
local sounds=require('casino.sound')
local buttons=require('casino.buttons')
local limits=require('casino.limits')
local M={}
M.spinTime=5
M.laps=2        -- wheel turns before it stops
M.ballLaps=4    -- extra turns the ball runs the other way round the track
M.drop=.75      -- fraction of the spin after which the ball has dropped into its pocket
-- Keys: a letter per tile, S or Space spins.
M.boardChars={z='low',x='mid',c='high',g='zero',e='even',o='odd'}
-- opts: target, wallet, clock(), random(lo,hi), button(event,p1)->'LEFT'|'CENTER'|'RIGHT',
-- sound, voice
function M.run(opts)
 local t=opts.target
 local wallet=opts.wallet
 local clock=opts.clock or function() return os.epoch('utc')/1000 end
 local random=opts.random or math.random
 local button=opts.button or function(e,p) if e=='redstone' then return require('input').getButton(e,p) end end
 local sound=opts.sound or sounds()
 local host=opts.voice or require('casino.voice').host()
 local view=renderer.new(t)
 local chips=limits.filter(rules.chips)
 local tableMax=math.max(limits.read().maxBet,chips[#chips])
 local chipIndex=1
 local stakes={}      -- {bet name = credits} on the board now
 local wins           -- after a spin: {bet name = credits back}
 local TWO=2*math.pi
 -- The wheel's turn (Pine3D rotY) and the ball, at rest in the pocket at the pointer.
 local wheelAngle=scene.angle(1)-scene.pointer
 local pocketR=(scene.inner+scene.outer)/2
 local ball={angle=scene.pointer,radius=pocketR+.5,y=scene.top+.25}
 local spin           -- {from, to, target, t0} while the wheel turns
 local message,highlight='',false
 local request
 local function say(text,hi) message=text; highlight=hi or false end
 local function chip() return chips[chipIndex] end
 local function balance() local s=wallet:session(); return s and s.balance end
 local function wait(s) coroutine.yield({wait=clock()+s}) end
 local function ask(options,card) return coroutine.yield({ask=options,card=card,board=true}) end
 -- Settle with the house; on failure hold the table until a retry succeeds.
 local function settle(round,amount)
  local ok=wallet:settle(round,amount)
  while not ok do
   say('HOUSE OFFLINE: PAYOUT PENDING')
   local a=coroutine.yield({ask={{name='retry',label='RETRY'}}})
   if a=='retry' then ok=wallet:retry() end
  end
 end
 local function place(name)
  local bet=rules.byName[name]; if not bet then return end
  if not wallet:session() then return end
  local total=rules.staked(stakes)+chip()
  if total>tableMax then say(('TABLE LIMIT %d CREDITS'):format(tableMax)); sound:play(clock(),'bass',.8,6); return end
  if total>(balance() or 0) then say('NOT ENOUGH CREDITS FOR THAT CHIP'); sound:play(clock(),'bass',.8,6); return end
  wins=nil
  stakes[name]=(stakes[name] or 0)+chip()
  say(('%d ON %s  PAYS %s'):format(stakes[name],bet.label,rules.odds(bet)))
  sound:play(clock(),'hat',.7,14)
 end
 local function round()
  local total=rules.staked(stakes)
  local r,err=wallet:begin(total,rules.maximum(stakes))
  if not r then say(tostring(err):upper()); return end
  local n=random(0,15)
  wins=nil
  local target=rules.slot(n)
  local final=scene.angle(target)-scene.pointer
  local to=wheelAngle+M.laps*TWO+((final-wheelAngle)%TWO)
  spin={from=wheelAngle,to=to,target=target,t0=clock()}
  say('NO MORE BETS')
  sound:play(clock(),'snare',.6,10)
  wait(M.spinTime)
  spin=nil
  local back,won=rules.payout(stakes,n)
  settle(r,back)
  wins=won
  local net=back-total
  local what=rules.describe(n)
  if net>0 then say(('%s\nYOU WIN %d'):format(what,net),true)
  elseif net==0 then say(('%s\nEVEN: %d BACK'):format(what,back))
  elseif back>0 then say(('%s\n%d BACK'):format(what,back))
  else say(('%s\nNO WIN'):format(what)) end
  if net>0 then for k,p in ipairs({12,16,19,24}) do sound:play(clock()+k*.1,'bell',1,p) end
  else sound:play(clock()+.1,'bass',1,6) end
  if net>=total*5 then host:say('host/bigwin',{now=true})
  elseif net>0 then host:say('host/win',{now=true})
  elseif net<0 then host:say('host/lose',{now=true}) end
  wait(.6)
 end
 local function script()
  while true do
   local s=wallet:session()
   local options
   if s then
    local any=rules.staked(stakes)>0
    options={{name='bet',label='CHIP '..chip()},{name='cancel',label=any and 'CLEAR' or ''},
     {name='spin',label=any and 'SPIN' or ''},{name='cash',label=wallet.mode=='live' and 'SIGN OUT' or 'RESET'}}
    if message=='' or message:find('SIGN') or message:find('PRACTICE') then say('TAP A BET\nTO PLACE A CHIP\nTHEN SPIN') end
   else
    options={}
    if wallet.signIn then options[#options+1]={name='signin',label='SIGN IN',icon='?',tone='go'} end
    if wallet.practice then options[#options+1]={name='practice',label='PRACTICE'} end
    say(wallet.problem and wallet.problem:upper() or 'WHO ARE YOU?\nTAP SIGN IN\nTO PLAY')
   end
   local a=ask(options,true)
   local tile=type(a)=='string' and a:match('^place:(.+)$')
   if tile then place(tile)
   elseif a=='bet' then chipIndex=chipIndex%#chips+1; say(('CHIP %d: TAP A BET TO PLACE IT'):format(chip())); sound:play(clock(),'pling',.6,6+chipIndex*3)
   elseif a=='cancel' then stakes={}; wins=nil; say('BETS CLEARED'); sound:play(clock(),'hat',.6,8)
   elseif a=='spin' then
    local total=rules.staked(stakes)
    if total==0 then say('TAP A BET FIRST')
    elseif (balance() or 0)<total then say('NOT ENOUGH CREDITS: CLEAR SOME BETS')
    else round() end
   elseif a=='cash' then
    stakes={}; wins=nil
    if wallet.mode=='live' then
     local had=wallet:cashout()
     if had then say(('SIGNED OUT\n%d CREDITS\nON YOUR ACCOUNT'):format(had),true) end
    else wallet:cashout(); say('PRACTICE METER RESET TO 100') end
    wait(1.5); message=''
   elseif a=='practice' then
    if wallet:practice() then say('PRACTICE\nPLAY FOR FUN\nNO IRON',true) end
    wait(1)
   elseif a=='signin' then
    if wallet:signIn(t) then message='' end
   end
  end
 end
 local co=coroutine.create(script)
 local function resume(...)
  local ok,r=coroutine.resume(co,...)
  if not ok then error(r,0) end
  -- CC APIs yield an event filter (often nil); this script's own waits and choices
  -- yield request tables. Raw events go only to API waits.
  if type(r)=='table' and (r.ask or r.wait) then request=r
  else request={event=true,filter=r} end
 end
 local function choose(i,name)
  if not request or not request.ask then return end
  local opts=request.ask
  if name then
   if name:match('^place:') then if request.board then resume(name) end; return end
   for _,o in ipairs(opts) do if o.name==name and o.label~='' then return resume(name) end end
   return
  end
  if opts[i] and opts[i].label~='' then resume(opts[i].name) end
 end
 local nextCard=0
 local lastTick
 -- The wheel slows to a stop; the ball runs the other way round the track, drops in
 -- and rides its pocket round to the pointer.
 local function turn(now)
  local u=math.min(1,(now-spin.t0)/M.spinTime)
  wheelAngle=spin.from+(spin.to-spin.from)*(1-(1-u)^3)
  local pocket=scene.angle(spin.target)-wheelAngle
  local s=math.min(1,u/M.drop)
  ball.angle=pocket-M.ballLaps*TWO*(1-s)^2
  local d=math.max(0,math.min(1,(u-M.drop+.2)/.2))
  local bounce=d>0 and d<1 and math.abs(math.sin(d*math.pi*3))*.25*(1-d) or 0
  ball.radius=(scene.outer+scene.track)/2*(1-d)+(pocketR+.5)*d
  ball.y=scene.top+.25+bounce
  local rel=math.floor((ball.angle+wheelAngle)/(TWO/16)+.5)
  if rel~=lastTick then lastTick=rel; sound:play(now,'hat',d>0 and .7 or .3,d>0 and 10 or 18) end
 end
 local function update(now)
  if spin then turn(now) end
  if request and request.wait and now>=request.wait then resume() end
  if now>=nextCard and not (request and request.event) then
   nextCard=now+1
   if wallet:refresh() and request and request.card then resume('card') end
  end
  sound:tick(now); host:tick()
 end
 local function draw()
  if wallet.busy then return end -- "WHO ARE YOU?" is on the screen
  view:draw({wheel=wheelAngle,ball=ball,stakes=stakes,wins=wins,credits=balance(),bet=rules.staked(stakes),
   title=wallet.title or 'PINE ROULETTE',spinning=spin~=nil,
   message=message,highlight=highlight,options=request and request.ask})
  -- The player's mascot and name. A small screen has no room beside the wheel, so
  -- the name goes on the title bar, after the title.
  if wallet.mode~='exhibition' then
   local w=t.getSize()
   if w>=60 then require('casino.mascots').badge(t,wallet:session())
   else
    local s=wallet:session()
    if s and s.name then
     local name=' '..tostring(s.name):upper()..' '
     t.setCursorPos(#tostring(wallet.title or 'PINE ROULETTE')+4,1); t.setBackgroundColor(colors.white); t.setTextColor(colors.black); t.write(name)
    end
   end
  end
 end
 wallet:refresh()
 resume()
 local timer=os.startTimer(0)
 while true do
  local e,a,b,c=os.pullEvent()
  host:event(e,a,b)
  local forwarding=request and request.event
  if forwarding and (not request.filter or request.filter==e) then resume(e,a,b,c) end
  if e=='timer' and a==timer then
   update(clock()); draw(); timer=os.startTimer(.05)
  elseif forwarding then
   if e=='disk' or e=='disk_eject' then nextCard=0 end
  elseif e=='key' then
   if a==keys.q or a==keys.backspace then
    if not spin and request and request.ask and request.card then return end
   elseif a==keys.space and request and request.board then choose(nil,'spin')
   elseif request and request.ask then
    local i=buttons.key(a,request.ask)
    if i then choose(i) end
   end
  elseif e=='char' then
   local ch=tostring(a):lower()
   if M.boardChars[ch] then choose(nil,'place:'..M.boardChars[ch])
   elseif ch=='s' and request and request.board then choose(nil,'spin') end
  elseif e=='monitor_touch' or e=='mouse_click' then
   local w,h=t.getSize()
   if buttons.pad and e=='mouse_click' then
    -- The computer's screen: the six bets come first, then the game's buttons.
    local list=renderer.padOptions({stakes=stakes,wins=wins,options=request and request.ask})
    local k=buttons.hit(w,h,list,b,c,e); local o=k and list[k]
    if o and o.name:find('^place:') then if request and request.board then choose(nil,o.name) end
    elseif o and request and request.ask then choose(k-#rules.bets) end
   else
    local i=request and request.ask and buttons.hit(w,h,request.ask,b,c,e)
    if i then choose(i)
    else
     local name=renderer.hit(w,h,b,c)
     if name then choose(nil,'place:'..name) end
    end
   end
  elseif e=='disk' or e=='disk_eject' then nextCard=0
  elseif e=='term_resize' or e=='monitor_resize' then draw()
  else
   local btn=button(e,a)
   if btn then choose(({LEFT=1,CENTER=2,RIGHT=3})[btn]) end
  end
 end
end
return M
