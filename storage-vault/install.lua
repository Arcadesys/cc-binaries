-- Storage Vault installer
--   wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/storage-vault/install.lua
--
-- Downloads Storage Vault into /storage-vault and makes the computer start it at boot.
-- Options:
--   demo           start the pretend-storage demo instead of reading an RS Bridge
--   --no-startup   don't start it at boot
--   --base URL     download from another raw base (a fork or branch)
local BASE="https://raw.githubusercontent.com/Arcadesys/cc-binaries/release"
local DIR="/storage-vault"
local FILES={"vault.lua","scene.lua","bigtext.lua","vendor/Pine3D.lua","vendor/betterblittle.lua","vendor/LICENSE"}
local args={...}
local demo,startup=false,true
local i=1
while i<=#args do
 if args[i]=="demo" then demo=true
 elseif args[i]=="--no-startup" then startup=false
 elseif args[i]=="--base" then i=i+1; BASE=args[i] end
 i=i+1
end
BASE=BASE:gsub("/+$","")
print("Installing Storage Vault...")
for _,f in ipairs(FILES) do
 local url=BASE.."/storage-vault/"..f
 local r,err=http.get(url)
 if not r then printError("Could not download "..f..": "..tostring(err)); return end
 local body=r.readAll(); r.close()
 local h=fs.open(fs.combine(DIR,f),"w"); h.write(body); h.close()
 print("  "..f)
end
local run='shell.run("'..DIR..'/vault.lua'..(demo and ' demo' or '')..'")\n'
local alias='shell.setAlias("vault", "'..DIR..'/vault.lua")\n'
if startup then
 if fs.exists("/startup.lua") then
  local h=fs.open("/startup.lua","r"); local old=h.readAll(); h.close()
  if not old:find(DIR,1,true) then fs.delete("/startup.lua.bak"); fs.copy("/startup.lua","/startup.lua.bak"); print("Old startup.lua saved as startup.lua.bak") end
 end
 local h=fs.open("/startup.lua","w"); h.write(alias..run); h.close()
end
shell.setAlias("vault",DIR.."/vault.lua")
print("Done. Type: vault"..(demo and " demo" or ""))
shell.run(DIR.."/vault.lua"..(demo and " demo" or ""))
