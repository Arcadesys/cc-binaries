-- One place for the casino's bet limits. Edit /casino-limits.json on a game computer:
--   {"minBet": 1, "maxBet": 64}
-- Each gambling game keeps its own bet steps and offers only the steps inside the
-- limits. With no file, or a broken one, the defaults below apply.
local M={path='/casino-limits.json',defaults={minBet=1,maxBet=64}}
local function whole(n) return type(n)=='number' and n==n and n>=1 and n%1==0 and n<=1000000 end
function M.read()
 local out={minBet=M.defaults.minBet,maxBet=M.defaults.maxBet}
 local ok,v=pcall(function()
  if not (fs and fs.exists(M.path)) then return nil end
  local f=fs.open(M.path,'r'); local text=f.readAll(); f.close()
  return textutils.unserializeJSON(text)
 end)
 if ok and type(v)=='table' then
  if whole(v.minBet) then out.minBet=v.minBet end
  if whole(v.maxBet) then out.maxBet=v.maxBet end
 end
 if out.minBet>out.maxBet then out.minBet,out.maxBet=M.defaults.minBet,M.defaults.maxBet end
 return out
end
-- The steps from a game's list that fall inside the limits, in order. If none do,
-- the one step closest to the limits, so the game always has a bet to offer.
function M.filter(steps,limits)
 limits=limits or M.read()
 local out={}
 for _,s in ipairs(steps) do if s>=limits.minBet and s<=limits.maxBet then out[#out+1]=s end end
 if #out==0 then
  local best
  for _,s in ipairs(steps) do
   local d=s<limits.minBet and limits.minBet-s or s-limits.maxBet
   if not best or d<best.d then best={s=s,d=d} end
  end
  out[1]=best and best.s or limits.minBet
 end
 return out
end
return M
