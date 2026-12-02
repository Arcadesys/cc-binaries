-- Factory Manager: the storage genie. Ask for an item on the monitor and the RS
-- Bridge hands it out into a chest.
--
-- Where items go: `genieOutput` in /.factory-manager, either a side of the RS
-- Bridge ("up", "north", ...) or the name of a chest the computer can see
-- ("left", "minecraft:chest_3"). With no setting, the genie uses the first
-- chest, barrel or other plain inventory touching the computer (checked
-- first) or on its wired network, else the block above the bridge ("up").
--
-- Advanced Peripherals 0.8 (ATM10): exportItem(target, filter). target is the
-- name of any peripheral the computer sees (a side like "left" works), or "@"
-- plus a side of the bridge ("@up"). 0.7 was exportItem(filter, side).
--
-- Built for low vision: big black-on-white and black-on-yellow buttons, and
-- every answer spelled out in words.
local G = {}

G.AMOUNTS = { 1, 8, 16, 64 }
G.SIDES = { up = true, down = true, north = true, south = true, east = true, west = true,
    top = true, bottom = true, left = true, right = true, front = true, back = true }
-- The computer's own sides: a chest there is a peripheral the bridge reaches by name.
G.COMPUTER_SIDES = { top = true, bottom = true, left = true, right = true, front = true, back = true }
local COMPASS = { up = true, down = true, north = true, south = true, east = true, west = true }

-- Inventories worth handing items to: chests, barrels, crates, shulker boxes.
local OUTPUT_HINTS = { "chest", "barrel", "crate", "shulker", "drawer", "hopper" }
local function isOutput(P, name, bridge)
    if name == bridge then return false end
    local ok, t = pcall(P.getType, name)
    if not ok or type(t) ~= "string" then return false end
    t = t:lower()
    if t:find("bridge") or t:find("monitor") or t:find("modem") or t:find("computer") or t:find("drive") then return false end
    for _, hint in ipairs(OUTPUT_HINTS) do if t:find(hint, 1, true) then return true end end
    return false
end

