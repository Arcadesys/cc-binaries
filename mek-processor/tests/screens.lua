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

do
    local f = io.open('../cc-turtleos/turtleos/autocraft_presets.json'); files['/mek-processor/autocraft_presets.json'] = f:read('a'); f:close()
end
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
    clear = term_.clear, setCursorPos = term_.setCursorPos, getSize = term_.getSize }
-- print and read on the computer screen, for the command pictures.
local function newline() local _, y = term_.getCursorPos(); term_.setCursorPos(1, y + 1) end
print = function(text) term_.write(tostring(text or '')); newline() end
local shot
-- What the player types, in order; each answer can take a picture first.
local typed, typedShots = {}, {}
local function shotLater(name) typedShots[#typedShots + 1] = name end
read = function()
    local text = table.remove(typed, 1) or ''
    term_.write(text)
    local name = table.remove(typedShots, 1)
    if name then shot(name, term_) end
    newline()
    return text
end
write = function(text) term_.write(text) end

-- The pretend network: an RS Bridge, all nine factories (two enriching), a monitor.
local store = { ['minecraft:raw_iron'] = 900, ['minecraft:raw_gold'] = 300, ['minecraft:cobblestone'] = 5000,
    ['minecraft:gravel'] = 500, ['minecraft:iron_ingot'] = 40, ['minecraft:redstone'] = 900,
    ['mysticalagriculture:water_essence'] = 200, ['mysticalagriculture:dirt_essence'] = 200,
    ['minecraft:coal'] = 64, ['minecraft:raw_copper'] = 400, ['minecraft:copper_ingot'] = 900,
    ['mekanism:ingot_osmium'] = 64, ['minecraft:sand'] = 64 }
-- Two plain furnaces on the network: they take what they are given.
local furnaceSlots = { ['minecraft:furnace_0'] = {}, ['minecraft:furnace_1'] = {} }
local function furnace(name)
    return { list = function() local l = {} for k, v in pairs(furnaceSlots[name]) do l[k] = { name = v.name, count = v.count } end return l end }
end
-- A vanilla Crafter beside the computer (on its back): nine slots, crafts on a pulse
-- when the grid is 9 iron ingots or the clay ball's essences.
local grid = {}
local crafter = { list = function() local l = {} for k, v in pairs(grid) do l[k] = { name = v.name, count = v.count } end return l end }
local crafted = 0
local function craftOnce()
    local key = {}
    for k = 1, 9 do key[k] = grid[k] and grid[k].name:gsub('^.-:', '') or '-' end
    key = table.concat(key, ',')
    if key == 'iron_ingot,iron_ingot,iron_ingot,iron_ingot,iron_ingot,iron_ingot,iron_ingot,iron_ingot,iron_ingot'
        or key == 'water_essence,dirt_essence,-,dirt_essence,water_essence,-,-,-,-' then
        for k, v in pairs(grid) do v.count = v.count - 1; if v.count == 0 then grid[k] = nil end end
        crafted = crafted + 1
    end
end
local lastSide = {}
redstone = { setOutput = function(side, on)
    if side == 'back' and on and not lastSide[side] then craftOnce() end
    lastSide[side] = on
end }
sleep = function() end
local tags = { ['minecraft:raw_iron'] = { 'c:raw_materials' }, ['minecraft:raw_gold'] = { 'c:raw_materials' } }
local bridge = {
    getItems = function()
        local l = {}
        for n, c in pairs(store) do
            local label = n:gsub('^.-:', ''):gsub('_', ' '):gsub('(%a)([%w]*)', function(a, r) return a:upper() .. r end)
            l[#l + 1] = { name = n, count = c, tags = tags[n], displayName = '[' .. label .. ']' }
        end
        return l
    end,
    exportItem = function(f, t)
        local n = math.min(f.count, store[f.name] or 0)
        if furnaceSlots[t] then
            local fs = furnaceSlots[t]
            local s = fs[f.toSlot]
            if s and s.name ~= f.name then return 0 end
            n = math.min(n, 64 - (s and s.count or 0))
            fs[f.toSlot] = { name = f.name, count = (s and s.count or 0) + n }
        elseif t == 'back' then
            local s = grid[f.toSlot]
            if s and s.name ~= f.name then return 0 end
            n = math.min(n, 64 - (s and s.count or 0))
            grid[f.toSlot] = { name = f.name, count = (s and s.count or 0) + n }
        end
        store[f.name] = (store[f.name] or 0) - n
        return n
    end,
    importItem = function(f, t)
        local n = 0
        if t ~= 'back' then return 0 end
        for k, v in pairs(grid) do if v.name == f.name then n = n + v.count; grid[k] = nil end end
        store[f.name] = (store[f.name] or 0) + n
        return n
    end,
}
local devices = {
    rsBridge_0 = { 'rs_bridge', bridge }, monitor_0 = { 'monitor', mon }, back = { 'minecraft:crafter', crafter },
    ['mekanism:elite_enriching_factory_1'] = { 'inventory', {} },
    ['minecraft:furnace_0'] = { 'minecraft:furnace', furnace('minecraft:furnace_0') },
    ['minecraft:furnace_1'] = { 'minecraft:furnace', furnace('minecraft:furnace_1') },
}
for _, f in ipairs({ 'smelting', 'enriching', 'crushing', 'compressing', 'combining', 'purifying', 'injecting', 'infusing', 'sawing' }) do
    devices['mekanism:elite_' .. f .. '_factory_0'] = { 'inventory', {} }
end
peripheral = {
    getNames = function() local l = {} for k in pairs(devices) do l[#l + 1] = k end return l end,
    getType = function(n) return devices[n] and devices[n][1] end,
    wrap = function(n) return devices[n] and devices[n][2] end,
}
shell = { getRunningProgram = function() return 'mek-processor/process.lua' end }
-- The recipe book is a real file beside this test.
local realDofile = dofile
dofile = function(path) return realDofile((path:gsub('^/mek%-processor/', './'))) end

local events = {}
local timers = 0
os = setmetatable({ startTimer = function() timers = timers + 1; events[#events + 1] = { 'timer', timers }; return timers end }, { __index = os })
function shot(name, t)
    local f = io.open(out .. '/' .. name .. '.json', 'w'); f:write(t.dump()); f:close()
end
-- Script: after the first round, add presets 1 and 4 and 6 with P, picture, quit.
local redstoneAtS -- BUILD used some redstone before S is pressed
local script = {
    'timer', function() shot('process-1-empty', term_) end,
    -- Add your own: an item from storage, what to do, how many to keep.
    { 'char', 'p' }, function()
        shot('process-2-add', term_)
        typed = { 'iron', '64' }
        shotLater('process-3-type'); shotLater('process-6-keep')
    end, { 'char', '1' },
    function() shot('process-4-pick', term_) end, { 'char', '1' },
    function() shot('process-5-what', term_) end, { 'char', '2' },
    function() shot('process-6b-max', term_) end, { 'char', '1' },
    function() shot('process-7-added', term_) end, { 'char', 'x' },
    -- Ready-made ones.
    { 'char', 'p' }, { 'char', '2' }, function() shot('process-8-ready-made', term_) end, { 'char', '5' }, { 'char', 'x' },
    { 'char', 'p' }, { 'char', '2' }, { 'char', '1' }, { 'char', 'x' },
    { 'char', 'p' }, { 'char', '2' }, { 'char', '7' }, { 'char', 'x' },
    'timer', function() shot('process-9-running', term_); shot('process-monitor', mon) end,
    -- Turn one off, delete one.
    { 'char', '2' }, 'timer', function() shot('process-10-one-off', term_) end,
    { 'char', 'd' }, function() shot('process-11-delete', term_) end, { 'char', '4' }, { 'char', 'x' },
    -- The Crafter: iron ingots into blocks (CRAFT, all 9 slots), then an Autocrafter recipe.
    { 'char', 'p' }, function() typed = { 'iron ingot', '' } end, { 'char', '1' }, { 'char', '1' },
    function() shot('process-13-what-craft', term_) end, { 'char', '0' },
    function() shot('process-14-shape', term_) end, { 'char', '1' }, { 'char', 'x' },
    { 'char', 'p' }, function() typed = { 'clay', '' }; shotLater('process-15-recipe-type') end, { 'char', '3' },
    function() shot('process-16-recipes', term_) end, { 'char', '1' }, { 'char', 'x' },
    'timer', function() shot('process-17-crafting', term_) end,
    -- Smelting with a maximum: raw copper, stop at 1,024 copper ingots.
    { 'char', 'p' }, function() typed = { 'raw copper', '' } end, { 'char', '1' }, { 'char', '1' },
    function() shot('process-18-smelt', term_) end, { 'char', '1' },
    function() shot('process-19-max', term_) end, { 'char', '4' },
    function() shot('process-20-count', term_) end, { 'char', '1' }, { 'char', 'x' },
    'timer', function() shot('process-21-smelting', term_) end,
    function() store['minecraft:copper_ingot'] = 2000 end,
    'timer', function() shot('process-22-at-max', term_) end,
    -- A factory taken away: the screen names it.
    function() devices['mekanism:elite_sawing_factory_0'] = nil end, { 'peripheral_detach', 'mekanism:elite_sawing_factory_0' },
    function() shot('process-12-missing', term_) end,
    -- BUILD: 4 steel casings, worked out backwards from iron, coal, osmium and sand.
    function() typed = { 'steel casing' }; shotLater('build-1-what') end, { 'char', 'b' },
    function() shot('build-2-which', term_) end, { 'char', '1' },
    function() shot('build-3-how-many', term_) end, { 'char', '3' },
    function() shot('build-4-plan', term_) end, { 'char', '1' },
    function() shot('build-5-started', term_) end, { 'char', 'x' },
    'timer', function() shot('build-6-running', term_); shot('build-monitor', mon) end,
    -- Something with a missing ingredient: the plan names it in orange.
    function() store['mekanism:ingot_osmium'] = 0 end,
    function() typed = { 'electrolytic separator' } end, { 'char', 'b' }, { 'char', '1' }, { 'char', '1' },
    function() shot('build-7-plan-missing', term_) end, { 'char', '1' }, { 'char', 'x' },
    'timer', function() shot('build-8-needs', term_) end,
    -- S: every dust into ingots; delete the build orders so the screen has room.
    function() assert(files['/process.json']:find('steel_casing', 1, true), 'Saved the build order') end,
    { 'char', 'd' }, { 'char', '1' }, { 'char', 'x' }, { 'char', 'd' }, { 'char', '1' }, { 'char', 'x' },
    function() store['mekanism:dust_tin'], store['mekanism:dust_steel'] = 300, 500; redstoneAtS = store['minecraft:redstone'] end,
    { 'char', 's' }, function() shot('smelt-1-ask', term_) end, { 'char', '2' },
    function() shot('smelt-2-on', term_) end, { 'char', 'x' },
    'timer', 'timer', function() shot('smelt-3-running', term_); shot('smelt-monitor', mon) end,
    -- Again: it offers OFF, and never makes a second one.
    { 'char', 's' }, function() shot('smelt-4-ask-again', term_) end, { 'char', '4' }, { 'char', 'x' },
    function()
        local _, n = files['/process.json']:gsub('c:dusts', '')
        assert(n == 1 and files['/process.json']:find('"off":true', 1, true), 'One dust smelter, now off')
    end,
    'timer', { 'char', 'q' },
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
assert(files['/process.json']:find('Cobblestone', 1, true), 'Saved the patterns')
assert(files['/process.json']:find('"keep":64', 1, true), 'Saved the keep amount: ' .. files['/process.json'])
assert(not files['/process.json']:find('Logs', 1, true), 'Deleted pattern 4 (Logs)')
assert(store['minecraft:raw_iron'] < 900, 'Fed raw iron')
assert(crafted > 0, 'The Crafter crafted')
assert(store['minecraft:iron_ingot'] < 40, 'Iron ingots went into the Crafter: ' .. store['minecraft:iron_ingot'] .. ' crafted ' .. crafted)
assert(store['mysticalagriculture:water_essence'] < 200, 'Essence went into the Crafter')
assert(next(grid) == nil, 'Crafter grid empty after crafting')
assert(store['minecraft:cobblestone'] < 5000, 'Fed cobblestone')
assert(store['mekanism:dust_tin'] < 300 and store['mekanism:dust_steel'] < 500, 'S smelted both dusts')
assert(store['minecraft:redstone'] == redstoneAtS, 'S left the redstone alone')
assert(store['minecraft:coal'] < 64, 'BUILD fed coal into the enricher')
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
typed = { '{"item":"minecraft:raw_gold","process":"enriching","keep":64}' }
loadfile('process.lua')('add')
term_.write('> process list'); newline()
loadfile('process.lua')('list')
shot('process-add-command', term_)
assert(files['/process.json']:find('raw_gold', 1, true), 'Custom pattern saved')
io.write('screens ok\n')
