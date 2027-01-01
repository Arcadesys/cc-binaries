-- Draconic Reactor: charges, runs and steers a Draconic Evolution reactor, and shuts it
-- down before it can explode. Big, plain screen; every state is written in words.
--
-- Wired modems on: this computer, one Reactor Stabilizer (or the Energy Injector), the
-- flux gate that feeds the injector, and the flux gate behind the stabilizer. An energy
-- core pylon, a monitor and a speaker on the same network are used too.
--
--   draconic                run (also what starts on boot)
--   draconic status         print the readings once
--   draconic gates          show which gate does what
--   draconic gates in NAME [NAME]   the gates that feed the shield; the rest take power out
--   draconic limits         show where it stops the reactor
--   draconic set NAME N     change a limit (goalTemp, maxTemp, minShield, maxUsed, minBackup)
local dir = fs.getDir(shell and shell.getRunningProgram() or "draconic/reactor.lua")
package.path = "/" .. dir .. "/?.lua;" .. package.path
local control = require("control")

local CONFIG = "/draconic.json"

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
    OK = { colors.black, colors.lime }, EMPTY = { colors.black, colors.yellow },
}

local function fit(s, w) return tostring(s):sub(1, math.max(0, w)) end

local function fill(t, y, w, bg)
    t.setCursorPos(1, y); t.setBackgroundColor(bg); t.write((" "):rep(w))
end

local function put(t, x, y, text, fg, bg)
    t.setCursorPos(x, y); t.setTextColor(fg); t.setBackgroundColor(bg or colors.black); t.write(text)
end

