-- Gameplay clips for the Pine Arcade menu tiles: attract/clips/<game>.txt, recorded by
-- tools/screens/clips.lua from each game's attract demo. A clip is small pixel frames in
-- the casino palette; shown(w, h) turns them into blit rows for a w x h character tile,
-- two pixels across and three down per character, stretched or shrunk to fit.
local M={}
local LETTERS='abcdefghijklmnop'
local HEX='0123456789abcdef'
local index={}
for i=1,16 do index[LETTERS:sub(i,i)]=i end
-- Text of a clip file -> {w, h, step, frames = {{row of colour numbers 1..16}...}}.
function M.parse(text)
 local lines={}
 for line in text:gmatch('[^\n]+') do lines[#lines+1]=line end
 local w,h,step=(lines[1] or ''):match('^clip (%d+) (%d+) ([%d%.]+)')
 if not w then return nil end
 local clip={w=tonumber(w),h=tonumber(h),step=tonumber(step),frames={}}
 local frame,before
 for i=2,#lines do
  local line=lines[i]
  if line=='-' then
   before=frame; frame={}; clip.frames[#clip.frames+1]=frame
  elseif frame then
   local y=#frame+1
   if line=='=' then frame[y]=before[y]
   elseif line=='^' then frame[y]=frame[y-1]
   else
    -- A patch starts with the column it changes from; a whole row has none.
    local from,runs=line:match('^(%d+):(.*)$')
    local row
    if from then
     row={}
     for x,c in ipairs(before[y]) do row[x]=c end
    else row={}; runs=line end
    local x=tonumber(from) or 1
    for letter,n in runs:gmatch('(%a)(%d*)') do
     local c=index[letter]
     for _=1,tonumber(n) or 1 do row[x]=c; x=x+1 end
    end
    frame[y]=row
   end
  end
 end
 return clip
end
-- The clip for game name in install folder dir, or nil.
function M.load(dir,name)
 local path='/'..fs.combine(dir or '','attract/clips/'..name..'.txt')
 if not fs.exists(path) then return nil end
 local f=fs.open(path,'r'); local text=f.readAll(); f.close()
 return M.parse(text)
end
-- One character from six pixels (left to right, top to bottom): text, fg, bg as blit chars.
local function cell(p)
 local count,first,second={},nil,nil
 for i=1,6 do count[p[i]]=(count[p[i]] or 0)+1 end
 for c,n in pairs(count) do
  if not first or n>count[first] or (n==count[first] and c<first) then second=first; first=c
  elseif not second or n>count[second] or (n==count[second] and c<second) then second=c end
 end
 if not second then return ' ',HEX:sub(first,first),HEX:sub(first,first) end
 -- The bottom-right pixel is always the background colour.
 local bg=p[6]==second and second or first
 local fg=bg==first and second or first
 local bits=0
 for i=1,5 do if p[i]==fg then bits=bits+2^(i-1) end end
 return string.char(128+bits),HEX:sub(fg,fg),HEX:sub(bg,bg)
end
-- Frame i of the clip for a w x h tile: {{text, fg, bg} per row}. Each frame is made the
-- first time it is shown at that size and kept, so no single draw takes long.
function M.frame(clip,w,h,i)
 clip.sizes=clip.sizes or {}
 local key=w..'x'..h
 local made=clip.sizes[key]
 if not made then made={}; clip.sizes[key]=made end
 i=(i-1)%#clip.frames+1
 if made[i] then return made[i] end
 local frame=clip.frames[i]
 local pw,ph=w*2,h*3
 -- Keep the clip's shape and fill the tile, trimming its edges.
 local scale=math.max(pw/clip.w,ph/clip.h)
 local ox,oy=(pw-clip.w*scale)/2,(ph-clip.h*scale)/2
 local rows={}
 for cy=1,h do
  local text,fg,bg={},{},{}
  for cx=1,w do
   local p={}
   for k=1,6 do
    local px=(cx-1)*2+(k-1)%2; local py=(cy-1)*3+math.floor((k-1)/2)
    local sx=math.floor((px+.5-ox)/scale)+1; local sy=math.floor((py+.5-oy)/scale)+1
    local row=sy>=1 and frame[sy]
    p[k]=row and sx>=1 and row[sx] or 16
   end
   text[cx],fg[cx],bg[cx]=cell(p)
  end
  rows[cy]={table.concat(text),table.concat(fg),table.concat(bg)}
 end
 made[i]=rows
 return rows
end
return M
