-- Loot Provider installer
--   wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/loot-provider/install.lua
--
-- Downloads Loot Provider into /loot-provider. Loot Provider listens on the
-- wireless network, pulls requested items out of Refined Storage through an
-- RS Bridge, and drops them in a chest that touches the bridge.
--
-- Options:
--   --startup      start Loot Provider when the computer turns on
--   --client       also install the loot_ask test client
--   --base URL     download from another raw base (a fork or branch)
local BASE = "https://raw.githubusercontent.com/Arcadesys/cc-binaries/main"
local DIR = "/loot-provider"
local FILES = { "loot_provider.lua" }

local args = { ... }
local startup, client = false, false
local i = 1
while i <= #args do
    if args[i] == "--startup" then startup = true
    elseif args[i] == "--client" then client = true
    elseif args[i] == "--base" then i = i + 1; BASE = args[i] end
    i = i + 1
end
if not BASE then error("--base needs a URL", 0) end
BASE = BASE:gsub("/+$", "")
if client then FILES[#FILES + 1] = "loot_ask.lua" end

if not http then error("HTTP is turned off on this server.", 0) end

print("Installing Loot Provider...")
local got = {}
for _, f in ipairs(FILES) do
    local url = BASE .. "/loot-provider/" .. f
    local r, err = http.get(url, nil, true)
    if not r then
        printError("Could not download " .. f .. ": " .. tostring(err))
        print("Nothing was changed.")
        return
    end
    local body = r.readAll()
    r.close()
    if not body or #body == 0 then
        printError("Empty file: " .. f)
        print("Nothing was changed.")
        return
    end
    got[f] = body
    print("  " .. f)
end

fs.makeDir(DIR)
for f, body in pairs(got) do
    local h = fs.open(fs.combine(DIR, f), "wb")
    h.write(body)
    h.close()
end

shell.setAlias("loot", DIR .. "/loot_provider.lua")
if client then shell.setAlias("loot_ask", DIR .. "/loot_ask.lua") end

if startup then
    local line = 'shell.setAlias("loot", "' .. DIR .. '/loot_provider.lua")\n'
        .. 'shell.run("' .. DIR .. '/loot_provider.lua")\n'
    if fs.isDir("/startup") then
        local h = fs.open("/startup/loot-provider.lua", "w")
        h.write(line)
        h.close()
    else
        local old
        if fs.exists("/startup.lua") then
            local h = fs.open("/startup.lua", "r")
            old = h.readAll()
            h.close()
        end
        if old and not old:find(DIR, 1, true) then
            -- keep the old startup, then run Loot Provider after it
            fs.delete("/startup.lua.bak")
            fs.copy("/startup.lua", "/startup.lua.bak")
            print("Old startup.lua saved as startup.lua.bak")
            local h = fs.open("/startup.lua", "w")
            h.write(old .. "\n" .. line)
            h.close()
        elseif not old then
            local h = fs.open("/startup.lua", "w")
            h.write(line)
            h.close()
        end
    end
    print("Starts when the computer turns on.")
end

print("")
print("INSTALLED")
print("Set the chest side if needed:")
print("  set loot.output east")
print("Type loot to start it.")