local function center(t, y, w, text, fg, bg)
    text = fit(text, w)
    fill(t, y, w, bg)
    put(t, math.floor((w - #text) / 2) + 1, y, text, fg, bg)
end

-- Bar: white cells for the amount, gray for the rest, a "|" at the limit.
local function bar(t, x, y, width, frac, limit)
    if width < 3 then return end
    local n = math.floor(math.max(0, math.min(1, frac or 0)) * width + 0.5)
    local mark = limit and math.max(1, math.min(width, math.floor(limit * width + 0.5)))
    for i = 1, width do
        local filled = i <= n
        put(t, x + i - 1, y, i == mark and "|" or " ", filled and colors.black or colors.white, filled and colors.white or colors.gray)
    end
end

-- Buttons along one 3-row band; returns their hit boxes { x1, x2, y1, y2, id }.
local function buttons(t, y, w, list)
    local boxes, total = {}, #list - 1
    for _, b in ipairs(list) do total = total + b.w end
    local x = math.max(1, math.floor((w - total) / 2) + 1)
    for _, b in ipairs(list) do
        for r = 0, 2 do put(t, x, y + r, (" "):rep(b.w), b.fg, b.bg) end
        local label = fit(b.label, b.w)
        put(t, x + math.floor((b.w - #label) / 2), y + 1, label, b.fg, b.bg)
        boxes[#boxes + 1] = { x, x + b.w - 1, y, y + 2, b.id }
        x = x + b.w + 1
    end
    return boxes
end

-- Dark red, so white on red reads clearly (the default red is too light).
local function palette(t)
    if t.setPaletteColor then t.setPaletteColor(colors.red, 0xA00000) end
end
local function unpalette(t)
    if t.setPaletteColor and term.nativePaletteColor then t.setPaletteColor(colors.red, term.nativePaletteColor(colors.red)) end
end

-- The gate question: which flux gate feeds the shield?
local function drawSetup(t, view)
    local w, h = t.getSize()
    t.setBackgroundColor(colors.black); t.clear()
    fill(t, 1, w, colors.white); put(t, 2, 1, "DRACONIC REACTOR", colors.black, colors.white)
    center(t, 3, w, "WHICH GATE FEEDS THE REACTOR?", colors.black, colors.yellow)
    center(t, 4, w, "The one pointing at the Energy Injector", colors.black, colors.yellow)
    local boxes, y = {}, 6
    for i, n in ipairs(view.setup) do
        if i > 9 or y + 1 > h - 4 then break end
        fill(t, y, w, colors.white); put(t, 2, y, fit(i .. "  " .. n, w - 2), colors.black, colors.white)
        boxes[#boxes + 1] = { 1, w, y, y, i }
        y = y + 2
    end
    put(t, 2, h - 2, fit("To see a gate's name, click its modem off and", w - 2), colors.white)
    put(t, 2, h - 1, fit("on again. The name shows in chat.", w - 2), colors.white)
    fill(t, h, w, colors.gray); put(t, 2, h, fit("Type its number, or tap it.  Q back", w - 2), colors.white, colors.gray)
    return boxes
end

-- The whole screen. Short screens (a monitor at big text) drop the spacer rows;
-- narrow ones drop the bars and use short buttons.
local function draw(t, view)
    if view.setup and view.keys then return drawSetup(t, view) end
    local w, h = t.getSize()
    local tall, narrow = h >= 19, w < 46
    local r, mem, lim = view.r, view.mem, view.lim
    t.setBackgroundColor(colors.black); t.clear()
    fill(t, 1, w, colors.white)
    put(t, 2, 1, fit("DRACONIC REACTOR", w - 2), colors.black, colors.white)
    local b = control.banner(mem, r, lim, view.backup, view.gateWhy)
    local look = LOOK[b.kind]
    local y = 2
    if tall then fill(t, y, w, look[2]); y = y + 1 end
    center(t, y, w, b[1], look[1], look[2])
    center(t, y + 1, w, b[2], look[1], look[2])
    y = y + (tall and 3 or 2)
    if r.ok then
        for _, row in ipairs((control.judge(r, lim, mem.mult, view.backup, view.gateWhy))) do
            put(t, 2, y, fit(row.label, 12), colors.white)
            put(t, 14, y, fit(row.text, 8), colors.white)
            if row.state ~= "" then
                local lk = LOOK[row.state] or LOOK.OK
                put(t, 23, y, " " .. row.state .. (" "):rep(6 - #row.state), lk[1], lk[2])
            end
            bar(t, 31, y, w - 31, row.frac, row.limit)
            y = y + 1
        end
        local run = r.status == "running"
        put(t, 2, y, "MAKING", colors.white)
        put(t, 14, y, fit(control.short(run and r.gen or 0) .. " OP/t", w - 14), colors.white)
        y = y + 1
        if tall or h - y >= 4 then
            put(t, 2, y, "YOU KEEP", colors.white)
            local flowIn = r.hot and mem.flowIn or 0
            local text = control.short((run and r.gen or 0) - flowIn) .. " OP/t"
            if not narrow then text = text .. "  (shield uses " .. control.short(flowIn) .. ")" end
            put(t, 14, y, fit(text, w - 14), colors.white)
            y = y + 1
        end
    else
        put(t, 2, y, fit(r.detail or "", w - 2), colors.white)
    end
    local by = tall and math.max(y, h - (view.keys and 5 or 3)) or math.max(y, h - 2)
    local boxes = {}
    if by + 2 <= h then
        local big, small = narrow and 8 or 13, narrow and 5 or 9
        boxes = buttons(t, by, w, {
            { id = "stop", label = "STOP", w = big, fg = colors.white, bg = colors.red },
            { id = "start", label = "START", w = big, fg = colors.black, bg = colors.lime },
            { id = "less", label = narrow and "-" or "- POWER", w = small, fg = colors.black, bg = colors.white },
            { id = "more", label = narrow and "+" or "+ POWER", w = small, fg = colors.black, bg = colors.white },
        })
    end
    if view.keys then
        if view.message and by + 3 < h then put(t, 2, h - 1, fit(view.message, w - 2), colors.yellow) end
        fill(t, h, w, colors.gray)
        put(t, 2, h, fit("S stop  R start  +/- power  G gates  Q quit", w - 2), colors.white, colors.gray)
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

local function all(jobs)
    if #jobs == 0 then return end
    if parallel and parallel.waitForAll then parallel.waitForAll(table.unpack(jobs)) else for _, f in ipairs(jobs) do f() end end
end

local function wrap(name) return name and peripheral.wrap(name) or nil end

-- The reactor and the backup power together, so both cost one game tick.
local function readAll(found)
    local p, store = wrap(found.reactor), wrap(found.storage and found.storage.name)
    local info, err, stored, most
    local jobs = {}
    if p then
        jobs[1] = function()
            local ok, v = pcall(p.getReactorInfo)
            if ok then info = v else err = tostring(v) end
        end
    end
    if store then
        local pylon = found.storage.kind == "pylon"
        -- Mekanism counts in joules: 2.5 J = 1 OP.
        local get, max, unit = pylon and store.getEnergyStored or store.getEnergy, pylon and store.getMaxEnergyStored or store.getMaxEnergy, pylon and 1 or 0.4
        if get and max then
            jobs[#jobs + 1] = function() local ok, v = pcall(get); stored = ok and tonumber(v) and v * unit end
            jobs[#jobs + 1] = function() local ok, v = pcall(max); most = ok and tonumber(v) and v * unit end
        end
    end
    all(jobs)
    local r = p and control.parse(info, err) or { ok = false, why = "REACTOR NOT FOUND" }
    local backup = stored and most and most > 0 and { stored = stored, max = most } or nil
    return r, backup
end

-- Open each gate by its share of flow.
local function setGates(names, flow, jobs)
    for _, n in ipairs(names) do
        local g = wrap(n)
        local share = math.floor(math.max(0, math.min(flow, 9e15)) / #names)
        if g then
            jobs[#jobs + 1] = function() pcall(g.setFlowOverride, share) end
            jobs[#jobs + 1] = function() pcall(g.setOverrideEnabled, true) end
        end
    end
end

local function say(text, color)
    if term.isColor() then term.setTextColor(color or colors.white) end
    print(text)
    term.setTextColor(colors.white)
end

local function run()
    local cfg = loadCfg()
    local lim = control.limits(cfg)
    local mem = { mult = tonumber(cfg.multiplier), supply = tonumber(cfg.supply) }
    local found = control.find(peripheral)
    local ins, outs, gateWhy = control.gates(cfg, found)
    local r, backup = { ok = false, why = "REACTOR NOT FOUND" }, nil
    local message, want, setup
    local monitors, speakers, boxes = {}, {}, {}
    local rescan, redraw, alarmLeft, charging = true, true, 0, nil

    -- Monitors only; safe to call from the screen side.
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
        found = control.find(peripheral)
        ins, outs, gateWhy = control.gates(cfg, found)
    end
    local function screens()
        local view = { r = r, mem = mem, lim = lim, backup = backup, gateWhy = gateWhy, message = message, setup = setup }
        for n, m in pairs(monitors) do boxes[n] = draw(m, view) end
        view.keys = true
        boxes.term = draw(term.current(), view)
    end

    -- One round: read, decide, act, set the gates. About 3 game ticks.
    local function round()
        if rescan then rescan = false; devices() end
        local pressed = want; want = nil
        r, backup = readAll(found)
        if r.ok then
            local m = control.multiplier(r)
            if m then mem.mult = m end
            control.measure(mem, r, math.floor(os.clock() * 20 + 0.5))
        end
        -- Told to charge last round, and still cold: the reactor said no.
        if charging and r.ok and r.status ~= "warming_up" then
            message, mem.go = "It won't charge. Check its 4 stabilizers.", nil
        end
        charging = nil
        local wasGo = mem.go
        local action, msg = control.decide(mem, r, lim, pressed, backup, gateWhy)
        if wasGo and not mem.go and r.status == "warming_up" or action == "activate" then
            cfg.supply, cfg.multiplier = mem.supply, mem.mult; saveCfg(cfg)
        end
        if msg then message = msg end
        local jobs = {}
        if action and found.reactor then
            jobs[1] = function() pcall(peripheral.call, found.reactor, action .. "Reactor") end
            charging = action == "charge"
            if action == "stop" and pressed ~= "stop" and r.ok then alarmLeft = 24 end
        end
        local flowIn, flowOut = control.flows(r, lim, mem)
        if r.ok then mem.flowIn, mem.blind = flowIn, nil
        elseif not mem.blind then mem.flowIn, mem.blind = flowIn, true end
        -- Gates are only touched when it is clear which is which, and never to 0 blindly.
        if r.ok or (mem.flowIn or 0) > 0 then
            setGates(ins, flowIn, jobs)
            setGates(outs, flowOut, jobs)
        end
        all(jobs)
        if r.ok and r.status == "beyond_hope" then alarmLeft = 24 end
        if alarmLeft > 0 then
            if alarmLeft % 4 == 0 then for _, s in ipairs(speakers) do pcall(s.playNote, "bell", 3, 18) end end
            alarmLeft = alarmLeft - 1
        end
        if cfg.alarmSide and redstone then
            pcall(redstone.setOutput, cfg.alarmSide, mem.latch ~= nil and mem.latch ~= "STOPPED BY HAND")
        end
        redraw = true
    end

    -- Stop it and leave the shield gate wide enough to last until it is cool, with nobody
    -- watching: the drain only falls after a stop.
    local function leave()
        if not found.reactor then return false end
        local now = readAll(found)
        local hot = now.ok and now.hot or not now.ok and mem.wasHot
        if not hot and not (now.ok and now.status == "warming_up") then return false end
        local jobs = { function() pcall(peripheral.call, found.reactor, "stopReactor") end }
        if hot then
            local flowIn = control.flows(now, lim, mem)
            setGates(ins, flowIn * 1.25, jobs)
            setGates(outs, 0, jobs)
        end
        all(jobs)
        return hot
    end

    local function askGates()
        if r.ok and r.hot then message = "Gates can only be changed when it is off."
        elseif #found.gates < 2 then message = "Put a wired modem on each flux gate first."
        else setup = found.gates end
    end
    local function press(id)
        if id == "stop" or id == "start" then want = id
        elseif id == "less" or id == "more" then
            local goal, why = control.newGoal(r, lim, mem, id == "more" and 1 or -1)
            if goal ~= lim.goalTemp then lim.goalTemp = goal; cfg.goalTemp = goal; saveCfg(cfg) end
            message = why or ("Heat goal %d C"):format(goal)
        elseif type(id) == "number" and setup and setup[id] and not (r.ok and r.hot) then
            cfg.gateIn, cfg.gateOut = { setup[id] }, {}
            for i, n in ipairs(setup) do if i ~= id then cfg.gateOut[#cfg.gateOut + 1] = n end end
            saveCfg(cfg); setup = nil
            ins, outs, gateWhy = control.gates(cfg, found)
            message = cfg.gateIn[1] .. " feeds the shield."
        end
        screens()
    end
    local function hit(list, x, y)
        for _, b in ipairs(list or {}) do
            if x >= b[1] and x <= b[2] and y >= b[3] and y <= b[4] then return b[5] end
        end
    end

    -- Two loops side by side, so a key pressed while the reactor is being read isn't lost.
    local function steering()
        while true do
            round()
            local timer = os.startTimer(0.05)
            repeat local ev, id = os.pullEventRaw() until ev == "timer" and id == timer
        end
    end
    local function screen()
        local timer = os.startTimer(0.25)
        while true do
            local ev, a, b, c = os.pullEventRaw()
            if ev == "timer" and a == timer then
                if redraw then redraw = false; screens() end
                timer = os.startTimer(0.25)
            elseif ev == "peripheral" or ev == "peripheral_detach" then rescan = true
            elseif ev == "monitor_resize" then screens()
            elseif ev == "char" then
                local k = a:lower()
                if setup and tonumber(k) then press(tonumber(k))
                elseif setup and k == "q" then setup = nil; screens()
                elseif k == "s" or k == " " then press("stop")
                elseif k == "r" then press("start")
                elseif k == "+" or k == "=" then press("more")
                elseif k == "-" or k == "_" then press("less")
                elseif k == "g" then askGates(); screens()
                elseif k == "q" then return end
            elseif ev == "mouse_click" then
                local id = hit(boxes.term, b, c); if id then press(id) end
            elseif ev == "monitor_touch" then
                local id = hit(boxes[a], b, c); if id then press(id) end
            elseif ev == "terminate" then return end
        end
    end

    palette(term.current())
    -- A bug here must not leave a hot core alone: stop it, hold the shield, carry on watching.
    while true do
        local ok, err = pcall(parallel.waitForAny, steering, screen)
        if ok or tostring(err):find("Terminated", 1, true) then break end
        pcall(leave)
        mem.latch, mem.go, message = "PROGRAM ERROR", nil, tostring(err)
        rescan = true
        local timer = os.startTimer(1)
        repeat local ev, id = os.pullEventRaw() until ev == "timer" and id == timer or ev == "terminate"
    end
    local _, wasHot = pcall(leave)
    unpalette(term.current())
    for _, m in pairs(monitors) do
        unpalette(m)
        m.setBackgroundColor(colors.black); m.clear(); m.setCursorPos(1, 1)
        m.setTextColor(colors.white); m.write("REACTOR NOT WATCHED")
    end
    term.setBackgroundColor(colors.black); term.clear(); term.setCursorPos(1, 1)
    if wasHot == true then
        say("Reactor told to shut down, because nothing is watching it now.", colors.yellow)
        say("Keep its shield power on until it is under 2000 C.", colors.yellow)
    end
    say("Draconic Reactor closed. Type draconic to start it again.", colors.yellow)
end

---------------------------------------------------------------- commands

local NAMES = { "goalTemp", "maxTemp", "minShield", "maxUsed", "minBackup" }

local function showLimit(k, v)
    if k == "minShield" or k == "maxUsed" then return ("%-10s %d %%"):format(k, math.floor(v * 100 + 0.5)) end
    if k == "minBackup" then return ("%-10s %s OP"):format(k, control.short(v)) end
    return ("%-10s %d C"):format(k, v)
end

local function command(args)
    local cmd, cfg = args[1], loadCfg()
    local found = control.find(peripheral)
    if cmd == "status" then
        local r, backup = readAll(found)
        if not r.ok then say(r.why .. (r.detail and (": " .. r.detail) or ""), colors.red); return end
        local _, _, why = control.gates(cfg, found)
        say("Reactor: " .. r.status:upper():gsub("_", " "))
        for _, row in ipairs((control.judge(r, control.limits(cfg), cfg.multiplier, backup, why))) do
            print(("%-12s %-9s %s"):format(row.label, row.text, row.state))
        end
        print("MAKING       " .. control.short(r.status == "running" and r.gen or 0) .. " OP/t")
        if why then say(why, colors.yellow) end
    elseif cmd == "gates" and args[2] == "in" and args[3] then
        local r = readAll(found)
        if r.ok and r.hot then say("Gates can only be changed when it is off.", colors.red); return end
        local isIn, here = {}, {}
        for _, n in ipairs(found.gates) do here[n] = true end
        cfg.gateIn, cfg.gateOut = {}, {}
        for i = 3, #args do
            if not here[args[i]] then say("No flux gate called " .. args[i] .. " here. Type: draconic gates", colors.red); return end
            isIn[args[i]] = true; cfg.gateIn[#cfg.gateIn + 1] = args[i]
        end
        for _, n in ipairs(found.gates) do if not isIn[n] then cfg.gateOut[#cfg.gateOut + 1] = n end end
        if #cfg.gateOut == 0 then say("One gate must be left to take power out.", colors.red); return end
        saveCfg(cfg); say("Saved.", colors.lime)
        command({ "gates" })
    elseif cmd == "gates" then
        if #found.gates == 0 then say("No flux gates found. Put a wired modem on each.", colors.yellow) end
        local job = {}
        for _, n in ipairs(cfg.gateIn or {}) do job[n] = "feeds the shield" end
        for _, n in ipairs(cfg.gateOut or {}) do job[n] = "takes power out" end
        for _, n in ipairs(found.gates) do print(n .. "  " .. (job[n] or "not set")) end
    elseif cmd == "limits" then
        local lim = control.limits(cfg)
        say("Heat goal, and where it stops the reactor:")
        for _, k in ipairs(NAMES) do print(showLimit(k, lim[k])) end
        print("Change one: draconic set maxTemp 7000")
    elseif cmd == "set" then
        local value, known = tonumber(args[3]), nil
        for _, k in ipairs(NAMES) do if k:lower() == tostring(args[2]):lower() then known = k end end
        if not known or not value then say("Use: draconic set NAME NUMBER  (names: draconic limits)", colors.red); return end
        -- Shares can be given as 80 or 0.8.
        if (known == "minShield" or known == "maxUsed") and value > 1 then value = value / 100 end
        cfg[known] = value
        local got = control.limits(cfg)[known]
        cfg[known] = got; saveCfg(cfg)
        if got ~= value then say("That is past what is safe, so it is set to:", colors.yellow) end
        print(showLimit(known, got))
        print("Restart the reactor program (or the computer) to use it.")
    else
        say("Use: draconic, draconic status, draconic gates, draconic limits, draconic set NAME N", colors.yellow)
    end
end

local args = { ... }
if #args == 0 then run() else command(args) end
