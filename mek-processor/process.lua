-- Mekanism Processing: feeds Mekanism machines from the RS network.
--
-- Wire the computer, an RS Bridge and the machines together with wired modems
-- (right-click each modem so it turns red). The machines send their results back
-- into storage themselves (auto-eject into pipes, an RS Importer, ...). This
-- program finds the bridge and every machine by itself, then keeps feeding them
-- whatever your patterns say.
--
--   process              run (the screen; also what starts on boot)
--   process list         the patterns
--   process load [N]     add a ready-made pattern (no N = show the list)
--   process add          paste a pattern as JSON (one line), see engine.lua
--   process remove N     delete pattern N
--   process off N / on N stop or restart pattern N
--   process machines     what it found on the network
local dir = fs.getDir(shell and shell.getRunningProgram() or "mek-processor/process.lua")
package.path = "/" .. dir .. "/?.lua;" .. package.path
local engine = require("engine")
local presets = require("presets")

local CONFIG = "/process.json"
local SAVED = { "name", "machine", "in", "tag", "out", "stock", "makes", "keep", "off" }

---------------------------------------------------------------- config

local function load()
    local cfg
    if fs.exists(CONFIG) then
        local f = fs.open(CONFIG, "r"); local s = f.readAll(); f.close()
        cfg = textutils.unserializeJSON(s)
    end
    cfg = type(cfg) == "table" and cfg or {}
    cfg.patterns = type(cfg.patterns) == "table" and cfg.patterns or {}
    local ok = {}
    for _, p in ipairs(cfg.patterns) do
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

local function copyPreset(p)
    local c = {}
    for _, k in ipairs(SAVED) do c[k] = p[k] end
    return c
end

---------------------------------------------------------------- screen

local STATUS_COLOR = {
    WORKING = colors.lime, STOCKED = colors.lightBlue, ["NO INPUT"] = colors.orange,
    BUSY = colors.yellow, ["NO MACHINE"] = colors.red, OFF = colors.lightGray,
    WAITING = colors.white,
}
local STATUS_WORDS = {
    WORKING = "WORKING", STOCKED = "STOCKED - enough made", ["NO INPUT"] = "NO INPUT in storage",
    BUSY = "MACHINES FULL", ["NO MACHINE"] = "NO MACHINE found", OFF = "OFF", WAITING = "WAITING",
}

local function fit(s, w) s = tostring(s); if #s > w then return s:sub(1, math.max(1, w)) end return s end

