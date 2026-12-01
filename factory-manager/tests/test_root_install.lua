-- The root installer (install.lua): the big menu and the four profiles.
-- Run with: python3 factory-manager/tests/ccsim.py
local ROOT = "/src/install.lua"
local SHA = ("ab12"):rep(10)

-- CC's wget, as far as the installers use it: `wget run URL args...`.
local WGET = [[
local args = { ... }
assert(args[1] == "run", "only wget run")
local h = http.get(args[2])
if not h then error("Could not download " .. args[2], 0) end
local fn = assert(load(h.readAll(), "=" .. args[2], "t", _ENV)); h.close()
fn(table.unpack(args, 3))
]]

local function computer()
    local f = fs.open("/wget.lua", "w"); f.write(WGET); f.close()
    -- GitHub: the API names the newest commit; raw files at that commit are this checkout.
    local get = http.get
    _G.__pinned = {}
    http.get = function(url, headers)
        url = tostring(url)
        if url:find("api.github.com", 1, true) then
            assert(headers and headers.Accept == "application/vnd.github.sha", "asks for the bare sha")
            return { readAll = function() return SHA .. "\n" end, close = function() end }
        end
        if url:find("/" .. SHA .. "/", 1, true) then
            __pinned[#__pinned + 1] = url
            url = url:gsub("/" .. SHA .. "/", "/main/")
        end
        return get(url, headers)
    end
end

local function shot(name)
    _G.__shots = _G.__shots or {}
    local w, h = __screen.getSize()
    local cells = {}
    for y = 1, h do for x = 1, w do
        local c = __screen.cells[y * 1000 + x] or { " ", 1, 32768 }
        cells[#cells + 1] = { string.byte(c[1]), c[2], c[3] }
    end end
    _G.__shots[#_G.__shots + 1] = { name = name, w = w, h = h, cells = cells }
end
local function row(word)
    local _, h = __screen.getSize()
    for y = 1, h do if __screen.line(y):find(word, 1, true) then return y end end
end
local function readJSON(path)
    local f = fs.open(path, "r"); local v = textutils.unserializeJSON(f.readAll()); f.close(); return v
end
local function startup()
    local f = fs.open("/startup.lua", "r"); local v = f.readAll(); f.close(); return v
end

return {
    { "menu: four big choices plus MORE, tap or type a number", function(T)
        computer()
        T.ok(shell.run(ROOT), "installer ran")
    end, script = {
        function()
            local text = __screen.text()
            for _, word in ipairs({ "WHAT IS THIS COMPUTER FOR?", "1  ARCADE", "2  DISCO", "3  STORAGE GENIE", "4  CASINO", "5  MORE" }) do
                assert(text:find(word, 1, true), "menu shows " .. word .. ":\n" .. text)
            end
            shot("1-menu")
            -- tap CASINO: its block is two rows tall; the second row works too
            os.queueEvent("mouse_click", 1, 10, row("4  CASINO") + 1)
        end,
        function()
            local text = __screen.text()
            assert(text:find("CASINO: WHAT IS THIS COMPUTER?", 1, true), text)
            for _, word in ipairs({ "GAME CABINET", "RACE WALL", "BETTING KIOSK", "CASHIER", "HOUSE BANK" }) do
                assert(text:find(word, 1, true), "role " .. word .. ":\n" .. text)
            end
            shot("2-casino-roles")
        end,
        { "char", "q" },
        function() assert(__screen.text():find("Cancelled", 1, true), __screen.text()) end,
    } },
    { "install arcade: the arcade games, free play, boots into the menu", function(T)
        computer()
        T.ok(shell.run(ROOT, "arcade"), "installer ran")
        T.ok(fs.exists("/arcade/pinearcade.lua"), "Pine Arcade menu")
        for _, f in ipairs({ "pine-ball/ball.lua", "pine-links/golf.lua", "pine-lanes/bowl.lua", "pine-dungeon/dungeon.lua", "pine-face/face.lua", "wordle.lua", "casino/prizes.lua" }) do
            T.ok(fs.exists("/arcade/" .. f), "installed " .. f)
        end
        T.ok(not fs.exists("/arcade/pineslots.lua"), "no gambling games on an arcade computer")
        T.ok(startup():find("pinearcade", 1, true), "boots into Pine Arcade")
        T.ok(#__pinned > 50, "files come from the pinned version")
        local state = readJSON("/.install.json")
        T.eq(state.profile, "arcade", "remembers the profile")
        T.ok(state.base == nil, "no custom source saved")
        T.ok(fs.exists("/install.lua"), "keeps the installer for updates")
        T.ok(__screen.text():find("install update", 1, true), "says how to update")
        shot("3-arcade-done")
    end },
    { "install casino, cashier: joins the house and boots into the cashier", function(T)
        computer()
        __devices.modem_0 = { types = { "modem" }, methods = { isWireless = function() return false end } }
        __answers = { "7" }
        T.ok(shell.run(ROOT, "casino"), "installer ran")
    end, script = {
        function()
            assert(__screen.text():find("CASHIER", 1, true), __screen.text())
            os.queueEvent("char", "4")
        end,
        function()
            local c = readJSON("/house-config.json")
            assert(c.role == "cashier" and c.host == 7 and c.modem == "modem_0", textutils.serializeJSON(c))
            assert(startup():find('shell.run("house", "cashier")', 1, true), startup())
            local state = readJSON("/.install.json")
            assert(state.profile == "casino" and state.role == "cashier" and state.host == 7, textutils.serializeJSON(state))
            assert(__screen.text():find("Reboots into the cashier", 1, true), __screen.text())
            shot("4-casino-cashier")
        end,
    } },
    { "install update: same profile and role, house setup kept, no questions", function(T)
        computer()
        __devices.modem_0 = { types = { "modem" }, methods = { isWireless = function() return false end } }
        local f = fs.open("/.install.json", "w"); f.write('{"profile":"casino","role":"kiosk","host":3}'); f.close()
        f = fs.open("/house-config.json", "w"); f.write('{"role":"station","modem":"modem_0","host":3}'); f.close()
        f = fs.open("/startup.lua", "w"); f.write("print('mine')"); f.close()
        T.ok(shell.run(ROOT, "update"), "update ran")
        T.ok(fs.exists("/arcade/race.lua"), "race installed")
        T.eq(readJSON("/house-config.json").host, 3, "house config kept")
        T.ok(startup():find('shell.run("race", "station")', 1, true), "boots into the kiosk")
        T.ok(fs.exists("/startup.lua.bak"), "the old startup is kept")
        T.ok(__screen.text():find("Reboots into the betting kiosk", 1, true), __screen.text())
    end },
    { "a branch install stays on that branch for updates", function(T)
        computer()
        T.ok(shell.run(ROOT, "arcade", "--base", "https://raw.githubusercontent.com/Arcadesys/cc-binaries/main"), "installer ran")
        T.eq(#__pinned, 0, "a chosen source is used as given")
        T.eq(readJSON("/.install.json").base, "https://raw.githubusercontent.com/Arcadesys/cc-binaries/main", "remembers it")
    end },
    { "old one-liner: install arcade race --startup", function(T)
        computer()
        T.ok(shell.run(ROOT, "arcade", "race", "--startup"), "installer ran")
        T.ok(fs.exists("/arcade/race.lua"), "race installed")
        T.ok(not fs.exists("/arcade/pine-ball/ball.lua"), "only what was asked for")
        T.ok(not fs.exists("/.install.json"), "not a profile install")
    end },
    { "install genie: Factory Manager with the genie, starts right away", function(T)
        computer()
        T.ok(shell.run(ROOT, "genie"), "installer ran")
    end, script = {
        function()
            assert(fs.exists("/factory-manager/genie.lua"), "genie installed")
            assert(fs.exists("/factory-manager/vendor/voice.lua"), "voice installed")
            assert(readJSON("/.install.json").profile == "genie", "remembered")
        end,
        { "char", "q" },
    } },
    { "help lists the four one-liners", function(T)
        computer()
        T.ok(shell.run(ROOT, "list"), "ran")
        for _, k in ipairs({ "install arcade", "install disco", "install genie", "install casino", "install update" }) do
            T.ok(__screen.text():find(k, 1, true), k)
        end
    end },
}
