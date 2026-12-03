-- Screenshots of the casino sign-in screen (casino/signin.lua): WHO ARE YOU?, a
-- player's hello, the mascot picker, NEW PLAYER typing and word-only sign in.
-- Run from cc-arcade: lua5.4 tools/screens/signin.lua OUTDIR [WIDTH HEIGHT]
-- Then: python3 tools/screens/png.py OUTDIR
local out=arg[1] or 'screens'
local W,H=tonumber(arg[2] or 51),tonumber(arg[3] or 19)
local screen=dofile('tools/screens/screen.lua')
local function computer()
 local env=setmetatable({},{__index=_G}); env._G=env
 env.keys=setmetatable({},{__index=function(t,k) rawset(t,k,k); return k end})
 env.colors={}
 for i,name in ipairs({'white','orange','magenta','lightBlue','yellow','lime','pink','gray','lightGray','cyan','purple','blue','brown','green','red','black'}) do env.colors[name]=math.tointeger(2^(i-1)) end
 env.colours=env.colors
 local files={}
 env.fs={exists=function(p) return files[p]~=nil end,delete=function(p) files[p]=nil end,
  open=function(p,mode)
   if mode=='w' then local buf={}; return {write=function(s) buf[#buf+1]=s end,close=function() files[p]=table.concat(buf) end} end
   return {readAll=function() return files[p] end,close=function() end}
  end}
 env.textutils={serializeJSON=function() return '{}' end,unserializeJSON=function() return {} end}
 env.os={epoch=function() return 0 end,startTimer=function() return 1 end,cancelTimer=function() end}
 local loaded={}
 function env.require(name)
  if loaded[name]~=nil then return loaded[name] end
  local fn,err=loadfile(name:gsub('%.','/')..'.lua','t',env); assert(fn,err)
  local value=fn(name); loaded[name]=value==nil and true or value; return loaded[name]
 end
 return env
end
local roster={
 {account='brisk',name='BRISK',mascot='bunny'},{account='crane',name='CRANE',mascot='fox'},
 {account='dwarf',name='DWARF',mascot='bear'},{account='ghost',name='GHOST',mascot='wolf'},
 {account='lemon',name='LEMON',mascot='deer'},{account='mango',name='MANGO',mascot='otter'},
 {account='pixel',name='PIXEL',mascot='cat'},{account='quilt',name='QUILT',mascot='raccoon'},
 {account='robin',name='ROBIN',mascot='fox'},{account='stoat',name='STOAT',mascot='otter'},
 {account='tulip',name='TULIP',mascot='bunny'},{account='zesty',name='ZESTY',mascot='cat'},
 {account='amber',name='AMBER',mascot='deer'},
}
table.sort(roster,function(a,b) return a.name<b.name end)
local dir={}
function dir.list() return roster end
function dir.find(word) for _,p in ipairs(roster) do if p.name==word:upper() then return p end end end
function dir.register(word,mascot) return {account=word:lower(),name=word:upper(),mascot=mascot} end
function dir.mascot() return true end

local function shoot(name,opts,steps)
 local t=screen.new(W,H)
 local env=computer()
 local s=env.require('casino.signin').new(t,dir,opts)
 for _,step in ipairs(steps or {}) do
  if type(step)=='table' then s:touch(step[1],step[2])
  elseif #step==1 then s:char(step)
  else s:key(env.keys[step]) end
 end
 s:draw()
 local path=('%s/%dx%d-%s.json'):format(out,W,H,name)
 local f=assert(io.open(path,'w')); f:write(t.dump()); f:close()
 print('wrote '..path)
 return s
end
-- Middle of the first tile.
local env=computer()
local grid=env.require('casino.signin').grid(W,H)
local first={grid[1].x1+5,grid[1].y1+2}
shoot('1-who-are-you',{mode='list'})
shoot('2-more-players',{mode='list'},{'three'})
shoot('3-hello',{mode='list'},{first})
shoot('4-mascot',{mode='list'},{first,'two'})
shoot('5-new-player',{mode='list'},{'two','F','R','O'})
shoot('6-new-mascot',{mode='list'},{'two','F','R','O','S','T','enter'})
shoot('7-type-word',{mode='word'},{'C','R','A'})
shoot('8-no-player',{mode='word'},{'C','R','A','T','E','enter'})
