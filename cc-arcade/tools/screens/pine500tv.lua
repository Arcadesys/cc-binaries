-- Pictures of the Pine 500 spectator screen: a real host and a real screen talking over a
-- pretend modem. Run from cc-arcade: lua5.4 tools/screens/pine500tv.lua OUTDIR [WIDTH HEIGHT]
-- Then: python3 tools/screens/png.py OUTDIR
local out,W,H=arg[1] or 'screens',tonumber(arg[2] or 164),tonumber(arg[3] or 81)
local screen=dofile('tools/screens/screen.lua'); local sim=dofile('tools/screens/sim.lua')
local clock,queue=0,{}
local silent=setmetatable({},{__index=function() return function() end end})
local function computer(id,w,h,options)
 local m=screen.new(w,h); local env=sim.computer(m); env.term.redirect(m)
 local o={id=id,seed=4,hard=true,course=tonumber(arg[4] or 1),sound=silent,now=function() return clock end,find=function(_,fn) fn('modem') end,
  rednet={isOpen=function() return true end,open=function() end,send=function(to,msg) queue[#queue+1]={from=id,to=to,msg=msg} end,
   broadcast=function(msg) queue[#queue+1]={from=id,msg=msg} end}}
 for k,v in pairs(options) do o[k]=v end
 return {id=id,m=m,env=env,app=env.require('pine500.app').new(o)}
end
local tv=computer(9,W,H,{watch=true}); local r=tv.env.require('pine500.render').new(tv.m)
local pcs={tv}
local v
local function run(n,till)
 for _=1,n do
  clock=clock+100
  local q=queue; queue={}
  for _,m in ipairs(q) do for _,pc in ipairs(pcs) do if pc.id~=m.from and (not m.to or m.to==pc.id) then pc.app:handle({'rednet_message',m.from,m.msg,'pine-500-v2'}) end end end
  for _,pc in ipairs(pcs) do pc.app:update() end
  v=tv.app:view(); if v.phase=='play' then r:draw(v) end
  if till and till() then return true end
 end
end
local function shot(name)
 v=tv.app:view(); r:draw(v)
 local f=assert(io.open(('%s/tv-%dx%d-%s.json'):format(out,W,H,name),'w')); f:write(tv.m.dump()); f:close()
end
run(5); shot('1-no-race')
local host=computer(1,51,19,{}); pcs[2]=host
local bot=host.env.require('pine500.bot').new(5)
function host.app:mask() local s=self.session; return s.state and bot:input(s.state,1) or 0 end
run(30); host.app.session.seats[1].name='AUSTEN'; run(15); shot('2-lobby')
host.app:command('start'); run(15); shot('3-grid')
local seen,n={},3
while tv.app.session.phase~='over' and n<40 do
 if not run(4000,function() local s=v.tv; return tv.app.session.phase=='over' or s and not seen[s.name] and s.name~='grid' end) or tv.app.session.phase=='over' then break end
 local name=v.tv.name; seen[name]=true; run(name=='crash' and 7 or name=='trackside' and 12 or 14)
 n=n+1; shot(n..'-'..(v.tv and v.tv.name or 'x'))
end
run(4000,function() return tv.app.session.phase=='over' end); run(3); shot((n+1)..'-results')
