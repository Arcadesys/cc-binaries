-- Factory Manager: the "Do you have...?" search and the Storage Vault page.
-- Run with: python3 factory-manager/tests/ccsim.py
-- tests/shots.py runs this file too and saves the monitor as pictures.
local Search = assert(loadfile("/src/factory-manager/search.lua", nil, _ENV))()
local INSTALLER = "/src/factory-manager/install.lua"

local ITEMS = {
    { "minecraft:cobblestone", "Cobblestone", 1843200 }, { "minecraft:iron_ingot", "Iron Ingot", 48210 },
    { "minecraft:iron_ore", "Iron Ore", 3100 }, { "minecraft:raw_iron", "Raw Iron", 920 },
    { "minecraft:redstone", "Redstone", 31900 }, { "minecraft:diamond", "Diamond", 2304 },
    { "mekanism:ingot_osmium", "Osmium Ingot", 12750 }, { "minecraft:oak_log", "Oak Log", 8800 },
    { "mysticalagriculture:inferium_essence", "Inferium Essence", 650000 }, { "minecraft:coal", "Coal", 5120 },
    { "minecraft:glass", "Glass", 3400 }, { "minecraft:emerald", "Emerald", 410 },
    { "allthemodium:allthemodium_ingot", "Allthemodium Ingot", 96 },
}

local function items()
    local out = {}
    for i, it in ipairs(ITEMS) do out[i] = { name = it[1], label = it[2], count = it[3] } end
    return out
end

