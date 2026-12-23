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
    local app=require("lib.app").new({solo=true,seed=1,sound={play=function() end,tick=function() end},now=function() return 0 end});app:command("start")
    early=0
    for n=1,3 do r:draw(app:view()); assert(early==0,"the monitor was drawn on before the frame was ready"); assert(shown==n,"each frame is shown once") end
    r:close()
  end)
  window.create=create; term.redirect(original); assert(ok,err)
end
return true
