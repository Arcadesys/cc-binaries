-- Factory Manager installer
--   wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/factory-manager/install.lua
--
-- Downloads Factory Manager into /factory-manager, makes the computer start it
-- at boot, and starts it right away (no reboot). If an old ArcadeOS install is
-- found it offers to remove it first, which also frees the disk space.
--
-- Options:
--   --yes          don't ask; remove ArcadeOS if it is there
--   --keep-old     never remove ArcadeOS files
--   --no-startup   don't start Factory Manager at boot
--   --no-run       don't start Factory Manager when the install finishes
--   --base URL     download from another raw base (a fork or branch)
--   --local DIR    copy from a local checkout instead of downloading
local DEFAULT_BASE = "https://raw.githubusercontent.com/Arcadesys/cc-binaries/release"
local DIR = "/factory-manager"
local FILES = {
    "fm.lua", "data.lua", "view.lua", "view3d.lua", "search.lua", "genie.lua",
    "vendor/Pine3D.lua", "vendor/betterblittle.lua", "vendor/LICENSE",
    -- The genie talks with the casino host's voice (clips download on first use).
    "vendor/voice.lua",
    -- The Storage Vault page uses the Storage Vault app's own files, so both
    -- always show the same (latest) vault.
    "vault/vault.lua", "vault/scene.lua", "vault/bigtext.lua",
}
-- Where a file lives in the repository, if not under factory-manager/.
local SOURCES = {
    ["vault/vault.lua"] = "storage-vault/vault.lua",
    ["vault/scene.lua"] = "storage-vault/scene.lua",
    ["vault/bigtext.lua"] = "storage-vault/bigtext.lua",
    ["vendor/voice.lua"] = "cc-arcade/casino/voice.lua",
}
local function source(rel) return SOURCES[rel] or ("factory-manager/" .. rel) end
local STARTUP_LINES = 'shell.setAlias("fm", "/factory-manager/fm.lua")\nshell.run("/factory-manager/fm.lua")\n'
local OLD_STARTUP = 'shell.run("/arcadeos/boot.lua")\n'

local args = { ... }
local opts = { base = DEFAULT_BASE }
local i = 1
while i <= #args do
    local a = args[i]
    if a == "--yes" or a == "-y" then opts.yes = true
    elseif a == "--keep-old" then opts.keepOld = true
    elseif a == "--no-startup" then opts.noStartup = true
    elseif a == "--no-run" then opts.noRun = true
    elseif a == "--base" then i = i + 1; opts.base = args[i]
    elseif a == "--local" then i = i + 1; opts.localDir = args[i]
    end
    i = i + 1
end
opts.base = (opts.base or DEFAULT_BASE):gsub("/+$", "")

-- Plain screen: white on black, short lines, no meaning carried by color.
local function plain()
    term.setBackgroundColor(colors.black)
    term.setTextColor(colors.white)
end
local function say(s) plain(); print(s) end
local function shout(s)
    if term.isColor() then term.setTextColor(colors.yellow) end
    print(s)
    plain()
end
local function stop(lines)
    shout("INSTALL STOPPED")
    for _, l in ipairs(lines) do say(l) end
    error("", 0)
end
local function yes(question)
    if opts.yes then return true end
    shout(question)
    write("Type Y or N: ")
    local a = (read() or ""):lower()
    return a == "y" or a == "yes"
end

plain()
term.clear()
term.setCursorPos(1, 1)
shout("FACTORY MANAGER SETUP")
say("")

--------------------------------------------------------------------------
-- Old ArcadeOS: it filled most of the disk and took over startup.lua.

local function startupText()
    if not fs.exists("/startup.lua") or fs.isDir("/startup.lua") then return nil end
    local h = fs.open("/startup.lua", "r")
    local s = h.readAll()
    h.close()
    return s
end

if fs.exists("/arcadeos") and not opts.keepOld then
    say("Old ArcadeOS found.")
    if yes("Remove ArcadeOS?") then
        for _, p in ipairs({ "/arcadeos", "/pkg" }) do
            if fs.exists(p) then fs.delete(p) end
        end
        if startupText() == OLD_STARTUP then fs.delete("/startup.lua") end
        say("ArcadeOS removed.")
    else
        say("Keeping ArcadeOS files.")
    end
    say("")
end

--------------------------------------------------------------------------
-- Download everything first, so a failed download changes nothing.

local function fetch(rel)
    if opts.localDir then
        local p = fs.combine(opts.localDir, source(rel))
        if not fs.exists(p) then return nil, "missing " .. p end
        local h = fs.open(p, "rb")
        local data = h.readAll()
        h.close()
        return data
    end
    if not http then return nil, "HTTP is turned off on this server." end
    local url = opts.base .. "/" .. source(rel)
    local err
    for try = 1, 3 do
        local h, e = http.get(url, nil, true)
        if h then
            local data = h.readAll()
            h.close()
            if data and #data > 0 then return data end
            e = "empty file"
        end
        err = e or "no answer"
        if try < 3 then sleep(try) end
    end
    return nil, err .. "\n" .. url
end

say("Downloading " .. #FILES .. " files...")
local got, need = {}, 0
for n, rel in ipairs(FILES) do
    local data, err = fetch(rel)
    if not data then
        stop({ "Could not download", rel, tostring(err), "", "Nothing was changed.", "Check HTTP, then try again." })
    end
    got[rel] = data
    need = need + #data
    -- one line that counts up, so earlier messages stay on screen
    local _, y = term.getCursorPos()
    if n > 1 then y = y - 1 end
    term.setCursorPos(1, y)
    term.clearLine()
    say(("%d of %d  %s"):format(n, #FILES, rel))
end

local have = fs.getFreeSpace("/")
for _, rel in ipairs(FILES) do
    local p = fs.combine(DIR, rel)
    if fs.exists(p) then have = have + fs.getSize(p) end
end
if need > have then
    stop({ "Not enough disk space.", ("Needs %dK, free %dK."):format(math.ceil(need / 1024), math.floor(have / 1024)),
        "Delete some files and", "try again." })
end

for _, rel in ipairs(FILES) do
    local p = fs.combine(DIR, rel)
    fs.makeDir(fs.getDir(p))
    local h = fs.open(p, "wb")
    if not h then stop({ "Cannot write " .. p }) end
    h.write(got[rel])
    h.close()
end
say("Files saved in " .. DIR)

--------------------------------------------------------------------------
-- Start at boot. Another program's startup.lua is kept as startup.lua.bak.

if not opts.noStartup then
    if fs.isDir("/startup") then
        local h = fs.open("/startup/factory-manager.lua", "w")
        h.write(STARTUP_LINES)
        h.close()
    else
        local old = startupText()
        if old and old ~= STARTUP_LINES then
            local bak = "/startup.lua.bak"
            local n = 2
            while fs.exists(bak) do bak = "/startup.lua.bak" .. n; n = n + 1 end
            fs.move("/startup.lua", bak)
            say("Old startup.lua saved")
            say("as " .. bak)
        elseif fs.exists("/startup.lua") then
            fs.delete("/startup.lua")
        end
        local h = fs.open("/startup.lua", "w")
        h.write(STARTUP_LINES)
        h.close()
    end
    say("Starts when the computer")
    say("turns on.")
end
if shell and shell.setAlias then shell.setAlias("fm", DIR .. "/fm.lua") end

say("")
shout("INSTALLED")
say("Type fm to start it.")
if opts.noRun or not shell then return end
say("Starting now...")
sleep(1)
shell.run(DIR .. "/fm.lua")
