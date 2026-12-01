-- The root installer (install.lua) and its program list (projects.lua).
-- Run with: python3 factory-manager/tests/ccsim.py
local ROOT = "/src/install.lua"

local function read(p)
    local h = fs.open(p, "r")
    if not h then return nil end
    local s = h.readAll()
    h.close()
    return s
end

local PROJECTS = assert(loadfile("/src/projects.lua", nil, {}))()

-- An Advanced Monitor that resizes with its text scale, like the real one.
local mon
local function monitor(bw, bh)
    mon = __newScreen(bw, bh, true)
    local base = { bw, bh }
    mon.scaleCalls = 0
    mon.setTextScale = function(s)
        mon.scaleCalls = mon.scaleCalls + 1
        local w, h = mon.getSize()
        mon.scale = s
        mon.resize(math.floor(base[1] / s), math.floor(base[2] / s))
        local nw, nh = mon.getSize()
        if nw ~= w or nh ~= h then os.queueEvent("monitor_resize", "monitor_0") end
    end
    _G.__devices = { monitor_0 = { types = { "monitor" }, obj = mon } }
    return mon
end

local function find(m, word)
    local _, h = m.getSize()
    for y = 1, h do
        local x = m.line(y):find(word, 1, true)
        if x then return x, y end
    end
