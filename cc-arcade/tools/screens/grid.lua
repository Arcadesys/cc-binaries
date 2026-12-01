-- Pine Arcade's game grid on pretend screens: saves a few pages and frames at each size.
-- Run from cc-arcade: lua5.4 tools/screens/grid.lua OUTDIR [W H ...]
-- Then: python3 tools/screens/png.py OUTDIR
local out=arg[1] or 'screens'
local screen=dofile('tools/screens/screen.lua')
local sim=dofile('tools/screens/sim.lua')
local sizes={}
for i=2,#arg,2 do sizes[#sizes+1]={tonumber(arg[i]),tonumber(arg[i+1])} end
if #sizes==0 then sizes={{51,19},{82,40},{39,13}} end
local app=nil
for _,size in ipairs(sizes) do
 local W,H=size[1],size[2]
 local monitor=screen.new(W,H)
 local env=sim.computer(monitor)
 env.require('casino.palette').apply(monitor)
 local grid=env.require('pinearcade.grid')
 local clips=env.require('pinearcade.clips')
 local games=env.require('attract.app').games
 local items={}
 for _,name in ipairs(sim.GAMES) do
  local g=games[name]
  items[#items+1]={name=name,title=g.title,description=g.description,clip=clips.load('',name)}
 end
 items[#items+1]={name='boot',title='Startup'}
 local L=grid.layout(W,H)
 local pages=math.ceil(#items/L.perPage)
 for page=1,math.min(pages,2) do
  for _,frame in ipairs({1,12}) do
   grid.draw(monitor,L,{items=items,page=page,pages=pages,frame=frame,focus=page==1 and frame==12 and 1 or nil})
   local path=('%s/grid-%dx%d-p%d-f%d.json'):format(out,W,H,page,frame)
   local f=assert(io.open(path,'w')); f:write(monitor.dump()); f:close(); print('wrote '..path)
  end
 end
 grid.draw(monitor,L,{items=items,page=pages,pages=pages,frame=5})
 local path=('%s/grid-%dx%d-last.json'):format(out,W,H)
 local f=assert(io.open(path,'w')); f:write(monitor.dump()); f:close(); print('wrote '..path)
end
