-- Pine Wallpapers: the shuffle, the colour changes and the disco beat.
--
-- Plain Lua with no CC:Tweaked calls, so tests can run it anywhere.
--
--   D.picker(n, walls, seed, inOrder)   which scene each wall shows in each time slot
--   D.variant(seed, slot, wall)          random look for one showing: colours, layout, speed
--   D.beat(now, bpm)                     the beat: a pulse that jumps to 1 on each beat
--   D.palette(base, hue, bright)         a scene's colours turned round the colour wheel
--
-- Comfort rule: the beat is capped at 150 a minute (2.5 a second), under the 3 flashes a
-- second limit for flashing pictures. Pulses only brighten and dim the bright colours
-- between 72% and 100%. Black stays black and the screen never flashes white.
local M={}
M.maxBpm=150
M.minBright=.72

---------------------------------------------------------------- random numbers
-- Same as scenes.rng: the same seed always gives the same numbers on every computer.
function M.rng(seed)
 local s=math.floor(seed)%2147483648
 return function(lo,hi)
  s=(s*1103515245+12345)%2147483648
  local u=s/2147483648
  if lo then return lo+u*(hi-lo) end
  return u
 end
end
local function mix(a,b) return (math.floor(a)*7919+math.floor(b)*104729+12345)%2147483647 end

---------------------------------------------------------------- shuffle
-- Scenes are dealt from a shuffled deck, one card per wall per time slot. A deck lasts
-- m = n / walls slots, so nothing repeats inside it. Where one deck meets the next, the
-- new deck's first cards are swapped away from the cards the old deck ended on (only
-- middle cards are swapped, never the last ones, so this never depends on decks further
-- back). So no wall shows the same scene twice in a row and walls side by side never
-- match. Any computer can work out any slot on its own and agree with any other.
function M.picker(n,walls,seed,inOrder)
 local W=math.max(1,math.min(walls,math.floor(n/3)))
 local m=math.floor(n/W)
 local function raw(c)
  local p={}
  for i=1,n do p[i]=i end
  local rand=M.rng(mix(seed,c))
  rand(); rand()
  for i=n,2,-1 do local j=math.floor(rand()*i)+1; p[i],p[j]=p[j],p[i] end
  return p
 end
 local cacheC,cacheP
 local function deck(c)
  if c==cacheC then return cacheP end
  local p=raw(c)
  local prev=raw(c-1)
  local last={}
  for i=(m-1)*W+1,m*W do last[prev[i]]=true end
  for i=1,W do
   if last[p[i]] then
    for j=W+1,n do
     local middle=j<=(m-1)*W or j>m*W
     if middle and not last[p[j]] then p[i],p[j]=p[j],p[i]; break end
    end
   end
  end
  cacheC,cacheP=c,p
  return p
 end
 return function(slot,wall)
  if inOrder then return (slot*walls+wall-1)%n+1 end
  local c=math.floor(slot/m)
  return deck(c)[(slot-c*m)*W+(wall-1)%W+1]
 end
end

-- A random look for one showing: where the scenery sits (layout seed), how far round the
-- colour wheel its colours turn, how fast it moves and where in its loop it starts.
local HUES={0,0,0,40,90,150,200,270,320}
function M.variant(seed,slot,wall)
 local rand=M.rng(mix(mix(seed,slot),wall+17))
 rand()
 return {
  seed=math.floor(rand()*2147483646)+1,
  hue=HUES[math.floor(rand()*#HUES)+1],
  speed=.85+rand()*.35,
  offset=rand()*240,
 }
end

---------------------------------------------------------------- colour
local function split(hex) return math.floor(hex/65536)%256/255,math.floor(hex/256)%256/255,hex%256/255 end
local function join(r,g,b)
 local function c(v) return math.max(0,math.min(255,math.floor(v*255+.5))) end
 return c(r)*65536+c(g)*256+c(b)
end
function M.toHsv(hex)
 local r,g,b=split(hex)
 local mx,mn=math.max(r,g,b),math.min(r,g,b)
 local d=mx-mn
 local h=0
 if d>0 then
  if mx==r then h=((g-b)/d)%6 elseif mx==g then h=(b-r)/d+2 else h=(r-g)/d+4 end
  h=h*60
 end
 return h,mx>0 and d/mx or 0,mx
end
function M.fromHsv(h,s,v)
 h=h%360
 local c=v*s; local x=c*(1-math.abs((h/60)%2-1)); local m=v-c
 local r,g,b
 if h<60 then r,g,b=c,x,0 elseif h<120 then r,g,b=x,c,0 elseif h<180 then r,g,b=0,c,x
 elseif h<240 then r,g,b=0,x,c elseif h<300 then r,g,b=x,0,c else r,g,b=c,0,x end
 return join(r+m,g+m,b+m)
end
-- Turn one colour round the colour wheel and set its brightness (1 = as it was).
-- Greys, black and white keep their colour; only bright colours change.
function M.shift(hex,hue,bright)
 local h,s,v=M.toHsv(hex)
 if s<.2 or v<.25 then
  if v<.25 or bright>=1 then return hex end
  return M.fromHsv(h,s,v*bright)
 end
 return M.fromHsv(h+(hue or 0),s,v*(bright or 1))
end
function M.palette(base,hue,bright)
 local out={}
 for name,hex in pairs(base) do
  if name=='black' or name=='white' then out[name]=hex
  else out[name]=M.shift(hex,hue,bright) end
 end
 return out
end

---------------------------------------------------------------- beat
-- The beat follows the clock, so two computers on the same server keep the same beat.
-- pulse jumps to 1 on each beat and fades over the beat; n counts beats; bar counts
-- groups of four. Every fourth bar is a "big" bar, when the walls pulse harder.
function M.clampBpm(bpm) return math.max(60,math.min(M.maxBpm,bpm or 120)) end
function M.beat(now,bpm)
 bpm=M.clampBpm(bpm)
 local b=now*bpm/60
 local n=math.floor(b)
 local phase=b-n
 local pulse=math.exp(-phase*5)
 local bar=math.floor(n/4)
 return {pulse=pulse,n=n,phase=phase,bar=bar,big=bar%4==3,bpm=bpm}
end
-- How bright the bright colours are on this frame of the disco.
function M.brightness(beat)
 local depth=beat.big and (1-M.minBright) or (1-M.minBright)*.6
 return 1-depth*(1-beat.pulse)
end
-- Disco colours: the whole palette slowly turns round the colour wheel (one full turn
-- every 32 beats), with a small extra step on each new bar.
function M.discoHue(beat,now)
 return (now*beat.bpm/60/32*360+beat.bar*25)%360
end
return M
