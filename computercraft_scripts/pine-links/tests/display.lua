-- Real Pine3D drawing and responsive control layout at supported widths.
local render=require('lib.render')
local App=require('lib.app')
local original=term.current()
for _,size in ipairs({{39,19},{51,19}}) do
  local target=window.create(original,1,1,size[1],size[2],true)
  term.redirect(target)
  local r=render.new(target)
  local app=App.new({})
  app:action('start')
  for _,camera in ipairs({'tee','overview','map'}) do
    app.camera=camera; r:draw(app:view())
    local actions={}
    for _,b in ipairs(r.buttons) do
      assert(b.x>=1 and b.y>=1 and b.x+b.w-1<=size[1] and b.y+b.h-1<=size[2],'target out of bounds')
      assert(b.w>=5 and b.h>=2,'target too small')
      if b.zone then assert(b.w==size[1] and b.h>=4,'the course is a big target') end
      actions[b.id]=true
    end
    for _,id in ipairs({'swing','aim','power','club_prev','club_name','club_next','aim_cup','view','pause'}) do assert(actions[id],'missing control '..id) end
  end
  r:close(); term.redirect(original)
  print('PASS display '..size[1]..'x'..size[2]..': three Pine3D cameras, all targets within bounds')
end
-- No flicker: nothing reaches the monitor while a frame is being drawn, only the finished
-- frame in one pass.
do
  local original,create=term.current(),window.create
  local early,shown,hidden=0,0,nil
  local monitor={}
  for k,v in pairs(original) do monitor[k]=v end
  for _,k in ipairs({"write","blit","clear","clearLine"}) do
    monitor[k]=function(...) early=early+1; return original[k](...) end
  end
  window.create=function(parent,x,y,w,h,visible)
    if parent~=monitor then
      local inner=create(parent,x,y,w,h,visible)
      if hidden and inner.setVisible==hidden.setVisible then inner.setVisible=function() end end
      return inner
    end
    assert(visible==false and not hidden,"one hidden buffer per screen")
    hidden={}
    for k,v in pairs(create(original,x,y,w,h,false)) do hidden[k]=v end
    hidden.setVisible=function(on) if on then shown=shown+1 end end
    return hidden
  end
  term.redirect(monitor)
  local ok,err=pcall(function()
    local r=require("lib.render").new(monitor)
    local app=require("lib.app").new({seed=1})
    early=0
    for n=1,3 do r:draw(app:view()); assert(early==0,"the monitor was drawn on before the frame was ready"); assert(shown==n,"each frame is shown once") end
    r:close()
  end)
  window.create=create; term.redirect(original); assert(ok,err)
end
return true
