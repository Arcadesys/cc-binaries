-- Factory Manager: SEND picks a chest and moves items into it, with fake peripherals.
-- Run with: python3 factory-manager/tests/ccsim.py
local Send = assert(loadfile("/src/factory-manager/send.lua", nil, _ENV))()

-- A fake `peripheral` API. devices = { name = { types = {...}, methods = {...} } }
-- `chests` maps a bridge side or a peripheral name to how many items it can still take.
local function world(devices, room)
    local P, log = {}, {}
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
    local function take(where, filter)
        local free = room[where]
        if not free then return 0 end
        local n = math.min(free, filter.count)
        room[where] = free - n
        log[#log + 1] = ("%s x%d -> %s"):format(filter.name, n, where)
        return n
    end
    devices.rs_bridge_0 = { types = { "rs_bridge" }, methods = {
        exportItem = function(filter, dir) return take(dir, filter) end,
        exportItemToPeripheral = function(filter, name) return take(name, filter) end,
    } }
    return P, log
end

local ITEM = { name = "minecraft:iron_ingot", label = "Iron Ingot", count = 5000 }
local function inv(t) return { types = t, methods = {} } end

return {
    { "a chest at the bridge is the default", function(T)
        local P, log = world({
            ["minecraft:chest_0"] = inv({ "minecraft:chest", "inventory" }),
        }, { east = 1000, ["minecraft:chest_0"] = 1000 })
        local r = Send.send(P, "rs_bridge_0", ITEM, 64, {})
        T.ok(r.ok, "sent")
        T.eq(r.delivered, 64, "whole stack")
        T.eq(r.text, "Sent 64 Iron Ingot", "says what it did")
        T.eq(r.learn, "east", "remembers the bridge side")
        T.eq(log[#log], "minecraft:iron_ingot x63 -> east", "rest went to the same chest")
        T.eq(#log, 2, "one probe item, then the rest")
    end },
    { "a remembered chest skips the probing", function(T)
        local P, log = world({}, { east = 1000 })
        local r = Send.send(P, "rs_bridge_0", ITEM, 64, { chest = "east" })
        T.eq(r.delivered, 64, "sent")
        T.eq(#log, 1, "straight to the chest, one export")
        T.ok(r.learn == nil, "nothing new to learn")
    end },
    { "no chest at the bridge: a basic chest on the network, before other storage", function(T)
        local P, log = world({
            ["minecraft:barrel_0"] = inv({ "minecraft:barrel", "inventory" }),
            ["minecraft:chest_7"] = inv({ "minecraft:chest", "inventory" }),
            ["minecraft:furnace_0"] = inv({ "minecraft:furnace", "inventory" }),
        }, { ["minecraft:barrel_0"] = 1000, ["minecraft:chest_7"] = 1000, ["minecraft:furnace_0"] = 1000 })
        local r = Send.send(P, "rs_bridge_0", ITEM, 64, {})
        T.eq(r.delivered, 64, "sent")
        T.eq(log[1], "minecraft:iron_ingot x64 -> minecraft:chest_7", "the basic chest")
        T.eq(r.learn, "minecraft:chest_7", "remembers it")
        for _, line in ipairs(log) do T.ok(not line:find("furnace", 1, true), "never a furnace") end
    end },
    { "a full chest sends the rest to the next storage unit", function(T)
        local P, log = world({
            ["minecraft:barrel_0"] = inv({ "minecraft:barrel", "inventory" }),
        }, { east = 40, ["minecraft:barrel_0"] = 1000 })
        local r = Send.send(P, "rs_bridge_0", ITEM, 100, { chest = "east" })
        T.ok(r.ok, "all 100 landed")
        T.eq(r.delivered, 100, "delivered")
        T.eq(log[1], "minecraft:iron_ingot x40 -> east", "chest filled")
        T.eq(log[2], "minecraft:iron_ingot x60 -> minecraft:barrel_0", "barrel took the rest")
        T.ok(r.learn == nil, "default stays the bridge chest")
    end },
    { "never sends more than storage holds, and says when it is out", function(T)
        local P, log = world({}, { east = 1000 })
        local few = { name = "minecraft:diamond", label = "Diamond", count = 3 }
        T.eq(Send.send(P, "rs_bridge_0", few, 64, { chest = "east" }).delivered, 3, "only the three")
        local none = { name = "minecraft:coal", label = "Coal", count = 0 }
        local r = Send.send(P, "rs_bridge_0", none, 64, { chest = "east" })
        T.ok(not r.ok, "nothing to send")
        T.eq(r.text, "Out of Coal", "says so")
    end },
    { "no chest anywhere: plain words, nothing lost", function(T)
        local P, log = world({}, {})
        local r = Send.send(P, "rs_bridge_0", ITEM, 64, {})
        T.ok(not r.ok, "failed")
        T.eq(r.delivered, 0, "nothing moved")
        T.eq(r.text, "Nothing sent. No chest, or it is full.", "says why")
        T.eq(#log, 0, "no items went anywhere")
    end },
    { "the RS network's own blocks are never a destination", function(T)
        local P, log = world({
            ["refinedstorage:interface_0"] = inv({ "refinedstorage:interface", "inventory" }),
        }, { ["refinedstorage:interface_0"] = 1000 })
        local r = Send.send(P, "rs_bridge_0", ITEM, 64, {})
        T.eq(r.delivered, 0, "items would only loop back in")
    end },
    { "a bridge that cannot export says so", function(T)
        local P = world({}, {})
        -- the bridge has no export methods at all
        local devices = { rs_bridge_0 = { types = { "rs_bridge" }, methods = { getItems = function() return {} end } } }
        function P.getNames() return { "rs_bridge_0" } end
        function P.getType(n) return table.unpack(devices[n].types) end
        function P.getMethods(n)
            local out = {}
            for m in pairs(devices[n].methods) do out[#out + 1] = m end
            return out
        end
        local r = Send.send(P, "rs_bridge_0", ITEM, 64, {})
        T.ok(not r.ok, "failed")
        T.eq(r.text, "This bridge cannot send items", "says so")
    end },
}
