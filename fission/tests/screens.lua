-- Runs the real reactor.lua against a pretend reactor and takes pictures of the
-- computer screen and a monitor. From the fission folder:
--   lua5.4 tests/screens.lua OUT_DIR     then  python3 ../cc-arcade/tools/screens/png.py OUT_DIR
-- Fails on any Lua error, or if the reactor is not stopped when it should be.
local out = assert(arg[1], 'usage: lua5.4 tests/screens.lua OUT_DIR')
package.path = './?.lua;./tests/?.lua;' .. package.path
local screen = dofile('../cc-arcade/tools/screens/screen.lua')
local fake = require('fake')
colors = {}
for i, name in ipairs({ 'white', 'orange', 'magenta', 'lightBlue', 'yellow', 'lime', 'pink', 'gray', 'lightGray', 'cyan', 'purple', 'blue', 'brown', 'green', 'red', 'black' }) do colors[name] = math.tointeger(2 ^ (i - 1)) end

local files = {}
fs = {
    exists = function(p) return files[p] ~= nil end,
    getDir = function(p) return (p:match('^(.*)/[^/]*$') or '') end,
    open = function(p, mode)
        if mode == 'r' then return { readAll = function() return files[p] end, close = function() end } end
        local buf = {}
        return { write = function(s) buf[#buf + 1] = s end, close = function() files[p] = table.concat(buf) end }
    end,
}
textutils = { serializeJSON = function() return '{}' end, unserializeJSON = function() return {} end }

local term_ = screen.new(51, 19)
-- A 5 x 3 block monitor, sized the way CC:Tweaked works it out for each text scale.
local function monitorSize(bw, bh, scale)
    local edge = 2 * (2 + 0.5) / 16
    return math.max(1, math.floor((bw - edge) / (scale * 6 / 64) + 0.5)),
        math.max(1, math.floor((bh - edge) / (scale * 9 / 64) + 0.5))
end
local monScreen = screen.new(monitorSize(5, 3, 1))
local mon = setmetatable({}, { __index = function(_, k)
    if monScreen[k] == nil then return nil end
    return function(...) return monScreen[k](...) end
end })
local monScale, scaleCalls = nil, 0
rawset(mon, 'setTextScale', function(scale) monScale = scale; scaleCalls = scaleCalls + 1; monScreen = screen.new(monitorSize(5, 3, scale)) end)
term = { current = function() return term_ end, isColor = function() return true end,
    setTextColor = term_.setTextColor, setBackgroundColor = term_.setBackgroundColor,
    clear = term_.clear, setCursorPos = term_.setCursorPos, getSize = term_.getSize }
local function newline() local _, y = term_.getCursorPos(); term_.setCursorPos(1, y + 1) end
print = function(text) term_.write(tostring(text or '')); newline() end

local p, s = fake({ active = true, temp = 640, coolant = 0.97, heated = 0.12, waste = 0.31, fuel = 0.86, burn = 8, maxBurn = 40 })
local notes = 0
local speaker = { playNote = function() notes = notes + 1 end }
local devices = { fissionReactorLogicAdapter_0 = { 'fissionReactorLogicAdapter', p },
    monitor_0 = { 'monitor', mon }, speaker_0 = { 'speaker', speaker } }
peripheral = {
    getNames = function() local l = {} for k in pairs(devices) do l[#l + 1] = k end table.sort(l) return l end,
    getType = function(n) return devices[n] and devices[n][1] end,
    wrap = function(n) return devices[n] and devices[n][2] end,
}
shell = { getRunningProgram = function() return 'fission/reactor.lua' end }

local timers = 0
os = setmetatable({ startTimer = function() timers = timers + 1; return timers end }, { __index = os })
local function shot(name, t)
    local f = io.open(out .. '/' .. name .. '.json', 'w'); f:write(t.dump()); f:close()
end
local function both(name) shot(name, term_); shot(name .. '-monitor', mon) end
local function want(v, msg) assert(v, msg) end

local script = {
    'timer', function() both('reactor-1-running') end,
    -- Setting the text scale queues monitor_resize in CC:Tweaked: it must not set it again
    -- (that loops until the event queue overflows).
    function() scaleCalls = 0 end, { 'monitor_resize', 'monitor_0' },
    function() want(scaleCalls == 0, 'monitor_resize re-set the text scale') end,
    -- Burn rate up twice with the keyboard, once on the monitor's + button.
    { 'char', '+' }, { 'char', '+' }, function() want(s.burn == 10, 'burn 10: ' .. s.burn) end,
    -- Waste creeping up: WATCH.
    function() s.waste = 0.70 end, 'timer', function() both('reactor-2-watch') end,
    -- Too hot: it stops itself and the speaker rings.
    function() s.waste = 0.31; s.temp = 1012 end, 'timer',
    function() want(not s.active, 'scrammed when too hot'); both('reactor-3-too-hot') end,
    'timer', function() want(notes > 0, 'alarm rang') end,
    -- Someone presses Activate in the reactor's own screen: stopped again.
    function() s.active = true end, 'timer', function() want(not s.active, 'kept off') end,
    -- START while still hot: refused.
    { 'char', 'r' }, function() want(not s.active, 'no start while hot'); shot('reactor-4-cant-start', term_) end,
    -- Cooled: safe again, START on the monitor.
    function() s.temp = 420 end, 'timer', function() both('reactor-5-safe-again') end,
    'touch_start', function() want(s.active, 'started from the monitor'); shot('reactor-6-started', term_) end,
    -- STOP by hand.
    { 'char', 's' }, function() want(not s.active, 'stopped by hand'); both('reactor-7-off') end,
    -- Modem knocked off: says so.
    function() devices.fissionReactorLogicAdapter_0 = nil end, { 'peripheral_detach', 'fissionReactorLogicAdapter_0' },
    function() both('reactor-8-lost') end,
    'timer', function() want(notes > 0, 'still fine') end,
    -- Back, running, then Ctrl+T: the reactor stops with the program.
    function() devices.fissionReactorLogicAdapter_0 = { 'fissionReactorLogicAdapter', p } end,
    { 'peripheral', 'fissionReactorLogicAdapter_0' },
    { 'char', 'r' }, function() want(s.active, 'started again') end,
    { 'terminate' },
}
local step = 0
local startBox
os.pullEventRaw = function()
    while true do
        step = step + 1
        local e = script[step]
        if e == nil then error('script ran out') end
        if type(e) == 'function' then e()
        elseif e == 'timer' then return 'timer', timers
        elseif e == 'touch_start' then
            -- Find START on the monitor and tap its middle.
            local w, h = monScreen.getSize()
            for y = 1, h do
                local line = monScreen.getLine and monScreen.getLine(y)
                local x = line and line:find('START', 1, true)
                if x and y > 4 then return 'monitor_touch', 'monitor_0', x + 2, y end
            end
            error('no START button on the monitor')
        else return table.unpack(e) end
    end
end
dofile('reactor.lua')
assert(step == #script, 'stopped early at step ' .. step)
assert(not s.active, 'Closing the program stopped the reactor')
assert(monScale and monScale >= 1, 'Monitor text is big: scale ' .. tostring(monScale))
shot('reactor-9-closed', term_)
-- Commands.
term_.setBackgroundColor(colors.black); term_.clear(); term_.setCursorPos(1, 1)
s.active = true
term_.write('> reactor status'); newline()
loadfile('reactor.lua')('status')
term_.write('> reactor limits'); newline()
loadfile('reactor.lua')('limits')
shot('reactor-10-commands', term_)
io.write(('screens ok (monitor scale %s)\n'):format(tostring(monScale)))
