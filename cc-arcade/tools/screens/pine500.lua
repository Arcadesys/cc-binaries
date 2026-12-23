-- Pictures of Pine 500 through its real app and renderer on a pretend screen.
-- Run from cc-arcade: lua5.4 tools/screens/pine500.lua OUTDIR [WIDTH HEIGHT]
-- Then: python3 tools/screens/png.py OUTDIR
local out,W,H=arg[1] or 'screens',tonumber(arg[2] or 51),tonumber(arg[3] or 19)
local screen=dofile('tools/screens/screen.lua')
local sim=dofile('tools/screens/sim.lua')
local monitor=screen.new(W,H)
local env=sim.computer(monitor)
env.term.redirect(monitor)
local clock=0
local world=env.require('pine500.world')
local silent=setmetatable({},{__index=function() return function() end end})
local app=env.require('pine500.app').new({solo=true,seed=2,sound=silent,now=function() return clock end})
local r=env.require('pine500.render').new(monitor)
local driver=env.require('pine500.bot').new(5)
function app:mask() local s=self.session; return s.state and driver:input(s.state,1) or 0 end
local function shot(name)
 r:draw(app:view())
 local f=assert(io.open(('%s/%dx%d-%s.json'):format(out,W,H,name),'w')); f:write(monitor.dump()); f:close()
end
local function run(n,till)
 for _=1,n do clock=clock+100; app:update(); r:draw(app:view()); if till and till(app.session.state) then return true end end
end
shot('1-lobby'); app:command('course'); shot('2-lobby-grand-prix'); app:command('course')
app:command('start'); run(12); shot('3-countdown')
run(62); shot('4-behind'); app:command('camera'); shot('5-driver'); app:command('camera'); shot('6-above'); app:command('camera')
if run(600,function(s) return world.beside(s.cars,1) end) then shot('7-spotter') end
-- A wreck ahead on the back straight, then straight into the wall beside it.
local scene=env.require('derby.scene')
local cars=app.session.state.cars
local back=scene.length*.42
local lap=cars[1].dist-cars[1].dist%scene.length
local function put(i,s,off,v)
 local p=cars[i]; p.dist=lap+s; local x,z,a=world.place(s,off)
 p.x,p.z,p.a,p.road,p.s,p.off,p.state,p.shield,p.dmg,p.w=x,z,a,a,s%scene.length,off,'drive',0,p.dmg,0
 p.vx,p.vz=math.cos(a)*v,-math.sin(a)*v
end
put(1,back,1,44); cars[1].dmg=34; put(3,back+34,-3.4,0); cars[3].state,cars[3].t,cars[3].dmg='wreck',3,100
put(2,back+13,3.6,44); put(4,back+22,1,44); put(5,back+90,-2,44); put(6,back-25,-2,40)
run(3); shot('8-yellow-flag')
local me=cars[1]
me.a=me.road-1.2; me.vx,me.vz=math.cos(me.a)*46,-math.sin(me.a)*46
run(30,function(s) return s.cars[1].state=='wreck' end); shot('9-crash'); run(4); shot('10-crash'); run(12); shot('11-crash')
app:command('help'); shot('12-help'); app:command('help'); app:command('menu'); shot('13-menu'); app:command('resume')
run(4000,function() return app.session.phase=='over' end); shot('14-results')
