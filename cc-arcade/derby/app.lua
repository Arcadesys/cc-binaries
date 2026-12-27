local M={}
-- The race wall. With demo, it runs practice races on its own (no host, no money).
-- options.keepKeys: Q and Backspace don't close it (the practice table shares the keyboard
-- with the kiosk).
function M.display(client,t,demo,verify,options)
 options=options or {}
 -- The race wall uses the finest text scale: an 8 x 6 wall is then 164 x 81.
 if t.setTextScale then t.setTextScale(.5) end
 local sim=require('derby.sim'); local render=require('derby.render').new(t)
 local house=require('derby.house')
 local snapshot={phase='CONNECTING',positions=house.zeros(),lanes=house.grid(),order={}}
 local race=demo and sim.new(1977); local tick=0
 local nextStep=os.epoch('utc'); local started=nextStep; local frames=0
 local sfx=require('derby.sfx').new()
 local host=require('casino.voice').host(); local announcer=require('derby.announcer').new(host)
 -- Snapshots wait on rednet; events that arrive meanwhile still reach the host.
 if client then client.onEvent=function(e,a,b) host:event(e,a,b) end end
 local timer=os.startTimer(.05)
 while true do
  local e,a,b=os.pullEvent()
  host:event(e,a,b)
  if e=='timer' and a==timer then
   local now=os.epoch('utc')
   if demo then
    while now>=nextStep do
     tick=tick+1; nextStep=nextStep+100
     if tick>80 and #race.order<sim.count then sim.step(race) end
    end
    snapshot={phase=tick<=50 and 'OPEN' or tick<=80 and 'LOCKED' or (#race.order==sim.count and 'RESULT' or 'RUNNING'),
     positions=sim.positions(race),lanes=sim.lanesOf(race),order=race.order,tick=race.tick,
     seconds=tick<=50 and math.ceil((50-tick)/10) or tick<=80 and math.ceil((80-tick)/10) or 0,payouts=require('derby.odds').payouts}
    for k,list in pairs(sim.contact(race)) do snapshot[k]=list end
    if verify and #race.order==sim.count then
     local f=assert(fs.open('/derby-exhibition.json','w'))
     f.write(textutils.serializeJSON({seed=race.seed,order=race.order,frames=frames,elapsed=(now-started)/1000,fps=frames/math.max(.001,(now-started)/1000)})); f.close(); verify=false
    end
    if tick>race.tick+80+120 then race=sim.new(race.seed+1); tick=0 end
   else
    local r=client:read({op='snapshot'})
    snapshot=r.ok and r or {phase='HOUSE OFFLINE',positions=snapshot.positions,lanes=snapshot.lanes,order={},paused=true}
   end
   sfx:hear(snapshot,now); announcer:hear(snapshot,now); host:tick()
   render:draw(snapshot,now/1000,demo); frames=frames+1; timer=os.startTimer(.05)
  elseif e=='key' and not options.keepKeys and (a==keys.q or a==keys.backspace) then return
  elseif e=='term_resize' or e=='monitor_resize' then render:draw(snapshot,os.epoch('utc')/1000,demo) end
 end
end
local function run(args)
 local config=require('derby.config'); local ui=require('derby.ui')
 settings.load('/derby-settings')
 local command=args[1] or 'station'
 -- With no house set up (no wired modem yet, or no bank), the race wall and kiosk show
 -- practice races instead of stopping: the title bar says PRACTICE and no money moves.
 if command=='--demo' or command=='demo' or ((command=='station' or command=='display') and not config.read()) then return M.display(nil,ui.target(),true,args[2]=='--verify') end
 -- The practice table: the kiosk with pretend players and a house on this computer,
 -- and the race on an attached monitor if there is one. No bank or cashier.
 if command=='practice' then
  local monitor=peripheral.find('monitor')
  return require('derby.practice').run(monitor and term.native() or ui.target(),monitor)
 end
 if command=='setup' then return config.setup(args[2],args[3],args[4]) end
 if command=='test' then
  -- Test mode: every game uses a pretend player. house test on [credits] | off
  local test=require('casino.testmode')
  if args[2]=='off' then test.off(); print('Test mode off. Games use real players again.'); return end
  if args[2]=='on' or args[2]==nil then
   test.on(args[3]); print('Test mode on: a pretend player with '..test.read().balance..' credits.')
   print('Every game on this computer uses it. No bank or cashier needed.')
   print('Top up: house test on 500    Turn off: house test off'); return
  end
  error('Use: house test on [credits] | house test off',0)
 end
 if command=='players' then
  -- How people sign in here: tap your name in a list, or type your word.
  local c=config.read()
  if (args[2]=='list' or args[2]=='word') and not c then error('Set this computer up first (house setup ...), then choose.',0) end
  if args[2]=='list' or args[2]=='word' then
   c.signIn=args[2]; config.write(c)
   print(args[2]=='word' and 'Sign in by typing your 5 letter word (no names shown).' or 'Sign in by tapping your name (WHO ARE YOU? list).')
   return
  end
  print('Sign in here: '..require('derby.players').mode()); print('Change: house players list | house players word'); return
 end
 local c=config.read()
 -- house cashier/station/display makes this computer that job, whatever it was set up as
 -- (never the bank). It rejoins the bank with the new job.
 if (command=='cashier' and not c) or (c and c.role~='host' and c.role~=command and (command=='cashier' or command=='station' or command=='display')) then
  c=c or {}; print('Setting this computer up as the '..command..'...')
  c.role=command; c.stationKey=nil; config.network(c)
  if command=='cashier' and not c.storage then config.setupCashier(c) end
  config.write(c)
 end
 if not c then print('House is not configured. Free race demo: race'); print('Configure: house setup station (finds the modem and the bank by itself)'); return end
 if command=='host' then assert(c.role=='host','Configure this computer as the host'); return require('derby.server').run(c) end
 if command=='pair' then return require('derby.pair').run(c) end
 local client=require('derby.client').new(c)
 if command=='podium' then return require('derby.podium').run(client,ui.target()) end
 if command=='display' then return M.display(client,ui.target(),false)
 elseif command=='cashier' then assert(c.role=='cashier','This computer is the house bank, not the cashier'); return require('derby.cashier').run(client,ui.target())
 elseif command=='station' then return require('derby.station').run(client,ui.target()) end
 error('Use: house host|display|podium|station|cashier|pair|setup|test|players|practice or race --demo',0)
end
function M.run(args)
 local t=require('derby.ui').target()
 local restore=require('derby.palette').save(t)
 local old=term.current()
 local ok,err=xpcall(function() run(args) end,debug.traceback)
 term.redirect(old); restore()
 if not ok then error(err,0) end
end
return M
