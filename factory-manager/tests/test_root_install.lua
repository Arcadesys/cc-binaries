-- The root installer (install.lua): roles from install/roles, one downloader,
-- the update check at boot. Run with: python3 factory-manager/tests/ccsim.py
-- (CCSIM_ONLY=words runs only the cases whose names have those words.)
local ROOT = "/src/install.lua"
local HOME = "/cc/install.lua"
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

local realGet = http.get
-- A fresh computer. opts.pin: GitHub's API names a commit and raw files at it
-- are this checkout. opts.offline: nothing answers. opts.bad: a function(url)
-- returning replacement content (a stale or cut-off file).
local function computer(o)
    o = o or {}
    local f = fs.open("/wget.lua", "w"); f.write(WGET); f.close()
    _G.__pinned, _G.__asked = {}, {}
    http.get = function(url, headers, binary)
        url = tostring(url)
        __asked[#__asked + 1] = url
        if o.offline then return nil, "Could not connect" end
        if url:find("api.github.com", 1, true) then
            if not o.pin then return nil, "rate limited" end
            assert(headers and headers.Accept == "application/vnd.github.sha", "asks for the bare sha")
            return { readAll = function() return SHA .. "\n" end, close = function() end }
        end
        if url:find("/" .. SHA .. "/", 1, true) then
            __pinned[#__pinned + 1] = url
            url = url:gsub("/" .. SHA .. "/", "/main/")
        end
        if o.bad then
            local body = o.bad(url)
            if body then return { readAll = function() return body end, close = function() end } end
        end
        return realGet(url, headers, binary)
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
    local f = fs.open(path, "r"); if not f then return nil end
    local v = textutils.unserializeJSON(f.readAll()); f.close(); return v
end
local function read(path)
    local f = fs.open(path, "r"); if not f then return nil end
    local v = f.readAll(); f.close(); return v
end
local function put(path, text)
    fs.makeDir(fs.getDir(path))
    local f = fs.open(path, "w"); f.write(text); f.close()
end
local function screenHas(word) return __screen.text():find(word, 1, true) ~= nil end
local function boot() return shell.run("/startup.lua") end
local STARTUP = 'shell.run("/cc/install.lua", "boot")'

return {
    { "menu: seven big roles plus MORE; casino asks which job", function(T)
        computer()
        T.ok(shell.run(ROOT), "installer ran")
    end, script = {
        function()
            for _, word in ipairs({ "WHAT IS THIS COMPUTER FOR?", "1  FACTORY", "2  TURTLE", "3  ARCADE", "4  CASINO", "5  DISCO", "6  THEATER", "7  AUTOCRAFTER", "8  MORE" }) do
                assert(screenHas(word), "menu shows " .. word .. ":\n" .. __screen.text())
            end
            shot("1-menu")
            -- tap CASINO: its block is two rows tall; the second row works too
            os.queueEvent("mouse_click", 1, 10, row("4  CASINO") + 1)
        end,
        function()
            assert(screenHas("CASINO: WHAT IS THIS COMPUTER?"), __screen.text())
            for _, word in ipairs({ "GAME CABINET", "RACE WALL", "BETTING KIOSK", "CASHIER", "HOUSE BANK" }) do
                assert(screenHas(word), "job " .. word .. ":\n" .. __screen.text())
            end
            shot("2-casino-jobs")
        end,
        { "char", "q" },
        function() assert(screenHas("Cancelled"), __screen.text()) end,
    } },

    { "MORE lists the single programs", function(T)
        computer()
        T.ok(shell.run(ROOT), "installer ran")
    end, script = {
        { "char", "8" },
        function()
            for _, word in ipairs({ "MORE PROGRAMS", "STORAGE VAULT", "ONE WALLPAPER", "ONE ARCADE GAME", "CC-FACTORY", "SCREENSAVER" }) do
                assert(screenHas(word), word .. ":\n" .. __screen.text())
            end
            shot("3-more")
        end,
        { "char", "q" },
    } },

    { "get all: every game fits a 1 MB computer, with the same code in every file", function(T)
        computer()
        T.ok(shell.run("/src/cc-arcade/get.lua", "all"), "get all ran:\n" .. __screen.text() .. "\nFREE " .. fs.getFreeSpace("/"))
        T.ok(fs.getFreeSpace("/") >= 40000, "free space " .. fs.getFreeSpace("/"))
        local manifest = readJSON("/src/cc-arcade/manifest.json")
        local n = 0
        for _, p in pairs(manifest.programs) do for _, f in ipairs(p.files) do
            local at = "/arcade/" .. f.path
            if f.path:find("%.lua$") and fs.exists(at) then
                local mine, theirs = load(read(at), "=x"), load(read("/src/" .. (f.src or "cc-arcade/" .. f.path)), "=x")
                T.ok(mine and theirs and string.dump(mine) == string.dump(theirs), f.path .. " is the same program")
                n = n + 1
            end
        end end
        T.ok(n > 100, "checked " .. n .. " files")
    end },

    { "install arcade: free play games fit a 1 MB computer, startup checks for updates", function(T)
        computer()
        local ran = shell.run(ROOT, "arcade", "--no-run")
        T.ok(ran, "installer ran:\n" .. __screen.text() .. "\nFREE " .. fs.getFreeSpace("/"))
        T.ok(fs.exists("/arcade/pinearcade.lua"), "Pine Arcade menu")
        for _, f in ipairs({ "pine-lanes/bowl.lua", "pine-links/golf.lua", "pine-face/face.lua", "pinewords.lua", "get.lua", "pine500.lua",
                "pinejack.lua", "pinebox.lua", "casino/voice.lua", "attract.lua", "attract/clips/pinelanes.txt" }) do
            T.ok(fs.exists("/arcade/" .. f), "installed " .. f)
        end
        -- Slots and the Grand Prix are Casino only, and so is the house tool (the race engine).
        -- Pine 500 brings only the race's scenery (derby/scene.lua).
        for _, f in ipairs({ "pineslots.lua", "race.lua", "house.lua", "derby/sim.lua",
                "attract/clips/pineslots.txt", "attract/clips/race.txt" }) do
            T.ok(not fs.exists("/arcade/" .. f), "left out " .. f)
        end
        -- Golf and bowling share one copy of lib/big.lua and lib/mascots.lua, in derby/lib.
        for _, game in ipairs({ "pine-links", "pine-lanes" }) do
            T.ok(not fs.exists("/arcade/" .. game .. "/lib/big.lua"), game .. " keeps no copy of its own")
            local env = setmetatable({}, { __index = _G })
            env.require, env.package = dofile("/rom/modules/main/cc/require.lua").make(env, "/arcade/" .. game)
            env.package.path = env.package.path .. ";/arcade/derby/?.lua;/arcade/?.lua"
            for _, m in ipairs({ "lib.big", "lib.mascots" }) do
                T.ok(type(env.require(m)) == "table", game .. " loads " .. m)
            end
        end
        -- Room to spare on CC:Tweaked's default 1,000,000-byte disk (Austen hit "out of space").
        T.ok(fs.getFreeSpace("/") >= 130000, "free space " .. fs.getFreeSpace("/"))
        T.ok(not fs.exists("/house-config.json"), "not joined to the house: free play")
        T.ok(read("/startup.lua"):find(STARTUP, 1, true), read("/startup.lua"))
        T.ok(fs.exists(HOME), "installer kept for updates")
        local state = readJSON("/.install.json")
        T.eq(state.role_key, "arcade", "role saved")
        T.eq(state.version, read("/src/install/version.txt"):match("%x+"), "version saved")
        T.ok(state.files["/arcade/pinearcade.lua"], "files tracked")
        local get = readJSON("/arcade/.get.json")
        T.ok(get.catalog.pinearcade and get.catalog.pinewords and not get.catalog.pineslots and not get.catalog.race,
            "Pine Arcade sees the free play games only")
        T.ok(screenHas("It checks for updates each time it starts."), __screen.text())
        shot("4-arcade-done")
    end },

    { "install faceball: a Pine Face computer that starts the game on boot", function(T)
        computer()
        T.ok(shell.run(ROOT, "faceball", "--no-run"), "installer ran:\n" .. __screen.text())
        T.ok(fs.exists("/arcade/pine-face/face.lua"), "Pine Face installed")
        T.ok(not fs.exists("/arcade/pinearcade.lua") and not fs.exists("/arcade/attract.lua"), "no arcade menu or attract mode")
        T.ok(read("/startup.lua"):find(STARTUP, 1, true), read("/startup.lua"))
        local state = readJSON("/.install.json")
        T.eq(state.role_key, "faceball", "role saved")
        T.eq(state.start.run, "/arcade/pine-face/face.lua", "boots straight into Pine Face")
        T.ok(fs.getFreeSpace("/") >= 500000, "plenty of room: " .. fs.getFreeSpace("/"))
    end },

    { "install pine500: a driving game computer that starts the game on boot", function(T)
        computer()
        T.ok(shell.run(ROOT, "pine500", "--no-run"), "installer ran:\n" .. __screen.text())
        T.ok(fs.exists("/arcade/pine500.lua") and fs.exists("/arcade/derby/scene.lua"), "Pine 500 and the race scenery installed")
        T.ok(not fs.exists("/arcade/pinearcade.lua") and not fs.exists("/arcade/house.lua"), "no arcade menu or house")
        T.ok(read("/startup.lua"):find(STARTUP, 1, true), read("/startup.lua"))
        local state = readJSON("/.install.json")
        T.eq(state.role_key, "pine500", "role saved")
        T.eq(state.start.run, "/arcade/pine500.lua", "boots straight into Pine 500")
        T.ok(fs.getFreeSpace("/") >= 500000, "plenty of room: " .. fs.getFreeSpace("/"))
    end },

    { "install pine500tv: a spectator screen that only watches", function(T)
        computer()
        T.ok(shell.run(ROOT, "pine500tv", "--no-run"), "installer ran:\n" .. __screen.text())
        local state = readJSON("/.install.json")
        T.eq(state.start.run, "/arcade/pine500.lua", "starts Pine 500")
        T.eq(state.start.args[1], "--watch", "as a spectator screen")
        T.ok(fs.exists("/arcade/pine500/tv.lua"), "camera director installed")
    end },

    { "every file is checked: a cut-off download stops the install and changes nothing", function(T)
        computer({ bad = function(url) if url:find("pinearcade.lua", 1, true) then return "-- cut off" end end })
        put("/startup.lua", "print('mine')")
        local ok = shell.run(ROOT, "arcade", "--no-run")
        T.ok(not ok, "reports failure")
        T.ok(screenHas("INSTALL STOPPED"), __screen.text())
        T.ok(screenHas("Nothing was changed."), __screen.text())
        T.ok(not fs.exists("/arcade"), "no files written")
        T.eq(read("/startup.lua"), "print('mine')", "startup untouched")
        local tries = 0
        for _, u in ipairs(__asked) do if u:find("pinearcade.lua", 1, true) then tries = tries + 1 end end
        T.eq(tries, 4, "tried the file 4 times")
    end },

    { "pinned: every file comes from one commit when GitHub's API answers", function(T)
        computer({ pin = true })
        T.ok(shell.run(ROOT, "factory", "--no-run"), "installer ran")
        T.ok(#__pinned >= 14, "files from the pinned commit: " .. #__pinned)
        for _, u in ipairs(__asked) do T.ok(not u:find("/main/", 1, true) and not u:find("/release/", 1, true), "only the pinned commit: " .. u) end
    end },

    { "install factory: starts right away; Q quits", function(T)
        computer()
        T.ok(shell.run(ROOT, "factory"), "installer ran")
    end, script = {
        function()
            assert(fs.exists("/factory-manager/genie.lua"), "genie installed")
            assert(fs.exists("/factory-manager/vault/scene.lua"), "vault page installed")
            assert(readJSON("/.install.json").role_key == "factory", "remembered")
            assert(screenHas("FACTORY MANAGER"), __screen.text())
        end,
        { "char", "q" },
        function() assert(shell.resolveProgram("fm"), "fm command") end,
    } },

    { "old name genie installs the factory role", function(T)
        computer()
        T.ok(shell.run(ROOT, "genie", "--no-run"), "installer ran")
        T.eq(readJSON("/.install.json").role_key, "factory", "factory role")
    end },

    { "boot: up to date starts at once", function(T)
        computer()
        T.ok(shell.run(ROOT, "factory", "--no-run"), "installed")
        _G.__asked = {}
        T.ok(boot(), "booted")
    end, script = { 3,
        function()
            assert(#__asked == 1 and __asked[1]:find("version.txt", 1, true), "one small check: " .. table.concat(__asked, " "))
            assert(screenHas("FACTORY MANAGER"), __screen.text())
        end,
        { "char", "q" },
    } },

    { "boot: a newer version downloads only what changed", function(T)
        computer()
        T.ok(shell.run(ROOT, "factory", "--no-run"), "installed")
        -- pretend this computer has last week's version: one file differs
        local state = readJSON("/.install.json")
        state.version = "000000000000"
        state.files["/factory-manager/data.lua"].sum = 1
        put("/.install.json", textutils.serializeJSON(state))
        put("/factory-manager/data.lua", "-- old")
        put("/.factory-manager", "{ watch = {} }")
        _G.__asked = {}
        T.ok(boot(), "booted")
    end, script = { 3,
        function()
            assert(read("/factory-manager/data.lua") == read("/src/factory-manager/data.lua"), "updated")
            assert(read("/.factory-manager") == "{ watch = {} }", "settings kept")
            local files = 0
            for _, u in ipairs(__asked) do if u:find("factory-manager/", 1, true) then files = files + 1 end end
            assert(files == 1, "one file downloaded: " .. files)
            assert(readJSON("/.install.json").version ~= "000000000000", "version saved")
        end,
        { "char", "q" },
    } },

    { "boot: offline starts anyway", function(T)
        computer()
        T.ok(shell.run(ROOT, "factory", "--no-run"), "installed")
        computer({ offline = true })
        T.ok(boot(), "booted")
    end, script = { 3,
        function() assert(screenHas("FACTORY MANAGER"), "started offline:\n" .. __screen.text()) end,
        { "char", "q" },
    } },

    { "boot: GitHub serving a stale file keeps the old version and starts", function(T)
        computer()
        T.ok(shell.run(ROOT, "factory", "--no-run"), "installed")
        local state = readJSON("/.install.json")
        state.version = "000000000000"
        state.files["/factory-manager/view.lua"].sum = 1
        put("/.install.json", textutils.serializeJSON(state))
        computer({ bad = function(url) if url:find("view.lua", 1, true) then return "-- stale" end end })
        T.ok(boot(), "booted")
    end, script = { 30,
        function()
            assert(read("/factory-manager/view.lua") == read("/src/factory-manager/view.lua"), "old file kept")
            assert(readJSON("/.install.json").version == "000000000000", "still the old version")
            assert(screenHas("FACTORY MANAGER"), __screen.text())
        end,
        { "char", "q" },
    } },

    { "updates off: no check at boot", function(T)
        computer()
        T.ok(shell.run(ROOT, "factory", "--no-run"), "installed")
        local state = readJSON("/.install.json"); state.auto = false
        put("/.install.json", textutils.serializeJSON(state))
        _G.__asked = {}
        T.ok(boot(), "booted")
    end, script = { 3,
        function() assert(#__asked == 0, "asked nothing: " .. table.concat(__asked, " ")) end,
        { "char", "q" },
    } },

    { "install casino, cashier: joins the house; job typed by number", function(T)
        computer()
        __devices.modem_0 = { types = { "modem" }, methods = { isWireless = function() return false end } }
        -- Austen's cashier: an empty drawer on each side of the computer, nothing to type.
        for _, side in ipairs({ "left", "right" }) do
            __devices[side] = { types = { "functionalstorage:oak_1", "inventory" }, methods = {
                list = function() return {} end, pushItems = function() return 0 end, getItemDetail = function() return nil end } }
        end
        -- No bank ID question (the bank advertises itself) and no storage questions.
        _G.__answers = {}
        T.ok(shell.run(ROOT, "casino", "--no-run"), "installer ran")
    end, script = {
        { "char", "4" },
        function()
            local c = readJSON("/house-config.json")
            assert(c and c.role == "cashier" and c.host == nil and c.modem == "modem_0", textutils.serializeJSON(c or {}))
            assert(c.storage == "left" and c.intake == "left" and c.payout == "right", textutils.serializeJSON(c))
            local state = readJSON("/.install.json")
            assert(state.role_key == "casino" and state.job == "cashier", textutils.serializeJSON(state))
            assert(state.start.run == "house" and state.start.args[1] == "cashier", "starts the cashier")
            assert(fs.exists("/arcade/house.lua"), "house installed")
            assert(not fs.exists("/arcade/pineslots.lua"), "only what the cashier needs")
            shot("5-casino-cashier")
        end,
    } },

    { "install casino, cabinet: fits a 1 MB computer without Lanes or Links", function(T)
        computer()
        _G.__answers = { "" }
        T.ok(shell.run(ROOT, "casino", "cabinet", "--no-run"), "installer ran:\n" .. __screen.text() .. "\nFREE " .. fs.getFreeSpace("/"))
        for _, f in ipairs({ "pineslots.lua", "pinejack.lua", "pinebox.lua", "race.lua", "house.lua", "pine-face/face.lua", "pinewords.lua" }) do
            T.ok(fs.exists("/arcade/" .. f), "installed " .. f)
        end
        -- Austen: the cabinet leaves out bowling and golf (they are on Arcade computers).
        -- Pine Ball and Pine Dungeon are gone from every role (Austen, 2026-12-03).
        for _, f in ipairs({ "pine-lanes/bowl.lua", "pine-links/golf.lua", "pine-ball/ball.lua", "pine-dungeon/dungeon.lua" }) do
            T.ok(not fs.exists("/arcade/" .. f), "left out " .. f)
        end
        T.ok(fs.getFreeSpace("/") >= 150000, "free space " .. fs.getFreeSpace("/"))
    end },

    { "install update from the older installer: same job, house kept, no questions", function(T)
        computer()
        __devices.modem_0 = { types = { "modem" }, methods = { isWireless = function() return false end } }
        put("/.install.json", '{"profile":"casino","role":"kiosk","host":3}')
        put("/house-config.json", '{"role":"station","modem":"modem_0","host":3}')
        put("/startup.lua", "print('mine')")
        T.ok(shell.run(ROOT, "update", "--no-run"), "update ran")
        T.ok(fs.exists("/arcade/race.lua"), "race installed")
        T.eq(readJSON("/house-config.json").host, 3, "house config kept")
        local state = readJSON("/.install.json")
        T.eq(state.job, "kiosk", "kiosk kept")
        T.eq(state.start.args[1], "station", "starts the betting kiosk")
        T.eq(read("/startup.lua.bak"), "print('mine')", "the old startup is kept")
        T.ok(read("/startup.lua"):find(STARTUP, 1, true), "ours now")
    end },

    { "channels: new computers follow release, older ones and --early follow main", function(T)
        local function asked(word)
            for _, u in ipairs(__asked) do if u:find(word, 1, true) then return true end end
            return false
        end
        computer({ pin = true })
        T.ok(shell.run(ROOT, "factory", "--no-run"), "installed")
        T.eq(readJSON("/.install.json").channel, "release", "a new computer waits for releases")
        T.ok(asked("/commits/release") and not asked("/commits/main"), "asks for the release")
        -- An install from before channels existed.
        local state = readJSON("/.install.json")
        state.channel, state.version = nil, "000000000000"
        put("/.install.json", textutils.serializeJSON(state))
        computer({ pin = true })
        T.ok(shell.run(HOME, "update"), "updated")
        T.eq(readJSON("/.install.json").channel, "main", "an older computer stays on main")
        T.ok(asked("/commits/main") and not asked("/release"), "asks only main")
        computer({ pin = true })
        T.ok(shell.run(ROOT, "arcade", "--early", "--no-run"), "installed early")
        T.eq(readJSON("/.install.json").channel, "main", "--early follows main")
        T.eq(readJSON("/arcade/.get.json").base, "https://raw.githubusercontent.com/Arcadesys/cc-binaries/main", "get follows it too")
    end },

    { "admin: the updates button goes on, off, every change, on", function(T)
        computer()
        T.ok(shell.run(ROOT, "factory", "--no-run"), "installed")
        T.ok(shell.run(HOME), "admin ran")
        local state = readJSON("/.install.json")
        T.eq(state.channel, "release", "back on releases"); T.eq(state.auto, true, "still on")
    end, script = {
        function() assert(screenHas("UPDATES ARE ON"), __screen.text()) end,
        { "char", "3" },
        function() assert(screenHas("UPDATES ARE OFF"), __screen.text()) end,
        { "char", "3" },
        function()
            assert(screenHas("UPDATES: EVERY CHANGE"), __screen.text())
            assert(readJSON("/.install.json").channel == "main", "follows main")
        end,
        { "char", "3" },
        function() assert(screenHas("UPDATES ARE ON"), __screen.text()) end,
        { "char", "q" },
    } },

    { "install update: newest files, no questions", function(T)
        computer()
        T.ok(shell.run(ROOT, "factory", "--no-run"), "installed")
        local state = readJSON("/.install.json")
        state.version = "000000000000"; state.files["/factory-manager/fm.lua"].sum = 1
        put("/.install.json", textutils.serializeJSON(state))
        T.ok(shell.run(HOME, "update"), "update ran")
        T.ok(screenHas("Updated 1 file"), __screen.text())
    end },

    { "a new role removes the old role's files and keeps settings", function(T)
        computer()
        T.ok(shell.run(ROOT, "factory", "--no-run"), "factory")
        put("/.factory-manager", "{ watch = {} }")
        T.ok(shell.run(HOME, "disco", "--no-run"), "disco")
        T.ok(not fs.exists("/factory-manager/fm.lua"), "factory files removed")
        T.ok(fs.exists("/wallpapers/wallpaper.lua"), "disco installed")
        T.eq(read("/.factory-manager"), "{ watch = {} }", "settings kept")
        T.ok(fs.exists(HOME), "installer kept")
    end },

    { "a full disk says so and changes nothing", function(T)
        computer()
        put("/big.dat", ("x"):rep(fs.getFreeSpace("/") - 100000))
        local ok = shell.run(ROOT, "casino", "cabinet", "--no-run")
        T.ok(not ok, "reports failure")
        T.ok(screenHas("Not enough disk space"), __screen.text())
        T.ok(not fs.exists("/arcade"), "nothing written")
    end },

    { "a nearly full disk: an install fits, or changes nothing, but never stops halfway", function(T)
        -- Austen's computer (2026-12-23): 127 of 127 files downloaded, then "Out of space".
        local fits, refused = 0, 0
        for left = 840000, 880000, 2500 do
            __disk.wipe(); computer()
            put("/big.dat", ("x"):rep(fs.getFreeSpace("/") - left))
            local ok = shell.run(ROOT, "arcade", "--no-run")
            T.ok(not screenHas("Out of space"), "at " .. left .. ":\n" .. __screen.text())
            if ok then
                fits = fits + 1
                T.eq(readJSON("/.install.json").role_key, "arcade", "finished at " .. left)
            else
                refused = refused + 1
                T.ok(screenHas("Not enough disk space"), "at " .. left .. ":\n" .. __screen.text())
                T.ok(screenHas("/big.dat"), "names what fills the disk:\n" .. __screen.text())
                T.ok(not fs.exists("/arcade"), "nothing written at " .. left)
                if refused == 1 then shot("full-disk") end
            end
        end
        T.ok(fits > 0 and refused > 0, "both sides tried: " .. fits .. " fit, " .. refused .. " refused")
    end },

    { "a nearly full disk: an update never stops halfway, with or without a saved version", function(T)
        local saved, without = 0, 0
        for left = 210000, 270000, 2000 do
            __disk.wipe(); computer()
            T.ok(shell.run(ROOT, "factory", "--no-run"), "factory")
            local state = readJSON("/.install.json")
            state.version = "0123456789ab"
            for _, f in pairs(state.files) do f.sum = 1 end
            put("/.install.json", textutils.serializeJSON(state))
            put("/big.dat", ("x"):rep(fs.getFreeSpace("/") - left))
            T.ok(shell.run(HOME, "update"), "at " .. left .. ":\n" .. __screen.text())
            T.ok(screenHas("Updated "), "at " .. left .. ":\n" .. __screen.text())
            if fs.exists("/.install-prev/state.json") then saved = saved + 1 else without = without + 1 end
        end
        T.ok(saved > 0 and without > 0, "both sides tried: " .. saved .. " saved, " .. without .. " without")
    end },

    { "a new role may use the room of the old role's saved version", function(T)
        computer()
        T.ok(shell.run(ROOT, "vault", "--no-run"), "vault:\n" .. __screen.text())
        for _, size in ipairs({ 150000, 155000, 300000 }) do
            put("/.install-prev/old.lua", ("x"):rep(size))
            put("/.install-prev/state.json", "{}")
            T.ok(shell.run(HOME, "arcade", "--no-run"), "arcade over " .. size .. ":\n" .. __screen.text())
            T.ok(not fs.exists("/.install-prev"), "old version cleared")
            T.ok(shell.run(HOME, "vault", "--no-run"), "back to vault:\n" .. __screen.text())
        end
    end },

    { "turtle: refused on a computer; on a turtle it installs, labels, holds updates mid-job", function(T)
        computer()
        T.ok(not shell.run(ROOT, "turtle", "--no-run"), "refused on a computer")
        T.ok(screenHas("runs on turtles"), __screen.text())
        _G.turtle = {}
        put("/startup.lua", 'shell.run("boot.lua")\n')
        T.ok(shell.run(ROOT, "turtle", "--no-run"), "installed on a turtle:\n" .. __screen.text())
        _G.turtle = nil
        T.ok(fs.exists("/turtleos/lib/jobs.lua") and fs.exists("/boot.lua"), "TurtleOS files")
        T.ok(os.getComputerLabel(), "labelled")
        put("/.turtleos/autorun", "{}")
        local state = readJSON("/.install.json"); state.start = { run = "/noop.lua" }
        put("/.install.json", textutils.serializeJSON(state)); put("/noop.lua", "")
        _G.__asked = {}
        T.ok(boot(), "booted")
        T.eq(#__asked, 0, "no update while a job is saved")
    end },

    { "install arcade --game: a one-game cabinet boots into attract mode", function(T)
        computer()
        T.ok(shell.run(ROOT, "arcade", "--no-run", "--game", "pinelanes"), "installer ran")
        T.ok(fs.exists("/arcade/attract.lua") and fs.exists("/arcade/attract/demos/pinelanes.lua"), "attract mode installed")
        T.eq(readJSON("/arcade/.get.json").boot, "pinelanes", "the cabinet plays Pine Lanes")
        T.ok(screenHas("in attract mode"), __screen.text())
    end },

    { "get boot on a managed arcade keeps the update check in startup", function(T)
        computer()
        T.ok(shell.run(ROOT, "arcade", "--no-run"), "installed")
        local before = read("/startup.lua")
        shell.setDir("/arcade")
        T.ok(shell.run("/arcade/get.lua", "boot", "pinewords"), "get boot")
        shell.setDir("")
        T.eq(read("/startup.lua"), before, "startup kept")
        T.eq(readJSON("/arcade/.get.json").boot, "pinewords", "choice saved for the next start")
    end },

    { "a cabinet that played only Wordle still starts it after the rename", function(T)
        computer()
        T.ok(shell.run(ROOT, "arcade", "--no-run"), "installed")
        local function put(path, v) local f = fs.open(path, "w"); f.write(textutils.serializeJSON(v)); f.close() end
        local g = readJSON("/arcade/.get.json")
        g.boot, g.startup = "wordle", true
        put("/arcade/.get.json", g)
        local s = readJSON("/.install.json")
        s.version = "older"
        put("/.install.json", s)
        T.ok(shell.run("/cc/install.lua", "update"), "updated")
        g = readJSON("/arcade/.get.json")
        T.eq(g.boot, "pinewords", "the same game under its new name")
        T.eq(g.catalog.pinewords.title, "Pine Words", "new title")
        for _, n in ipairs(g.programs) do T.ok(n ~= "wordle", "the old name is not in the menu") end
        T.ok(shell.run("/arcade/get.lua", "boot", "wordle"), "the old word still works")
        T.eq(readJSON("/arcade/.get.json").boot, "pinewords", "and means Pine Words")
    end },

    { "a branch install stays on that branch for updates", function(T)
        computer({ pin = true })
        T.ok(shell.run(ROOT, "factory", "--base", "https://raw.githubusercontent.com/Arcadesys/cc-binaries/main", "--no-run"), "installer ran")
        T.eq(#__pinned, 0, "a chosen source is used as given")
        T.eq(readJSON("/.install.json").base, "https://raw.githubusercontent.com/Arcadesys/cc-binaries/main", "remembers it")
    end },

    { "old one-liner: install arcade race --startup still uses get.lua", function(T)
        computer()
        T.ok(shell.run(ROOT, "arcade", "race", "--startup"), "installer ran")
        T.ok(fs.exists("/arcade/race.lua"), "race installed")
        T.ok(not fs.exists("/.install.json"), "not a role install")
    end },

    { "boot: A opens the admin menu; Q starts the program", function(T)
        computer()
        T.ok(shell.run(ROOT, "factory", "--no-run"), "installed")
        T.ok(boot(), "booted")
    end, script = {
        { "char", "a" },
        function()
            for _, word in ipairs({ "ADMIN: FACTORY", "UPDATE NOW", "CHANGE WHAT IT IS", "UPDATES ARE ON", "SET ADMIN PIN", "INFO", "REMOVE EVERYTHING", "Q starts it" }) do
                assert(screenHas(word), word .. ":\n" .. __screen.text())
            end
            assert(not screenHas("CASINO JOB") and not screenHas("GO BACK"), __screen.text())
            shot("6-admin")
        end,
        { "char", "q" },
        function() assert(screenHas("FACTORY MANAGER"), __screen.text()) end,
        { "char", "q" },
    } },

    { "install on an installed computer: admin menu; updates off; info", function(T)
        computer()
        T.ok(shell.run(ROOT, "factory", "--no-run"), "installed")
        T.ok(shell.run(HOME), "admin ran")
        T.eq(readJSON("/.install.json").auto, false, "updates off saved")
    end, script = {
        { "char", "3" },
        function() assert(screenHas("UPDATES ARE OFF"), __screen.text()) end,
        { "char", "5" },
        function()
            for _, word in ipairs({ "ABOUT THIS COMPUTER", "Version:", "OFF", "Disk free:" }) do
                assert(screenHas(word), word .. ":\n" .. __screen.text())
            end
        end,
        { "char", "x" },
        { "char", "q" },
    } },

    { "casino offers a PIN; the admin menu and a new role need it", function(T)
        computer()
        __devices.modem_0 = { types = { "modem" }, methods = { isWireless = function() return false end } }
        _G.__answers = { "1234", "1234" }
        -- Austen's cashier: an empty drawer on each side of the computer, nothing to type.
        for _, side in ipairs({ "left", "right" }) do
            __devices[side] = { types = { "functionalstorage:oak_1", "inventory" }, methods = {
                list = function() return {} end, pushItems = function() return 0 end, getItemDetail = function() return nil end } }
        end
        T.ok(shell.run(ROOT, "casino", "cashier", "--no-run"), "installed")
        T.ok(readJSON("/.install.json").pin, "PIN saved")
        -- No value anywhere in the file is the PIN as typed. (A plain text search
        -- would also hit file sizes such as 12349 in the install record.)
        local function plain(v)
            if v == "1234" or v == 1234 then return true end
            if type(v) == "table" then for _, x in pairs(v) do if plain(x) then return true end end end
            return false
        end
        T.ok(not plain(readJSON("/.install.json")), "not saved as typed")
        _G.__answers = { "1", "2", "3" }
        T.ok(shell.run(HOME), "ran")
        T.ok(screenHas("No admin menu without the PIN."), __screen.text())
        _G.__answers = { "9", "9", "9" }
        T.ok(not shell.run(HOME, "disco", "--no-run"), "refused")
        T.ok(screenHas("Wrong PIN"), __screen.text())
        T.eq(readJSON("/.install.json").role_key, "casino", "unchanged")
        _G.__answers = { "1234" }
        T.ok(shell.run(HOME, "--no-run"), "admin ran")
    end, script = {
        function() assert(screenHas("ADMIN: CASINO: CASHIER"), __screen.text()) end,
        { "char", "q" },
    } },

    { "admin: change casino job from cashier to kiosk, same house bank", function(T)
        computer()
        __devices.modem_0 = { types = { "modem" }, methods = { isWireless = function() return false end } }
        _G.__answers = { "" }
        -- Austen's cashier: an empty drawer on each side of the computer, nothing to type.
        for _, side in ipairs({ "left", "right" }) do
            __devices[side] = { types = { "functionalstorage:oak_1", "inventory" }, methods = {
                list = function() return {} end, pushItems = function() return 0 end, getItemDetail = function() return nil end } }
        end
        T.ok(shell.run(ROOT, "casino", "cashier", "--no-run"), "installed")
        T.ok(shell.run(HOME, "--no-run"), "admin ran")
        local c = readJSON("/house-config.json")
        T.ok(c, "house config:\n" .. __screen.text())
        T.ok(c.role == "station" and c.host == nil, textutils.serializeJSON(c))
        T.eq(readJSON("/house-config.json.old").role, "cashier", "old settings kept")
        local state = readJSON("/.install.json")
        T.eq(state.job, "kiosk", "kiosk now")
        T.ok(fs.exists("/arcade/race.lua"), "race installed")
        T.ok(not screenHas("PAIR WITH HOUSE BANK"), "no pairing step: " .. __screen.text())
    end, script = {
        function() assert(screenHas("CHANGE CASINO JOB"), __screen.text()) end,
        { "char", "3" },
        function() assert(screenHas("CASINO: WHAT IS THIS COMPUTER?"), __screen.text()) end,
        { "char", "3" },
    } },

    { "admin: go back to the last version; updates then skip the bad one", function(T)
        computer()
        T.ok(shell.run(ROOT, "factory", "--no-run"), "installed")
        local state = readJSON("/.install.json")
        state.version = "000000000000"; state.files["/factory-manager/data.lua"].sum = 1
        put("/.install.json", textutils.serializeJSON(state))
        put("/factory-manager/data.lua", "-- old")
        T.ok(shell.run(HOME, "update"), "updated")
        T.eq(read("/factory-manager/data.lua"), read("/src/factory-manager/data.lua"), "new file")
        T.ok(fs.exists("/.install-prev/state.json"), "old version kept")
        local new = readJSON("/.install.json").version
        T.ok(shell.run(HOME, "--no-run"), "admin ran")
        T.eq(read("/factory-manager/data.lua"), "-- old", "old file back")
        state = readJSON("/.install.json")
        T.eq(state.version, "000000000000", "old version")
        T.eq(state.skip, new, "skips the taken-back version")
        T.ok(not fs.exists("/.install-prev"), "backup used up")
        T.ok(shell.run(HOME, "update"), "update ran")
        T.ok(screenHas("Staying on version 000000000000"), __screen.text())
        T.eq(read("/factory-manager/data.lua"), "-- old", "still old")
    end, script = {
        function() assert(screenHas("GO BACK TO LAST VERSION"), __screen.text()) end,
        { "char", "4" },
        function() assert(screenHas("Back on version 000000000000"), __screen.text()) end,
        { "char", "x" },
        { "char", "q" },
    } },

    { "two quick crashes after an update go back to the last version", function(T)
        computer()
        T.ok(shell.run(ROOT, "factory", "--no-run"), "installed")
        put("/ok.lua", "print('old version ran')")
        put("/crash.lua", "error('boom', 0)")
        local state = readJSON("/.install.json")
        state.version = "000000000000"; state.files["/factory-manager/data.lua"].sum = 1
        state.start = { run = "/ok.lua" }
        put("/.install.json", textutils.serializeJSON(state))
        put("/factory-manager/data.lua", "-- old")
        T.ok(shell.run(HOME, "update"), "updated")
        state = readJSON("/.install.json"); state.start = { run = "/crash.lua" }
        put("/.install.json", textutils.serializeJSON(state))
        boot()
        T.eq(readJSON("/.install.json").crashes, 1, "one crash counted")
        T.eq(read("/factory-manager/data.lua"), read("/src/factory-manager/data.lua"), "still new after one")
        boot()
        T.ok(screenHas("old version ran"), __screen.text())
        T.eq(read("/factory-manager/data.lua"), "-- old", "went back")
        state = readJSON("/.install.json")
        T.eq(state.version, "000000000000", "old version")
        T.eq(state.crashes, nil, "count cleared")
    end },

    { "Ctrl+T is not a crash", function(T)
        computer()
        T.ok(shell.run(ROOT, "factory", "--no-run"), "installed")
        local state = readJSON("/.install.json"); state.auto = false; state.start = { run = "/stop.lua" }
        put("/.install.json", textutils.serializeJSON(state))
        put("/stop.lua", "error('Terminated', 0)")
        boot()
        T.eq(readJSON("/.install.json").crashes, nil, "not counted")
    end },

    { "admin: remove everything keeps settings", function(T)
        computer()
        T.ok(shell.run(ROOT, "factory", "--no-run"), "installed")
        put("/.factory-manager", "{ watch = {} }")
        T.ok(shell.run(HOME, "--no-run"), "admin ran")
        for _, p in ipairs({ "/factory-manager/fm.lua", "/startup.lua", "/.install.json", HOME, "/factory-manager" }) do
            T.ok(not fs.exists(p), "removed " .. p)
        end
        T.eq(read("/.factory-manager"), "{ watch = {} }", "settings kept")
        T.ok(screenHas("REMOVED"), __screen.text())
    end, script = {
        { "char", "6" },
        function() assert(screenHas("REMOVE EVERYTHING?") and screenHas("NO, KEEP IT"), __screen.text()) end,
        { "char", "2" },
    } },

    { "install theater: Pine Tube, asks for the converter and checks it", function(T)
        computer()
        local get = http.get
        http.get = function(url, ...)
            if tostring(url):find("10.0.0.5:8460", 1, true) then
                __asked[#__asked + 1] = url
                return { readAll = function() return '{"pinetube":1,"yt_dlp":true}' end, close = function() end }
            end
            return get(url, ...)
        end
        settings.unset("pinetube.server")
        _G.__answers = { "10.0.0.5:8460/" }
        T.ok(shell.run(ROOT, "theater", "--no-run"), "installer ran")
        for _, f in ipairs({ "tube.lua", "views.lua", "bigtext.lua", "vendor/Pine3D.lua", "vendor/betterblittle.lua" }) do
            T.ok(fs.exists("/pinetube/" .. f), "installed " .. f)
        end
        T.eq(settings.get("pinetube.server"), "http://10.0.0.5:8460", "address saved, http:// added, slash dropped")
        local knocked = false
        for _, u in ipairs(__asked) do if u == "http://10.0.0.5:8460/health" then knocked = true end end
        T.ok(knocked, "knocked on the converter")
        local state = readJSON("/.install.json")
        T.eq(state.role_key, "theater", "role saved")
        T.eq(state.start.run, "/pinetube/tube.lua", "starts Pine Tube")
        T.eq(state.start.args[1], "theater", "in theater mode")
        T.eq(shell.aliases().tube, "/pinetube/tube.lua", "tube command")
        shot("5-theater-done")
        -- The admin menu can change the address; an address that doesn't answer is kept, with a warning.
        _G.__answers = { "10.0.0.9:8460" }
        T.ok(shell.run(HOME, "--no-run"), "admin ran")
        T.eq(settings.get("pinetube.server"), "http://10.0.0.9:8460", "new address saved")
    end, script = {
        function()
            assert(screenHas("SET CONVERTER ADDRESS") and screenHas("Now: http://10.0.0.5:8460"), __screen.text())
            shot("6-theater-admin")
            os.queueEvent("mouse_click", 1, 10, row("SET CONVERTER ADDRESS"))
        end,
        function()
            assert(screenHas("Couldn't reach it") and screenHas("Saved anyway"), __screen.text())
            shot("7-theater-unreachable")
        end,
        { "char", "x" },
        function() assert(screenHas("ADMIN: THEATER"), __screen.text()) end,
        { "char", "q" },
    } },

    { "install tube: the old name finds THEATER; Enter skips the address", function(T)
        computer()
        settings.unset("pinetube.server")
        _G.__answers = { "" }
        T.ok(shell.run(ROOT, "tube", "--no-run"), "installer ran")
        T.eq(readJSON("/.install.json").role_key, "theater", "same role")
        T.eq(settings.get("pinetube.server"), nil, "nothing saved")
    end },

    { "help lists the roles", function(T)
        computer()
        T.ok(shell.run(ROOT, "list"), "ran")
        for _, k in ipairs({ "install factory", "install turtle", "install arcade", "install casino", "install disco", "install theater", "install update" }) do
            T.ok(screenHas(k), k)
        end
    end },
}
