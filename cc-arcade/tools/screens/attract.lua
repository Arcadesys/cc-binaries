-- Attract mode on a pretend computer: every game's demo (attract/demos/<game>.lua) runs
-- through attract/harness.lua for a while on a pretend monitor, driven by a pretend clock,
-- and the screen is saved at a few moments. Fails if a demo crashes, makes a sound,
-- writes a file, or the TOUCH TO PLAY band goes missing.
-- Run from cc-arcade: lua5.4 tools/screens/attract.lua OUTDIR [WIDTH HEIGHT [GAME]]
-- Then: python3 tools/screens/png.py OUTDIR
local out=arg[1] or 'screens'
local W,H=tonumber(arg[2] or 51),tonumber(arg[3] or 19)
local only=arg[4]
local screen=dofile('tools/screens/screen.lua')
local sim=dofile('tools/screens/sim.lua')
local problems={}
local function fail(text) problems[#problems+1]=text; print('FAIL '..text) end
local computer=sim.computer
local GAMES=sim.GAMES
local function save(monitor,name)
 local path=('%s/%s.json'):format(out,name)
 local f=assert(io.open(path,'w')); f:write(monitor.dump()); f:close(); print('wrote '..path)
end
-- Run one demo for seconds, saving the screen at each time in shots.
local function demo(game,seconds,shots,touchAt)
 return sim.demo(game,W,H,seconds,shots,function(at,monitor,shot)
  save(monitor,game..'-'..shot)
  if H<30 and not monitor.getLine(H):find('TOUCH TO PLAY',1,true) then fail(game..': no TOUCH TO PLAY band at '..at..'s') end
 end,touchAt)
end
for _,game in ipairs(GAMES) do
 if not only or only==game then
  local ok,result,why,sim,monitor=pcall(demo,game,40,{6,18,32})
  if not ok then fail(game..' crashed the harness: '..tostring(result))
  else
   if why then fail(game..' demo stopped: '..tostring(why)) end
   if result~='done' then fail(game..' ended with '..tostring(result)) end
   if sim.sounds>0 then fail(game..' made '..sim.sounds..' sounds') end
   if sim.writes>0 then fail(game..' wrote files '..sim.writes..' times') end
   print(('PASS %s (%s)'):format(game,tostring(result)))
  end
 end
end
-- A touch ends a demo at once.
if not only or only=='touch' then
 local ok,result=pcall(demo,'pinejack',40,{},3)
 if not ok or result~='play' then fail('a touch did not end the demo: '..tostring(result)) else print('PASS touch ends the demo') end
end
-- The title card.
if not only or only=='title' then
 local monitor=screen.new(W,H)
 local env=computer(monitor)
 env.require('casino.palette').apply(monitor)
 for _,game in ipairs(GAMES) do
  local app=env.require('attract.app')
  local item=app.games[game]; item.name=game
  local card=env.require('attract.title').new(monitor,item)
  card:draw(1.3)
  save(monitor,'title-'..game)
 end
end
if #problems>0 then print(#problems..' problem(s)'); os.exit(1) end
print('All attract demos passed')
