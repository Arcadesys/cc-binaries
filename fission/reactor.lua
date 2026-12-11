-- Fission Reactor: watches a Mekanism fission reactor and stops it (SCRAM) before it
-- can get hurt. Big, plain screen; every state is written in words.
--
-- Put a wired modem on the computer and on a Fission Reactor Logic Adapter (or a
-- Fission Reactor Port), join them with cable, right-click both modems so they turn
-- red. A monitor and a speaker on the same network are used too.
--
-- It stops the reactor when it is too hot, damaged, low on coolant, or when the heated
-- coolant or waste tank is nearly full, or when it can't read the reactor. After a stop
-- the reactor stays off until someone presses START and every gauge reads OK.
--
--   reactor               run (also what starts on boot)
--   reactor status        print the readings once
--   reactor limits        show where it stops the reactor
--   reactor set NAME N    change a limit (maxTemp, maxDamage, minCoolant, maxHeated,
--                         maxWaste, maxBurn); it can only be made safer than the ceiling
local dir = fs.getDir(shell and shell.getRunningProgram() or "fission/reactor.lua")
package.path = "/" .. dir .. "/?.lua;" .. package.path
local safety = require("safety")

local CONFIG = "/reactor.json"
local TICK = 0.25

---------------------------------------------------------------- config

local function loadCfg()
    local cfg
    if fs.exists(CONFIG) then
        local f = fs.open(CONFIG, "r"); local s = f.readAll(); f.close()
        cfg = textutils.unserializeJSON(s)
    end
    return type(cfg) == "table" and cfg or {}
end

local function saveCfg(cfg)
    local f = fs.open(CONFIG, "w"); f.write(textutils.serializeJSON(cfg)); f.close()
end

---------------------------------------------------------------- drawing

-- Strong pairs only: black on lime / yellow / white, white on red.
local LOOK = {
    RUN = { colors.black, colors.lime }, OFF = { colors.black, colors.white },
    STOP = { colors.white, colors.red }, WATCH = { colors.black, colors.yellow },
    OK = { colors.black, colors.lime }, LOW = { colors.black, colors.yellow },
}

local function fit(s, w) s = tostring(s); if #s > w then return s:sub(1, math.max(0, w)) end return s end

local function fill(t, y, w, bg)
    t.setCursorPos(1, y); t.setBackgroundColor(bg); t.write((" "):rep(w))
end

local function put(t, x, y, text, fg, bg)
    t.setCursorPos(x, y); t.setTextColor(fg); t.setBackgroundColor(bg); t.write(text)
end