local function line(t, y, text, fg, bg)
    local w = t.getSize()
    t.setCursorPos(1, y)
    t.setBackgroundColor(bg or colors.black)
    t.setTextColor(fg or colors.white)
    t.write(fit(text, w) .. (" "):rep(math.max(0, w - #text)))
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
        line(t, y, "NO RS BRIDGE FOUND", colors.white, colors.red); y = y + 1
        line(t, y, "Put a wired modem on it, turn it red", colors.white); y = y + 1
    else
        line(t, y, "Storage OK  Machines: " .. view.count, colors.white); y = y + 1
    end
    y = y + 1
    local bottom = view.help and h - 1 or h
    if #view.patterns == 0 then
        line(t, y, "No patterns yet.", colors.yellow); y = y + 1
        if view.help then line(t, y, "Press P to pick one.", colors.yellow) end
    end
    for i, p in ipairs(view.patterns) do
        if y + 1 > bottom then
            line(t, bottom, "+ more: make the screen bigger", colors.lightGray); break
        end
        local s = p.status or "WAITING"
        line(t, y, (i <= 9 and tostring(i) or " ") .. " " .. p.name, colors.white)
        local detail = "  " .. (STATUS_WORDS[s] or s)
        if s == "WORKING" and (p.moved or 0) > 0 then detail = detail .. "  fed " .. p.moved end
        if p.machineCount and p.machineCount > 0 and s ~= "NO MACHINE" then
            local more = "  " .. p.machineCount .. (p.machineCount == 1 and " machine" or " machines")
            -- Only when it fits: a cut-off word is harder to read than none.
            if #detail + #more <= w then detail = detail .. more end
        end
        line(t, y + 1, detail, STATUS_COLOR[s] or colors.white)
        rows[y], rows[y + 1] = i, i
        y = y + 2
    end
    if view.help then
        line(t, h, " 1-9 ON/OFF  P ADD  Q QUIT", colors.black, colors.yellow)
    end
    return rows
end

-- Biggest text that still fits the patterns on a monitor.
local function sizeMonitor(mon, rows)
    if not mon.setTextScale then return end
    for _, scale in ipairs({ 3, 2.5, 2, 1.5, 1, 0.5 }) do
        mon.setTextScale(scale)
        local w, h = mon.getSize()
        if (w >= 22 and h >= rows) or scale == 0.5 then return end
    end
end

---------------------------------------------------------------- commands

local function say(text, color)
    if term.isColor() and color then term.setTextColor(color) end
    print(text)
    term.setTextColor(colors.white)
end

local function listPresets()
    for i, p in ipairs(presets) do
        say(i .. " " .. p.name, colors.yellow)
        say("   " .. p.about)
    end
end

local function showPatterns(cfg)
    say(#cfg.patterns .. " patterns", colors.yellow)
    for i, p in ipairs(cfg.patterns) do
        say(i .. " " .. p.name .. " -> " .. p.machine .. (p.off and "  (OFF)" or ""))
    end
end

local function addPreset(cfg, which)
    local n = tonumber(which)
    local p = n and presets[n]
    if not p and which then
        for _, q in ipairs(presets) do
            if q.name:lower():find(tostring(which):lower(), 1, true) then p = q; break end
        end
    end
    if not p then return nil end
    local c = engine.check(copyPreset(p))
    cfg.patterns[#cfg.patterns + 1] = c
    save(cfg)
    return c
end

local function command(args)
    local cfg = load()
    local verb = args[1]
    if verb == "list" then
        showPatterns(cfg)
    elseif verb == "load" then
        if not args[2] then listPresets(); say("Type: process load NUMBER", colors.yellow); return end
        local c = addPreset(cfg, table.concat(args, " ", 2))
        if c then say("Added: " .. c.name, colors.lime) else say("No such preset", colors.red) end
    elseif verb == "add" then
        say("Paste one pattern (or a list) as JSON, then Enter:", colors.yellow)
        local text = args[2] and table.concat(args, " ", 2) or read()
        local v = textutils.unserializeJSON(text or "")
        if type(v) ~= "table" then say("That isn't JSON", colors.red); return end
        local list = (#v > 0) and v or { v }
        local added = 0
        for _, p in ipairs(list) do
            local good, why = engine.check(p)
            if good then cfg.patterns[#cfg.patterns + 1] = good; added = added + 1
            else say(why, colors.red) end
        end
        save(cfg)
        say("Added " .. added .. " patterns", colors.lime)
    elseif verb == "remove" or verb == "off" or verb == "on" then
        local n = tonumber(args[2])
        local p = n and cfg.patterns[n]
        if not p then say("Which one? process " .. verb .. " NUMBER", colors.red); showPatterns(cfg); return end
        if verb == "remove" then table.remove(cfg.patterns, n); say("Removed: " .. p.name, colors.lime)
        else p.off = (verb == "off") or nil; say(p.name .. ": " .. verb:upper(), colors.lime) end
        save(cfg)
    elseif verb == "machines" then
        local found = engine.discover(peripheral)
        say("RS Bridge: " .. (found.bridge or "NOT FOUND"), found.bridge and colors.lime or colors.red)
        say(found.count .. " Mekanism machines", colors.yellow)
        for _, m in ipairs(found.machines) do say(m.name .. "  (" .. (m.kind or "other") .. ")") end
    else
        say("process, process list, load, add, remove N, off N, on N, machines", colors.yellow)
    end
end

---------------------------------------------------------------- running

local function pickPreset(cfg)
    term.setBackgroundColor(colors.black); term.clear(); term.setCursorPos(1, 1)
    say("ADD A PATTERN - press its number", colors.yellow)
    listPresets()
    say("Any other key: back", colors.lightGray)
    local _, ch = os.pullEvent("char")
    local c = addPreset(cfg, tonumber(ch))
    return c
end

local function run()
    local cfg = load()
    local batch, wait = tonumber(cfg.batch) or 16, tonumber(cfg.wait) or 5
    local found, mover, bridge = { machines = {}, count = 0 }, nil, nil
    local function rediscover()
        found = engine.discover(peripheral)
        local b = found.bridge and peripheral.wrap(found.bridge)
        if b ~= bridge then bridge = b; mover = b and engine.mover(b, function() end) end
    end
    rediscover()
    local monitorRows = {}
    local function screens()
        local view = { bridge = found.bridge, count = found.count or 0, patterns = cfg.patterns }
        view.help = true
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
    local rounds = 0
    local function toggle(n)
        local p = cfg.patterns[n]
        if not p then return end
        p.off = not p.off or nil
        p.status = p.off and "OFF" or "WAITING"
        save(cfg); screens()
    end
    local timer = os.startTimer(0)
    screens()
    while true do
        local ev, a, b, c = os.pullEvent()
        if ev == "timer" and a == timer then
            rounds = rounds + 1
            if rounds % 6 == 0 then rediscover() end
            if bridge then
                local snap = engine.snapshot(bridge)
                if snap then
                    engine.round({ patterns = cfg.patterns, machines = found.machines, P = peripheral,
                        mover = mover, snap = snap, batch = batch })
                end
            end
            screens()
            timer = os.startTimer(wait)
        elseif ev == "peripheral" or ev == "peripheral_detach" then
            rediscover(); screens()
        elseif ev == "char" then
            local n = tonumber(a)
            if a == "q" or a == "Q" then break
            elseif a == "p" or a == "P" then
                pickPreset(cfg); screens()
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