end
local function tap(m, word)
    local x, y = find(m, word)
    assert(x, "no " .. word .. " on the monitor:\n" .. m.text())
    os.queueEvent("monitor_touch", "monitor_0", x + math.floor(#word / 2), y)
end
-- Taps the lowest match: the buttons sit at the bottom, and words like
-- INSTALL also appear in the text above them.
local function tapLast(m, word)
    local _, h = m.getSize()
    for y = h, 1, -1 do
        local x = m.line(y):find(word, 1, true)
        if x then
            os.queueEvent("monitor_touch", "monitor_0", x + math.floor(#word / 2), y)
            return
        end
    end
    error("no " .. word .. " on the monitor:\n" .. m.text())
end
local function wait(n)
    local out = {}
    for i = 1, n do out[i] = function() end end
    return table.unpack(out)
end

-- Files in a folder (not below it) that are Lua programs, minus the installer.
local function programFiles(dir)
    local out = {}
    for _, name in ipairs(fs.list("/src/" .. dir)) do
        if name:match("%.lua$") and name ~= "install.lua" and not fs.isDir("/src/" .. dir .. "/" .. name) then
            out[#out + 1] = name
        end
    end
    return out
end

return {
    { "projects.lua: every entry is complete and points at a real installer", function(T)
        local seen = {}
        for _, p in ipairs(PROJECTS) do
            for _, field in ipairs({ "id", "name", "blurb", "path", "runs" }) do
                T.ok(type(p[field]) == "string" and p[field] ~= "", (p.id or "?") .. " has " .. field)
            end
            T.ok(not seen[p.id], "id " .. p.id .. " is used once")
            seen[p.id] = true
            T.ok(fs.exists("/src/" .. p.path), p.id .. " installer exists: " .. p.path)
            T.ok(p.runs == "computer" or p.runs == "turtle", p.id .. " runs on a computer or a turtle")
            T.ok(type(p.needs) == "table" and #p.needs > 0, p.id .. " says what it needs")
        end
    end },
    { "every folder with an installer is on the menu", function(T)
        local listed = {}
        for _, p in ipairs(PROJECTS) do listed[p.path:match("^[^/]+")] = true end
        for _, name in ipairs(fs.list("/src")) do
            if fs.isDir("/src/" .. name) and not name:match("^%.") then
                local has = fs.exists("/src/" .. name .. "/install.lua") or fs.exists("/src/" .. name .. "/get.lua")
                    or fs.exists("/src/" .. name .. "/dist/factory.lua")
                if has then T.ok(listed[name], name .. " has an installer but is not in projects.lua") end
            end
        end
    end },
    { "each project installer fetches every program file in its folder", function(T)
        -- The guard against "I added a file and the installer never got it".
        local checks = {
            { "factory-manager", "factory-manager/install.lua" },
            { "loot-provider", "loot-provider/install.lua" },
            { "storage-vault", "storage-vault/install.lua" },
        }
        for _, c in ipairs(checks) do
            local installer = read("/src/" .. c[2])
            for _, file in ipairs(programFiles(c[1])) do
                T.ok(installer:find(file, 1, true), c[1] .. "/" .. file .. " is not in " .. c[2])
            end
        end
    end },
    { "install list shows every program", function(T)
        T.ok(shell.run(ROOT, "list"), "ran")
        local text = __screen.text()
        for _, p in ipairs(PROJECTS) do T.ok(text:find(p.name, 1, true), p.name .. " listed:\n" .. text) end
    end },
    { "install <id> installs that program with its options", function(T)
        T.ok(shell.run(ROOT, "loot", "--client"), "ran")
        for _, f in ipairs({ "loot_provider.lua", "loot_ask.lua" }) do
            T.eq(read("/loot-provider/" .. f), read("/src/loot-provider/" .. f), "installed " .. f)
        end
        T.ok(__screen.text():find("set loot.output", 1, true), "tells you what to do next")
    end },
    { "an unknown name lists the programs and fails", function(T)
        T.ok(not shell.run(ROOT, "nosuch"), "fails")
        T.ok(__screen.text():find("No program called nosuch", 1, true), __screen.text())
        T.ok(__screen.text():find("Loot Provider", 1, true), "shows the list")
    end },
    { "monitor menu: look through, install, see it installed, quit", function(T)
        monitor(82, 40)
        T.ok(shell.run(ROOT), "installer ran")
        T.ok(__screen.text():find("Closed the installer", 1, true), "quit cleanly")
    end, script = {
        wait(3),
        function()
            assert(find(mon, "CC-BINARIES INSTALLER"), mon.text())
            assert(find(mon, "Factory Manager"), "first program:\n" .. mon.text())
            assert(find(mon, "1/" .. #PROJECTS), mon.text())
            assert(find(mon, "YOU NEED"), "shows what it needs:\n" .. mon.text())
            assert(find(mon, "RS Bridge"), mon.text())
            assert(find(mon, "NOT INSTALLED YET"), mon.text())
            assert(find(mon, "INSTALL"), mon.text())
            tapLast(mon, "NEXT >")
        end,
        wait(2),
        function()
            assert(find(mon, "Loot Provider"), "second program:\n" .. mon.text())
            assert(find(mon, "2/" .. #PROJECTS), mon.text())
            assert(find(mon, "Chest touching the bridge"), mon.text())
            tapLast(mon, "INSTALL")
        end,
        wait(2),
        function()
            assert(find(mon, "DONE: Loot Provider"), "install output shows on the monitor:\n" .. mon.text())
            assert(read("/loot-provider/loot_provider.lua") == read("/src/loot-provider/loot_provider.lua"), "files landed")
            assert(find(mon, "set loot.output"), "next step is on screen:\n" .. mon.text())
        end,
        { "key", keys.enter },
        wait(2),
        function()
            assert(find(mon, "Loot Provider"), "back on the menu:\n" .. mon.text())
            assert(find(mon, "UPDATE"), "INSTALL becomes UPDATE:\n" .. mon.text())
            assert(find(mon, "INSTALLED  /loot-provider"), mon.text())
            tapLast(mon, "< PREV")
        end,
        wait(2),
        function()
            assert(find(mon, "Factory Manager"), mon.text())
            tap(mon, " X")
        end,
    } },
    { "a big wall shows the whole list, and tapping a name jumps to it", function(T)
        monitor(164, 81)
        T.ok(shell.run(ROOT), "installer ran")
    end, script = {
        wait(3),
        function()
            for _, p in ipairs(PROJECTS) do
                assert(find(mon, p.name), p.name .. " is in the list:\n" .. mon.text())
            end
            assert(find(mon, "* = installed"), "has a legend:\n" .. mon.text())
            tap(mon, "Storage Vault")
        end,
        wait(2),
        function()
            local _, y = find(mon, "3/" .. #PROJECTS)
            assert(y, "third program is on the page:\n" .. mon.text())
            assert(find(mon, "A 3D show of your"), mon.text())
        end,
        { "char", "q" },
    } },
    { "no monitor: the computer's own screen works with keys", function(T)
        _G.__devices = {}
        T.ok(shell.run(ROOT), "installer ran")
    end, script = {
        wait(3),
        function()
            local text = __screen.text()
            assert(text:find("Factory Manager", 1, true), text)
            assert(text:find("YOU NEED", 1, true), text)
        end,
        { "key", keys.right },
        function()
            assert(__screen.text():find("Loot Provider", 1, true), __screen.text())
        end,
        { "key", keys.enter },
        wait(2),
        function()
            assert(__screen.text():find("DONE: Loot Provider", 1, true), __screen.text())
            assert(read("/loot-provider/loot_provider.lua"), "installed")
        end,
        { "key", keys.enter },
        wait(2),
        { "char", "q" },
    } },
}