local function center(t, y, w, text, fg, bg)
    text = fit(text, w)
    fill(t, y, w, bg)
    put(t, math.floor((w - #text) / 2) + 1, y, text, fg, bg)
end

-- Bar: white cells for the amount, dark gray for the rest, a "|" at the limit.
local function bar(t, x, y, width, frac, limit)
    if width < 3 then return end
    frac = math.max(0, math.min(1, frac or 0))
    local n = math.floor(frac * width + 0.5)
    local mark = limit and math.max(1, math.min(width, math.floor(limit * width + 0.5)))
    for i = 1, width do
        local filled = i <= n
        local ch = (i == mark) and "|" or " "
        put(t, x + i - 1, y, ch, filled and colors.black or colors.white, filled and colors.white or colors.gray)
    end
end

-- Buttons along one 3-row band; returns their hit boxes { x1, x2, y1, y2, id }.
local function buttons(t, y, w, list)
    local boxes = {}
    local gap = 1
    local total = 0
    for _, b in ipairs(list) do total = total + b.w end
    total = total + gap * (#list - 1)
    local x = math.max(1, math.floor((w - total) / 2) + 1)
    for _, b in ipairs(list) do
        local fg, bg = b.fg, b.bg
        for r = 0, 2 do put(t, x, y + r, (" "):rep(b.w), fg, bg) end
        local label = fit(b.label, b.w)
        put(t, x + math.floor((b.w - #label) / 2), y + 1, label, fg, bg)
        boxes[#boxes + 1] = { x, x + b.w - 1, y, y + 2, b.id }
        x = x + b.w + gap
    end
    return boxes
end

-- Dark red, so white on red reads clearly (the default red is too light).
local RED = 0xA00000
local function palette(t)
    if t.setPaletteColor then t.setPaletteColor(colors.red, RED) end
end
local function unpalette(t)
    if t.setPaletteColor and term.nativePaletteColor then
        t.setPaletteColor(colors.red, term.nativePaletteColor(colors.red))
    end
end

-- The whole screen. Short screens (a monitor at big text) drop the spacer rows;
-- narrow ones drop the bars and use short buttons.
local function draw(t, view)
    local w, h = t.getSize()
    local tall = h >= 19
    local narrow = w < 46
    t.setBackgroundColor(colors.black); t.clear()
    local r, mem, lim = view.r, view.mem, view.lim
    -- Title.
    fill(t, 1, w, colors.white)
    put(t, 2, 1, fit("FISSION REACTOR", w - 2), colors.black, colors.white)
    -- Banner: the state in words.
    local b = safety.banner(mem, r, lim)
    local look = LOOK[b.kind]
    local y = 2
    if tall then fill(t, y, w, look[2]); y = y + 1 end
    center(t, y, w, b[1], look[1], look[2])
    center(t, y + 1, w, b[2], look[1], look[2])
    y = y + (tall and 3 or 2)
    if r.ok then
        local rows = safety.judge(r, lim)
        local valueX, stateX = 14, 23
        local barX = 31
        for _, row in ipairs(rows) do
            put(t, 2, y, fit(row.label, 12), colors.white, colors.black)
            put(t, valueX, y, fit(row.text, 8), colors.white, colors.black)
            local lk = LOOK[row.state] or LOOK.OK
            put(t, stateX, y, " " .. fit(row.state, 5) .. (" "):rep(6 - #row.state), lk[1], lk[2])
            bar(t, barX, y, w - barX, row.frac, row.limit)
            y = y + 1
        end
        -- Burn rate.
        local burn = tonumber(r.burn) or 0
        local text = ("%.1f of %d mB/t"):format(burn, tonumber(r.maxBurn) or 0)
        if r.active and r.actualBurn and math.abs(r.actualBurn - burn) > 0.05 then
            text = text .. (" (burning %.1f)"):format(r.actualBurn)
        end
        put(t, 2, y, "BURN RATE", colors.white, colors.black)
        put(t, valueX, y, fit(text, w - valueX), colors.white, colors.black)
        y = y + 1
    else
        put(t, 2, y, fit(r.detail or "", w - 2), colors.white, colors.black)
    end
    -- Buttons: at the bottom of a tall screen, right under the gauges on a short one.
    local by = tall and math.max(y + 1, h - (view.keys and 5 or 3)) or math.max(y, h - 2)
    local boxes = {}
    if by + 2 <= h then
        local big = narrow and 8 or 14
        boxes = buttons(t, by, w, {
            { id = "stop", label = "STOP", w = big, fg = colors.white, bg = colors.red },
            { id = "start", label = "START", w = big, fg = colors.black, bg = colors.lime },
            { id = "less", label = narrow and "-" or "- BURN", w = narrow and 5 or 8, fg = colors.black, bg = colors.white },
            { id = "more", label = narrow and "+" or "+ BURN", w = narrow and 5 or 8, fg = colors.black, bg = colors.white },
        })
    end
    if view.keys then
        if view.message and by + 3 < h then put(t, 2, h - 1, fit(view.message, w - 2), colors.yellow, colors.black) end
        fill(t, h, w, colors.gray)
        put(t, 2, h, fit("S stop  R start  +/- burn  Q quit (stops it)", w - 2), colors.white, colors.gray)
    end
    return boxes
end

-- Biggest text that still fits on a monitor: 13 rows and 30 columns at least.
local function sizeMonitor(mon)
    if not mon.setTextScale then return end
    for _, scale in ipairs({ 5, 4.5, 4, 3.5, 3, 2.5, 2, 1.5, 1, 0.5 }) do
        mon.setTextScale(scale)
        local w, h = mon.getSize()
        if w >= 30 and h >= 13 then return end
    end
end

---------------------------------------------------------------- the reactor

local function runAll(...)
    if parallel and parallel.waitForAll then parallel.waitForAll(...) else for _, f in ipairs({ ... }) do f() end end
end

local function act(p, action)
    if not p or not action then return true end
    local ok, err = pcall(p[action])
    -- "already off" / "already on" is fine.
    return ok, err
end

local function alarm(speakers)
    for _, s in ipairs(speakers) do pcall(s.playNote, "bell", 3, 18) end
end

local function say(text, color)
    if term.isColor() then term.setTextColor(color or colors.white) end
    print(text)
    term.setTextColor(colors.white)
end

local function run()
    local cfg = loadCfg()
    local lim = safety.limits(cfg)
    local mem = {}
    local name, p = safety.find(peripheral)
    local r = safety.read(p, runAll)
    local message
    local monitors, speakers = {}, {}
    local boxes = {}
    local alarmLeft = 0
    local function devices()
        -- Text scale is set only on monitors new to us: setting it queues a
        -- monitor_resize, which must not lead back here.
        local old = monitors
        monitors, speakers = {}, {}
        for _, n in ipairs(peripheral.getNames()) do
            local t = peripheral.getType(n)
            if t == "monitor" then
                local m = old[n]
                if not m then m = peripheral.wrap(n); sizeMonitor(m); palette(m) end
                monitors[n] = m
            elseif t == "speaker" then speakers[#speakers + 1] = peripheral.wrap(n) end
        end
        name, p = safety.find(peripheral)
    end
    local function screens()
        boxes = {}
        boxes.term = draw(term.current(), { r = r, mem = mem, lim = lim, keys = true, message = message })
        for n, m in pairs(monitors) do boxes[n] = draw(m, { r = r, mem = mem, lim = lim }) end
    end
    local function redstoneAlarm()
        if cfg.alarmSide and redstone then
            pcall(redstone.setOutput, cfg.alarmSide, mem.latch ~= nil and mem.latch ~= "STOPPED BY HAND")
        end
    end
    -- One round: read, decide, act. want = 'start' / 'stop' / nil.
    local function round(want)
        r = safety.read(p, runAll)
        local action, msg = safety.decide(mem, r, lim, want)
        if action and p then
            local ok, err = act(p, action)
            if not ok and action == "activate" then msg = "Mekanism said no: " .. tostring(err) end
            -- A safety stop that really stopped it: ring the speakers.
            if ok and action == "scram" and want ~= "stop" then alarmLeft = 6 end
            if ok then r = safety.read(p, runAll) end
        end
        if msg then message = msg end
        redstoneAlarm()
    end
    local function burn(delta)
        if not r.ok or not p then return end
        local target = safety.burnTarget(r, lim, (tonumber(r.burn) or 0) + delta * safety.burnStep(r))
        local ok, err = pcall(p.setBurnRate, target)
        if ok then r.burn = target end
        message = ok and ("Burn rate " .. ("%.1f"):format(target) .. " mB/t") or ("Mekanism said no: " .. tostring(err))
    end
    local function press(id)
        if id == "stop" then round("stop")
        elseif id == "start" then round("start")
        elseif id == "less" then burn(-1)
        elseif id == "more" then burn(1) end
        screens()
    end
    local function hit(list, x, y)
        for _, b in ipairs(list or {}) do
            if x >= b[1] and x <= b[2] and y >= b[3] and y <= b[4] then return b[5] end
        end
    end
    palette(term.current())
    devices()
    round(nil)
    screens()
    local timer = os.startTimer(TICK)
    while true do
        local ev, a, b, c = os.pullEventRaw()
        if ev == "timer" and a == timer then
            round(nil)
            if alarmLeft > 0 then alarmLeft = alarmLeft - 1; alarm(speakers) end
            screens()
            timer = os.startTimer(TICK)
        elseif ev == "peripheral" or ev == "peripheral_detach" then
            devices(); round(nil); screens()
        elseif ev == "monitor_resize" then
            screens()
        elseif ev == "char" then
            if a == "s" or a == "S" or a == " " then press("stop")
            elseif a == "r" or a == "R" then press("start")
            elseif a == "+" or a == "=" then press("more")
            elseif a == "-" or a == "_" then press("less")
            elseif a == "q" or a == "Q" then break end
        elseif ev == "mouse_click" then
            local id = hit(boxes.term, b, c); if id then press(id) end
        elseif ev == "monitor_touch" then
            local id = hit(boxes[a], b, c); if id then press(id) end
        elseif ev == "terminate" then
            break
        end
    end
    -- Nobody is watching any more, so the reactor stops too.
    local stopped = r.ok and r.active and act(p, "scram")
    unpalette(term.current())
    for _, m in pairs(monitors) do
        unpalette(m)
        m.setBackgroundColor(colors.black); m.clear(); m.setCursorPos(1, 1)
        m.setTextColor(colors.white); m.write("REACTOR NOT WATCHED")
    end
    term.setBackgroundColor(colors.black); term.clear(); term.setCursorPos(1, 1)
    if stopped then say("Reactor stopped, because nothing is watching it now.", colors.yellow) end
    say("Fission Reactor closed. Type reactor to start it again.", colors.yellow)
end

---------------------------------------------------------------- commands

local NAMES = { "maxTemp", "maxDamage", "minCoolant", "maxHeated", "maxWaste", "maxBurn" }
local UNITS = { maxTemp = " K", maxDamage = " %", maxBurn = " mB/t" }

local function showLimit(k, v)
    if k:find("Coolant") or k:find("Heated") or k:find("Waste") then
        return ("%-11s %d %%"):format(k, math.floor(v * 100 + 0.5))
    end
    return ("%-11s %s%s"):format(k, tostring(v), UNITS[k] or "")
end

local function command(args)
    local cmd = args[1]
    if cmd == "status" then
        local name, p = safety.find(peripheral)
        local r = safety.read(p, runAll)
        if not r.ok then say(r.why .. (r.detail and (": " .. r.detail) or ""), colors.red); return end
        say("Reactor: " .. name .. "  " .. (r.active and "RUNNING" or "OFF"))
        for _, row in ipairs(safety.judge(r, safety.limits(loadCfg()))) do
            print(("%-12s %-8s %s"):format(row.label, row.text, row.state))
        end
        print(("BURN RATE    %.1f of %d mB/t"):format(tonumber(r.burn) or 0, tonumber(r.maxBurn) or 0))
    elseif cmd == "limits" then
        local lim = safety.limits(loadCfg())
        say("It stops the reactor at:")
        for _, k in ipairs(NAMES) do
            if lim[k] then print(showLimit(k, lim[k])) end
        end
        print("Change one: reactor set maxTemp 900")
    elseif cmd == "set" then
        local key, value = args[2], tonumber(args[3])
        local known
        for _, k in ipairs(NAMES) do if k:lower() == tostring(key):lower() then known = k end end
        if not known or not value then say("Use: reactor set NAME NUMBER  (names: reactor limits)", colors.red); return end
        -- Tank limits can be given as 80 or 0.8.
        if (known == "minCoolant" or known == "maxHeated" or known == "maxWaste") and value > 1 then value = value / 100 end
        local cfg = loadCfg()
        cfg[known] = value
        local got = safety.limits(cfg)[known]
        if known ~= "maxBurn" then cfg[known] = got end
        saveCfg(cfg)
        if got ~= value and known ~= "maxBurn" then say("That is past the safe ceiling, so it is set to:", colors.yellow) end
        print(showLimit(known, got or value))
        print("Restart the reactor program (or the computer) to use it.")
    else
        say("Use: reactor, reactor status, reactor limits, reactor set NAME N", colors.yellow)
    end
end

local args = { ... }
if #args == 0 then run() else command(args) end
