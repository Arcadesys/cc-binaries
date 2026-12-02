-- Factory Manager: peripheral reading and monitor layout, with fake peripherals.
-- Run with: python3 factory-manager/tests/ccsim.py
local function loadApp(name)
    local fn = assert(loadfile("/src/factory-manager/" .. name .. ".lua", nil, _ENV))
    return fn()
end
local data = loadApp("data")
local V = loadApp("view")
local V3 = loadApp("view3d")
local Genie = loadApp("genie")
V.init(data)

-- A fake `peripheral` API: devices = { name = { types = {...}, methods = { m = fn } } }
local function fakePeripheral(devices)
    local P = {}
    function P.getNames()
        local out = {}
        for n in pairs(devices) do out[#out + 1] = n end
        return out
    end
    function P.getType(n) return table.unpack(devices[n].types) end
    function P.getMethods(n)
        local out = {}
        for m in pairs(devices[n].methods) do out[#out + 1] = m end
        return out
    end
    function P.call(n, m, ...) return devices[n].methods[m](...) end
    function P.isPresent(n) return devices[n] ~= nil end
    return P
end

-- A fake monitor that records every cell and fails on writes off the screen.
local function fakeMonitor(w, h, color)
    local t = { cells = {}, scale = 1 }
    local cx, cy, fg, bg = 1, 1, colors.white, colors.black
    function t.getSize() return w, h end
    function t.isColor() return color ~= false end
    function t.setTextScale(s) t.scale = s; w, h = math.floor(t.base[1] / s), math.floor(t.base[2] / s) end
    t.base = { w, h }
    function t.setCursorPos(x, y) cx, cy = x, y end
    function t.setTextColor(c) fg = c end
    function t.setBackgroundColor(c) bg = c end
    function t.clear() t.cells = {} end
    function t.write(s)
        s = tostring(s)
        for i = 1, #s do
            local x = cx + i - 1
            assert(x >= 1 and x <= w and cy >= 1 and cy <= h,
                ("write off screen at %d,%d (%dx%d): %q"):format(x, cy, w, h, s))
            t.cells[cy * 1000 + x] = { s:sub(i, i), fg, bg }
        end
        cx = cx + #s
    end
    -- enough of a monitor for window.create (Pine3D draws through a window)
    function t.blit(text, fgs, bgs) t.write(text) end
    function t.getCursorPos() return cx, cy end
    function t.getTextColor() return fg end
    function t.getBackgroundColor() return bg end
    function t.setCursorBlink() end
    function t.getPaletteColor(c) return term.nativePaletteColor(c) end
    function t.setPaletteColor() end
    function t.scroll() end
    t.isColour, t.getPaletteColour, t.setPaletteColour = t.isColor, t.getPaletteColor, t.setPaletteColor
    t.setTextColour, t.setBackgroundColour = t.setTextColor, t.setBackgroundColor
    t.getTextColour, t.getBackgroundColour = t.getTextColor, t.getBackgroundColor
    function t.line(y)
        local out = {}
        for x = 1, w do out[x] = (t.cells[y * 1000 + x] or { " " })[1] end
        return table.concat(out)
    end
    function t.text()
        local out = {}
        for y = 1, h do out[y] = t.line(y) end
        return table.concat(out, "\n")
    end
    return t
end

local function factory()
    return fakePeripheral({
        rs_bridge_0 = { types = { "rs_bridge" }, methods = {
            isOnline = function() return true end,
            getItems = function() return {
                { name = "minecraft:cobblestone", displayName = "Cobblestone", count = 1234567 },
                { name = "minecraft:iron_ingot", displayName = "Iron Ingot", count = 120 },
                { name = "minecraft:cobblestone", displayName = "Cobblestone", count = 3 },
            } end,
            getUsedItemStorage = function() return 950 end,
            getTotalItemStorage = function() return 1000 end,
        } },
        inductionPort_0 = { types = { "inductionPort" }, methods = {
            getEnergy = function() return 500 end, getMaxEnergy = function() return 1000 end,
            getEnergyFilledPercentage = function() return 0.5 end,
            getLastInput = function() return 0 end,
        } },
        ["powah:energy_cell_1"] = { types = { "powah:energy_cell", "energy_storage" }, methods = {
            getEnergy = function() return 100 end, getEnergyCapacity = function() return 1000 end,
        } },
        enrichmentChamber_0 = { types = { "enrichmentChamber" }, methods = {
            getEnergy = function() return 5 end, getMaxEnergy = function() return 10 end,
            getEnergyFilledPercentage = function() return 0.5 end,
            getEnergyUsage = function() return 50 end,
        } },
        crusher_1 = { types = { "crusher" }, methods = {
            getEnergyUsage = function() return 0 end,
        } },
        broken_0 = { types = { "crusher" }, methods = {
            getEnergyUsage = function() error("not formed") end,
        } },
        monitor_0 = { types = { "monitor" }, methods = { getSize = function() return 1, 1 end } },
    })
end

_G.__fx = { fakeMonitor = fakeMonitor, factory = factory }
return {
    { "reads storage, merging duplicate stacks", function(T)
        local s = data.collect(factory(), {})
        T.ok(s.storage.found, "bridge found")
        T.eq(s.storage.items[1].name, "minecraft:cobblestone", "largest first")
        T.eq(s.storage.items[1].count, 1234570, "stacks merged")
        T.eq(#s.storage.items, 2, "two kinds")
        T.eq(s.storage.fill, 0.95, "fill")
    end },
    { "ATM10 bridge offline says why, and items beat isOnline", function(T)
        local function bridge(cap, items)
            return { isOnline = function() return false end, getItems = function() return items end,
                getEnergyCapacity = function() return cap end }
        end
        local s = data.collect(fakePeripheral({ rs_bridge_0 = { types = { "rs_bridge" }, methods = bridge(0, {}) } }), {})
        T.ok(s.storage.found, "found")
        T.eq(s.storage.online, false, "offline")
        T.eq(s.storage.why, "link", "not touching cable")
        T.eq(s.alerts[1].text, "RS Bridge not touching RS cable", "alert says what to do")
        s = data.collect(fakePeripheral({ rs_bridge_0 = { types = { "rs_bridge" }, methods = bridge(500, {}) } }), {})
        T.eq(s.storage.why, "power", "controller unpowered")
        s = data.collect(fakePeripheral({ rs_bridge_0 = { types = { "rs_bridge" },
            methods = bridge(0, { { name = "minecraft:dirt", count = 3 } }) } }), {})
        T.eq(s.storage.online, true, "lists items, so online")
    end },
    { "the bridge that sees items wins, any type spelling", function(T)
        local s = data.collect(fakePeripheral({
            rs_bridge_0 = { types = { "rs_bridge" }, methods = {
                isOnline = function() return false end, getItems = function() return {} end } },
            right = { types = { "advancedperipherals:rs_bridge_v2" }, methods = {
                getItems = function() return { { name = "minecraft:dirt", count = 7 } } end } },
        }), {})
        T.eq(s.storage.name, "right", "working bridge chosen")
        T.eq(s.storage.total, 7, "its items")
    end },
    { "genie: a chest right beside the computer, AP 0.8 argument order", function(T)
        local calls = {}
        local devs = {
            right = { types = { "rs_bridge" }, methods = {
                exportItem = function(target, filter)
                    if type(target) ~= "string" then error("bad argument #1 (string expected, got table)") end
                    calls[#calls + 1] = { target = target, name = filter.name, count = filter.count }
                    if target ~= "left" and target ~= "@up" then return nil, "INVENTORY_NOT_FOUND" end
                    return filter.count
                end } },
            left = { types = { "minecraft:chest", "inventory" }, methods = { size = function() return 27 end } },
            ["minecraft:barrel_0"] = { types = { "minecraft:barrel", "inventory" }, methods = {} },
            monitor_0 = { types = { "monitor" }, methods = {} },
        }
        local P = fakePeripheral(devs)
        T.eq(Genie.target(P, "right", {}), "left", "side chest beats a network barrel")
        T.eq(Genie.give(P, "right", "minecraft:iron_ingot", 16, "left"), 16, "16 moved")
        T.eq(calls[1].target, "left", "chest asked for by name")
        T.eq(Genie.give(P, "right", "minecraft:iron_ingot", 8, "up"), 8, "bridge side works")
        T.eq(calls[#calls].target, "@up", "bridge side as @up")
        local n, why = Genie.give(P, "right", "minecraft:iron_ingot", 8, "back")
        T.eq(n, nil, "no chest there"); T.eq(why, "No chest at back.", "says where")
        devs.left = nil
        T.eq(Genie.target(P, "right", {}), "minecraft:barrel_0", "else a network barrel")
    end },
    { "older bridges report amount from listItems", function(T)
        local P = fakePeripheral({ rsBridge_0 = { types = { "rsBridge" }, methods = {
            listItems = function() return { { name = "minecraft:dirt", amount = 64 } } end,
        } } })
        local s = data.collect(P, {})
        T.eq(s.storage.total, 64, "amount read")
        T.eq(s.storage.items[1].label, "Dirt", "label from id")
    end },
    { "splits energy storage from machines", function(T)
        local s = data.collect(factory(), {})
        T.eq(#s.power.sources, 2, "matrix and cell are storage")
        T.eq(#s.machines.list, 3, "three machines")
        T.eq(s.machines.working, 1, "one working")
        local byName = {}
        for _, m in ipairs(s.machines.list) do byName[m.name] = m.state end
        T.eq(byName.enrichmentChamber_0, "WORKING", "busy")
        T.eq(byName.crusher_1, "IDLE", "idle")
        T.eq(byName.broken_0, "UNKNOWN", "errors don't crash")
        T.eq(s.power.fill, 0.3, "average of 50% and 10%")
    end },
    { "alerts are spelled out", function(T)
        local s = data.collect(factory(), { watch = { { name = "minecraft:iron_ingot", min = 500 } } })
        local text = {}
        for _, a in ipairs(s.alerts) do text[#text + 1] = a.text end
        text = table.concat(text, "|")
        T.ok(text:find("Storage almost full", 1, true), text)
        T.ok(text:find("Low: Iron Ingot 120 of 500", 1, true), text)
        T.ok(not text:find("Power low", 1, true), text)
        T.ok(s.watch[1].low, "watch marked low")
    end },
    { "ignore list and labels", function(T)
        local s = data.collect(factory(), { ignore = { "crusher_1", "broken_0" },
            labels = { enrichmentChamber_0 = "Ore line" } })
        T.eq(#s.machines.list, 1, "ignored")
        T.eq(s.machines.list[1].label, "Ore line", "label")
    end },
    { "nothing attached", function(T)
        local s = data.collect(fakePeripheral({}), {})
        T.ok(not s.storage.found, "no bridge")
        T.eq(s.power.fill, nil, "no power")
        T.eq(#s.alerts, 0, "no alerts")
    end },
    { "short numbers", function(T)
        T.eq(data.short(999), "999", "plain")
        T.eq(data.short(1234), "1.2K", "K")
        T.eq(data.short(5000000), "5M", "M")
        T.eq(data.short(250000), "250K", "big K")
    end },
    { "every page fits small, medium and large monitors", function(T)
        local s = data.collect(factory(), { watch = { { name = "minecraft:iron_ingot", min = 500 } } })
        local empty = data.collect(fakePeripheral({}), {})
        for _, size in ipairs({ { 26, 12 }, { 29, 12 }, { 39, 19 }, { 61, 26 }, { 100, 40 } }) do
            for _, state in ipairs({ s, empty }) do
                for _, page in ipairs(V.TEXT_PAGES) do
                    local mon = fakeMonitor(size[1], size[2])
                    local layout = V.draw(mon, page, state, {}, 0, "12:00 PM")
                    T.eq(#layout.buttons, #V.PAGES, "one button per page")
                    -- every button is reachable by touch and maps back to its page
                    for _, r in ipairs(layout.buttons) do
                        T.eq(V.hit(layout, r[1], r[4]), r[5], "hit " .. r[5])
                    end
                end
            end
        end
    end },
    { "status page says it in words", function(T)
        local s = data.collect(factory(), {})
        local mon = fakeMonitor(39, 19)
        V.draw(mon, "STATUS", s, {}, 0, "12:00 PM")
        local text = mon.text()
        T.ok(text:find("POWER 30%", 1, true), text)
        T.ok(text:find("FULL", 1, true), text)
        T.ok(text:find("1 OF 3 BUSY", 1, true), text)
        T.ok(text:find(">STATUS", 1, true) or text:find(">STAT", 1, true), "selected page marked by a symbol, not only color")
    end },
    { "black and white monitors get only black and white", function(T)
        local mon = fakeMonitor(29, 12, false)
        V.draw(mon, "STATUS", data.collect(factory(), {}), {}, 0, "")
        for _, cell in pairs(mon.cells) do
            T.ok(cell[2] == colors.white or cell[2] == colors.black, "fg")
            T.ok(cell[3] == colors.white or cell[3] == colors.black, "bg")
        end
    end },
    { "auto text size picks the largest that fits", function(T)
        local mon = fakeMonitor(164, 81) -- 8x6 monitor at scale 0.5 is 164x81
        mon.base = { 82, 40 }             -- sizes at scale 1
        local s = V.autoScale(mon)
        local w, h = mon.getSize()
        T.ok(w >= V.MIN_W and h >= V.MIN_H, "fits")
        T.eq(s, 3, "scale")
    end },
    { "items page scrolls", function(T)
        local devices = { rs_bridge_0 = { types = { "rs_bridge" }, methods = { getItems = function()
            local list = {}
            for i = 1, 40 do list[i] = { name = "mod:item_" .. i, count = i } end
            return list
        end } } }
        local s = data.collect(fakePeripheral(devices), {})
        local mon = fakeMonitor(29, 12)
        local layout = V.draw(mon, "ITEMS", s, {}, 0, "")
        T.ok(layout.maxScroll > 0, "can scroll")
        V.draw(mon, "ITEMS", s, {}, 999, "")
        T.ok(mon.text():find("Item 1", 1, true), "last item reachable")
    end },
    { "3D labels: number, then name or the problem", function(T)
        local s = data.collect(factory(), {})
        local L = V3.labels(s, {})
        T.eq(L[1][1], "30%", "power value"); T.eq(L[1][2], "POWER", "power ok")
        T.eq(L[2][1], "95%", "storage value"); T.eq(L[2][2], "FULL", "storage full")
        T.ok(L[2][3], "full is a warning")
        T.eq(L[3][1], "1/3", "machines"); T.eq(L[3][2], "BUSY", "machines word")
        local empty = V3.labels(data.collect(fakePeripheral({}), {}), {})
        T.eq(empty[1][1], "--", "no power")
        local low = V3.labels(data.collect(factory(), {}), { lowPower = 0.5 })
        T.eq(low[1][2], "LOW", "low power")
    end },
    { "big font covers every label character", function(T)
        for _, word in ipairs({ "POWER", "ITEMS", "BUSY", "FULL", "LOW", "OFF", "MACH", "0123456789", "%/-!" }) do
            for i = 1, #word do T.ok(V3.FONT[word:sub(i, i)], "glyph " .. word:sub(i, i)) end
        end
        T.eq(V3.bigWidth("POWER"), 19, "5 glyphs, 3 wide, 1 gap")
        local mon = fakeMonitor(10, 6)
        V3.bigText(mon, 1, 1, "POWER", colors.white, colors.black) -- clipped, must not write off screen
    end },
    { "3D view draws on monitors of every size", function(T)
        local pine = V3.loadPine({ "/src/factory-manager/vendor" })
        T.ok(pine, "Pine3D loads from vendor/")
        local s = data.collect(factory(), {})
        for _, size in ipairs({ { 39, 19 }, { 61, 26 }, { 100, 52 }, { 164, 81 } }) do
            local mon = fakeMonitor(size[1], size[2])
            local scene = V3.new(mon, pine)
            local layout = scene:draw(s, {})
            T.ok(layout.tapAll, "tap anywhere for text")
            -- the big labels are drawn as white blocks in the band under the picture
            local lit = 0
            for y = scene.layout.sceneH + 1, size[2] do
                for x = 1, size[1] do
                    local cell = mon.cells[y * 1000 + x]
                    if cell and cell[3] == colors.white then lit = lit + 1 end
                end
            end
            T.ok(lit > 50, "labels drawn at " .. size[1] .. "x" .. size[2])
        end
    end },
}
