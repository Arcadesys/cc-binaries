-- Runs the real process.lua against a pretend RS network and takes pictures of the
-- computer screen and a monitor. From the mek-processor folder:
--   lua5.4 tests/screens.lua OUT_DIR       then  python3 ../cc-arcade/tools/screens/png.py OUT_DIR
-- Fails on any Lua error in the program.
local out = assert(arg[1], 'usage: lua5.4 tests/screens.lua OUT_DIR')
package.path = './?.lua;' .. package.path
local screen = dofile('../cc-arcade/tools/screens/screen.lua')
colors = {}
for i, name in ipairs({ 'white', 'orange', 'magenta', 'lightBlue', 'yellow', 'lime', 'pink', 'gray', 'lightGray', 'cyan', 'purple', 'blue', 'brown', 'green', 'red', 'black' }) do colors[name] = math.tointeger(2 ^ (i - 1)) end

-- A tiny JSON for textutils (enough for the config file).
local function enc(v)
    local t = type(v)
    if t == 'table' then
        if #v > 0 or next(v) == nil then
            local p = {}; for _, x in ipairs(v) do p[#p + 1] = enc(x) end
            return '[' .. table.concat(p, ',') .. ']'
        end
        local keys = {}; for k in pairs(v) do keys[#keys + 1] = k end; table.sort(keys)
        local p = {}; for _, k in ipairs(keys) do p[#p + 1] = enc(tostring(k)) .. ':' .. enc(v[k]) end
        return '{' .. table.concat(p, ',') .. '}'
    elseif t == 'string' then return '"' .. v:gsub('"', '\\"') .. '"'
    else return tostring(v) end
end
local function dec(s)
    local lua = s:gsub('%[', '{'):gsub('%]', '}'):gsub('"([^"]-)"%s*:', '["%1"]=')
    local f = load('return ' .. lua, 'json', 't', {})
    if not f then return nil end
    local ok, v = pcall(f); return ok and v or nil
end
textutils = { serializeJSON = enc, unserializeJSON = dec }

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

local term_ = screen.new(51, 19)
-- A 4 x 3 block monitor: its size in characters changes with the text scale, the
-- way CC:Tweaked works it out, so the picture shows the scale the program picks.
local function monitorSize(bw, bh, scale)
    local edge = 2 * (2 + 0.5) / 16
    return math.max(1, math.floor((bw - edge) / (scale * 6 / 64) + 0.5)),
        math.max(1, math.floor((bh - edge) / (scale * 9 / 64) + 0.5))
end
local monScreen = screen.new(monitorSize(4, 3, 1))
local mon = setmetatable({}, { __index = function(_, k)
    return function(...) return monScreen[k](...) end
end })
rawset(mon, 'setTextScale', function(scale) monScreen = screen.new(monitorSize(4, 3, scale)) end)
rawset(mon, 'dump', function() return monScreen.dump() end)
term = { current = function() return term_ end, isColor = function() return true end,
    setTextColor = term_.setTextColor, setBackgroundColor = term_.setBackgroundColor,
    clear = term_.clear, setCursorPos = term_.setCursorPos }
-- print and read on the computer screen, for the command pictures.
local function newline() local _, y = term_.getCursorPos(); term_.setCursorPos(1, y + 1) end
print = function(text) term_.write(tostring(text or '')); newline() end
local typed = ''
read = function() term_.write(typed); newline(); return typed end
write = function(text) term_.write(text) end

-- The pretend network: an RS Bridge, two enrichment chambers, a crusher, a monitor.
local store = { ['minecraft:raw_iron'] = 900, ['minecraft:raw_gold'] = 300, ['minecraft:cobblestone'] = 5000,
    ['minecraft:gravel'] = 500, ['minecraft:iron_ingot'] = 40, ['minecraft:redstone'] = 900 }
local tags = { ['minecraft:raw_iron'] = { 'c:raw_materials' }, ['minecraft:raw_gold'] = { 'c:raw_materials' } }
local bridge = {
    getItems = function()
        local l = {}
        for n, c in pairs(store) do l[#l + 1] = { name = n, count = c, tags = tags[n] } end
        return l
    end,
    exportItem = function(f, t) local n = math.min(f.count, store[f.name] or 0); store[f.name] = (store[f.name] or 0) - n; return n end,
}
local devices = {
    rsBridge_0 = { 'rs_bridge', bridge }, monitor_0 = { 'monitor', mon },
    ['mekanism:enrichment_chamber_0'] = { 'inventory', {} }, ['mekanism:enrichment_chamber_1'] = { 'inventory', {} },
    ['mekanism:crusher_0'] = { 'inventory', {} },
}
peripheral = {
    getNames = function() local l = {} for k in pairs(devices) do l[#l + 1] = k end return l end,
    getType = function(n) return devices[n] and devices[n][1] end,
    wrap = function(n) return devices[n] and devices[n][2] end,
}
shell = { getRunningProgram = function() return 'mek-processor/process.lua' end }

local events = {}
local timers = 0
os = setmetatable({ startTimer = function() timers = timers + 1; events[#events + 1] = { 'timer', timers }; return timers end }, { __index = os })
local function shot(name, t)
    local f = io.open(out .. '/' .. name .. '.json', 'w'); f:write(t.dump()); f:close()
end
-- Script: after the first round, add presets 1 and 4 and 6 with P, picture, quit.
local script = {
    'timer', function() shot('process-empty', term_) end,
    { 'char', 'p' }, function() shot('process-presets', term_) end, { 'char', '1' }, { 'char', 'p' }, { 'char', '4' }, { 'char', 'p' }, { 'char', '3' },
    { 'char', 'p' }, { 'char', '6' },
    'timer', function() shot('process-computer', term_); shot('process-monitor', mon) end,
    { 'char', '2' }, 'timer', function() shot('process-one-off', term_) end,
    { 'char', 'q' },
}
local step = 0
os.pullEvent = function(filter)
    while true do
        step = step + 1
        local s = script[step]
        if s == nil then error('script ran out') end
        if type(s) == 'function' then s()
        elseif s == 'timer' then
            -- Only the newest timer is the program's; older ones it ignores.
            if #events > 0 then local e = events[#events]; events = {}; return table.unpack(e) end
        elseif filter == nil or s[1] == filter then return table.unpack(s) end
    end
end
dofile('process.lua')
assert(step == #script, 'stopped early at step ' .. step)
assert(files['/process.json']:find('Cobblestone to gravel', 1, true), 'Saved the patterns')
assert(store['minecraft:raw_iron'] < 900, 'Fed raw iron')
assert(store['minecraft:cobblestone'] < 5000, 'Fed cobblestone')
assert(store['minecraft:iron_ingot'] == 40, 'Infused alloy keeps 64 iron, so none fed')
-- The commands: adding your own pattern by pasting JSON, then the list.
local function command(name, ...)
    term_.setBackgroundColor(colors.black); term_.clear(); term_.setCursorPos(1, 1)
    term_.setTextColor(colors.white)
    loadfile('process.lua')(...)
    shot(name, term_)
end
term.setTextColor = term_.setTextColor
term_.setBackgroundColor(colors.black); term_.clear(); term_.setCursorPos(1, 1)
term_.write('> process add'); newline()
typed = '{"name":"Iron dust","machine":"enrichment","in":["minecraft:raw_iron"],"out":"mekanism:dust_iron","stock":512}'
loadfile('process.lua')('add')
term_.write('> process list'); newline()
loadfile('process.lua')('list')
shot('process-add-command', term_)
assert(files['/process.json']:find('Iron dust', 1, true), 'Custom pattern saved')
io.write('screens ok\n')
