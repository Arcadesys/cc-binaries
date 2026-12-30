-- Runs the real reactor.lua against the pretend reactor, tick by tick, with key presses
-- and touches, and takes pictures of the computer and a monitor. From the draconic folder:
--   lua5.4 tests/screens.lua OUT_DIR     then  python3 ../cc-arcade/tools/screens/png.py OUT_DIR
-- Reactor and gate calls take a game tick each, as in Minecraft. Fails on any Lua error.
local out = assert(arg[1], 'usage: lua5.4 tests/screens.lua OUT_DIR')
package.path = './?.lua;./tests/?.lua;' .. package.path
local screen = dofile('../cc-arcade/tools/screens/screen.lua')
local fake = require('fake')
colors = {}
for i, name in ipairs({ 'white', 'orange', 'magenta', 'lightBlue', 'yellow', 'lime', 'pink', 'gray', 'lightGray', 'cyan', 'purple', 'blue', 'brown', 'green', 'red', 'black' }) do colors[name] = math.tointeger(2 ^ (i - 1)) end

local files = {}
local function serial(v)
    if type(v) == 'table' then
        local l = {}
        for k, x in pairs(v) do l[#l + 1] = ('[%q]=%s'):format(k, serial(x)):gsub('%["(%d+)"%]', '[%1]') end
        return '{' .. table.concat(l, ',') .. '}'
    end
    return ('%q'):format(v)
end
textutils = { serializeJSON = serial, unserializeJSON = function(s) return load('return ' .. s)() end }
fs = {
    exists = function(p) return files[p] ~= nil end,
    getDir = function(p) return (p:match('^(.*)/[^/]*$') or '') end,
    open = function(p, mode)
        if mode == 'r' then return { readAll = function() return files[p] end, close = function() end } end
        local buf = {}
        return { write = function(s) buf[#buf + 1] = s end, close = function() files[p] = table.concat(buf) end }
    end,
}

local term_ = screen.new(51, 19)
-- A 5 x 3 block monitor, sized the way CC:Tweaked works it out for each text scale.
local function monitorSize(bw, bh, scale)
    local edge = 2 * (2 + 0.5) / 16
    return math.max(1, math.floor((bw - edge) / (scale * 6 / 64) + 0.5)), math.max(1, math.floor((bh - edge) / (scale * 9 / 64) + 0.5))
end
local monScreen, scaleCalls = screen.new(monitorSize(5, 3, 1)), 0
local mon = setmetatable({}, { __index = function(_, k)
    if monScreen[k] == nil then return nil end
    return function(...) return monScreen[k](...) end
end })
rawset(mon, 'setTextScale', function(scale) scaleCalls = scaleCalls + 1; monScreen = screen.new(monitorSize(5, 3, scale)) end)
term = { current = function() return term_ end, isColor = function() return true end, setTextColor = term_.setTextColor,
    setBackgroundColor = term_.setBackgroundColor, clear = term_.clear, setCursorPos = term_.setCursorPos, getSize = term_.getSize }
print = function(text) term_.write(tostring(text or '')); local _, y = term_.getCursorPos(); term_.setCursorPos(1, y + 1) end

---------------------------------------------------------------- a little Minecraft
local s = fake({ storage = 5e11 })
local timers, queue, nextId, notes = {}, {}, 0, 0
os = setmetatable({ startTimer = function(t) nextId = nextId + 1; timers[nextId] = s.ticks + math.max(1, math.floor(t * 20 + 0.5)); return nextId end,
    pullEventRaw = function() return coroutine.yield() end, clock = function() return s.ticks / 20 end }, { __index = os })
parallel = {}
local function group(fns, any)
    local cos, filter = {}, table.pack()
    for i, f in ipairs(fns) do cos[i] = coroutine.create(f) end
    local left = #cos
    while true do
        for i, co in ipairs(cos) do
            if coroutine.status(co) ~= 'dead' then
                local ok, err = coroutine.resume(co, table.unpack(filter, 1, filter.n))
                if not ok then error(err, 0) end
                if coroutine.status(co) == 'dead' then left = left - 1; if any then return i end end
            end
        end
        if left == 0 then return end
        filter = table.pack(coroutine.yield())
    end
end
parallel.waitForAll = function(...) return group({ ... }) end
parallel.waitForAny = function(...) return group({ ... }, true) end
local breakReads = false
local function slow(p) -- each call waits for the next tick, like CC's main-thread calls
    local q = {}
    for k, f in pairs(p) do
        q[k] = function(...)
            local id = os.startTimer(0.05)
            repeat local ev, a = coroutine.yield(); if ev == 'terminate' then error('Terminated', 0) end until ev == 'timer' and a == id
            return f(...)
        end
    end
    return q
end
local devices = { draconic_reactor_0 = { 'draconic_reactor', slow(s.reactor) }, flow_gate_0 = { 'flow_gate', slow(s.outGate) },
    flow_gate_1 = { 'flow_gate', slow(s.inGate) }, draconic_rf_storage_0 = { 'draconic_rf_storage', slow(s.pylon) },
    monitor_0 = { 'monitor', mon }, speaker_0 = { 'speaker', { playNote = function() notes = notes + 1 end } } }
peripheral = {
    getNames = function() local l = {} for k in pairs(devices) do l[#l + 1] = k end table.sort(l) return l end,
    getType = function(n) return devices[n] and devices[n][1] end,
    wrap = function(n) if breakReads and n == 'draconic_reactor_0' then error('pretend bug', 0) end return devices[n] and devices[n][2] end,
    call = function(n, m, ...) return devices[n][2][m](...) end,
}
shell = { getRunningProgram = function() return 'draconic/reactor.lua' end }

---------------------------------------------------------------- the story
local program
local function start() program = coroutine.create(function() dofile('reactor.lua') end); assert(coroutine.resume(program)) end
local function send(...)
    if coroutine.status(program) == 'dead' then return end
    local ok, err = coroutine.resume(program, ...)
    if not ok then error(err, 0) end
end
local function ticks(n)
    for _ = 1, n do
        s.tick()
        local due = {}
        for id, at in pairs(timers) do if at <= s.ticks then due[#due + 1] = id end end
        table.sort(due)
        for _, id in ipairs(due) do timers[id] = nil; send('timer', id) end
    end
end
local function key(c) send('char', c); ticks(8) end
local function shown(text, t)
    t = t or term_
    local _, h = t.getSize()
    for y = 1, h do local x = t.getLine(y):find(text, 1, true); if x then return x, y end end
end
local function want(v, msg) if not v then for y = 1, 19 do io.stderr:write(term_.getLine(y), '\n') end end assert(v, msg) end
local function shot(name, both)
    local f = io.open(out .. '/' .. name .. '.json', 'w'); f:write(term_.dump()); f:close()
    if both then f = io.open(out .. '/' .. name .. '-monitor.json', 'w'); f:write(monScreen.dump()); f:close() end
end

start(); ticks(12)
want(shown('GATES NOT SET'), 'asks for the gates'); shot('draconic-1-not-set')
want(s.gateIn == 0, 'gates untouched')
key('r'); want(s.status == 'cold', 'no start without gates')
key('g'); want(shown('WHICH GATE FEEDS'), 'gate question'); shot('draconic-2-gates')
key('2'); want(shown('Press START'), 'ready'); shot('draconic-3-off', true)
scaleCalls = 0; send('monitor_resize', 'monitor_0'); ticks(8); want(scaleCalls == 0, 'monitor_resize must not set the scale again')
-- START on the monitor.
do
    local _, h = monScreen.getSize()
    for y = h, h - 2, -1 do local x = monScreen.getLine(y):find('START', 1, true); if x then send('monitor_touch', 'monitor_0', x + 2, y); break end end
    ticks(8)
end
want(s.status == 'warming_up', 'charging'); ticks(100); want(shown('CHARGING'), 'says charging'); shot('draconic-4-charging')
ticks(400); want(s.status == 'running', 'started by itself')
ticks(3000); want(shown('RUNNING') and not shown('WATCH'), 'running'); shot('draconic-5-running', true)
want(math.abs(s.temp - 5000) < 60, 'at the heat goal: ' .. s.temp); want(s.minField > 0.45, 'shield ' .. s.minField)
key('+'); key('+'); ticks(1500); want(math.abs(s.temp - 5500) < 80, 'hotter: ' .. s.temp)
key('g'); want(shown('only be changed when it is off'), 'gates fixed while hot')
-- Every key counts, even while the reactor is being read.
for _ = 1, 10 do send('char', '-'); s.tick() end ticks(8); want(shown('Steering for 3000 C'), 'all ten presses counted')
for _ = 1, 8 do key('+') end ticks(2500)
-- Something empties the storage: it stops in time and the speaker rings.
s.storage = 4.5e8; ticks(10)
want(s.status == 'stopping', 'stopped for low storage'); want(shown('BACKUP POWER LOW'), 'says why'); want(notes > 0, 'alarm rang')
shot('draconic-6-stopping', true)
ticks(6000); want(s.status == 'cooling' or s.status == 'cold', 'cooled: ' .. s.status); want(s.storage > 5e7, "storage lasted: " .. s.storage)
want(shown('STOPPED: BACKUP POWER LOW'), 'reason stays'); shot('draconic-7-stopped')
key('r'); want(shown('Starting needs'), 'no start with little storage'); shot('draconic-8-cant-start')
-- Filled again. A program error while hot: it stops the reactor and says so.
s.storage = 5e11; key('r'); ticks(600); want(s.status == 'running', 'second run'); ticks(1500)
breakReads = true; ticks(10); breakReads = false; ticks(60)
want(s.status == 'stopping', 'error stopped it: ' .. s.status); want(shown('PROGRAM ERROR'), 'says so')
ticks(6000); want(s.status == 'cooling' or s.status == 'cold', 'cool after the error')
-- Running again, then the shield gate's modem comes off.
key('r'); ticks(3000); want(s.status == 'running', 'third run')
local gate = devices.flow_gate_1; devices.flow_gate_1 = nil; send('peripheral_detach', 'flow_gate_1'); ticks(12)
want(s.status == 'stopping' and shown('SHIELD GATE LOST'), 'lost gate stops it')
ticks(6000); want(s.status ~= 'beyond_hope' and s.temp < 2000, 'cooled on the last setting')
devices.flow_gate_1 = gate; send('peripheral', 'flow_gate_1'); ticks(20)
-- Running, then Q: told to stop, shield left on, nobody watching.
key('r'); ticks(3000); want(s.status == 'running', 'fourth run')
send('char', 'q'); ticks(12); want(coroutine.status(program) == 'dead', 'closed'); want(s.status == 'stopping', 'Q stops it')
shot('draconic-9-closed'); want(shown('Keep its shield power on'), 'warns')
ticks(6000); want(s.temp < 2000 and s.status ~= 'beyond_hope', 'cooled alone'); want(s.minField > 0.40, 'shield all along: ' .. s.minField)
-- Ctrl+T does the same.
start(); ticks(20); key('r'); ticks(1500); want(s.status == 'running', 'fifth run')
send('terminate'); ticks(12); want(coroutine.status(program) == 'dead' and s.status == 'stopping', 'Ctrl+T stops it')
ticks(6000); want(s.status ~= 'beyond_hope', 'fine')
-- Meltdown screen.
s.status = 'beyond_hope'; start(); ticks(12); want(shown('GET AWAY NOW'), 'meltdown'); shot('draconic-10-meltdown', true)
send('char', 'q'); ticks(12); s.status = 'cold'
-- Commands.
for _, c in ipairs({ { 'status' }, { 'gates' }, { 'limits' }, { 'set', 'maxTemp', '20000' }, { 'gates', 'in', 'flow_gate_1' }, { 'help' } }) do
    term_.setBackgroundColor(colors.black); term_.clear(); term_.setCursorPos(1, 1)
    program = coroutine.create(function() loadfile('reactor.lua')(table.unpack(c)) end); assert(coroutine.resume(program)); ticks(6)
    want(coroutine.status(program) == 'dead', c[1] .. ' ends'); shot('draconic-11-' .. table.concat(c, '-'))
end
io.write('screens ok\n')
