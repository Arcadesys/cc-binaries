-- Mekanism Processing: feeds the Mekanism factories from the RS network.
--
-- Wire the computer, an RS Bridge and one of each Mekanism factory together with
-- wired modems (right-click each modem so it turns red). The factories send their
-- results back into storage themselves (auto-eject into pipes, an RS Importer).
-- This program finds the bridge and the factories by itself, then keeps feeding
-- them what your patterns say: an item, and what to do with it.
--
--   process              run (the screen; also what starts on boot)
--   process list         the patterns
--   process load [N]     add a ready-made pattern (no N = show the list)
--   process add          paste a pattern as JSON (one line), see engine.lua
--   process remove N     delete pattern N
--   process off N / on N stop or restart pattern N
--   process factories    what it found on the network
local dir = fs.getDir(shell and shell.getRunningProgram() or "mek-processor/process.lua")
package.path = "/" .. dir .. "/?.lua;" .. package.path
local engine = require("engine")
local presets = require("presets")

local CONFIG = "/process.json"
local SAVED = { "name", "process", "item", "tag", "keep", "off" }

---------------------------------------------------------------- config

local function load()
    local cfg
    if fs.exists(CONFIG) then
        local f = fs.open(CONFIG, "r"); local s = f.readAll(); f.close()
        cfg = textutils.unserializeJSON(s)
    end
    cfg = type(cfg) == "table" and cfg or {}
    local ok = {}
    for _, p in ipairs(type(cfg.patterns) == "table" and cfg.patterns or {}) do
        local good = engine.check(p)
        if good then ok[#ok + 1] = good end
    end
    cfg.patterns = ok
    return cfg
end

local function save(cfg)
    local out = { batch = cfg.batch, wait = cfg.wait, patterns = {} }
    for _, p in ipairs(cfg.patterns) do
        local copy = {}
        for _, k in ipairs(SAVED) do copy[k] = p[k] end
        out.patterns[#out.patterns + 1] = copy
    end
    local f = fs.open(CONFIG, "w"); f.write(textutils.serializeJSON(out)); f.close()
end

local function addPattern(cfg, p)
    local good, why = engine.check(p)
    if not good then return nil, why end
    cfg.patterns[#cfg.patterns + 1] = good
    save(cfg)
    return good
end

local function fromPreset(which)
    local n = tonumber(which)
    if n then return presets[n] end
    for _, q in ipairs(presets) do
        if which and q.name:lower():find(tostring(which):lower(), 1, true) then return q end
    end
end

---------------------------------------------------------------- screen

local STATUS_COLOR = {
    WORKING = colors.lime, NOTHING = colors.lightGray, FULL = colors.yellow,
    ["NO FACTORY"] = colors.red, OFF = colors.lightGray, WAITING = colors.white,
}

local function amount(n)
    local s = tostring(math.floor(n))
    while true do
        local k
        s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
        if k == 0 then return s end
    end
end

-- The status in words: the long form when it fits in w, else the short one.
local function statusWords(p, w)
    local s = p.status or "WAITING"
    local long, short = s, s
    if s == "WORKING" then long = "WORKING  fed " .. amount(p.moved or 0)
    elseif s == "NOTHING" then
        short = "NOTHING TO DO"
        long = short .. (p.keep > 0 and ("  keeps " .. amount(p.keep)) or "  none in storage")
    elseif s == "FULL" then long, short = "FACTORY FULL", "FULL"
    elseif s == "NO FACTORY" then long = "NO " .. engine.BY_KEY[p.process].machine:upper() .. " FOUND" end
    if #long + 2 <= w then return long end
    return short
end

local function fit(s, w) s = tostring(s); if #s > w then return s:sub(1, math.max(1, w)) end return s end

local function line(t, y, text, fg, bg)
    local w = t.getSize()
    t.setCursorPos(1, y)
    t.setBackgroundColor(bg or colors.black)
    t.setTextColor(fg or colors.white)
    t.write(fit(text, w) .. (" "):rep(math.max(0, w - #text)))
end

-- "1 Raw Iron  ENRICH  keep 64", shortened to fit: a cut-off word reads worse than none.
local function title(i, p, w)
    local head = (i <= 9 and tostring(i) or " ") .. " " .. p.name
    local what = "  " .. engine.BY_KEY[p.process].label
    local keep = p.keep > 0 and ("  keep " .. amount(p.keep)) or ""
    if #head + #what + #keep <= w then return head .. what .. keep end
    if #head + #what <= w then return head .. what end
    return head
end

-- Draws the status on t. view.help adds the key help at the bottom (computer screen).
-- Returns which pattern is on each row, for taps.
local function draw(t, view)
    local w, h = t.getSize()
    local rows = {}
    t.setBackgroundColor(colors.black); t.clear()
    line(t, 1, " MEKANISM PROCESSING", colors.black, colors.white)
    local y = 2
    if not view.bridge then
        line(t, y, " NO RS BRIDGE FOUND", colors.white, colors.red); y = y + 1
        line(t, y, "Put a wired modem on it, turn it red", colors.white); y = y + 1
    else
        -- Every factory type should be there; name any that is missing.
        local missing = {}
        for _, p in ipairs(engine.PROCESSES) do
            if not view.factories[p.key] then missing[#missing + 1] = p.label end
        end
        if #missing == 0 then
            local ok = "Storage OK   All 9 factories found"
            line(t, y, #ok <= w and ok or "All 9 factories OK", colors.white)
        else
            line(t, y, " MISSING: " .. table.concat(missing, " "), colors.black, colors.orange)
        end
        y = y + 1
    end
    y = y + 1
    local bottom = view.help and h - 1 or h
    if #view.patterns == 0 then
        line(t, y, "No patterns yet.", colors.yellow); y = y + 1
        if view.help then line(t, y, "Press P to add one.", colors.yellow) end
    end
    for i, p in ipairs(view.patterns) do
        if y + 1 > bottom then
            line(t, bottom, "+ more: make the screen bigger", colors.lightGray); break
        end
        line(t, y, title(i, p, w), colors.white)
        line(t, y + 1, "  " .. statusWords(p, w), STATUS_COLOR[p.status or "WAITING"] or colors.white)
        rows[y], rows[y + 1] = i, i
        y = y + 2
    end
    if view.help then
        line(t, h, " 1-9 ON/OFF   P ADD   D DELETE   Q QUIT", colors.black, colors.yellow)
    end
    return rows
end

-- Biggest text that still fits the patterns on a monitor.
local function sizeMonitor(mon, rows)
    if not mon.setTextScale then return end
    for _, scale in ipairs({ 3, 2.5, 2, 1.5, 1, 0.5 }) do
        mon.setTextScale(scale)
        local w, h = mon.getSize()
        if (w >= 24 and h >= rows) or scale == 0.5 then return end
    end
end

---------------------------------------------------------------- menus (computer screen)

local BANDS = { colors.yellow, colors.lightBlue, colors.lime, colors.orange, colors.pink,
    colors.cyan, colors.white, colors.magenta, colors.lightGray }

-- A question and up to 9 choices as bright bands with black text. Returns the
-- number pressed, or nil for any other key.
local function choose(question, choices, note)
    local t = term.current()
    local w, h = t.getSize()
    t.setBackgroundColor(colors.black); t.clear()
    line(t, 1, " " .. question, colors.black, colors.white)
    local each = math.max(1, math.min(2, math.floor((h - 3) / math.max(1, #choices))))
    local y = 3
    for i, c in ipairs(choices) do
        line(t, y, " " .. i .. "  " .. c[1], colors.black, BANDS[(i - 1) % #BANDS + 1])
        if each == 2 and c[2] then line(t, y + 1, "    " .. c[2], colors.white) end
        y = y + each
    end
    line(t, h, " " .. (note or "Press a number. Any other key: back"), colors.lightGray)
    local _, ch = os.pullEvent("char")
    local n = tonumber(ch)
    if n and choices[n] then return n end
    return nil
end

-- A question answered by typing. Returns the text typed.
local function ask(question, hint)
    local t = term.current()
    t.setBackgroundColor(colors.black); t.clear()
    line(t, 1, " " .. question, colors.black, colors.white)
    line(t, 3, hint or "", colors.yellow)
    t.setCursorPos(1, 5); t.setTextColor(colors.white); t.write("> ")
    return read() or ""
end

local function notice(text, color)
    local t = term.current()
    local _, h = t.getSize()
    t.setBackgroundColor(colors.black); t.clear()
    line(t, 1, " MEKANISM PROCESSING", colors.black, colors.white)
    line(t, 4, " " .. text, colors.black, color or colors.lime)
    line(t, h, " Press any key", colors.lightGray)
    os.pullEvent("char")
end

-- P: an item from storage and what to do with it, or a ready-made pattern.
local function addMenu(cfg, snap)
    local how = choose("ADD A PATTERN", {
        { "PICK AN ITEM FROM STORAGE", "Then pick what the factory does" },
        { "READY-MADE", "Raw ores, dusts, alloy, gravel, ..." },
    })
    if how == 2 then
        local list = {}
        for _, p in ipairs(presets) do list[#list + 1] = { p.name .. "  " .. engine.BY_KEY[p.process].label, p.about } end
        local n = choose("READY-MADE PATTERNS", list)
        if n then
            local p = addPattern(cfg, presets[n])
            if p then notice("ADDED: " .. p.name) end
        end
        return
    end
    if how ~= 1 then return end
    if not snap then notice("NO RS BRIDGE: can't see storage", colors.red); return end
    local text = ask("WHICH ITEM?", "Type part of its name, then Enter")
    local _, h = term.getSize()
    local found = engine.search(snap, text, math.min(9, math.floor((h - 3) / 2)))
    if #found == 0 then notice("NOTHING IN STORAGE MATCHES \"" .. text:upper() .. "\"", colors.orange); return end
    local list = {}
    for _, name in ipairs(found) do
        list[#list + 1] = { (snap.labels[name] or engine.pretty(name)), amount(snap.counts[name]) .. " in storage" }
    end
    local n = choose("WHICH ONE?", list)
    if not n then return end
    local item = found[n]
    local label = snap.labels[item] or engine.pretty(item)
    local procs = {}
    for _, p in ipairs(engine.PROCESSES) do procs[#procs + 1] = { p.label .. "  (" .. p.machine .. ")" } end
    local k = choose("WHAT SHOULD THE FACTORY DO?", procs)
    if not k then return end
    local keep = tonumber((ask("KEEP HOW MANY " .. label:upper() .. "?",
        "Storage keeps this many. Enter = process them all"):gsub("[^%d]", ""))) or 0
    local p = addPattern(cfg, { item = item, name = label, process = engine.PROCESSES[k].key, keep = keep })
    if p then notice("ADDED: " .. p.name .. "  " .. engine.BY_KEY[p.process].label) end
end

-- D: delete a pattern.
local function deleteMenu(cfg)
    if #cfg.patterns == 0 then return end
    local list = {}
    for i, p in ipairs(cfg.patterns) do
        if i > 9 then break end
        list[#list + 1] = { p.name .. "  " .. engine.BY_KEY[p.process].label }
    end
    local n = choose("DELETE WHICH PATTERN?", list)
    if n then
        local p = table.remove(cfg.patterns, n)
        save(cfg)
        notice("DELETED: " .. p.name, colors.orange)
    end
end

---------------------------------------------------------------- commands

local function say(text, color)
    if term.isColor() and color then term.setTextColor(color) end
    print(text)
    term.setTextColor(colors.white)
end

local function showPatterns(cfg)
    say(#cfg.patterns .. " patterns", colors.yellow)
    for i, p in ipairs(cfg.patterns) do
        say(i .. " " .. p.name .. "  " .. engine.BY_KEY[p.process].label
            .. (p.keep > 0 and ("  keep " .. amount(p.keep)) or "") .. (p.off and "  (OFF)" or ""))
    end
end

local function command(args)
    local cfg = load()
    local verb = args[1]
    if verb == "list" then
        showPatterns(cfg)
    elseif verb == "load" then
        if not args[2] then
            for i, p in ipairs(presets) do say(i .. " " .. p.name, colors.yellow); say("   " .. p.about) end
            say("Type: process load NUMBER", colors.yellow)
            return
        end
        local p = fromPreset(table.concat(args, " ", 2))
        local c = p and addPattern(cfg, p)
        if c then say("Added: " .. c.name, colors.lime) else say("No such preset", colors.red) end
    elseif verb == "add" then
        say("Paste one pattern (or a list) as JSON, then Enter:", colors.yellow)
        local v = textutils.unserializeJSON(read() or "")
        if type(v) ~= "table" then say("That isn't JSON", colors.red); return end
        local added = 0
        for _, p in ipairs((#v > 0) and v or { v }) do
            local good, why = addPattern(cfg, p)
            if good then added = added + 1 else say(why, colors.red) end
        end
        say("Added " .. added .. " patterns", colors.lime)
    elseif verb == "remove" or verb == "off" or verb == "on" then
        local n = tonumber(args[2])
        local p = n and cfg.patterns[n]
        if not p then say("Which one? process " .. verb .. " NUMBER", colors.red); showPatterns(cfg); return end
        if verb == "remove" then table.remove(cfg.patterns, n); say("Removed: " .. p.name, colors.lime)
        else p.off = (verb == "off") or nil; say(p.name .. ": " .. verb:upper(), colors.lime) end
        save(cfg)
    elseif verb == "factories" or verb == "machines" then
        local found = engine.discover(peripheral)
        say("RS Bridge: " .. (found.bridge or "NOT FOUND"), found.bridge and colors.lime or colors.red)
        for _, p in ipairs(engine.PROCESSES) do
            local list = found.factories[p.key] or {}
            say(p.label .. ": " .. (#list > 0 and table.concat(list, ", ") or "NONE"), #list > 0 and colors.white or colors.red)
        end
    else
        say("process, process list, load, add, remove N, off N, on N, factories", colors.yellow)
    end
end

---------------------------------------------------------------- running

local function run()
    local cfg = load()
    local batch, wait = tonumber(cfg.batch) or 16, tonumber(cfg.wait) or 5
    local found, mover, bridge, snap = { factories = {}, count = 0 }, nil, nil, nil
    local function rediscover()
        found = engine.discover(peripheral)
        local b = found.bridge and peripheral.wrap(found.bridge)
        if b ~= bridge then bridge = b; mover = b and engine.mover(b, function() end) end
    end
    rediscover()
    local monitorRows = {}
    local function screens()
        local view = { bridge = found.bridge, factories = found.factories, patterns = cfg.patterns, help = true }
        draw(term.current(), view)
        view.help = false
        for _, name in ipairs(peripheral.getNames()) do
            if peripheral.getType(name) == "monitor" then
                local mon = peripheral.wrap(name)
                sizeMonitor(mon, 4 + 2 * #cfg.patterns)
                monitorRows[name] = draw(mon, view)
            end
        end
    end
    local function toggle(n)
        local p = cfg.patterns[n]
        if not p then return end
        p.off = not p.off or nil
        p.status = p.off and "OFF" or "WAITING"
        save(cfg); screens()
    end
    local rounds = 0
    local timer = os.startTimer(0)
    screens()
    while true do
        local ev, a, b, c = os.pullEvent()
        if ev == "timer" and a == timer then
            rounds = rounds + 1
            if rounds % 6 == 0 then rediscover() end
            snap = bridge and engine.snapshot(bridge) or nil
            if snap then
                engine.round({ patterns = cfg.patterns, factories = found.factories,
                    mover = mover, snap = snap, batch = batch })
            end
            screens()
            timer = os.startTimer(wait)
        elseif ev == "peripheral" or ev == "peripheral_detach" then
            rediscover(); screens()
        elseif ev == "char" then
            local n = tonumber(a)
            if a == "q" or a == "Q" then break
            elseif a == "p" or a == "P" then
                -- Menus wait for keys only, so the round timer may be lost: restart it.
                addMenu(cfg, snap or (bridge and engine.snapshot(bridge))); screens()
                timer = os.startTimer(0)
            elseif a == "d" or a == "D" then
                deleteMenu(cfg); screens()
                timer = os.startTimer(0)
            elseif n then
                toggle(n)
            end
        elseif ev == "monitor_touch" then
            -- Tap a pattern on the monitor to turn it on or off.
            local rows = monitorRows[a]
            if rows and rows[c] then toggle(rows[c]) end
        end
    end
    term.setBackgroundColor(colors.black); term.clear(); term.setCursorPos(1, 1)
    say("Mekanism Processing stopped. Type process to start it again.", colors.yellow)
end

local args = { ... }
if #args == 0 then run() else command(args) end
