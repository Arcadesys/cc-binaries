-- Smoke test driver. CraftOS-PC runs this before its shell on every boot
-- (craftos --script tools/smoke/smoke.lua --args "<scenario> <base URL>");
-- tools/smoke/run.py starts it, one blank computer per scenario.
--
-- A scenario (tools/smoke/scenarios/<name>.lua) returns
--   { setup = function(T) ... end,           -- every boot: attach monitors, modems, ...
--     phases = { function(T) ... end, ... } } -- one per boot; T.reboot() ends a phase
-- and drives the computer like a player: T.start runs a program the way the shell
-- would, T.tap / T.key / T.type / T.ctrlT send input, T.waitFor reads the screen.
--
-- Fails on: a Lua error anywhere (printError), a program that stops when it should
-- still be running, text that never shows up, or the whole run taking too long.
-- Results go to /results (mounted from the host): log.txt, result.json, and a JSON
-- dump of every screen at each T.shot (tools/smoke/png.py turns them into PNGs).
-- CraftOS-PC runs --script from /rom/startup.lua, which every new shell runs again:
-- forget it, so the shells this starts don't start the smoke test inside themselves.
_G._CCPC_STARTUP_SCRIPT = nil
local args = { ... }
local SCENARIO, BASE = args[1], args[2]
local RESULTS = "/results"
local STATE = RESULTS .. "/state.json"

local function readJSON(p)
    if not fs.exists(p) then return nil end
    local f = fs.open(p, "r"); local s = f.readAll(); f.close()
    return textutils.unserializeJSON(s)
end
local function writeJSON(p, v)
    local f = fs.open(p, "w"); f.write(textutils.serializeJSON(v)); f.close()
end

local state = readJSON(STATE) or { phase = 0, shots = 0, failures = {} }
state.phase = state.phase + 1

local logFile = fs.open(RESULTS .. "/log.txt", "a")
local started = os.epoch("utc")
local function log(msg)
    local line = ("[boot %d %6.1fs] %s"):format(state.phase, (os.epoch("utc") - started) / 1000, msg)
    logFile.writeLine(line); logFile.flush()
end

