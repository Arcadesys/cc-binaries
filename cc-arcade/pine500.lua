-- Pine 500: drive the Grand Prix cars yourself, up to six players, one computer each.
--   pine500               join the race on the network, or host it if there is none
--   pine500 --join [ID]   join only, never host
--   pine500 --solo        you against five bots, no network
--   --terminal | --monitor NAME   which screen (default: the first colour monitor)
local args={...}
local options={}
local i=1
while i<=#args do
 local a=args[i]
 if a=='--terminal' then options.terminal=true
 elseif a=='--monitor' then i=i+1; options.monitor=assert(args[i],'--monitor needs a name')
 elseif a=='--solo' then options.solo=true
 elseif a=='--join' then
  if tonumber(args[i+1] or '') then i=i+1; options.join=args[i] else options.join=false end
 else error('Unknown option: '..a..'\nUsage: pine500 [--join [ID] | --solo] [--terminal | --monitor NAME]',0) end
 i=i+1
end
-- On a house station each race costs a credit (casino/coin.lua); anywhere else it's free.
local coin=require('casino.coin')
local made,pay=pcall(coin.new,'pine500')
if made then
 local paid,message=pay()
 if not paid then coin.notice(message) return end
 options.coin,options.prepaid=pay,options.join==nil
end
local hasPrize,prize=pcall(coin.prizer,'pine500')
if hasPrize then options.prize=prize end
require('pinearcade.lockout').run(function() require('pine500.app').run(options) end)
