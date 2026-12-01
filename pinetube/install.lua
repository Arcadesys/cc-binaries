-- Pine Tube installer
--   wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/pinetube/install.lua
--
-- Downloads Pine Tube into /pinetube and adds the `tube` command. Pine3D and the big
-- font are shared with Storage Vault, so they come from storage-vault/.
-- Options:
--   --server URL   remember the converter's address (same as: tube server URL)
--   --base URL     download from another raw base (a fork or branch)
local BASE="https://raw.githubusercontent.com/Arcadesys/cc-binaries/main"
local DIR="/pinetube"
local FILES={
 {"pinetube/tube.lua","tube.lua"},{"pinetube/views.lua","views.lua"},
 {"storage-vault/bigtext.lua","bigtext.lua"},{"storage-vault/vendor/Pine3D.lua","vendor/Pine3D.lua"},
 {"storage-vault/vendor/betterblittle.lua","vendor/betterblittle.lua"},{"storage-vault/vendor/LICENSE","vendor/LICENSE"},
}
local args={...}
local server
local i=1
while i<=#args do
 if args[i]=="--base" then i=i+1; BASE=args[i]
 elseif args[i]=="--server" then i=i+1; server=args[i] end
 i=i+1
end
BASE=BASE:gsub("/+$","")
print("Installing Pine Tube...")
for _,f in ipairs(FILES) do
 local r,err=http.get(BASE.."/"..f[1])
 if not r then printError("Could not download "..f[1]..": "..tostring(err)); return end
 local body=r.readAll(); r.close()
 local h=fs.open(fs.combine(DIR,f[2]),"w"); h.write(body); h.close()
 print("  "..f[2])
end
-- Keep the `tube` command after a reboot without taking over startup.lua.
local line='shell.setAlias("tube", "'..DIR..'/tube.lua")\n'
local old=""
if fs.exists("/startup.lua") then local h=fs.open("/startup.lua","r"); old=h.readAll(); h.close() end
if not old:find(DIR,1,true) then local h=fs.open("/startup.lua","w"); h.write(line..old); h.close() end
shell.setAlias("tube",DIR.."/tube.lua")
if server then settings.set("pinetube.server",server); settings.save() end
print("Done.")
if not settings.get("pinetube.server") then print("First, tell it where the converter is:"); print("  tube server http://ADDRESS:8460") end
print("Then: tube <YouTube link or search words>")