---------------------------------------------------------------- screens
-- The computer's own screen: a window over the real terminal, so it can be read back.
local native = term.current()
local W, H = native.getSize()
local screen = window.create(native, 1, 1, W, H, true)
term.redirect(screen)
term.native = function() return screen end
-- Everything ever written to the computer's screen, for text that comes and goes.
local transcript, transcriptSize = {}, 0
for _, k in ipairs({ "write", "blit" }) do
    local f = screen[k]
    screen[k] = function(text, ...)
        if type(text) == "string" and text ~= "" then
            transcript[#transcript + 1] = text
            transcriptSize = transcriptSize + #text
            if transcriptSize > 200000 then
                transcript = { table.concat(transcript):sub(-100000) }
                transcriptSize = #transcript[1]
            end
        end
        return f(text, ...)
    end
end

-- A parent for monitors nobody can see: every call is a no-op.
local nowhere = setmetatable({
    isColor = function() return true end, isColour = function() return true end,
    getSize = function() return 999, 999 end,
    getPaletteColor = term.nativePaletteColor, getPaletteColour = term.nativePaletteColor,
}, { __index = function() return function() end end })

-- Characters across and down for a monitor of bw x bh blocks at a text scale,
-- the way CC:Tweaked works it out.
local function monitorSize(bw, bh, scale)
    local edge = 2 * (2 + 0.5) / 16
    local w = math.floor((bw - edge) / (scale * 6 / 64) + 0.5)
    local h = math.floor((bh - edge) / (scale * 9 / 64) + 0.5)
    return math.max(1, w), math.max(1, h)
end

---------------------------------------------------------------- peripherals
-- Monitors are pretend ones (CraftOS-PC has none without a window), so their
-- text can be read back. Modems, speakers and other computers are CraftOS-PC's own.
local fakes, fakeOrder = {}, {}
local real = {}
for k, v in pairs(peripheral) do real[k] = v end

local function makeMonitor(name, bw, bh, color)
    local scale = 1
    local win = window.create(nowhere, 1, 1, 1, 1, false)
    local m = {}
    for k, v in pairs(win) do m[k] = v end
    local function resize()
        local w, h = monitorSize(bw, bh, scale)
        win.reposition(1, 1, w, h)
    end
    resize()
    m.isColor = function() return color end
    m.isColour = m.isColor
    m.setTextScale = function(s)
        if type(s) ~= "number" or s < 0.5 or s > 5 or (s * 2) % 1 ~= 0 then error("Expected number in range 0.5-5", 2) end
        if s ~= scale then scale = s; resize(); os.queueEvent("monitor_resize", name) end
    end
    m.getTextScale = function() return scale end
    -- Not a monitor method in-game; kept off the list programs see.
    m.getLine = nil; m.setVisible = nil; m.redraw = nil; m.restoreCursor = nil
    m.getPosition = nil; m.reposition = nil
    setmetatable(m, { __name = "peripheral", name = name, type = "monitor", types = { monitor = true } })
    return m, win
end

local function fakeNames()
    local t = real.getNames()
    for _, n in ipairs(fakeOrder) do t[#t + 1] = n end
    return t
end
peripheral.getNames = fakeNames
peripheral.isPresent = function(n) return fakes[n] ~= nil or real.isPresent(n) end
local function fakeOf(p)
    if type(p) == "string" then return fakes[p] end
    if type(p) == "table" and getmetatable(p) then return fakes[getmetatable(p).name] end
end
peripheral.getType = function(p)
    local f = fakeOf(p)
    if f then return f.type end
    return real.getType(p)
end
peripheral.hasType = function(p, ty)
    local f = fakeOf(p)
    if f then return f.type == ty or ty == "inventory" and f.inventory or false end
    return real.hasType(p, ty)
end
peripheral.getMethods = function(n)
    if fakes[n] then
        local t = {}
        for k in pairs(fakes[n].obj) do t[#t + 1] = k end
        table.sort(t); return t
    end
    return real.getMethods(n)
end
peripheral.call = function(n, method, ...)
    if fakes[n] then
        local f = fakes[n].obj[method]
        if not f then error("No such method " .. tostring(method), 2) end
        return f(...)
    end
    return real.call(n, method, ...)
end
peripheral.wrap = function(n)
    if fakes[n] then return fakes[n].obj end
    return real.wrap(n)
end
peripheral.find = function(ty, filter)
    local found = {}
    for _, n in ipairs(fakeNames()) do
        if peripheral.hasType(n, ty) then
            local p = peripheral.wrap(n)
            if p and (not filter or filter(n, p)) then found[#found + 1] = p end
        end
    end
    return table.unpack(found)
end

---------------------------------------------------------------- the test API
local T = { base = BASE, scenario = SCENARIO, phase = state.phase, W = W, H = H }
local tasks = {}     -- the programs T.start runs, plus the driver
local errors = {}    -- every printError since the last check
local app            -- the program under test

local realPrintError = printError
_G.printError = function(...)
    local parts = { ... }
    for i = 1, select("#", ...) do parts[i] = tostring(parts[i]) end
    local msg = table.concat(parts, " ")
    if msg ~= "" then errors[#errors + 1] = msg; log("printError: " .. msg) end
    return realPrintError(...)
end

local function fail(msg)
    error({ smoke = msg }, 0)
end
T.fail = fail
T.log = log

-- The screen (nil = the computer's own, or a monitor name): its rows as text.
local function surface(name)
    if name == nil or name == "term" then return screen end
    local f = fakes[name]
    if not f or not f.win then fail("no monitor called " .. tostring(name)) end
    return f.win
end
function T.lines(name)
    local s = surface(name)
    local _, h = s.getSize()
    local out = {}
    for y = 1, h do out[y] = (s.getLine(y)) end
    return out
end
function T.text(name) return table.concat(T.lines(name), "\n") end
-- Fingerprint of a screen including colours, to see whether it is moving.
function T.picture(name)
    local s = surface(name)
    local _, h = s.getSize()
    local out = {}
    for y = 1, h do local t, f, b = s.getLine(y); out[y] = t .. f .. b end
    return table.concat(out, "\n")
end
-- Whether text was ever written to the computer's screen (it may be gone now).
-- print() writes a word at a time, so this searches all the writing run together.
function T.saw(text)
    return table.concat(transcript):find(text, 1, true) ~= nil
end
-- Where text is on a screen: x, y of its first letter.
function T.find(text, name)
    for y, line in ipairs(T.lines(name)) do
        local x = line:find(text, 1, true)
        if x then return x, y end
    end
end
local function has(text, name)
    if type(text) == "table" then
        for _, t in ipairs(text) do if T.find(t, name) then return t end end
        return nil
    end
    return T.find(text, name) and text
end

function T.shot(label)
    state.shots = state.shots + 1
    local names = { "term" }
    for _, n in ipairs(fakeOrder) do if fakes[n].win then names[#names + 1] = n end end
    for _, n in ipairs(names) do
        local s = surface(n)
        local w, h = s.getSize()
        local dump = { w = w, h = h, palette = {}, rows = {} }
        for i = 0, 15 do
            local r, g, b = s.getPaletteColour(2 ^ i)
            dump.palette[("0123456789abcdef"):sub(i + 1, i + 1)] = colours.packRGB(r, g, b)
        end
        for y = 1, h do
            local t, f, b = s.getLine(y)
            local codes = {}
            for x = 1, #t do codes[x] = t:byte(x) end
            dump.rows[y] = { t = codes, f = f, b = b }
        end
        local file = ("%s/shots/%02d-%s-%s.json"):format(RESULTS, state.shots, label:gsub("[^%w]+", "-"), n)
        writeJSON(file, dump)
    end
    log("shot " .. state.shots .. ": " .. label)
end

-- Let everything run for a while (seconds).
function T.wait(seconds)
    local timer = os.startTimer(seconds or 0)
    repeat local _, id = os.pullEvent("timer") until id == timer
end

-- Fail on any Lua error printed since the last check (allow = patterns to ignore).
-- "Terminated" is what CraftOS prints when Ctrl+T stops a program: not a crash.
function T.noErrors(allow)
    local bad = {}
    for _, e in ipairs(errors) do
        local ok = e:find("^Terminated") ~= nil
        for _, p in ipairs(allow or {}) do if e:find(p) then ok = true end end
        if not ok then bad[#bad + 1] = e end
    end
    errors = {}
    if #bad > 0 then fail("error on screen: " .. table.concat(bad, " | ")) end
end

-- Text a crashed program leaves behind, wherever it shows up.
local CRASH = { "attempt to ", "bad argument", "stack traceback", ".lua:%d+:", "PRESS A KEY OR TAP TO GO BACK" }
local function crashText(name)
    for _, line in ipairs(T.lines(name)) do
        for _, p in ipairs(CRASH) do
            if line:find(p, 1, p:sub(1, 1) ~= ".") then return line end
        end
    end
end

-- Fail unless the program under test is still going, with no errors anywhere.
function T.alive(what)
    T.noErrors()
    if app and app.done then fail((what or "the program") .. " stopped: " .. tostring(app.err or "it returned")) end
    for _, n in ipairs({ "term", table.unpack(fakeOrder) }) do
        local c = (n == "term" or fakes[n].win) and crashText(n)
        if c then fail("crash text on " .. n .. ": " .. c) end
    end
end

-- Wait until text (or any of a list) is on a screen. opts: on = monitor, timeout.
function T.waitFor(text, opts)
    opts = opts or {}
    local deadline = os.clock() + (opts.timeout or 20)
    while true do
        local got = has(text, opts.on)
        if got then return got end
        if os.clock() > deadline then
            T.shot("missing")
            fail(("never saw %q on %s"):format(type(text) == "table" and table.concat(text, " / ") or text, opts.on or "the computer"))
        end
        if app and app.done and not opts.afterExit then
            T.shot("stopped")
            fail(("the program stopped before showing %q: %s"):format(type(text) == "table" and text[1] or text, tostring(app.err or "it returned")))
        end
        T.wait(0.2)
    end
end
-- Wait until text has gone.
function T.waitGone(text, opts)
    opts = opts or {}
    local deadline = os.clock() + (opts.timeout or 20)
    while has(text, opts.on) do
        if os.clock() > deadline then T.shot("stuck"); fail(("%q never went away"):format(text)) end
        T.wait(0.2)
    end
end
-- Fail unless a screen changes within a few seconds (animation, attract mode).
function T.moving(name, seconds)
    local before = T.picture(name)
    local deadline = os.clock() + (seconds or 5)
    while os.clock() < deadline do
        T.wait(0.25)
        if T.picture(name) ~= before then return true end
    end
    T.shot("frozen")
    fail((name or "the computer") .. "'s screen did not change for " .. (seconds or 5) .. " seconds")
end
-- Fail if a screen is all one colour with no text.
function T.notBlank(name)
    local s = surface(name)
    local _, h = s.getSize()
    local first
    for y = 1, h do
        local t, f, b = s.getLine(y)
        if t:find("%S") then return end
        first = first or b:sub(1, 1)
        if b:find("[^" .. first .. "]") then return end
    end
    T.shot("blank")
    fail((name or "the computer") .. " is blank")
end

---------------------------------------------------------------- input
function T.key(k, hold)
    local code = type(k) == "string" and keys[k] or k
    os.queueEvent("key", code, false)
    T.wait(hold or 0.05)
    os.queueEvent("key_up", code)
    T.wait(0.1)
end
function T.type(text)
    for c in text:gmatch(".") do os.queueEvent("char", c); T.wait(0.02) end
end
function T.enter() T.key(keys.enter) end
function T.answer(text) T.type(text); T.enter() end
-- Tap at x, y on the computer (a click) or on a monitor (a touch).
function T.tapAt(x, y, on)
    if on and on ~= "term" then
        os.queueEvent("monitor_touch", on, x, y)
    else
        os.queueEvent("mouse_click", 1, x, y)
        T.wait(0.05)
        os.queueEvent("mouse_up", 1, x, y)
    end
    T.wait(0.2)
end
-- Tap the middle of some text on a screen; waits for it first.
function T.tap(text, opts)
    opts = opts or {}
    T.waitFor(text, opts)
    local x, y = T.find(text, opts.on)
    T.tapAt(x + math.floor(#text / 2), y, opts.on)
end
-- Ctrl+T held: a terminate event, which only the program under test receives.
function T.ctrlT() os.queueEvent("terminate"); T.wait(0.3) end
-- The games Pine Arcade lists, in its order: { {name=, title=}, ... }.
function T.arcadeGames()
    local f = fs.open("/arcade/.get.json", "r")
    if not f then fail("no /arcade/.get.json: Pine Arcade is not installed") end
    local state = textutils.unserializeJSON(f.readAll()); f.close()
    local out = {}
    for _, n in ipairs(state.programs or {}) do
        local p = state.catalog and state.catalog[n]
        if p and p.kind == "game" then out[#out + 1] = { name = n, title = p.title } end
    end
    return out
end
-- From Pine Arcade's grid: open game number n's attract mode, touch to start the game,
-- check it runs, then leave by the X (or Ctrl+T with ctrlT = true).
-- keys = how many times to press Right first (the arrow keys walk the tiles).
function T.arcadeGame(title, keysRight, ctrlT)
    for _ = 1, keysRight do T.key("right"); T.wait(0.2) end
    T.key("enter")
    T.waitFor("TOUCH TO PLAY", { timeout = 20 })
    T.alive(title .. "'s attract mode")
    T.shot(title .. " attract")
    T.tapAt(math.floor(W / 2), math.floor(H / 2))
    T.waitGone("TOUCH TO PLAY", { timeout = 10 })
    T.wait(4)
    T.alive(title)
    T.notBlank()
    T.shot(title)
    if ctrlT then T.ctrlT() else T.tapX() end
    T.waitFor("TOUCH A GAME", { timeout = 20 })
    T.alive("Pine Arcade after " .. title)
end
-- The X in the top-right corner of a Pine Arcade game.
function T.tapX(on)
    local s = surface(on)
    local w = s.getSize()
    T.tapAt(w - 1, 1, on)
end

---------------------------------------------------------------- peripherals for scenarios
-- T.monitor(name, blocksWide, blocksHigh[, advanced = true])
function T.monitor(name, bw, bh, advanced)
    local obj, win = makeMonitor(name, bw or 1, bh or 1, advanced ~= false)
    fakes[name] = { type = "monitor", obj = obj, win = win }
    fakeOrder[#fakeOrder + 1] = name
    os.queueEvent("peripheral", name)
end
-- A pretend speaker: CraftOS-PC's real ones crash on machines with no sound card.
-- Counts what it is asked to play (T.sounds()), so a test can check for sound.
local played = 0
function T.speaker(name)
    local sp = {}
    function sp.playNote(instrument, volume, pitch)
        if type(instrument) ~= "string" then error("bad argument #1 (string expected)", 2) end
        played = played + 1; return true
    end
    function sp.playSound(sound) if type(sound) ~= "string" then error("bad argument #1 (string expected)", 2) end played = played + 1; return true end
    function sp.playAudio(samples)
        if type(samples) ~= "table" then error("bad argument #1 (table expected)", 2) end
        played = played + 1
        os.queueEvent("speaker_audio_empty", name)
        return true
    end
    function sp.stop() end
    setmetatable(sp, { __name = "peripheral", name = name, type = "speaker", types = { "speaker" } })
    fakes[name] = { type = "speaker", obj = sp }
    fakeOrder[#fakeOrder + 1] = name
end
function T.sounds() return played end

-- A pretend chest (CraftOS-PC has no inventories): items = { [slot] = {name=, count=} }.
function T.chest(name, items, size)
    items = items or {}
    size = size or 27
    local c = {}
    function c.size() return size end
    function c.list()
        local out = {}
        for k, v in pairs(items) do out[k] = { name = v.name, count = v.count } end
        return out
    end
    function c.getItemDetail(slot)
        local v = items[slot]
        return v and { name = v.name, count = v.count, displayName = v.name, maxCount = 64 } or nil
    end
    function c.getItemLimit() return 64 end
    local function move(from, fromSlot, to, limit, toSlot)
        local v = from[fromSlot]
        if not v then return 0 end
        local n = math.min(limit or v.count, v.count)
        if toSlot == nil then for i = 1, 27 do if not to[i] or to[i].name == v.name then toSlot = i; break end end end
        if not toSlot then return 0 end
        local d = to[toSlot] or { name = v.name, count = 0 }
        if d.name ~= v.name then return 0 end
        d.count = d.count + n; to[toSlot] = d
        v.count = v.count - n; if v.count <= 0 then from[fromSlot] = nil end
        return n
    end
    function c.pushItems(toName, fromSlot, limit, toSlot)
        local other = fakes[toName]
        if not other or not other.items then return 0 end
        return move(items, fromSlot, other.items, limit, toSlot)
    end
    function c.pullItems(fromName, fromSlot, limit, toSlot)
        local other = fakes[fromName]
        if not other or not other.items then return 0 end
        return move(other.items, fromSlot, items, limit, toSlot)
    end
    setmetatable(c, { __name = "peripheral", name = name, type = "minecraft:chest", types = { "minecraft:chest", "inventory" } })
    fakes[name] = { type = "minecraft:chest", obj = c, items = items, inventory = true }
    fakeOrder[#fakeOrder + 1] = name
end
-- CraftOS-PC's own peripherals: "modem" (wired), "speaker", "drive", "printer".
function T.attach(side, kind, ...)
    if real.isPresent(side) then return end
    local ok, err = periphemu.create(side, kind, ...)
    if not ok and err then fail("could not attach " .. kind .. ": " .. tostring(err)) end
end
-- A pretend turtle API (CraftOS-PC has no turtles): moves work, inventory is empty.
function T.turtle()
    local t = {}
    local yes = function() return true end
    for _, n in ipairs({ "forward", "back", "up", "down", "turnLeft", "turnRight", "select", "refuel",
        "dig", "digUp", "digDown", "place", "placeUp", "placeDown", "drop", "dropUp", "dropDown",
        "suck", "suckUp", "suckDown", "attack", "attackUp", "attackDown", "equipLeft", "equipRight", "craft", "transferTo" }) do
        t[n] = yes
    end
    t.detect = function() return false end; t.detectUp = t.detect; t.detectDown = t.detect
    t.inspect = function() return false, "No block to inspect" end; t.inspectUp = t.inspect; t.inspectDown = t.inspect
    t.compare = t.detect; t.compareUp = t.detect; t.compareDown = t.detect; t.compareTo = t.detect
    t.getFuelLevel = function() return 1000 end
    t.getFuelLimit = function() return 20000 end
    t.getSelectedSlot = function() return 1 end
    t.getItemCount = function() return 0 end
    t.getItemSpace = function() return 64 end
    t.getItemDetail = function() return nil end
    t.getEquippedLeft = function() return nil end; t.getEquippedRight = t.getEquippedLeft
    _G.turtle = t
end

---------------------------------------------------------------- programs
-- Run a shell command line the way a player would type it. With no command: boot
-- (the shell runs /startup.lua). Only one program under test at a time.
function T.start(command)
    local co = coroutine.create(function()
        local ok, err = pcall(function()
            if command then
                os.run({}, "/rom/programs/shell.lua", "/smoke/cmd.lua", command)
            else
                os.run({}, "/rom/programs/shell.lua")
            end
        end)
        if not ok then error(err, 0) end
    end)
    app = { co = co, command = command or "(boot)" }
    tasks[#tasks + 1] = app
    log("start " .. app.command)
    return app
end
-- Download and run the installer from BASE, like `wget run .../install.lua`.
function T.install(extra)
    return T.start("wget run " .. BASE .. "/install.lua --base " .. BASE .. (extra and (" " .. extra) or ""))
end
-- Answer whatever the installer (or a program) asks until goal shows up.
-- answers: { { "QUESTION TEXT", function(T) ... end }, ... }; each is answered once.
function T.answerUntil(goal, answers, timeout)
    local handled = {}
    local deadline = os.clock() + (timeout or 180)
    while not has(goal) do
        for i, a in ipairs(answers or {}) do
            if not handled[i] and T.find(a[1]) then
                handled[i] = true
                T.log("answering: " .. a[1])
                T.wait(0.3)
                a[2](T)
            end
        end
        if os.clock() > deadline then T.shot("missing"); fail(("never saw %q"):format(goal)) end
        if app and app.done then T.shot("stopped"); fail(("the installer stopped before %q: %s"):format(goal, tostring(app.err or "it returned"))) end
        T.wait(0.2)
    end
end
-- Install a role from the installer's first menu, answering its questions.
function T.installRole(title, answers)
    T.install()
    T.waitFor("WHAT IS THIS COMPUTER FOR?", { timeout = 60 })
    T.shot("installer")
    T.tap(title)
    T.answerUntil("DONE: ", answers)
    T.shot("installed")
    T.alive("the installer")
end
-- Boot the computer (the shell runs /startup.lua) and wait for the program to start.
function T.boot(title)
    T.start()
    T.waitFor("STARTING " .. title, { timeout = 30 })
    T.waitFor("Press A for the admin menu", { timeout = 40 })
    T.waitGone("Press A for the admin menu", { timeout = 10 })
    T.wait(1)
    T.alive(title)
end
function T.running() return app ~= nil and not app.done end
-- Wait for the program under test to finish on its own.
function T.waitExit(timeout)
    local deadline = os.clock() + (timeout or 20)
    while app and not app.done do
        if os.clock() > deadline then T.shot("still-running"); fail(app.command .. " did not stop") end
        T.wait(0.2)
    end
end
function T.reboot()
    error({ reboot = true }, 0)
end

---------------------------------------------------------------- run one boot
local function finish(ok, msg)
    if not ok then state.failures[#state.failures + 1] = ("boot %d: %s"):format(state.phase, msg) end
    state.done = true
    state.ok = #state.failures == 0
    writeJSON(STATE, state)
    writeJSON(RESULTS .. "/result.json", { ok = state.ok, failures = state.failures, phases = state.phase })
    log(state.ok and "PASS" or ("FAIL " .. msg))
    logFile.close()
    os.shutdown()
end

local okLoad, scenario = pcall(dofile, "/smoke/scenarios/" .. SCENARIO .. ".lua")
if not okLoad then finish(false, "could not load the scenario: " .. tostring(scenario)) return end
local phase = scenario.phases[state.phase]
if not phase then finish(false, "no phase " .. state.phase .. " (an unexpected reboot?)") return end
writeJSON(STATE, state)
log("scenario " .. SCENARIO .. " from " .. tostring(BASE))

local driver = {
    co = coroutine.create(function()
        if scenario.setup then scenario.setup(T) end
        phase(T)
    end),
    driver = true,
}
table.insert(tasks, 1, driver)

-- A small parallel: the driver and the programs share events; terminate goes only
-- to the program under test (so Ctrl+T acts like the player's).
local outcome
local event = {}
local loopOK, loopErr = pcall(function()
while not outcome do
    for i = 1, #tasks do
        local t = tasks[i]
        if t and not t.done and (t.filter == nil or t.filter == event[1] or event[1] == "terminate") then
            if not (event[1] == "terminate" and t.driver) then
                local ok, res = coroutine.resume(t.co, table.unpack(event, 1, event.n))
                if not ok then
                    t.done = true; t.err = res
                    if t.driver then
                        if type(res) == "table" and res.reboot then outcome = "reboot"
                        elseif type(res) == "table" and res.smoke then outcome = res.smoke
                        else outcome = "smoke test error: " .. tostring(res) end
                    else
                        log("program stopped with an error: " .. tostring(res))
                    end
                elseif coroutine.status(t.co) == "dead" then
                    t.done = true
                    if t.driver then outcome = "pass" else log("program finished: " .. t.command) end
                else
                    t.filter = res
                end
            end
        end
    end
    if not outcome then event = table.pack(os.pullEventRaw()) end
end
end)
if not loopOK then outcome = "smoke driver crashed: " .. tostring(loopErr) end

if outcome == "reboot" then
    log("reboot")
    writeJSON(STATE, state)
    logFile.close()
    os.reboot()
elseif outcome == "pass" then
    finish(true)
else
    pcall(T.shot, "fail")
    finish(false, outcome)
end
