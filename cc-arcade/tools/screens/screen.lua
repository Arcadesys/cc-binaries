-- A pretend advanced monitor for screenshots: records every character with its text and
-- background colour, plus the palette. Pine3D's hidden window draws straight onto it.
-- Used by tools/screens/shoot.lua; tools/screens/png.py turns a dump into a PNG.
local M={}
local HEX='0123456789abcdef'
local function code(c) local i=0; while c>1 do c=c/2; i=i+1 end return HEX:sub(i+1,i+1) end
function M.new(w,h)
 local s={w=w,h=h,x=1,y=1,fg='0',bg='f',text={},fgs={},bgs={},palette={}}
 -- CC:Tweaked's default palette, until a program changes it.
 local defaults={0xF0F0F0,0xF2B233,0xE57FD8,0x99B2F2,0xDEDE6C,0x7FCC19,0xF2B2CC,0x4C4C4C,0x999999,0x4C99B2,0xB266E5,0x3366CC,0x7F664C,0x57A64E,0xCC4C4C,0x111111}
 for i,v in ipairs(defaults) do s.palette[HEX:sub(i,i)]=v end
 for y=1,h do s.text[y]={}; s.fgs[y]={}; s.bgs[y]={}; for x=1,w do s.text[y][x]=' '; s.fgs[y][x]='0'; s.bgs[y][x]='f' end end
 local t={}
 function t.getSize() return s.w,s.h end
 function t.isColor() return true end; t.isColour=t.isColor
 function t.setPaletteColor(c,hex,g,b)
  if g then hex=math.floor(hex*255)*65536+math.floor(g*255)*256+math.floor(b*255) end
  s.palette[code(c)]=hex
 end
 t.setPaletteColour=t.setPaletteColor
 function t.getPaletteColor(c)
  local hex=s.palette[code(c)] or 0
  return math.floor(hex/65536)/255,math.floor(hex/256)%256/255,hex%256/255
 end
 t.getPaletteColour=t.getPaletteColor
 function t.setCursorPos(x,y) s.x,s.y=math.floor(x),math.floor(y) end
 function t.getCursorPos() return s.x,s.y end
 function t.setTextColor(c) s.fg=code(c) end; t.setTextColour=t.setTextColor
 function t.setBackgroundColor(c) s.bg=code(c) end; t.setBackgroundColour=t.setBackgroundColor
 function t.getTextColor() return 2^tonumber(s.fg,16) end; t.getTextColour=t.getTextColor
 function t.getBackgroundColor() return 2^tonumber(s.bg,16) end; t.getBackgroundColour=t.getBackgroundColor
 function t.setCursorBlink() end
 function t.getCursorBlink() return false end
 function t.blit(text,fg,bg)
  for i=1,#text do
   local x=s.x+i-1
   if s.y>=1 and s.y<=s.h and x>=1 and x<=s.w then
    s.text[s.y][x]=text:sub(i,i); s.fgs[s.y][x]=fg:sub(i,i); s.bgs[s.y][x]=bg:sub(i,i)
   end
  end
  s.x=s.x+#text
 end
 function t.write(text) text=tostring(text); t.blit(text,s.fg:rep(#text),s.bg:rep(#text)) end
 function t.clearLine() local x=s.x; s.x=1; t.write(string.rep(' ',s.w)); s.x=x end
 function t.clear() local x,y=s.x,s.y; for row=1,s.h do s.y=row; t.clearLine() end s.x,s.y=x,y end
 function t.scroll() end
 function t.setTextScale() end
 function t.redraw() end
 function t.setVisible() end
 -- Read back one cell, for tests.
 function t.char(x,y) return s.text[y][x] end
 function t.bg(x,y) return s.bgs[y][x] end
 function t.fgAt(x,y) return s.fgs[y][x] end
 function t.getLine(y) return table.concat(s.text[y]) end
 -- A JSON dump of the screen for png.py.
 function t.dump()
  local rows={}
  for y=1,s.h do
   local text={}
   for x=1,s.w do text[x]=string.format('%d',s.text[y][x]:byte()) end
   rows[y]=('{"t":[%s],"f":"%s","b":"%s"}'):format(table.concat(text,','),table.concat(s.fgs[y]),table.concat(s.bgs[y]))
  end
  local pal={}
  for i=1,16 do local k=HEX:sub(i,i); pal[i]=('"%s":%d'):format(k,s.palette[k] or 0) end
  return ('{"w":%d,"h":%d,"palette":{%s},"rows":[%s]}'):format(s.w,s.h,table.concat(pal,','),table.concat(rows,','))
 end
 return t
end
-- window.create stand-in: a window writes straight through to its parent at an offset.
function M.window(parent,x,y,w,h)
 local win={}; local ox,oy,ww,wh=x-1,y-1,w,h
 for k,v in pairs(parent) do win[k]=v end
 function win.getSize() return ww,wh end
 function win.setCursorPos(cx,cy) parent.setCursorPos(cx+ox,cy+oy) end
 function win.getCursorPos() local cx,cy=parent.getCursorPos(); return cx-ox,cy-oy end
 function win.getLine(cy) return parent.getLine(cy+oy):sub(ox+1,ox+ww) end
 function win.reposition(nx,ny,nw,nh) ox,oy=nx-1,ny-1; if nw then ww,wh=nw,nh end end
 return win
end
return M
