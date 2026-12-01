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
      assert(b.w>=8 and b.h>=2,'target too small')
      if b.zone then assert(b.w==size[1] and b.h>=4,'the course is a big target') end
      actions[b.id]=true
    end
    for _,id in ipairs({'swing','aim','power','club_prev','club_name','club_next','aim_cup','view','pause'}) do assert(actions[id],'missing control '..id) end
  end
  r:close(); term.redirect(original)
  print('PASS display '..size[1]..'x'..size[2]..': three Pine3D cameras, all targets within bounds')
end
return true
