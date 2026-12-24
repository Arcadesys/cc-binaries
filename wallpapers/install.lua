-- Pine Wallpapers installer
--   wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/wallpapers/install.lua
--
-- Downloads Pine Wallpapers into /wallpapers and makes the computer start it at boot.
-- Pine3D and the big font are shared with Storage Vault, so they come from storage-vault/.
-- Options:
--   disco          disco mode on every colour monitor
--   SCENE          start on one scene only (for example: city)
--   --no-startup   don't start it at boot
--   --base URL     download from another raw base (a fork or branch)
local BASE="https://raw.githubusercontent.com/Arcadesys/cc-binaries/release"
local DIR="/wallpapers"
local FILES={
 {"wallpapers/wallpaper.lua","wallpaper.lua"},{"wallpapers/scenes.lua","scenes.lua"},{"wallpapers/disco.lua","disco.lua"},
 {"storage-vault/bigtext.lua","bigtext.lua"},{"storage-vault/vendor/Pine3D.lua","vendor/Pine3D.lua"},
 {"storage-vault/vendor/betterblittle.lua","vendor/betterblittle.lua"},{"storage-vault/vendor/LICENSE","vendor/LICENSE"},
}
local args={...}
local startup,extra=true,{}
local i=1
while i<=#args do
 if args[i]=="--no-startup" then startup=false
 elseif args[i]=="--base" then i=i+1; BASE=args[i]
 else extra[#extra+1]=args[i] end
 i=i+1
end
BASE=BASE:gsub("/+$","")
print("Installing Pine Wallpapers...")
for _,f in ipairs(FILES) do
 local r,err=http.get(BASE.."/"..f[1])
 if not r then printError("Could not download "..f[1]..": "..tostring(err)); return end
 local body=r.readAll(); r.close()
 local h=fs.open(fs.combine(DIR,f[2]),"w"); h.write(body); h.close()
 print("  "..f[2])
end
local options=#extra>0 and (" "..table.concat(extra," ")) or ""
local alias='shell.setAlias("wallpaper", "'..DIR..'/wallpaper.lua")\n'
local run='shell.run("'..DIR..'/wallpaper.lua'..options..'")\n'
if startup then
 if fs.exists("/startup.lua") then
  local h=fs.open("/startup.lua","r"); local old=h.readAll(); h.close()
  if not old:find(DIR,1,true) then fs.delete("/startup.lua.bak"); fs.copy("/startup.lua","/startup.lua.bak"); print("Old startup.lua saved as startup.lua.bak") end
 end
 local h=fs.open("/startup.lua","w"); h.write(alias..run); h.close()
end
shell.setAlias("wallpaper",DIR.."/wallpaper.lua")
print("Done. Type: wallpaper   (or: wallpaper list)")
shell.run(DIR.."/wallpaper.lua"..options)
