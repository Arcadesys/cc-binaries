-- Arcade prizes: every arcade game costs 1 credit, and a good game pays iron back.
-- The house pays prizes as credits on the player's card; the cashier hands out
-- 1 iron ingot for each credit, so the screens say IRON.
--
-- Each game reports one number when it ends (its "value"). The prize is the
-- biggest step that number reaches. Change any game's steps on a game computer
-- with /casino-prizes.json, for example:
--   {"pinelanes": [[120,1],[180,3],[250,10]], "pinewords": []}
-- Each step is [value, iron]. An empty list turns that game's prizes off.
local M={path='/casino-prizes.json'}

-- value: what the game reports. Steps are {at least this value, iron}.
M.games={
 -- Strokes under par on the hole: par gets your iron back, birdie 3, ace 10.
 pinelinks={what='strokes under par',steps={{0,1},{1,3},{2,10}}},
 -- The best score in the match.
 pinelanes={what='best score',steps={{120,1},{160,2},{200,4},{250,8},{300,25}}},
 -- 1 when you win. Pine Face is easy to win, so it only gives your iron back.
 pineface={what='won',steps={{1,1}}},
 pine500={what='won',steps={{1,2}}},
 -- Guesses left over (solved in 2 = 4 left). Once a day per card on each computer.
 pinewords={what='guesses to spare',steps={{1,1},{2,2},{3,3},{4,5}},daily=true,was='wordle'},
}

local function whole(n) return type(n)=='number' and n==n and n>=0 and n%1==0 and n<=100000 end
local function valid(steps)
 if type(steps)~='table' then return false end
 for _,s in ipairs(steps) do
  if type(s)~='table' or type(s[1])~='number' or not whole(s[2]) then return false end
 end
 return true
end

-- The steps for one game, with any override from /casino-prizes.json.
function M.steps(game)
 local g=M.games[game]
 local steps=g and g.steps or {}
 local ok,v=pcall(function()
  if not (fs and fs.exists(M.path)) then return nil end
  local f=fs.open(M.path,'r'); local text=f.readAll(); f.close()
  return textutils.unserializeJSON(text)
 end)
 if ok and type(v)=='table' then
  local own=v[game]
  if own==nil and g and g.was then own=v[g.was] end -- the file may still use the old name
  if valid(own) then steps=own end
 end
 return steps
end

-- Iron for a game's value: the largest step it reaches, or 0.
function M.amount(game,value)
 if type(value)~='number' or value~=value then return 0 end
 local best=0
 for _,s in ipairs(M.steps(game)) do
  if value>=s[1] and s[2]>best then best=s[2] end
 end
 return best
end

-- The most a game can ever pay (the house reserves this much).
function M.maximum(game)
 local best=0
 for _,s in ipairs(M.steps(game)) do if s[2]>best then best=s[2] end end
 return best
end

function M.daily(game) local g=M.games[game]; return g and g.daily or false end

-- One line per step, for help screens: "200+ best score: 4 iron".
function M.describe(game)
 local g=M.games[game]; local out={}
 for _,s in ipairs(M.steps(game)) do out[#out+1]=('%s+ %s: %d iron'):format(tostring(s[1]),g and g.what or 'score',s[2]) end
 return out
end

return M
