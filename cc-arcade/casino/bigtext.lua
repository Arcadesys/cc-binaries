-- Big screen text: a 3 x 5 pixel font drawn with teletext block characters, so each
-- letter is about one and a half times the height of normal text. Two rows tall.
-- Used for touch button labels on large monitors (casino/buttons.lua).
local M={}
M.glyphs={
 A={'.#.','#.#','###','#.#','#.#'},B={'##.','#.#','##.','#.#','##.'},C={'.##','#..','#..','#..','.##'},
 D={'##.','#.#','#.#','#.#','##.'},E={'###','#..','##.','#..','###'},F={'###','#..','##.','#..','#..'},
 G={'.##','#..','#.#','#.#','.##'},H={'#.#','#.#','###','#.#','#.#'},I={'###','.#.','.#.','.#.','###'},
 J={'..#','..#','..#','#.#','.#.'},K={'#.#','#.#','##.','#.#','#.#'},L={'#..','#..','#..','#..','###'},
 M={'#.#','###','###','#.#','#.#'},N={'##.','#.#','#.#','#.#','#.#'},O={'.#.','#.#','#.#','#.#','.#.'},
 P={'##.','#.#','##.','#..','#..'},Q={'.#.','#.#','#.#','#.#','.##'},R={'##.','#.#','##.','#.#','#.#'},
 S={'.##','#..','.#.','..#','##.'},T={'###','.#.','.#.','.#.','.#.'},U={'#.#','#.#','#.#','#.#','###'},
 V={'#.#','#.#','#.#','#.#','.#.'},W={'#.#','#.#','###','###','#.#'},X={'#.#','#.#','.#.','#.#','#.#'},
 Y={'#.#','#.#','.#.','.#.','.#.'},Z={'###','..#','.#.','#..','###'},
 ['0']={'###','#.#','#.#','#.#','###'},['1']={'.#.','##.','.#.','.#.','###'},['2']={'##.','..#','.#.','#..','###'},
 ['3']={'##.','..#','.#.','..#','##.'},['4']={'#.#','#.#','###','..#','..#'},['5']={'###','#..','##.','..#','##.'},
 ['6']={'.##','#..','###','#.#','###'},['7']={'###','..#','.#.','.#.','.#.'},['8']={'###','#.#','###','#.#','###'},
 ['9']={'###','#.#','###','..#','##.'},[' ']={'...','...','...','...','...'},
 ['<']={'..#','.#.','#..','.#.','..#'},['>']={'#..','.#.','..#','.#.','#..'},['+']={'...','.#.','###','.#.','...'},
 ['-']={'...','...','###','...','...'},['#']={'#.#','###','#.#','###','#.#'},['/']={'..#','..#','.#.','#..','#..'},[':']={'...','.#.','...','.#.','...'},['.']={'...','...','...','...','.#.'},['?']={'###','..#','.#.','...','.#.'},
}
-- Width in screen columns, or nil if a character has no big glyph.
function M.width(text)
 for ch in text:gmatch('.') do if not M.glyphs[ch] then return nil end end
 return math.ceil((#text*4-1)/2)
end
local HEX='0123456789abcdef'
local function code(c) local i=0; while c>1 do c=c/2; i=i+1 end return HEX:sub(i+1,i+1) end
-- Draw text with its top-left corner at (x, y); takes two rows.
function M.draw(t,x,y,text,fg,bg)
 local F,B=code(fg),code(bg)
 local cols=M.width(text); if not cols then return false end
 local function on(px,py)
  local i=math.floor(px/4)+1; local gx=px%4
  if gx==3 or py>=5 then return false end
  local g=M.glyphs[text:sub(i,i)]
  return g~=nil and g[py+1]:sub(gx+1,gx+1)=='#'
 end
 for r=0,1 do
  local chars,fgs,bgs={},{},{}
  for c=0,cols-1 do
   local bits=0
   for k=0,5 do if on(c*2+k%2,r*3+math.floor(k/2)) then bits=bits+2^k end end
   bits=math.floor(bits)
   -- Teletext characters can only light five of the six blocks; a full sixth block
   -- is drawn by swapping the colours and lighting the others.
   if bits>=32 then chars[#chars+1]=string.char(128+(63-bits)); fgs[#fgs+1]=B; bgs[#bgs+1]=F
   else chars[#chars+1]=string.char(128+bits); fgs[#fgs+1]=F; bgs[#bgs+1]=B end
  end
  t.setCursorPos(x,y+r); t.blit(table.concat(chars),table.concat(fgs),table.concat(bgs))
 end
 return true
end
-- Giant letters for one number or a short word on a wide screen: each font pixel is a
-- block of 2 x 2 character cells, so a letter is 6 wide and 10 tall.
function M.giantWidth(text)
 for ch in text:gmatch('.') do if not M.glyphs[ch] then return nil end end
 return #text*8-2
end
function M.giant(t,x,y,text,fg)
 for ch in text:gmatch('.') do
  for row,bits in ipairs(M.glyphs[ch]) do
   for col=1,#bits do
    if bits:sub(col,col)=='#' then
     for dy=0,1 do t.setCursorPos(x+(col-1)*2,y+(row-1)*2+dy); t.setBackgroundColor(fg); t.write('  ') end
    end
   end
  end
  x=x+8
 end
end
return M