-- Where to send items: the setting, a chest by the computer or on the network, or "up".
function G.target(P, bridge, cfg)
    if cfg and type(cfg.genieOutput) == "string" and cfg.genieOutput ~= "" then return cfg.genieOutput end
    local sides, network = {}, {}
    local ok, list = pcall(P.getNames)
    if ok and type(list) == "table" then
        for _, n in ipairs(list) do
            if isOutput(P, n, bridge) then
                if G.COMPUTER_SIDES[n] then sides[#sides + 1] = n else network[#network + 1] = n end
            end
        end
    end
    table.sort(sides); table.sort(network)
    return sides[1] or network[1] or "up"
end

-- Ask the bridge for count of item (by registry name) into target.
-- Returns the number moved, or nil and a reason in plain words.
function G.give(P, bridge, item, count, target)
    if not bridge then return nil, "No RS Bridge found." end
    local filter = { name = item, count = count }
    local okMethods, methods = pcall(P.getMethods, bridge)
    local has = {}
    if okMethods and type(methods) == "table" then for _, m in ipairs(methods) do has[m] = true end end
    -- A peripheral the computer sees goes by its name; a compass side that
    -- isn't one means a side of the bridge ("@up" in 0.8).
    local present = false
    if P.isPresent then
        local okP, r = pcall(P.isPresent, target)
        present = okP and r == true
    end
    local name08 = target
    if not present and COMPASS[target] then name08 = "@" .. target end
    -- 0.8 argument order first, then 0.7's.
    local tries = {}
    if has.exportItem or not okMethods then
        tries[#tries + 1] = { "exportItem", name08, filter }
        tries[#tries + 1] = { "exportItem", filter, target }
    end
    if has.exportItemToPeripheral then tries[#tries + 1] = { "exportItemToPeripheral", filter, target } end
    if #tries == 0 then return nil, "This RS Bridge can't hand out items." end
    local why
    for _, try in ipairs(tries) do
        local ok, moved, err = pcall(P.call, bridge, try[1], try[2], try[3])
        if ok and type(moved) == "number" then
            if moved > 0 then return moved end
            -- The bridge understood and moved nothing: asking the old way won't help.
            return nil, (err and tostring(err):lower():find("space")) and "The chest is full."
                or "None handed out. Is the chest full?"
        elseif ok and type(moved) == "table" then
            -- Some versions answer with a table of the moved stack.
            local n = tonumber(moved.count or moved.amount) or 0
            if n > 0 then return n end
        elseif ok then
            why = err or why
        else
            why = why or moved
        end
    end
    if why then
        why = tostring(why)
        if why:lower():find("space") or why:lower():find("full") then return nil, "The chest is full." end
        if why:find("INVENTORY_NOT_FOUND") or why:lower():find("target") or why:lower():find("direction")
            or why:lower():find("peripheral") then
            return nil, "No chest at " .. tostring(target) .. "."
        end
    end
    return nil, "None handed out. Is the chest full?"
end

local function put(t, x, y, s, fg, bg)
    t.setCursorPos(x, y)
    t.setTextColor(fg)
    t.setBackgroundColor(bg)
    t.write(s)
end

local function fill(t, x1, y1, x2, y2, bg)
    local w = x2 - x1 + 1
    if w < 1 then return end
    for y = y1, y2 do put(t, x1, y, (" "):rep(w), colors.black, bg) end
end

local function centre(t, y, s, fg, bg)
    local w = t.getSize()
    s = s:sub(1, w)
    put(t, math.max(1, math.floor((w - #s) / 2) + 1), y, s, fg, bg)
end

-- "How many?" screen for item ({name,label,count}). Returns the layout.
function G.drawAsk(t, item, V3)
    local w, h = t.getSize()
    fill(t, 1, 1, w, h, colors.black)
    local close = " X CLOSE "
    fill(t, 1, 1, w, 1, colors.yellow)
    put(t, 2, 1, ("YOUR WISH?"):sub(1, math.max(1, w - #close - 2)), colors.black, colors.yellow)
    local cx = w - #close + 1
    put(t, cx, 1, close, colors.white, colors.black)
    local y = 3
    if V3 and h >= 24 then
        local word = "HOW MANY?"
        local bw = V3.bigWidth(word, 1)
        if bw <= w - 2 then
            V3.bigText(t, math.max(2, math.floor((w - bw) / 2) + 1), y, word, colors.white, colors.black, 1)
            y = y + 7
        end
    else
        centre(t, y, "HOW MANY?", colors.white, colors.black); y = y + 2
    end
    centre(t, y, tostring(item.label or item.name), colors.yellow, colors.black)
    centre(t, y + 1, ("%s in storage"):format(tostring(item.countText or item.count)), colors.white, colors.black)
    -- Four big buttons in a row (two rows on a narrow screen).
    local top = y + 3
    local cols = w >= 4 * 7 and 4 or 2
    local rows = math.ceil(#G.AMOUNTS / cols)
    local bh = math.max(1, math.min(5, math.floor((h - top + 1 - (rows - 1)) / rows)))
    local bw = math.floor((w - (cols + 1)) / cols)
    local buttons = {}
    for i, n in ipairs(G.AMOUNTS) do
        local r, c = math.floor((i - 1) / cols), (i - 1) % cols
        local x1 = 2 + c * (bw + 1)
        local y1 = top + r * (bh + 1)
        local enough = (item.count or 0) >= n
        local bg = enough and colors.white or colors.gray
        fill(t, x1, y1, x1 + bw - 1, y1 + bh - 1, bg)
        local label = tostring(n)
        put(t, x1 + math.floor((bw - #label) / 2), y1 + math.floor((bh - 1) / 2), label, colors.black, bg)
        buttons[#buttons + 1] = { x1, y1, x1 + bw - 1, y1 + bh - 1, n }
    end
    return { genie = "ask", buttons = buttons, close = { cx, 1, w, 1 } }
end

-- The answer: "WISH GRANTED" with what moved, or "NO CAN DO" with why.
function G.drawResult(t, ok, text, V3)
    local w, h = t.getSize()
    fill(t, 1, 1, w, h, colors.black)
    local word = ok and "GRANTED" or "NO CAN DO"
    local bg = ok and colors.white or colors.yellow
    local y = math.max(2, math.floor(h / 2) - 5)
    if V3 and V3.bigWidth(word, 1) + 4 <= w and h >= 16 then
        local bw = V3.bigWidth(word, 1) + 2
        local x = math.floor((w - bw) / 2) + 1
        fill(t, x, y, x + bw - 1, y + 6, bg)
        V3.bigText(t, x + 1, y + 1, word, colors.black, bg, 1)
        y = y + 8
    else
        centre(t, y, " " .. word .. " ", colors.black, bg); y = y + 2
    end
    -- Wrap the message on word boundaries.
    local line = ""
    for wd in tostring(text):gmatch("%S+") do
        if #line + #wd + 1 > w - 2 and line ~= "" then centre(t, y, line, colors.white, colors.black); y = y + 1; line = wd
        else line = line == "" and wd or (line .. " " .. wd) end
    end
    if line ~= "" then centre(t, y, line, colors.white, colors.black); y = y + 1 end
    centre(t, math.min(h, y + 1), "TOUCH TO GO BACK", colors.lightGray, colors.black)
    return { genie = "result", tapAll = true }
end

-- What a touch on the ask screen means: a number, "CLOSE", or nil.
function G.hit(layout, x, y)
    local c = layout.close
    if c and x >= c[1] and x <= c[3] and y >= c[2] and y <= c[4] then return "CLOSE" end
    for _, b in ipairs(layout.buttons or {}) do
        if x >= b[1] and x <= b[3] and y >= b[2] and y <= b[4] then return b[5] end
    end
end

-- The genie's voice: the casino host (vendor/voice.lua), if a speaker is attached.
-- Clips download on first use; a computer without HTTP or a speaker stays quiet.
G.LINES = { wish = "genie/wish", granted = "genie/granted", none = "genie/none" }
function G.voice(dir)
    local fn = loadfile("/" .. fs.combine(dir, "vendor/voice.lua"), nil, _ENV)
    if not fn then return nil end
    local ok, M = pcall(fn)
    if not ok or type(M) ~= "table" then return nil end
    local okHost, host = pcall(M.new, { takes = { ["genie/wish"] = 2, ["genie/granted"] = 2, ["genie/none"] = 2 } })
    if okHost and host and host.on then return host end
end

return G
