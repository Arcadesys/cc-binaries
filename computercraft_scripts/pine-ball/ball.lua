local args={...}
local base=fs.getDir(shell.getRunningProgram())
local env=setmetatable({}, {__index=_ENV})
env.require,env.package=require('cc.require').make(env,base)
-- The arcade installer (cc-arcade/get.lua) shares one Pine3D: use it when vendor/ is absent.
env.package.path=env.package.path..';/'..fs.combine(base,'..','derby')..'/?.lua'
local require=env.require
local options={}
local i=1
while i<=#args do
  if args[i]=='--terminal' then options.terminal=true
  elseif args[i]=='--monitor' then i=i+1; options.monitor=assert(args[i],'--monitor needs a name')
  elseif args[i]=='--duel' then options.mode='duel'
  elseif args[i]=='--innings' then i=i+1; options.innings=assert(tonumber(args[i]),'--innings needs a number')
  elseif args[i]=='--seed' then i=i+1; options.seed=assert(tonumber(args[i]),'--seed needs a number')
  elseif args[i]=='--log' then i=i+1; options.log=assert(args[i],'--log needs a path')
  else error('Unknown option: '..args[i]) end
  i=i+1
end
local log
if options.log then
  log=assert(fs.open(options.log,'w'))
  options.record=function(kind,data,app)
    if kind=='frame' or kind=='input' then return end
    log.writeLine(textutils.serializeJSON({kind=kind,data=data,phase=app.phase,clock=app.clock,time=os.epoch('utc')})); log.flush()
  end
end
-- On a house station each new game costs one credit from the house card
-- (cc-arcade/casino/coin.lua). Elsewhere, or without the arcade installed, it is free.
env.package.path=env.package.path..';/'..fs.combine(base,'..')..'/?.lua'
do
  local found,coin=pcall(require,'casino.coin')
  if found and type(coin)=='table' then
    local made,pay=pcall(coin.new,'pineball')
    -- A good game pays iron back (casino/prizes.lua); free play pays nothing.
    local hasPrize,prize=pcall(coin.prizer,'pineball')
    if hasPrize then options.prize=prize end
    if made then options.coin=pay end
  end
end
local ok,err=pcall(function() require('lib.app').run(options) end)
if log then log.close() end
if not ok then printError(err) else print('Pine Ball closed.') end
