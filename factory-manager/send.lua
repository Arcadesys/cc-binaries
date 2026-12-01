-- Factory Manager: SEND. Moves an item out of Refined Storage into a chest.
--
-- It uses the RS Bridge's own export methods (Advanced Peripherals):
--   exportItem(item, direction)          into a chest touching the bridge
--   exportItemToPeripheral(item, name)   into a chest on a wired modem network
--
-- Where it looks, in this order:
--   1. The chest it used last time (saved as `chest` in /.factory-manager).
--   2. A chest touching the bridge, on the factory dashboard side. This is
--      the default. It is found by trying each face of the bridge with ONE
--      item, so a wrong guess costs one item, not a stack.
--   3. A basic chest (minecraft:chest) on the wired modem network.
--   4. Any other storage unit on the network: barrels, drawers, crates,
--      vault blocks, shulker boxes.
-- If a chest is full, the rest goes to the next one down the list.
local M = {}

M.SIDES = { "north", "south", "east", "west", "down", "up" }
local IS_SIDE = {}
for _, s in ipairs(M.SIDES) do IS_SIDE[s] = true end

local BRIDGE_TYPES = { rs_bridge = true, rsBridge = true, me_bridge = true, meBridge = true }
local STORAGE_HINTS = { "chest", "barrel", "crate", "drawer", "vault", "shulker" }

local function typesOf(P, name)
    local list = {}
    local ok, a, b, c = pcall(P.getType, name)
    if ok then
        for _, t in ipairs({ a, b, c }) do if t then list[#list + 1] = t end end
    end
    return list
end

local function has(list, want)
    for _, t in ipairs(list) do if t == want then return true end end
    return false
end

-- Chests on this computer's wired network: { basic = {names}, other = {names} }.
function M.network(P, bridge)
    local out = { basic = {}, other = {} }
    local ok, names = pcall(P.getNames)
    if not ok or type(names) ~= "table" then return out end
    table.sort(names)
    for _, name in ipairs(names) do
        if name ~= bridge then
            local tl = typesOf(P, name)
            local skip = false
            for _, t in ipairs(tl) do
                local lower = t:lower()
                -- the RS network's own blocks would just loop items back in
                if BRIDGE_TYPES[t] or lower:find("^refinedstorage") then skip = true end
            end
            if not skip and has(tl, "inventory") then
                if has(tl, "minecraft:chest") then
                    out.basic[#out.basic + 1] = name
                else
                    local storage = false
                    for _, t in ipairs(tl) do
                        local lower = t:lower()
                        for _, hint in ipairs(STORAGE_HINTS) do
                            if lower:find(hint, 1, true) then storage = true end
                        end
                    end
                    if storage then out.other[#out.other + 1] = name end
                end
            end
        end
    end
    return out
end

-- Every place to try, best first. { kind = "side"|"peripheral", id, label,
-- rank, probe }. `probe` means "not confirmed yet: try one item first".
function M.destinations(P, bridge, cfg)
    cfg = cfg or {}
    local out, seen = {}, {}
    local function add(kind, id, label, rank, probe)
        local key = kind .. ":" .. id
        if seen[key] then return end
        seen[key] = true
        out[#out + 1] = { kind = kind, id = id, label = label, rank = rank, probe = probe }
    end
    local c = cfg.chest
    if type(c) == "string" and c ~= "" then
        if IS_SIDE[c] then add("side", c, "the bridge's " .. c .. " chest", 1)
        else add("peripheral", c, c, 1) end
    end
    if cfg.probe ~= false then
        for _, s in ipairs(M.SIDES) do add("side", s, "the bridge's " .. s .. " chest", 2, true) end
    end
    local net = M.network(P, bridge)
    for _, n in ipairs(net.basic) do add("peripheral", n, n, 3) end
    for _, n in ipairs(net.other) do add("peripheral", n, n, 4) end
    return out
end

local function export(P, bridge, d, name, n)
    local filter = { name = name, count = n }
    local ok, got
    if d.kind == "side" then
        ok, got = pcall(P.call, bridge, "exportItem", filter, d.id)
    else
        ok, got = pcall(P.call, bridge, "exportItemToPeripheral", filter, d.id)
    end
    if ok and type(got) == "number" and got > 0 then return got end
    return 0
end

-- Send up to `want` of item ({ name, label, count }) from the bridge.
-- Returns { ok, delivered, requested, text, learn }. `learn` is a chest worth
-- remembering as the default (save it as cfg.chest).
function M.send(P, bridge, item, want, cfg)
    cfg = cfg or {}
    local res = { ok = false, delivered = 0, requested = 0 }
    local label = tostring(item and (item.label or item.name) or "?")
    if not bridge then res.text = "No RS Bridge found"; return res end
    local count = math.floor(tonumber(want) or 64)
    if count < 1 then count = 1 end
    local have = math.floor(tonumber(item.count) or 0)
    if have < 1 then res.text = "Out of " .. label; return res end
    if count > have then count = have end
    res.requested = count

    local can = {}
    local okm, methods = pcall(P.getMethods, bridge)
    if okm and type(methods) == "table" then
        for _, m in ipairs(methods) do can[m] = true end
    end
    if not can.exportItem and not can.exportItemToPeripheral then
        res.text = "This bridge cannot send items"
        return res
    end

    local remaining, first = count, nil
    for _, d in ipairs(M.destinations(P, bridge, cfg)) do
        if remaining < 1 then break end
        local usable = (d.kind == "side" and can.exportItem) or (d.kind == "peripheral" and can.exportItemToPeripheral)
        if usable then
            local got = export(P, bridge, d, item.name, d.probe and 1 or remaining)
            if got > 0 then
                first = first or d
                res.delivered = res.delivered + got
                remaining = remaining - got
                if d.probe and remaining > 0 then
                    -- found a chest: now send the rest
                    local more = export(P, bridge, d, item.name, remaining)
                    res.delivered = res.delivered + more
                    remaining = remaining - more
                end
            end
        end
    end

    if res.delivered >= count then
        res.ok = true
        res.text = ("Sent %d %s"):format(res.delivered, label)
    elseif res.delivered > 0 then
        res.text = ("Sent %d of %d. Chest full."):format(res.delivered, count)
    else
        res.text = "Nothing sent. No chest, or it is full."
    end
    if first and not cfg.chest and first.rank <= 3 then res.learn = first.id end
    res.where = first and first.label or nil
    return res
end

return M
