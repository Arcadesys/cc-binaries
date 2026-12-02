-- Pine3D meshes for the roulette wheel. y is up; the camera sits on -x looking +x and
-- down, so the pocket nearest the camera is at angle pi and its number reads upright.
-- Angles are measured in the x-z plane: angle a is the point (cos a, sin a).
-- Pine3D's rotY turns a model by -rotY, so a pocket at wheel angle a shows at a-rotY.
local mesh=require('casino.mesh')
local font=require('casino.font')
local rules=require('pineroulette.rules')
local M={}
local tri,quad,box=mesh.tri,mesh.quad,mesh.box
local UP={0,1,0}
M.hub,M.inner,M.outer,M.track,M.rim=.75,1.55,2.55,2.95,3.25 -- radii
M.top=.3        -- height of the pocket floor
M.pointer=math.pi -- world angle of the pocket the ball ends in (nearest the camera)
local STEP=2*math.pi/16
-- Wheel angle of a slot's centre (slot 1 is 0, the first pocket of rules.wheel).
function M.angle(slot) return (slot-1)*STEP end
local function at(r,a,y) return {r*math.cos(a),y,r*math.sin(a)} end
local function ring(m,r1,r2,y,n,color,a0,a1)
 a0=a0 or 0; a1=a1 or 2*math.pi
 for i=0,n-1 do
  local p,q=a0+(a1-a0)*i/n,a0+(a1-a0)*(i+1)/n
  quad(m,at(r1,p,y),at(r2,p,y),at(r2,q,y),at(r1,q,y),color,UP)
 end
end
M.pocketColors={GREEN=colors.green,RED=colors.red,BLACK=colors.black}
-- The turning part: pockets with their numbers, frets between them, and the hub.
function M.wheel()
 local m={}
 for slot,n in ipairs(rules.wheel) do
  local a=M.angle(slot)
  ring(m,M.inner,M.outer,M.top,2,M.pocketColors[rules.colour(n)],a-STEP/2,a+STEP/2)
  -- Gold fret on the leading edge of each pocket.
  local e=a-STEP/2
  quad(m,at(M.inner,e-.012,M.top+.01),at(M.outer,e-.012,M.top+.01),at(M.outer,e+.03,M.top+.01),at(M.inner,e+.03,M.top+.01),colors.yellow,UP)
  -- The number, lying flat, upright when the pocket is nearest the camera.
  local text=tostring(n); local cell=.1
  local rc=(M.inner+M.outer)/2
  local right={math.sin(a),-math.cos(a)}; local up={-math.cos(a),-math.sin(a)}
  local cx,cz=rc*math.cos(a),rc*math.sin(a)
  local w=font.width(text)*cell
  font.draw(m,text,-w/2,2.5*cell,cell,colors.white,function(u,v)
   return {cx+u*right[1]+v*up[1],M.top+.02,cz+u*right[2]+v*up[2]} end,UP)
 end
 -- Hub: a chrome ring rising to a gold cap.
 ring(m,M.hub,M.inner,M.top,16,colors.lightGray)
 for i=0,7 do
  local p,q=i/8*2*math.pi,(i+1)/8*2*math.pi
  tri(m,at(M.hub,p,M.top),at(M.hub,q,M.top),{0,M.top+.55,0},i%2==0 and colors.yellow or colors.orange,nil)
 end
 return m
end
-- The bowl that stays still: the ball track, the rim, the table and the gold pointer.
function M.bowl()
 local m={}
 box(m,-4.2,-.3,-4.6,8.4,.3,9.2,colors.green)
 ring(m,M.outer,M.track,M.top-.02,24,colors.brown)
 ring(m,M.track,M.rim,M.top+.18,24,colors.brown)
 -- The rim wall facing in, so the ball looks like it runs inside a bowl.
 for i=0,23 do
  local p,q=i/24*2*math.pi,(i+1)/24*2*math.pi
  quad(m,at(M.track,p,M.top-.02),at(M.track,q,M.top-.02),at(M.track,q,M.top+.18),at(M.track,p,M.top+.18),colors.brown,nil)
 end
 -- Pointer: a gold wedge on the rim nearest the camera, aimed at the winning pocket.
 local a=M.pointer
 tri(m,at(M.rim+.55,a-.13,M.top+.2),at(M.rim+.55,a+.13,M.top+.2),at(M.track-.05,a,M.top+.2),colors.yellow,UP)
 return m
end
-- The ball: a small white double pyramid.
function M.ball()
 local m={}; local r=.24
 local pts={{r,0,0},{0,0,r},{-r,0,0},{0,0,-r}}
 for i=1,4 do
  local p,q=pts[i],pts[i%4+1]
  tri(m,p,q,{0,r,0},colors.white,nil); tri(m,p,q,{0,-r,0},colors.white,nil)
 end
 return m
end
return M
