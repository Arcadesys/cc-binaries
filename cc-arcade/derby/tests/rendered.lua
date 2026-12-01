local render=require('derby.render')
local sim=require('derby.sim')
local ui=require('derby.ui')
local odds=require('derby.odds')
local function dump(t,name)
 local w,h=t.getSize(); local pal={}; local lines={}; local hex='0123456789abcdef'
 for i=0,15 do pal[hex:sub(i+1,i+1)]=colors.packRGB(t.getPaletteColor(2^i)) end
 for y=1,h do local text,fg,bg=t.getLine(y); lines[y]={text={text:byte(1,-1)},fg=fg,bg=bg} end
 local f=fs.open('/results/'..name..'.screen.json','w'); f.write(textutils.serializeJSON({w=w,h=h,palette=pal,lines=lines})); f.close()
end
local function win(w,h) return window.create(term.current(),1,1,w,h,false) end
-- The race wall at 39x19 up to the 8 x 6 monitor wall at text scale 0.5 (164 x 81).
for _,size in ipairs({{51,19},{100,40},{164,81}}) do
 local t=win(size[1],size[2]); local renderer=render.new(t); local s=sim.new(743)
 for _=1,200 do sim.step(s) end
 local now=0
 local function frame(phase) now=now+.1; return renderer:draw({id='race-1',phase=phase,tick=s.tick,positions=sim.positions(s),lanes=sim.lanesOf(s),order=s.order,payouts=odds.payouts},now,true) end
 for k=1,60 do local shot=frame('RUNNING'); if k%15==0 then dump(t,'race-'..size[1]..'-'..shot) end end
 local frames=0; local samples={}; local start=os.epoch('utc')
 while #s.order<sim.count do
  sim.step(s); local before=os.epoch('utc')
  frame('RUNNING')
  samples[#samples+1]=os.epoch('utc')-before; frames=frames+1
  if frames%20==0 then os.queueEvent('render_yield'); os.pullEvent('render_yield') end
 end
 table.sort(samples)
 local fps=frames/math.max(.001,(os.epoch('utc')-start)/1000)
 print('Rendered '..size[1]..'x'..size[2]..': '..frames..' frames; '..string.format('%.1f',fps)..' fps; p95 '..samples[math.ceil(#samples*.95)]..'ms')
 -- The host sends 10 updates a second; the big wall may draw fewer and glide between.
 assert(fps>=(size[1]>=164 and 5 or 10),'Render throughput too low')
 for _=1,10 do frame('RESULT') end
 dump(t,'race-'..size[1]..'-result')
end
-- Drive the actual station event loop: keyboard selection, confirmation, touch, and card removal.
local originalPull,originalTimer,originalCard=os.pullEvent,os.startTimer,ui.card
os.pullEvent=function() return coroutine.yield() end
os.startTimer=function() return 77 end
local activeCard={account='house-1',path='disk',diskID=1}
ui.card=function() return activeCard end
local station=require('derby.station')
local buttons=require('casino.buttons')
for _,size in ipairs({{51,19},{50,26},{100,40}}) do
 local t=win(size[1],size[2]); local calls={}
 local client={}
 function client:read(q)
  if q.op=='snapshot' then return {ok=true,id='race-1',phase='OPEN',seconds=45,payouts=odds.payouts} end
  return {ok=true,balance=20}
 end
 function client:mutate(q) calls[#calls+1]=q; return {ok=true} end
 function client:retry() return {ok=true} end
 local co=coroutine.create(function() station.run(client,t,{sfx={tick=function() end,move=function() end,ticket=function() end}}) end)
 local function send(...) local ok,err=coroutine.resume(co,...); assert(ok,err) end
 send(); send('timer',77); dump(t,'station-'..size[1])
 send('key',keys.two); send('key',keys.three); dump(t,'confirm-'..size[1])
 activeCard=nil; send('key',keys.two); assert(#calls==0,'Card removal must cancel unsent bet')
 activeCard={account='house-1',path='disk',diskID=1}; send('timer',77)
 local tile=station.tiles(size[1],size[2])[2]
 send('monitor_touch','top',10,tile.y1)
 local stakeButtons=buttons.layout(size[1],size[2],{{label='BACK'},{label='BET 5'},{label='BET 10'},{label='BET 20'}})
 send('monitor_touch','top',stakeButtons[3].x1,stakeButtons[3].y1)
 local confirm=buttons.layout(size[1],size[2],{{label='BACK'},{label='CONFIRM'}})[2]
 send('monitor_touch','top',confirm.x1,confirm.y2)
 assert(#calls==1 and calls[1].horse==2 and calls[1].stake==10,'Touch picks car 2, stake 10, and confirms one ticket')
 send('key',keys.q); assert(coroutine.status(co)=='dead')
end
os.pullEvent,os.startTimer,ui.card=originalPull,originalTimer,originalCard
print('PASS actual rendered race wall, betting kiosk, confirmation and input scenarios')
