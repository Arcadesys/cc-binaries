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
    _G.__exports = {}
    _G.__sounds = {}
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
            getUsedItemStorage = function() return 2900000 end,
            getMaxItemStorage = function() return 4096000 end,
            -- a chest touches the bridge's north side only
            exportItem = function(filter, dir)
                __exports[#__exports + 1] = ("%s x%d %s"):format(filter.name, filter.count, dir)
                if dir == "north" then return filter.count end
                return 0
            end,
        } },
        monitor_0 = { types = { "monitor" }, obj = mon },
        speaker_0 = { types = { "speaker" }, methods = {
            playNote = function(inst, vol, pitch) __sounds[#__sounds + 1] = ("note %s %d"):format(inst, pitch); return true end,
            playSound = function(name) __sounds[#__sounds + 1] = "sound " .. name; return true end,
            playAudio = function() __sounds[#__sounds + 1] = "audio"; return true end,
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

-- A function call in the middle of a Lua list gives one value, so wait(40)
-- there is one step. pad(n) is a real table of n steps, for cat() below.
local function pad(n)
    local out = {}
    for i = 1, n do out[i] = function() end end
    return out
end
local function cat(...)
    local out = {}
    for _, part in ipairs({ ... }) do
        for _, item in ipairs(part) do out[#out + 1] = item end
    end
    return out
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
        T.eq(select(2, Search.press(q, "SEND")), "send", "send")
        T.eq(select(2, Search.press(q, "CLOSE")), "close", "close")
    end },
    { "the answer can be tapped, and YES and NO appear while asking", function(T)
        local t = __newScreen(82, 40, true)
        local layout = Search.draw(t, "IRON", Search.find(items(), "IRON"), nil, nil, false)
        T.ok(layout.answer, "the answer has a tap area")
        T.ok(not layout.yes and not layout.no, "no YES or NO until asked")
        local ax, ay = layout.answer[1] + 1, layout.answer[2]
        T.eq(Search.hit(layout, ax, ay), "ASK", "tapping the answer asks")
        T.eq(select(2, Search.press("IRON", "ASK")), "ask", "ask action")
        layout = Search.draw(t, "IRON", Search.find(items(), "IRON"), nil, nil, true)
        T.ok(layout.yes and layout.no, "YES and NO are on screen")
        T.eq(Search.hit(layout, layout.yes[1] + 1, layout.yes[2]), "YES", "tap YES")
        T.eq(Search.hit(layout, layout.no[1] + 1, layout.no[2]), "NO", "tap NO")
        T.eq(select(2, Search.press("IRON", "YES")), "yes", "yes action")
        T.eq(select(2, Search.press("IRON", "NO")), "no", "no action")
        local none = Search.draw(t, "NETH", Search.find(items(), "NETH"), nil, nil, true)
        T.ok(not none.answer and not none.yes, "nothing to ask about when nothing matches")
    end },
    { "keyboard fits and every key can be tapped", function(T)
        for _, size in ipairs({ { 36, 22 }, { 41, 27 }, { 54, 32 }, { 82, 40 } }) do
            local keys = Search.keyLayout(size[1], size[2])
            T.eq(#keys, 31, "26 letters, DEL, SPACE, CLEAR, SHOW and SEND")
            for _, k in ipairs(keys) do
                T.ok(k[1] >= 1 and k[3] <= size[1] and k[2] >= 1 and k[4] <= size[2], "key " .. k[5] .. " on screen")
                local hit = Search.hit({ keys = keys }, k[1], k[2])
                T.eq(hit, k[5], "tap " .. k[5])
            end
        end
    end },
    { "tap the result: WOULD YOU LIKE ONE? NO does nothing, YES sends it with the chest jingle", function(T)
        mon = factory()
        T.ok(shell.run(INSTALLER, "--no-run"), "installer ran")
        T.ok(shell.run("fm"), "fm ran")
    end, script = cat({
        wait(5),
        function() tap(mon, "FIND") end,
        wait(5),
        { "char", "i" }, { "char", "r" }, { "char", "o" }, { "char", "n" },
        function()
            assert(find(mon, "Iron Ingot"), mon.text())
            assert(not find(mon, "WOULD YOU LIKE ONE?"), "not asking yet")
            assert(#__sounds == 0, "quiet while typing")
            tap(mon, "Iron Ingot")
        end,
        wait(3),
        function()
            assert(find(mon, "WOULD YOU LIKE ONE?"), "asks:\n" .. mon.text())
            assert(find(mon, "YES") and find(mon, "NO"), mon.text())
            assert(#__exports == 0, "asking sends nothing")
            assert(__sounds[1] == "audio", "the question is spoken: " .. tostring(__sounds[1]))
            shot(mon, "4c-search-asking")
            tap(mon, "NO")
        end,
        wait(3),
        function()
            assert(not find(mon, "WOULD YOU LIKE ONE?"), "NO closes the question:\n" .. mon.text())
            assert(#__exports == 0, "NO sends nothing")
            tap(mon, "Iron Ingot")
        end,
        wait(3),
        function()
            assert(find(mon, "WOULD YOU LIKE ONE?"), "asks again")
            __sounds = {}
            local x, y = find(mon, "YES")
            os.queueEvent("monitor_touch", "monitor_0", x + 1, y)
        end,
    }, pad(40), {
        function()
            assert(find(mon, "Sent 64 Iron Ingot"), "YES sends it:\n" .. mon.text())
            assert(#__exports == 2, "one probe, then the rest: " .. table.concat(__exports, "; "))
            assert(__sounds[1] == "sound minecraft:block.chest.open", "the chest opens first: " .. tostring(__sounds[1]))
            local last = __sounds[#__sounds]
            assert(last == "note bell 24", "the jingle ends on the high bell: " .. tostring(last))
            local harp = 0
            for _, snd in ipairs(__sounds) do if snd:find("^note harp") then harp = harp + 1 end end
            assert(harp == 4, "four rising harp notes, got " .. harp)
        end,
        function() tap(mon, "X CLOSE") end,
        { "char", "q" },
    }) },
    { "FIND, type IRON, SHOW: the vault lights up the iron tower", function(T)
        mon = factory()
        T.ok(shell.run(INSTALLER, "--no-run"), "installer ran")
        T.ok(shell.run("fm"), "fm ran")
    end, script = cat({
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
            tap(mon, "SEND")
        end,
    }, pad(40), {
        function()
            assert(find(mon, "Sent 64 Iron Ingot"), "SEND says what it did:\n" .. mon.text())
            -- one probe item to find the chest, then the rest of the stack
            assert(#__exports == 2, "one probe, then the rest: " .. table.concat(__exports, "; "))
            assert(__exports[1]:find("iron_ingot x1 north", 1, true), __exports[1])
            assert(__exports[2]:find("iron_ingot x63 north", 1, true), __exports[2])
            local h = fs.open("/.factory-manager", "r")
            local saved = h.readAll()
            h.close()
            assert(saved:find('chest = "north"', 1, true), "remembers the chest:\n" .. saved)
            shot(mon, "4b-search-sent")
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
    }) },
}
