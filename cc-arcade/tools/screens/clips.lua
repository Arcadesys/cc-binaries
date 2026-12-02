-- Records the gameplay clips the Pine Arcade menu tiles loop (attract/clips/<game>.txt):
-- each game's attract demo runs on a pretend 51x19 computer, and a frame is kept every
-- STEP seconds. A frame is the screen as small pixels (2x3 per character, the way Pine3D
-- draws), halved, in the casino palette's colours, so any tile size can show it.
-- Run from cc-arcade: lua5.4 tools/screens/clips.lua [GAME]
-- File format: "clip W H STEP", then per frame a line "-" and H rows. A row is runs of a
-- colour letter (a = white ... p = black, the colour's bit number) and a count (left out
-- for 1); or "=" when it is the same as that row in the frame before; or "^" when it is the
-- same as the row above it; or "X:runs" when only the pixels from column X (counted from
-- 1) to the end of those runs changed since the frame before. The shortest one is kept.
local sim=dofile('tools/screens/sim.lua')
local only=arg[1]
local W,H=51,19
local START,STEP,FRAMES,LOOK=3,.5,16,60 -- keep the liveliest FRAMES of LOOK frames
-- The part of each game's 51x19 screen that is gameplay, leaving out its score lines and
-- buttons: {first row, last row, first column, last column}.
local CROP={pineball={4,15,1,51},pinelinks={5,16,1,51},pinelanes={7,14,1,51},pinedungeon={4,16,1,36},
 pineface={3,16,1,37},pineslots={2,15,1,51},pinejack={2,14,1,51},pinebox={2,13,1,51},pineroulette={2,11,1,20},wordle={2,18,8,44},race={3,16,1,51}}
local LETTERS='abcdefghijklmnop'
local casino=dofile('casino/palette.lua').values
local function rgb(v) return math.floor(v/65536),math.floor(v/256)%256,v%256 end
local function nearest(hex)
 local r,g,b=rgb(hex); local best,bd
 for i,v in ipairs(casino) do
  local R,G,B=rgb(v); local d=(r-R)^2*2+(g-G)^2*4+(b-B)^2*3
  if not bd or d<bd then best,bd=i,d end
 end
 return best
end
-- The screen as pixels: px[y][x] = casino colour number 1..16.
local function pixels(monitor,crop)
 local dump=monitor.dump()
 local pal={}
 for k,v in dump:match('"palette":{(.-)}'):gmatch('"(%x)":(%d+)') do pal[k]=nearest(tonumber(v)) end
 local px={}
 local y1,y2,x1,x2=crop[1],crop[2],crop[3],crop[4]
 for y=1,(y2-y1+1)*3 do px[y]={} end
 for y=y1,y2 do
  local line=monitor.getLine(y)
  for x=x1,x2 do
   local ch=line:byte(x)
   local fg=pal[monitor.fgAt and monitor.fgAt(x,y) or '0']
   local bg=pal[monitor.bg(x,y)]
   local bits
   if ch>=128 and ch<=159 then bits=ch-128
   elseif ch==32 then bits=0
   else bits=0 end -- a letter: just its background (text is noise this small)
   local k=1
   for sy=0,2 do for sx=0,1 do
    local on=k<=5 and math.floor(bits/2^(k-1))%2==1
    px[(y-y1)*3+sy+1][(x-x1)*2+sx+1]=on and fg or bg
    k=k+1
   end end
  end
 end
 return px
end
-- Halve: each 2x2 block becomes its most common colour.
local function halve(px)
 local out={}
 for y=1,math.floor(#px/2) do
  out[y]={}
  for x=1,math.floor(#px[1]/2) do
   local count,best,bn={},nil,0
   for dy=0,1 do for dx=0,1 do
    local c=px[(y-1)*2+1+dy][(x-1)*2+1+dx]; count[c]=(count[c] or 0)+1
    if count[c]>bn then best,bn=c,count[c] end
   end end
   out[y][x]=best
  end
 end
 return out
end
local function encode(row)
 local out={}; local x=1
 while x<=#row do
  local c=row[x]; local n=1
  while row[x+n]==c do n=n+1 end
  out[#out+1]=LETTERS:sub(c,c)..(n>1 and n or '')
  x=x+n
 end
 return table.concat(out)
end
for _,game in ipairs(sim.GAMES) do
 if not only or only==game then
  local shots={}
  for i=1,LOOK do shots[i]=START+(i-1)*STEP end
  local all={}
  sim.demo(game,W,H,START+LOOK*STEP+1,shots,function(_,monitor) all[#all+1]=pixels(monitor,CROP[game] or {1,H-1,1,W}) end)
  -- How lively a frame is: pixels changed since the frame before, plus colours on show.
  local score={}
  for i,f in ipairs(all) do
   local changed,seen,colours=0,{},0
   for y,row in ipairs(f) do for x,c in ipairs(row) do
    if i>1 and all[i-1][y][x]~=c then changed=changed+1 end
    if not seen[c] then seen[c]=true; colours=colours+1 end
   end end
   score[i]=changed+colours*40
  end
  local best,bestAt=-1,1
  for a=1,#all-FRAMES+1 do
   local sum=0; for i=a,a+FRAMES-1 do sum=sum+score[i] end
   if sum>best then best,bestAt=sum,a end
  end
  local frames={}
  for i=bestAt,bestAt+FRAMES-1 do frames[#frames+1]=halve(all[i]) end
  local lines={('clip %d %d %s'):format(#frames[1][1],#frames[1],STEP)}
  local before
  for _,f in ipairs(frames) do
   lines[#lines+1]='-'
   for y,row in ipairs(f) do
    local best=encode(row)
    local same=before and true
    if before then for x=1,#row do if before[y][x]~=row[x] then same=false; break end end end
    if same then best='='
    else
     if y>1 then
      local above=true
      for x=1,#row do if f[y-1][x]~=row[x] then above=false; break end end
      if above then best='^' end
     end
     if before and best~='^' then
      local first,last
      for x=1,#row do if before[y][x]~=row[x] then first=first or x; last=x end end
      local part={}
      for x=first,last do part[#part+1]=row[x] end
      local patch=first..':'..encode(part)
      if #patch<#best then best=patch end
     end
    end
    lines[#lines+1]=best
   end
   before=f
  end
  local path='attract/clips/'..game..'.txt'
  local file=assert(io.open(path,'w')); file:write(table.concat(lines,'\n')..'\n'); file:close()
  local size=#table.concat(lines,'\n')
  -- Read it back the way the menu does, and check every pixel.
  local back=dofile('pinearcade/clips.lua').parse(table.concat(lines,'\n'))
  assert(back and #back.frames==#frames,game..': frames lost')
  for k,f in ipairs(frames) do for y,row in ipairs(f) do for x,c in ipairs(row) do
   assert(back.frames[k][y][x]==c,('%s: frame %d row %d column %d reads back wrong'):format(game,k,y,x))
  end end end
  print(('wrote %s (%d frames from %.1fs, %.1f KiB)'):format(path,#frames,START+(bestAt-1)*STEP,size/1024))
 end
end
