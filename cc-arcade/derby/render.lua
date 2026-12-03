-- The race wall: Pine3D four-car race with a broadcast camera director, a title bar
-- with the race status, and a leaderboard in big letters along the bottom.
-- Built for a fixed monitor wall; it also works down to 39 x 19.
local pine=require('derby.vendor.Pine3D')
local scene=require('derby.scene')
local sim=require('derby.sim')
local director=require('derby.director')
local bigtext=require('casino.bigtext')
local M={}
M.minW,M.minH=39,19
M.podiumAfter=6 -- seconds of finish-line pictures before the podium
M.shotNames={grid='STARTING GRID',heli='HELICOPTER',overhead='WHOLE TRACK',chase='CHASE CAM',battle='BATTLE CAM',incar='IN CAR',headon='HEAD ON',trackside='TRACKSIDE',finish='FINISH LINE'}
M.ordinal={'1ST','2ND','3RD','4TH'}
local function line(t,y,text,fg,bg)
 local w,h=t.getSize(); if y>h or y<1 then return end
 t.setCursorPos(1,y); t.setBackgroundColor(bg or colors.black); t.setTextColor(fg or colors.white)
 t.write((text..string.rep(' ',w)):sub(1,w))
end
M.line=line
local function put(t,x,y,text,fg,bg)
 t.setCursorPos(x,y); t.setTextColor(fg); t.setBackgroundColor(bg); t.write(text)
end
local function clean(text) return (tostring(text):upper():gsub('.',function(ch) return bigtext.glyphs[ch] and ch or ' ' end)) end
-- Big letters if they fit in width, else plain text. Returns rows used.
local function say(t,x,y,text,fg,bg,width,big)
 text=clean(text)
 local bw=big and bigtext.width(text)
 if bw and bw<=width then bigtext.draw(t,x,y,text,fg,bg); return 2 end
 put(t,x,y,text:sub(1,width),fg,bg); return 1
end
-- Giant letters for the betting countdown on a big wall: each pixel of the big-screen
-- font is a block of 2 x 2 character cells, so a letter is 6 wide and 10 tall.
function M.giantWidth(text)
 for ch in text:gmatch('.') do if not bigtext.glyphs[ch] then return nil end end
 return #text*8-2
end
function M.giant(t,x,y,text,fg)
 local px=x
 for ch in text:gmatch('.') do
  for row,bits in ipairs(bigtext.glyphs[ch]) do
   for col=1,#bits do
    if bits:sub(col,col)=='#' then
     for dy=0,1 do t.setCursorPos(px+(col-1)*2,y+(row-1)*2+dy); t.setBackgroundColor(fg); t.write('  ') end
    end
   end
  end
  px=px+8
 end
end
-- Nose up or down a little on the hill, picked from the road's slope.
M.pitches={-.07,0,.07}
local function pitchIndex(slope) return slope>.025 and 3 or slope<-.025 and 1 or 2 end
-- Screen rows: title, the 3D view, then the leaderboard (big letters on a big wall).
function M.layout(w,h)
 local big=h>=40 and w>=100
 local board=big and 4*3+1 or 4
 return {big=big,board=board,viewTop=2,viewH=math.max(4,h-1-board),boardTop=h-board+1}
end
M.carColors={colors.red,colors.lightBlue,colors.lime,colors.yellow}
M.carText={colors.white,colors.black,colors.black,colors.black}
-- Text for the leaderboard rows: places during a race, odds while betting. Cars go by
-- number, never '#n': a big '#' reads like an H.
function M.rows(v)
 local positions=v.positions or {0,0,0,0}
 local out={}
 if v.phase=='OPEN' or v.phase=='LOCKED' or not v.phase then
  for i,car in ipairs(sim.cars) do
   local pay=v.payouts and v.payouts[i] and v.payouts[i]['5']
   out[i]={car=i,left=tostring(i),text=car.name..'  '..car.style,right=pay and ('5 PAYS '..pay) or ''}
  end
  return out
 end
 local ranks=director.ranks(positions)
 local finished={}; for k,i in ipairs(v.order or {}) do finished[i]=k end
 if #(v.order or {})>0 then
  -- Finishers first, in finishing order.
  table.sort(ranks,function(a,b)
   local fa,fb=finished[a],finished[b]
   if fa and fb then return fa<fb elseif fa or fb then return fa~=nil end
   return positions[a]>positions[b]
  end)
 end
 local lead=positions[ranks[1]] or 0
 for k,i in ipairs(ranks) do
  local gap=(lead-(positions[i] or 0))*sim.distance
  local lap=math.min(scene.laps,math.floor((positions[i] or 0)*scene.laps)+1)
  local right
  if finished[i] then right=finished[i]==1 and 'WINNER' or 'FINISHED'
  elseif k==1 then right='LAP '..lap..'/'..scene.laps
  else right=('-%.1f'):format(gap/10) end
  out[k]={car=i,left=M.ordinal[k],text=i..' '..sim.cars[i].name,right=right}
 end
 return out
