-- ccsim boot: builds enough of a CC:Tweaked computer on top of plain Lua 5.4
-- for Factory Manager and its installer. Loaded by ccsim.py.
local disk = __disk
local realLoad = load

-- Lua 5.4 rejects "%." in a gsub replacement; CC's Lua (Cobalt) allows it.
do
    local gsub = string.gsub
    string.gsub = function(str, pat, rep, n)
        if type(rep) == "string" then rep = gsub(rep, "%%([^%d%%])", "%1") end
        return gsub(str, pat, rep, n)
    end
end

-- CC's Lua (Cobalt) still has the Lua 5.2 math.atan2 and math.pow.
math.atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
math.pow = math.pow or function(a, b) return a ^ b end

local function s(v) if type(v) == "string" then return v end return tostring(v) end

------------------------------------------------------------------ fs
fs = {}
function fs.combine(...)
    local parts = {}
    for _, p in ipairs({ ... }) do
        for seg in s(p):gmatch("[^/\\]+") do
            if seg == ".." then if #parts > 0 then table.remove(parts) end
            elseif seg ~= "." then parts[#parts + 1] = seg end
        end
    end
    return table.concat(parts, "/")
end
function fs.getName(p) p = fs.combine(p); return p:match("([^/]+)$") or "root" end
function fs.getDir(p) p = fs.combine(p); local d = p:match("^(.*)/[^/]*$"); if d then return d end; if p == "" then return ".." end; return "" end
function fs.exists(p) return disk.exists(fs.combine(p)) end
function fs.isDir(p) return disk.isDir(fs.combine(p)) end
function fs.isReadOnly(p) return disk.isReadOnly(fs.combine(p)) end
function fs.list(p)
    local out = {}
    for v in python.iter(disk.list(fs.combine(p))) do out[#out + 1] = s(v) end
    return out
end
function fs.makeDir(p) disk.makeDir(fs.combine(p)) end
function fs.delete(p) disk.delete(fs.combine(p)) end
function fs.move(a, b) disk.move(fs.combine(a), fs.combine(b)) end
function fs.copy(a, b) disk.copy(fs.combine(a), fs.combine(b)) end
function fs.getSize(p) return disk.getSize(fs.combine(p)) end
function fs.getFreeSpace(p) return disk.getFreeSpace(fs.combine(p)) end
function fs.getDrive(p) return "hdd" end
function fs.open(p, mode)
    p = fs.combine(p)
    if mode:sub(1, 1) == "r" then
        local data = disk.read(p)
        if data == nil then return nil, "/" .. p .. ": No such file" end
        data = s(data)
        local pos = 1
        return {
            readAll = function() local r = data:sub(pos); pos = #data + 1; return r end,
            readLine = function(keep)
                if pos > #data then return nil end
                local e = data:find("\n", pos, true)
                local line
                if e then line = data:sub(pos, keep and e or e - 1); pos = e + 1
                else line = data:sub(pos); pos = #data + 1 end
                return line
            end,
            read = function(n) n = n or 1; local r = data:sub(pos, pos + n - 1); pos = pos + n; if r == "" then return nil end; return r end,
            close = function() end,
        }
    end
    if fs.isReadOnly(p) then return nil, "/" .. p .. ": Access denied" end
    local buf, append = {}, mode:sub(1, 1) == "a"
    if not append then disk.write(p, "", false) end
    return {
        write = function(x) buf[#buf + 1] = s(x) end,
        writeLine = function(x) buf[#buf + 1] = s(x) .. "\n" end,
        flush = function() disk.write(p, table.concat(buf), true); buf = {} end,
        close = function() disk.write(p, table.concat(buf), true); buf = {} end,
    }
end

function loadfile(path, mode, env)
    local h = fs.open(path, "r")
    if not h then return nil, "File not found" end
    local src = h.readAll(); h.close()
    return realLoad(src, "@/" .. fs.combine(path), mode or "t", env or _G)
end
function dofile(path) return assert(loadfile(path))() end

------------------------------------------------------------------ screen
local function newScreen(w, h, color)
    local t = { cells = {} }
    local cx, cy, fg, bg = 1, 1, 1, 32768
    local function cell(x, y) return t.cells[y * 1000 + x] end
    function t.getSize() return w, h end
    function t.isColor() return color end
    t.isColour = t.isColor
    function t.setCursorPos(x, y) cx, cy = math.floor(x), math.floor(y) end
    function t.getCursorPos() return cx, cy end
    function t.setTextColor(c) fg = c end
    function t.setBackgroundColor(c) bg = c end
    function t.getTextColor() return fg end
    function t.getBackgroundColor() return bg end
    t.setTextColour, t.setBackgroundColour, t.getTextColour, t.getBackgroundColour =
        t.setTextColor, t.setBackgroundColor, t.getTextColor, t.getBackgroundColor
    function t.setCursorBlink() end
    function t.getCursorBlink() return false end
    function t.write(str)
        str = s(str)
        for i = 1, #str do
            local x = cx + i - 1
            if x >= 1 and x <= w and cy >= 1 and cy <= h then t.cells[cy * 1000 + x] = { str:sub(i, i), fg, bg } end
        end
        cx = cx + #str
    end
    function t.blit(text, f, b)
        for i = 1, #text do
            local x = cx + i - 1
            if x >= 1 and x <= w and cy >= 1 and cy <= h then
                t.cells[cy * 1000 + x] = { text:sub(i, i), 2 ^ tonumber(f:sub(i, i), 16), 2 ^ tonumber(b:sub(i, i), 16) }
            end
        end
        cx = cx + #text
    end
    function t.clear() t.cells = {}; for y = 1, h do for x = 1, w do t.cells[y * 1000 + x] = { " ", fg, bg } end end end
    function t.clearLine() for x = 1, w do t.cells[cy * 1000 + x] = { " ", fg, bg } end end
    function t.scroll(n)
        local new = {}
        for y = 1, h do for x = 1, w do new[y * 1000 + x] = cell(x, y + n) or { " ", fg, bg } end end
        t.cells = new
    end
    function t.getPaletteColor(c) return term.nativePaletteColor(c) end
    function t.setPaletteColor() end
    t.getPaletteColour, t.setPaletteColour = t.getPaletteColor, t.setPaletteColor
    function t.setTextScale(sc) t.scale = sc end
    function t.getTextScale() return t.scale or 1 end
    function t.line(y)
        local out = {}
        for x = 1, w do out[x] = (cell(x, y) or { " " })[1] end
        return (table.concat(out):gsub("%s+$", ""))
    end
    function t.text()
        local out = {}
        for y = 1, h do out[y] = t.line(y) end
        return table.concat(out, "\n")
    end
    function t.resize(nw, nh) w, h = nw, nh end
    return t
end
__newScreen = newScreen

local screen = newScreen(__W, __H, __COLOR)
__screen = screen
local current = screen
term = {}
for k, v in pairs(screen) do if type(v) == "function" then term[k] = function(...) return current[k](...) end end end
function term.current() return current end
function term.native() return screen end
function term.redirect(t) local old = current; current = t; return old end
local PALETTE = { 0xF0F0F0, 0xF2B233, 0xE57FD8, 0x99B2F2, 0xDEDE6C, 0x7FCC19, 0xF2B2CC, 0x4C4C4C,
    0x999999, 0x4C99B2, 0xB266E5, 0x3366CC, 0x7F664C, 0x57A64E, 0xCC4C4C, 0x111111 }
function term.nativePaletteColor(c)
    local i = math.floor(math.log(c, 2) + 0.5) + 1
    local rgb = PALETTE[i] or 0
    return (rgb >> 16 & 255) / 255, (rgb >> 8 & 255) / 255, (rgb & 255) / 255
end
term.nativePaletteColour = term.nativePaletteColor

------------------------------------------------------------------ os + events
local clock, nextTimer, timers, queue = 0, 1, {}, {}
__answers = {}
os.version = function() return "CraftOS 1.9 (ccsim)" end
os.getComputerID = function() return 1 end
local label
os.getComputerLabel = function() return label end
os.setComputerLabel = function(l) label = l end
os.clock = function() return clock end
os.time = function() return 12.0 end
os.day = function() return 1 end
os.epoch = function() return math.floor(clock * 1000) end
function os.startTimer(t)
    local id = nextTimer; nextTimer = nextTimer + 1
    timers[id] = clock + math.max(t or 0, 0.05)
    return id
end
function os.cancelTimer(id) timers[id] = nil end
function os.queueEvent(...) queue[#queue + 1] = table.pack(...) end
function os.pullEventRaw(f) return coroutine.yield(f) end
function os.pullEvent(f)
    local ev = table.pack(os.pullEventRaw(f))
    if ev[1] == "terminate" then error("Terminated", 0) end
    return table.unpack(ev, 1, ev.n)
end
function os.shutdown() error("__shutdown", 0) end
function os.reboot() error("__reboot", 0) end
function sleep(t)
    local id = os.startTimer(t or 0)
    repeat local _, i = os.pullEvent("timer") until i == id
end
os.sleep = sleep

-- Next event: queued ones first, then the earliest timer (the clock jumps to it).
local function nextEvent()
    if #queue > 0 then return table.remove(queue, 1) end
    local best
    for id, at in pairs(timers) do if not best or at < timers[best] then best = id end end
    if not best then return nil end
    clock = math.max(clock, timers[best]); timers[best] = nil
    return table.pack("timer", best)
end

-- Run fn as the computer's only program. `script` is a list of events fed in
-- whenever the program waits and nothing else is queued; numbers advance the
-- clock by that many seconds first. Returns ok, err.
function __run(fn, script)
    script = script or {}
    local co = coroutine.create(fn)
    local filter
    local ev = table.pack()
    local steps, hold = 0, nil
    while true do
        local ok, res = coroutine.resume(co, table.unpack(ev, 1, ev.n))
        if not ok then return false, res end
        if coroutine.status(co) == "dead" then
            -- checks left in the script still run; events nobody read are a failure
            for _, item in ipairs(script) do
                if type(item) == "function" then
                    local okc, errc = pcall(item)
                    if not okc then return false, errc end
                elseif type(item) == "table" then
                    return false, "the program ended before scripted event " .. tostring(item[1]) .. " " .. tostring(item[2])
                end
            end
            return true
        end
        filter = res
        steps = steps + 1
        if steps > 100000 then return false, "too many steps" end
        while true do
            -- a number: let timers run that many seconds before the next item
            if type(script[1]) == "number" then hold = clock + table.remove(script, 1) end
            local nextItem = script[1]
            local fits = nextItem ~= nil and (filter == nil or (type(nextItem) == "table" and nextItem[1] == filter))
            if hold then
                local soonest
                for _, at in pairs(timers) do if not soonest or at < soonest then soonest = at end end
                if #queue == 0 and (not soonest or soonest > hold) then hold = nil else fits = false end
            end
            if #queue == 0 and fits then
                local item = table.remove(script, 1)
                if type(item) == "function" then
                    -- a check that runs while the program waits
                    local okc, errc = pcall(item)
                    if not okc then return false, errc end
                else
                    os.queueEvent(table.unpack(item))
                end
            end
            ev = nextEvent()
            if not ev then
                if #script == 0 then return true, "idle" end
                if not fits then return false, "program waits for " .. tostring(filter) .. ", next scripted item doesn't match" end
            elseif filter == nil or ev[1] == filter or ev[1] == "terminate" then
                break
            end
        end
    end
end

------------------------------------------------------------------ text io
function write(str)
    str = s(str)
    local w, h = term.getSize()
    local n = 0
    for part, nl in str:gmatch("([^\n]*)(\n?)") do
        if part ~= "" then term.write(part) end
        if nl ~= "" then
            local _, y = term.getCursorPos()
            if y >= h then term.scroll(1); term.setCursorPos(1, h) else term.setCursorPos(1, y + 1) end
            n = n + 1
        end
    end
    return n
end
function print(...)
    local parts = table.pack(...)
    for i = 1, parts.n do parts[i] = s(parts[i]) end
    return write(table.concat(parts, "\t", 1, parts.n) .. "\n")
end
function printError(...) print(...) end
function read()
    local a = table.remove(__answers, 1) or ""
    print(a)
    return a
end

------------------------------------------------------------------ http
http = {}
function http.get(url, headers, binary)
    local data = __http_read(url)
    if data == nil then return nil, "Not Found" end
    data = s(data)
    local done = false
    return {
        readAll = function() if done then return "" end; done = true; return data end,
        close = function() end,
        getResponseCode = function() return 200 end,
    }
end

-- http.request answers with an event, like CC: it goes through http.get, so a
-- test that replaces http.get changes both.
function http.request(url, body, headers, binary)
    if type(url) == "table" then url, headers, binary = url.url, url.headers, url.binary end
    local h, err = http.get(url, headers, binary)
    if h then os.queueEvent("http_success", url, h)
    else os.queueEvent("http_failure", url, err or "Not Found") end
    return true
end

------------------------------------------------------------------ peripheral
__devices = {}
peripheral = {}
function peripheral.getNames()
    local out = {}
    for n in pairs(__devices) do out[#out + 1] = n end
    table.sort(out)
    return out
end
function peripheral.isPresent(n) return __devices[n] ~= nil end
function peripheral.getType(n) local d = __devices[n]; if d then return table.unpack(d.types) end end
function peripheral.hasType(n, t)
    local d = __devices[n]; if not d then return nil end
    for _, x in ipairs(d.types) do if x == t then return true end end
    return false
end
function peripheral.getMethods(n)
    local d = __devices[n]; if not d then return nil end
    local out = {}
    for m in pairs(d.methods or d.obj or {}) do out[#out + 1] = m end
    return out
end
function peripheral.call(n, m, ...)
    local d = __devices[n]
    local f = (d.methods or d.obj)[m]
    return f(...)
end
function peripheral.wrap(n)
    local d = __devices[n]; if not d then return nil end
    return d.obj or d.methods
end
function peripheral.find(t)
    local out = {}
    for _, n in ipairs(peripheral.getNames()) do if peripheral.hasType(n, t) then out[#out + 1] = peripheral.wrap(n) end end
    return table.unpack(out)
end

------------------------------------------------------------------ ROM APIs
local function loadAPI(name)
    local env = setmetatable({}, { __index = _G })
    assert(loadfile("rom/apis/" .. name .. ".lua", nil, env))()
    local api = {}
    for k, v in pairs(env) do api[k] = v end
    _G[name] = api
end
_HOST = "ComputerCraft 1.113.0 (ccsim)"
_CC_DEFAULT_SETTINGS = ""
for _, name in ipairs({ "colors", "colours", "keys", "textutils", "window", "settings" }) do loadAPI(name) end
turtle = nil
pocket = nil
-- Enough rednet for programs that open a modem; nothing is ever received.
rednet = {
    open = function() end, close = function() end, isOpen = function() return true end,
    send = function() return true end, broadcast = function() end,
    receive = function(_, t) if t then sleep(t) end return nil end,
    host = function() end, unhost = function() end, lookup = function() return nil end,
}

------------------------------------------------------------------ shell
local aliases, running = {}, {}
-- CC has no global require/package; cc.require builds them per program.
require, package = nil, { loaded = {} }
local makeRequire = assert(loadfile("rom/modules/main/cc/require.lua", nil, _G))().make
shell = {}
function shell.setAlias(a, p) aliases[a] = p end
function shell.aliases() return aliases end
local cwd = ""
function shell.dir() return cwd end
function shell.setDir(d) cwd = fs.combine(s(d)) end
function shell.resolve(p) return fs.combine(p) end
function shell.resolveProgram(p)
    p = aliases[p] or p
    for _, c in ipairs({ fs.combine(cwd, p), fs.combine(cwd, p) .. ".lua", p, p .. ".lua" }) do
        if fs.exists(c) and not fs.isDir(c) then return fs.combine(c) end
    end
end
function shell.getRunningProgram() return running[#running] end
function shell.run(cmd, ...)
    local words = {}
    for w in s(cmd):gmatch("%S+") do words[#words + 1] = w end
    local args = { ... }
    for i = #words, 2, -1 do table.insert(args, 1, words[i]) end
    local path = shell.resolveProgram(words[1])
    if not path then print("No such program"); return false end
    local env = setmetatable({ shell = shell }, { __index = _G })
    env.require, env.package = makeRequire(env, fs.getDir(path))
    local fn, err = loadfile(path, nil, env)
    if not fn then print(err); return false end
    running[#running + 1] = path
    local ok, e = pcall(fn, table.unpack(args))
    table.remove(running)
    if not ok then
        if e == "__shutdown" or e == "__reboot" then error(e, 0) end
        if e and e ~= "" then printError(e) end
        return false
    end
    return true
end

------------------------------------------------------------------ test runner
function __run_tests(path)
    local results = {}
    local env = setmetatable({ shell = shell }, { __index = _G })
    env.require, env.package = makeRequire(env, fs.getDir(s(path)))
    local suite = assert(loadfile(s(path), nil, env))()
    for _, case in ipairs(suite) do
      if not __ONLY or case[1]:find(__ONLY, 1, true) then
        disk.wipe()
        __devices, __answers, aliases = {}, {}, {}
        shell.setDir("")
        term.redirect(screen)
        term.setBackgroundColor(32768); term.setTextColor(1); term.clear(); term.setCursorPos(1, 1)
        local T = {}
        function T.ok(v, msg) if not v then error("not ok: " .. s(msg), 2) end end
        function T.eq(a, b, msg) if a ~= b then error(("%s: expected %s, got %s"):format(s(msg), s(b), s(a)), 2) end end
        function T.log(msg) print(msg) end
        local ok, err = __run(function() case[2](T) end, case.script)
        results[#results + 1] = { name = case[1], ok = ok, err = ok and "" or s(err) }
      end
    end
    return results
end
