-- Double-size letters for buttons and headings, for players who can't read small text.
-- A 5-pixel-tall font drawn with ComputerCraft's 2 x 3 block characters: two screen rows
-- at scale 1. M, N and W are wider than the rest so they can't be mistaken for H.
-- The same file is in pine-lanes and pine-links; keep the two copies identical.
local M={}
-- Each glyph is its width in pixels, then five rows as base-32 digits (left pixel = high bit).
local G={A='325755',B='365656',C='374447',D='365556',E='374647',F='374644',G='374557',H='355755',I='111111',
 J='311157',K='355655',L='344447',M='5hrlhh',N='49db99',O='375557',P='375744',Q='4699b7',R='375655',S='374717',
 T='372222',U='355557',V='355552',W='5hhlla',X='355255',Y='355222',Z='371247',
 ['0']='375557',['1']='326227',['2']='371747',['3']='371317',['4']='355711',['5']='374616',['6']='374757',
 ['7']='371222',['8']='375757',['9']='375717',[' ']='200000',['<']='312421',['>']='342124',['+']='302720',
 ['-']='300700',['%']='351245',['!']='111101',['?']='371202',[':']='101010',['.']='100001',[',']='200012',['/']='311244'}
local HEX='0123456789abcdef'
local function code(c) local i=0; while c>1 do c=c/2; i=i+1 end return HEX:sub(i+1,i+1) end
-- Width in screen columns at a scale, or nil if a character has no big glyph.
function M.width(text,scale)
  local px=-1
  for ch in text:gmatch('.') do
    if not G[ch] then return nil end
    px=px+tonumber(G[ch]:sub(1,1))+1
  end
  return math.ceil(math.max(0,px)*(scale or 1)/2)
end
-- The first of texts that fits w x h in big letters, and the largest scale it fits at (up
-- to cap). Letters past scale 1 keep a column clear on each side.
function M.pick(texts,w,h,cap)
  if type(texts)~='table' then texts={texts} end
  for _,text in ipairs(texts) do
    for scale=math.min(cap or 9,math.floor(h*3/5)),1,-1 do
      local need=M.width(text,scale)
      if need and need<=w-(scale>1 and 2 or 0) then return text,scale end
    end
  end
end
-- Fill a w x h box and write one text in it: the first of texts that fits in big letters,
-- else the first in normal letters. Options: left (align left), cap (largest scale), edge (a dark line along
-- the bottom, so stacked buttons read as separate; needs dark text), dark(col) (true for
-- columns to draw with the colours swapped; a slider's filled part).
function M.box(t,x,y,w,h,texts,fg,bg,o)
  o=o or {}
  local on={}; for r=0,h*3-1 do on[r]={} end
  local text,scale=M.pick(texts,o.left and w-1 or w,h,o.cap)
  if text then
    local wide=M.width(text,scale)*2
    local px=o.left and 2 or math.floor((w*2-wide)/2)
    local top=math.max(0,math.floor((h*3-1-5*scale)/2))
    for ch in text:gmatch('.') do
      local g=G[ch]; local gw=tonumber(g:sub(1,1))
      for r=0,4 do
        local bits=tonumber(g:sub(r+2,r+2),32)
        for c=0,gw-1 do
          if math.floor(bits/2^(gw-1-c))%2==1 then
            for a=0,scale-1 do for b=0,scale-1 do on[top+r*scale+a][px+c*scale+b]=true end end
          end
        end
      end
      px=px+(gw+1)*scale
    end
  end
  if o.edge then for c=0,w*2-1 do on[h*3-1][c]=true end end
  local F,B=code(fg),code(bg)
  for r=0,h-1 do
    local chars,fs,bs={},{},{}
    for c=0,w-1 do
      local bits=0
      for k=0,5 do if on[r*3+math.floor(k/2)][c*2+k%2] then bits=bits+2^k end end
      local f,b=F,B
      if o.dark and o.dark(c) then f,b=B,F; if o.edge and r==h-1 then bits=bits%16 end end
      -- Block characters light five of the six pixels; the sixth is drawn by swapping colours.
      if bits>=32 then bits=63-bits; f,b=b,f end
      chars[c+1]=string.char(128+math.floor(bits)); fs[c+1]=f; bs[c+1]=b
    end
    t.setCursorPos(x,y+r); t.blit(table.concat(chars),table.concat(fs),table.concat(bs))
  end
  if not text then
    local plain=(type(texts)=='table' and texts[1] or texts or ''):sub(1,w)
    t.setCursorPos(x+(o.left and math.min(1,w-#plain) or math.floor((w-#plain)/2)),y+math.floor((h-1)/2))
    t.setTextColor(fg); t.setBackgroundColor(bg); t.write(plain)
  end
end
-- One letter size for each row of buttons: the largest every label in the row fits at.
-- Sets each button's cap.
function M.even(buttons)
  local row={}
  for _,b in ipairs(buttons) do
    if b.label~='' and not b.zone then
      local _,scale=M.pick(b.label,b.w,b.h)
      local k=b.y..','..b.h
      row[k]=math.min(row[k] or 9,scale or 1)
    end
  end
  for _,b in ipairs(buttons) do b.cap=row[b.y..','..b.h] end
end
-- A list of lines on black: big letters if they all fit, else normal. gold: the line number
-- to pick out as a heading.
function M.list(t,y,w,room,lines,gold)
  local large=room>=#lines*2
  for _,line in ipairs(lines) do large=large and M.pick(line,w-1,2)~=nil end
  for i,line in ipairs(lines) do
    local h=large and 2 or 1
    M.box(t,1,y+(i-1)*h,w,h,line,i==gold and colors.yellow or colors.white,colors.black,{left=true})
  end
end
-- Break text into lines of at most w normal letters, at spaces.
function M.wrap(text,w)
  local lines,line={},''
  for word in tostring(text):gmatch('%S+') do
    if #line>0 and #line+1+#word>w then lines[#lines+1]=line; line=word
    else line=#line>0 and line..' '..word or word end
  end
  if #line>0 then lines[#lines+1]=line end
  return lines
end
-- A message across the top of the picture: big if it fits, else normal letters on as many
-- lines as it needs. Returns how many rows it took.
function M.notice(t,y,w,text)
  if not text or text=='' then return 0 end
  text=tostring(text)
  if M.pick(text:upper(),w-1,2) then
    M.box(t,1,y,w,2,text:upper(),colors.yellow,colors.black,{left=true}); return 2
  end
  local lines=M.wrap(text,w-2)
  t.setTextColor(colors.yellow); t.setBackgroundColor(colors.black)
  for i,line in ipairs(lines) do t.setCursorPos(1,y+i-1); t.write(' '..line..(' '):rep(w-1-#line)) end
  return #lines
end
-- Sizes shared by a game's screens: button rows, and the two heading lines.
function M.metrics(h)
  local rowH=h<24 and 2 or h<36 and 3 or 5
  local headH=h<36 and 2 or 4
  return rowH,headH,headH*2+1
end
-- The two heading lines: what this is, then what matters now. The title leaves room for
-- the arcade's X in the corner.
function M.heading(t,w,h,title,status)
  local _,headH=M.metrics(h)
  M.box(t,1,1,w,headH,'',colors.black,colors.yellow)
  M.box(t,1,1,w-((w>=60 and h>=24) and 6 or 4),headH,title,colors.black,colors.yellow,{left=true})
  M.box(t,1,headH+1,w,headH,status,colors.white,colors.black,{left=true})
end
return M