end
-- The TV caption in the top corner of the picture: LIVE, the camera, and the car it's
-- on (number and name on the car's colour). Big letters on a big wall.
function M.caption(t,L,w,shot,onCars)
 local y=L.viewTop+1
 local x=2
 local function chip(text,fg,bg)
  text=' '..clean(text)..' '
  local bw=L.big and bigtext.width(text)
  if bw and x+bw<=w then
   for dy=0,1 do put(t,x,y+dy,string.rep(' ',bw),fg,bg) end
   bigtext.draw(t,x,y,text,fg,bg); x=x+bw+1
  elseif x+#text<=w then put(t,x,y,text,fg,bg); x=x+#text+1 end
 end
 chip('LIVE',colors.white,colors.red)
 chip(M.shotNames[shot] or shot,colors.black,colors.white)
 for _,i in ipairs(onCars or {}) do
  chip(i..' '..sim.cars[i].name,M.carText[i],M.carColors[i])
 end
end
function M.new(t)
 assert(t.isColor(),'The race needs an advanced colour computer or monitor')
 scene.applyPalette(t)
 local old=term.redirect(t)
 local w,h=t.getSize()
 local L=M.layout(w,h)
 local f=pine.newFrame(1,L.viewTop,w,L.viewH); f:setBackgroundColor(colors.blue); f:setFoV(60)
 -- The world in layers, drawn back to front (see scene.world).
 local W=scene.world()
 local sky=f:newObject(W.sky,0,0,0)
 local layers={{sky},{f:newObject(W.far,0,0,0)},{},{}}
 for _,p in ipairs(W.ground) do table.insert(layers[2],f:newObject(p.model,p.x,p.y,p.z)) end
 for _,p in ipairs(W.road) do table.insert(layers[3],f:newObject(p.model,p.x,p.y,p.z)) end
 local fixed={}
 for _,p in ipairs(W.solid) do fixed[#fixed+1]=f:newObject(p.model,p.x,p.y,p.z) end
 -- Each car: two wheel frames by three nose angles.
 local frames,cars={},{}
 for i=1,sim.count do
  frames[i]={}
  for k=1,2 do frames[i][k]={}; for n,pitch in ipairs(M.pitches) do frames[i][k][n]=scene.car(i,(k-1)*math.pi/2,pitch) end end
  cars[i]=f:newObject(frames[i][1][2],0,0,0)
 end
 term.redirect(old)
 local direct=director.new()
 local resultAt -- when this wall first saw the result (seconds)
 local shown -- smoothed positions and lanes
 local api={frame=f}
 local function look(c)
  local e,g=c.eye,c.target
  local dx,dz=g[1]-e[1],g[3]-e[3]
  f:setFoV(c.fov or 60)
  f:setCamera({x=e[1],y=e[2],z=e[3],rotX=-90,rotY=math.deg(math.atan2(dz,dx)),rotZ=math.deg(math.atan2(g[2]-e[2],math.sqrt(dx*dx+dz*dz)))})
 end
 -- v: snapshot. now: seconds (for the director). exhibition: no money on this race.
 function api:draw(v,now,exhibition)
  local previous=term.redirect(t)
  local ww,hh=t.getSize()
  if ww~=w or hh~=h then w,h=ww,hh; L=M.layout(w,h); f:setSize(1,L.viewTop,w,L.viewH) end
  if w<M.minW or h<M.minH then
   t.setBackgroundColor(colors.black); t.clear(); line(t,2,'RACE: display needs 39 x 19'); line(t,4,'Resize or use a larger monitor.'); term.redirect(previous); return
  end
  -- After the finish: a few seconds of the cars crossing the line, then the podium
  -- with who bet on whom (from the house) until the next race opens.
  if v.phase=='RESULT' then resultAt=resultAt or (now or 0) else resultAt=nil end
  if v.phase=='RESULT' and v.podium and v.podium.id==v.id and (now or 0)-resultAt>=M.podiumAfter then
   line(t,1,(' PINE GRAND PRIX | '..tostring(v.id):upper()..' | RESULT'):sub(1,math.max(0,w-6)),colors.yellow,colors.blue)
   require('derby.podium').draw(t,v.podium,2)
   term.redirect(previous); return 'podium'
  end
  -- Ease toward the host's numbers so cars glide between its 10-a-second updates.
  local target={positions={},lanes={}}
  -- Finished cars roll on past the line, spaced by finishing place, instead of stopping
  -- in a heap on it.
  local placed={}; for k,i in ipairs(v.order or {}) do placed[i]=k end
  for i=1,sim.count do
   target.positions[i]=placed[i] and 1+(sim.count+1-placed[i])*.006 or (v.positions or {})[i] or 0
   target.lanes[i]=(v.lanes or {})[i] or i-1
  end
  if not shown or target.positions[1]<shown.positions[1]-.2 then
   shown={positions={table.unpack(target.positions)},lanes={table.unpack(target.lanes)},at={},yaw={}}
  end
  for i=1,sim.count do
   local ease=placed[i] and .08 or .45
   shown.positions[i]=shown.positions[i]+(target.positions[i]-shown.positions[i])*ease
   shown.lanes[i]=shown.lanes[i]+(target.lanes[i]-shown.lanes[i])*.3
  end
  local view={phase=v.phase,positions=shown.positions,lanes=shown.lanes,order=v.order}
  local shot,camera,onCars=direct:update(view,now or 0)
  look(camera)
  sky:setPos(camera.eye[1],camera.eye[2],camera.eye[3])
  local objects={}
  for n,o in ipairs(fixed) do objects[n]=o end
  local running=v.phase=='RUNNING'
  for i,o in ipairs(cars) do
   local x,z,a,y,slope=scene.carPose(shown.positions[i],shown.lanes[i])
   -- Face where the car is really going, turning smoothly (see scene.steer).
   local last=shown.at[i] or {}
   shown.yaw[i]=scene.steer(shown.yaw[i],last[1],last[2],x,z,a)
   shown.at[i]={x,z}
   o:setModel(frames[i][running and math.floor((v.tick or 0)+i)%2+1 or 1][pitchIndex(slope or 0)])
   o:setPos(x,y or 0,z); o:setRot(0,shown.yaw[i],0)
   objects[#objects+1]=o
  end
  -- Sky, then grass, then road, then everything that stands up: each layer is drawn
  -- over the last (drawObjects starts a fresh depth buffer).
  f:drawObjects(layers[1]); f:drawObjects(layers[2]); f:drawObjects(layers[3]); f:drawObjects(objects)
  f:drawBuffer()
  -- Title bar: race and status on the left, the countdown on the right.
  local status=v.paused and 'PAUSED' or v.phase=='OPEN' and 'BETTING OPEN' or v.phase=='LOCKED' and 'BETS CLOSED' or v.phase=='RUNNING' and 'RACING'
   or v.phase=='RESULT' and 'RESULT' or v.phase=='CANCELLED' and 'CANCELLED: BETS REFUNDED' or (v.phase or 'CONNECTING')
  local title=' PINE GRAND PRIX'..(exhibition and ' (PRACTICE)' or (v.id and ' | '..tostring(v.id):upper() or ''))..' | '..status
  local clockText=''
  if (v.seconds or 0)>0 and not v.waiting then
   local n=v.seconds; clockText=(n<60 and n..'s' or ('%d:%02d'):format(math.floor(n/60),n%60))..' '
  end
  -- Leave room for the clock (and the exit X in the corner) so they never overlap.
  line(t,1,title:sub(1,math.max(0,w-#clockText-6)),colors.yellow,colors.blue)
  if clockText~='' then put(t,w-#clockText-5,1,clockText,colors.white,colors.blue) end
  -- Shot name in the corner of the picture, like a TV caption.
  M.caption(t,L,w,shot,onCars)
  -- Betting banner: the countdown in big letters so the whole room can see it.
  if v.phase=='OPEN' or v.phase=='LOCKED' then
   local n=v.seconds or 0
   local time=n<60 and (n..'S') or ('%d:%02d'):format(math.floor(n/60),n%60)
   local text=v.waiting and 'PLACE YOUR BETS' or v.phase=='LOCKED' and ('STARTING IN '..time) or ('BETS CLOSE IN '..time)
   local note=v.waiting and 'THE CLOCK STARTS WITH THE FIRST BET' or
    (v.phase=='OPEN' and v.places) and '2ND AND 3RD GET SOME BACK' or nil
   local y=L.viewTop+3
   local gw=M.giantWidth(clean(text))
   local rows=2
   if L.big and gw and gw<=w-2 then
    -- A big wall: letters ten rows tall, readable from across the room.
    rows=12
    for dy=0,rows-1 do line(t,y+dy,'',colors.black,colors.yellow) end
    M.giant(t,math.floor((w-gw)/2)+1,y+1,clean(text),colors.black)
   else
    line(t,y,'',colors.black,colors.yellow); line(t,y+1,'',colors.black,colors.yellow)
    local bw=bigtext.width(clean(text))
    if bw and bw<=w-2 then bigtext.draw(t,math.floor((w-bw)/2)+1,y,clean(text),colors.black,colors.yellow)
    else put(t,math.max(1,math.floor((w-#text)/2)+1),y,text,colors.black,colors.yellow) end
   end
   if note then
    local ny=y+rows
    local bw=L.big and bigtext.width(clean(note))
    line(t,ny,'',colors.white,colors.black)
    if bw and bw<=w-2 then line(t,ny+1,'',colors.white,colors.black); bigtext.draw(t,math.floor((w-bw)/2)+1,ny,clean(note),colors.white,colors.black)
    else put(t,math.max(1,math.floor((w-#note)/2)+1),ny,note:sub(1,w),colors.white,colors.black) end
   end
  end
  -- Winner banner.
  if v.phase=='RESULT' and v.order and v.order[1] then
   local win=v.order[1]
   local text='WINNER: '..sim.cars[win].name
   local y=L.viewTop+3 -- near the top, so the cars stay in view
   line(t,y,'',M.carText[win],M.carColors[win]); line(t,y+1,'',M.carText[win],M.carColors[win])
   local bw=bigtext.width(clean(text))
   if bw and bw<=w-2 then bigtext.draw(t,math.floor((w-bw)/2)+1,y,clean(text),M.carText[win],M.carColors[win])
   else put(t,math.max(1,math.floor((w-#text)/2)+1),y,text,M.carText[win],M.carColors[win]) end
  end
  -- Leaderboard.
  for y=L.boardTop,h do line(t,y,'',colors.white,colors.black) end
  local rowH=L.big and 3 or 1
  for k,r in ipairs(M.rows(v)) do
   local y=L.boardTop+(k-1)*rowH+(L.big and 1 or 0)
   local tag=L.big and 10 or 5
   for dy=0,(L.big and 1 or 0) do put(t,1,y+dy,string.rep(' ',tag),M.carText[r.car],M.carColors[r.car]) end
   say(t,2,y,r.left,M.carText[r.car],M.carColors[r.car],tag-1,L.big)
   local rw=#clean(r.right)*(L.big and 2 or 1)+1
   say(t,tag+2,y,r.text,colors.white,colors.black,w-tag-rw-3,L.big)
   say(t,w-rw,y,r.right,colors.yellow,colors.black,rw,L.big)
  end
  term.redirect(previous)
  return shot
 end
 return api
end
return M