-- An 8x6 Advanced Monitor wall (164x81 at the sharpest text size) and an
-- ATM10-style RS Bridge (Advanced Peripherals 0.8: getMaxItemStorage).
local function factory()
    local mon = __newScreen(82, 40, true)
    local base = { 82, 40 }
    -- Like CC:Tweaked: a text size that changes the size queues monitor_resize.
    mon.scaleCalls = 0
    mon.setTextScale = function(s)
        mon.scaleCalls = mon.scaleCalls + 1
        local w, h = mon.getSize()
        mon.scale = s
        mon.resize(math.floor(base[1] / s), math.floor(base[2] / s))
        local nw, nh = mon.getSize()
        if nw ~= w or nh ~= h then os.queueEvent("monitor_resize", "monitor_0") end
    end
    local scan = 0
    _G.__devices = {
        rs_bridge_0 = { types = { "rs_bridge" }, methods = {
            isOnline = function() return true end,
            getItems = function()
                scan = scan + 1
                local out = {}
                for i, it in ipairs(ITEMS) do
                    local n = it[3]
                    if i == 2 then n = n + (scan - 1) * 640 end -- iron keeps coming in
                    out[i] = { name = it[1], displayName = it[2], count = n }
                end
                return out
            end,
            -- The genie: hand items out into a chest. AP 0.8 (ATM10) is
            -- exportItem(target, filter): a peripheral name or "@side".
            exportItem = function(target, filter)
                if type(target) ~= "string" then error("bad argument #1 (string expected, got " .. type(target) .. ")") end
                if type(filter) ~= "table" then error("bad argument #2 (table expected)") end
                _G.__exports = _G.__exports or {}
                _G.__exports[#_G.__exports + 1] = { name = filter.name, count = filter.count, target = target }
                if _G.__chestFull then return 0, "Not enough space in target" end
                return filter.count
            end,
            getUsedItemStorage = function() return 2900000 end,
            getMaxItemStorage = function() return 4096000 end,
        } },
        monitor_0 = { types = { "monitor" }, obj = mon },
        ["minecraft:chest_0"] = { types = { "minecraft:chest", "inventory" }, methods = {
            size = function() return 27 end, list = function() return {} end,
        } },
    }
    return mon
end

local function find(mon, word)
    local w, h = mon.getSize()
    for y = 1, h do
        local x = mon.line(y):find(word, 1, true)
        if x then return x, y end
    end
end
local function tap(mon, word)
    local x, y = find(mon, word)
    assert(x, "no " .. word .. " on the monitor:\n" .. mon.text())
    os.queueEvent("monitor_touch", "monitor_0", x + math.floor(#word / 2), y)
end
local function shot(mon, name)
    _G.__shots = _G.__shots or {}
    local w, h = mon.getSize()
    local cells = {}
    for y = 1, h do for x = 1, w do
        local c = mon.cells[y * 1000 + x] or { " ", 1, 32768 }
        cells[#cells + 1] = { string.byte(c[1]), c[2], c[3] }
    end end
    _G.__shots[#_G.__shots + 1] = { name = name, w = w, h = h, cells = cells }
end
local function wait(n)
    local out = {}
    for i = 1, n do out[i] = function() end end
    return table.unpack(out)
end

local mon
local calls
-- A fingerprint of everything on the monitor, to see whether it moved.
local function picture(m)
    local w, h = m.getSize()
    local out = {}
    for y = 1, h do for x = 1, w do
        local c = m.cells[y * 1000 + x] or { " ", 0, 0 }
        out[#out + 1] = c[1] .. c[2] .. "/" .. c[3]
    end end
    return table.concat(out, ",")
end
local frames = {}
return {
    { "the vault keeps moving between readings", function(T)
        mon = factory()
        T.ok(shell.run(INSTALLER, "--no-run"), "installer ran")
        T.ok(shell.run("fm"), "fm ran")
    end, script = {
        wait(3),
        function() frames[1] = picture(mon); _G.__t1 = os.clock() end,
        wait(4),
        function() frames[2] = picture(mon); _G.__t2 = os.clock() end,
        function()
            assert(__screen.text():find("Page: VAULT", 1, true), __screen.text())
            assert(__t2 - __t1 < 2, "frames come often: " .. (__t2 - __t1) .. " s apart")
            assert(frames[1] ~= frames[2], "the picture changed between frames")
        end,
        { "char", "q" },
    } },
    { "the search screen and text pages settle: no resize loop", function(T)
        mon = factory()
        T.ok(shell.run(INSTALLER, "--no-run"), "installer ran")
        T.ok(shell.run("fm"), "fm ran")
    end, script = {
        wait(5),
        function() tap(mon, "FIND") end,
        wait(10),
        function()
            assert(find(mon, "DO YOU HAVE"), mon.text())
            assert(mon.scale ~= 0.5, "search keeps its own big text size, got " .. tostring(mon.scale))
            calls = mon.scaleCalls
        end,
        wait(20),
        function()
            assert(mon.scaleCalls == calls, ("text size set %d more times while idle"):format(mon.scaleCalls - calls))
            tap(mon, "X CLOSE")
        end,
        wait(5),
        function()
            local _, h = mon.getSize()
            os.queueEvent("monitor_touch", "monitor_0", 5, h)
        end,
        wait(10),
        function()
            assert(__screen.text():find("Page: STATUS", 1, true), __screen.text())
            calls = mon.scaleCalls
        end,
        wait(20),
        function()
            assert(mon.scaleCalls == calls, ("text page set the size %d more times while idle"):format(mon.scaleCalls - calls))
        end,
        { "char", "q" },
    } },
    { "search finds the best match", function(T)
        local r = Search.find(items(), "iron")
        T.eq(r.best.name, "minecraft:iron_ingot", "most iron first among names starting IRON")
        T.eq(r.total, 3, "three iron things")
        T.eq(Search.find(items(), "Iron Ore").best.name, "minecraft:iron_ore", "exact name wins")
        T.eq(Search.find(items(), "ingot iron").best.name, "minecraft:iron_ingot", "words in any order")
        T.eq(Search.find(items(), "osmium").best.name, "mekanism:ingot_osmium", "middle of a name")
        T.ok(not Search.find(items(), "netherite").best, "not there")
        T.eq(Search.answer(Search.find(items(), "netherite"))[1], "NO", "says NO")
        T.eq(Search.answer(Search.find(items(), "diamond"))[3], "2,304 in storage", "count with commas")
        T.ok(Search.answer(Search.find(items(), "")) == nil, "nothing typed, no answer")
    end },
    { "keys: typing, space, delete, clear", function(T)
        local q = Search.press("", "I")
        q = Search.press(q, "R"); q = Search.press(q, "SPACE"); q = Search.press(q, "SPACE")
        T.eq(q, "IR ", "one space only")
        T.eq((Search.press(q, "DEL")), "IR", "delete")
        T.eq((Search.press(q, "CLEAR")), "", "clear")
        T.eq(select(2, Search.press(q, "SHOW")), "show", "show")
        T.eq(select(2, Search.press(q, "GET")), "get", "get")
        T.eq(select(2, Search.press(q, "CLOSE")), "close", "close")
    end },
    { "keyboard fits and every key can be tapped", function(T)
        for _, size in ipairs({ { 36, 22 }, { 41, 27 }, { 54, 32 }, { 82, 40 } }) do
            local keys = Search.keyLayout(size[1], size[2])
            T.eq(#keys, 31, "26 letters, DEL, SPACE, CLEAR, SHOW and GET")
            for _, k in ipairs(keys) do
                T.ok(k[1] >= 1 and k[3] <= size[1] and k[2] >= 1 and k[4] <= size[2], "key " .. k[5] .. " on screen")
                local hit = Search.hit({ keys = keys }, k[1], k[2])
                T.eq(hit, k[5], "tap " .. k[5])
            end
        end
    end },
    { "FIND, type IRON, SHOW: the vault lights up the iron tower", function(T)
        mon = factory()
        T.ok(shell.run(INSTALLER, "--no-run"), "installer ran")
        T.ok(shell.run("fm"), "fm ran")
    end, script = {
        function()
            assert(__screen.text():find("Page: VAULT", 1, true), "opens on the vault:\n" .. __screen.text())
        end,
        { "key", keys.left },
        function()
            assert(__screen.text():find("Page: 3D", 1, true), __screen.text())
            assert(find(mon, "FIND"), "FIND on the 3D page")
            shot(mon, "1-factory-3d")
        end,
        { "key", keys.right },
        wait(40),
        function()
            assert(__screen.text():find("Page: VAULT", 1, true), __screen.text())
            assert(find(mon, "STORAGE VAULT"), mon.text())
            assert(find(mon, "71% FULL"), "fill from getMaxItemStorage:\n" .. mon.text())
            shot(mon, "2-vault")
            tap(mon, "FIND")
        end,
        function()
            assert(find(mon, "DO YOU HAVE"), mon.text())
            assert(find(mon, "SHOW"), "keyboard")
            shot(mon, "3-search-empty")
        end,
        { "char", "i" }, { "char", "r" }, { "char", "o" }, { "char", "n" },
        function()
            assert(find(mon, "> IRON_"), mon.text())
            assert(find(mon, "Iron Ingot"), mon.text())
            assert(find(mon, "in storage"), mon.text())
            assert(find(mon, "Also: Iron Ore"), mon.text())
            shot(mon, "4-search-yes")
            tap(mon, "CLEAR")
        end,
        function()
            -- tapped keys work too: N E T H
            for _, k in ipairs({ "N", "E", "T", "H" }) do
                local keys = Search.keyLayout(mon.getSize())
                for _, key in ipairs(keys) do
                    if key[5] == k then os.queueEvent("monitor_touch", "monitor_0", key[1], key[2]) end
                end
            end
        end,
        wait(4),
        function()
            assert(find(mon, "> NETH_"), mon.text())
            assert(find(mon, "Nothing called"), mon.text())
            shot(mon, "5-search-no")
            tap(mon, "CLEAR")
        end,
        { "char", "i" }, { "char", "r" }, { "char", "o" }, { "char", "n" },
        { "key", keys.enter },
        wait(30),
        function()
            local panel = __screen.text()
            assert(panel:find("Page: VAULT", 1, true), panel)
            assert(panel:find("YES: Iron Ingot", 1, true), panel)
            assert(find(mon, "FOUND IT"), mon.text())
            shot(mon, "6-vault-found")
        end,
        { "char", "q" },
    } },
    { "GET: the genie hands iron out into the chest", function(T)
        mon = factory()
        _G.__exports, _G.__chestFull = {}, false
        T.ok(shell.run(INSTALLER, "--no-run"), "installer ran")
        T.ok(shell.run("fm"), "fm ran")
    end, script = {
        wait(5),
        function() tap(mon, "FIND") end,
        wait(3),
        { "char", "i" }, { "char", "r" }, { "char", "o" }, { "char", "n" },
        function() tap(mon, "GET") end,
        wait(3),
        function()
            assert(find(mon, "YOUR WISH?"), mon.text())
            assert(find(mon, "Iron Ingot"), mon.text())
            assert(find(mon, "64"), "amount buttons:\n" .. mon.text())
            shot(mon, "7-genie-ask")
            tap(mon, "16")
        end,
        wait(3),
        function()
            local e = __exports[1]
            assert(e, "nothing exported")
            assert(e.name == "minecraft:iron_ingot" and e.count == 16, "asked for 16 iron: " .. tostring(e.name) .. " " .. tostring(e.count))
            assert(e.target == "minecraft:chest_0", "into the chest on the network: " .. tostring(e.target))
            assert(find(mon, "16 Iron Ingot in the chest"), mon.text())
            assert(__screen.text():find("GENIE: gave 16 Iron Ingot", 1, true), __screen.text())
            shot(mon, "8-genie-granted")
            _G.__chestFull = true
            tap(mon, "TOUCH TO GO BACK")
        end,
        wait(3),
        function()
            assert(find(mon, "DO YOU HAVE"), "back on the search:\n" .. mon.text())
            tap(mon, "GET")
        end,
        wait(3),
        function() tap(mon, "64") end,
        wait(3),
        function()
            assert(find(mon, "The chest is full."), mon.text())
            shot(mon, "9-genie-full")
            tap(mon, "TOUCH TO GO BACK")
        end,
        wait(2),
        function() tap(mon, "CLEAR") end,
        { "char", "z" }, { "char", "z" }, { "char", "z" },
        function() tap(mon, "GET") end,
        wait(3),
        function()
            assert(find(mon, "Nothing called"), "nothing to give:\n" .. mon.text())
            tap(mon, "TOUCH TO GO BACK")
        end,
        wait(2),
        function() tap(mon, "X CLOSE") end,
        wait(2),
        { "char", "q" },
    } },
    { "GET on the vault: some of what you have the most of", function(T)
        mon = factory()
        _G.__exports, _G.__chestFull = {}, false
        T.ok(shell.run(INSTALLER, "--no-run"), "installer ran")
        T.ok(shell.run("fm"), "fm ran")
    end, script = {
        wait(4),
        function()
            assert(__screen.text():find("Page: VAULT", 1, true), __screen.text())
            assert(find(mon, "COBBLESTONE"), "GET button names the biggest item:\n" .. mon.text())
            shot(mon, "10-vault-get")
            tap(mon, "COBBLESTONE")
        end,
        wait(3),
        function()
            assert(find(mon, "YOUR WISH?"), mon.text())
            assert(find(mon, "Cobblestone"), mon.text())
            shot(mon, "11-vault-get-ask")
            tap(mon, "64")
        end,
        wait(3),
        function()
            local e = __exports[#__exports]
            assert(e and e.name == "minecraft:cobblestone" and e.count == 64, "asked for 64 cobblestone")
            assert(find(mon, "64 Cobblestone in the chest"), mon.text())
            tap(mon, "TOUCH TO GO BACK")
        end,
        wait(3),
        function()
            assert(__screen.text():find("Page: VAULT", 1, true), "back on the vault:\n" .. __screen.text())
            assert(find(mon, "STORAGE VAULT"), mon.text())
        end,
        { "char", "q" },
    } },
}
