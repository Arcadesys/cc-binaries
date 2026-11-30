-- Factory Dashboard: shows power, storage, machines and alerts on an attached
-- monitor, while this computer's own screen stays a keyboard control panel.
--
-- Runs as an ArcadeOS app (Accessories > Factory Dashboard), or on its own:
--   /arcadeos/apps/dashboard/main.lua
-- Touch the buttons along the bottom of the monitor to switch pages.
local dir = fs.getDir(shell.getRunningProgram())
local function load(name)
    local fn, err = loadfile("/" .. fs.combine(dir, name .. ".lua"), nil, _ENV)
    if not fn then error(err, 0) end
    return fn()
end
local data = load("data")
local V = load("view")
V.init(data)

local CONFIG = "/.dashboard"
local REFRESH = 5

local function readConfig()
    local cfg
    if fs.exists(CONFIG) then
        local f = fs.open(CONFIG, "r")
        cfg = textutils.unserialize(f.readAll())
        f.close()
    end
    cfg = type(cfg) == "table" and cfg or {}
    cfg.watch = cfg.watch or {}
    return cfg
end

local function saveConfig(cfg)
    local f = fs.open(CONFIG, "w")
    f.write(textutils.serialize(cfg))
    f.close()
end

local cfg = readConfig()
local page, scroll = "HOME", 0
local mon, monName, scale
local state = data.collect(peripheral, cfg)
local layout = {}
local message = nil

local function findMonitor()
    mon, monName = nil, nil
    if cfg.monitor and peripheral.isPresent(cfg.monitor) and peripheral.hasType(cfg.monitor, "monitor") then
        monName = cfg.monitor
    else
        -- Prefer an advanced (color, touch) monitor.
        for _, n in ipairs(peripheral.getNames()) do
            if peripheral.hasType(n, "monitor") then
                if not monName or peripheral.call(n, "isColor") then monName = n end
            end
        end
    end
    if monName then
        mon = peripheral.wrap(monName)
        if cfg.scale then
            mon.setTextScale(cfg.scale)
            scale = cfg.scale
        else
            scale = V.autoScale(mon)
        end
    end
end

local function clock()
    return textutils.formatTime(os.time(), cfg.clock24 or false)
end

local function drawMonitor()
    if not mon then return end
    local ok, res = pcall(V.draw, mon, page, state, cfg, scroll, clock())
    if ok then layout = res else message = "Draw error: " .. tostring(res) end
end

-- The computer's own screen: big plain words, one per line.
local function drawPanel()
    local w, h = term.getSize()
    local color = term.isColor()
    term.setBackgroundColor(colors.black)
    term.clear()
    local y = 1
    local function line(s, c)
        if y > h then return end
        term.setCursorPos(1, y)
        term.setTextColor(color and (c or colors.white) or colors.white)
        term.write(s:sub(1, w))
        y = y + 1
    end
    line("FACTORY DASHBOARD", colors.yellow)
    line("")
    if mon then
        line("Monitor: " .. monName)
        line("Text size: " .. tostring(scale) .. (cfg.scale and "" or " (auto)"))
    else
        line("No monitor found.", colors.yellow)
        line("Attach one, it is found")
        line("automatically.")
    end
    line("Page: " .. page)
    line("")
    line("KEYS")
    line(" Left/Right  change page")
    line(" Up/Down     scroll items")
    line(" + or -      text size")
    line(" A  watch an item")
    line(" D  stop watching items")
    line(" R  refresh now")
    line(" Q  quit")
    if message then line(""); line(message, colors.yellow) end
end

local function redraw()
    drawMonitor()
    drawPanel()
end

local function refresh()
    state = data.collect(peripheral, cfg)
    redraw()
end

local function setPage(p)
    if p ~= page then page, scroll = p, 0 end
    redraw()
end

local function step(d)
    for i, p in ipairs(V.PAGES) do
        if p == page then
            setPage(V.PAGES[(i - 1 + d) % #V.PAGES + 1])
            return
        end
    end
end

local function changeScale(d)
    if not mon then return end
    local list = V.SCALES
    local idx = 1
    for i, s in ipairs(list) do if s == scale then idx = i end end
    idx = math.max(1, math.min(#list, idx - d)) -- list runs large to small
    scale = list[idx]
    cfg.scale = scale
    mon.setTextScale(scale)
    saveConfig(cfg)
    redraw()
end

local function ask(prompt)
    term.setTextColor(colors.white)
    term.setBackgroundColor(colors.black)
    term.clear()
    term.setCursorPos(1, 1)
    print(prompt)
    write("> ")
    return read()
end

local function addWatch()
    local name = ask("Item id to watch, for example\nminecraft:iron_ingot\n(empty to cancel)")
    if name and name ~= "" then
        local min = tonumber(ask("Warn when fewer than how many?"))
        if min then
            cfg.watch[#cfg.watch + 1] = { name = name, min = min }
            saveConfig(cfg)
            message = "Watching " .. name
        else
            message = "Not a number. Nothing saved."
        end
    end
    refresh()
end

local function clearWatch()
    local yes = ask("Stop watching all " .. #cfg.watch .. " items? Type yes")
    if yes == "yes" then
        cfg.watch = {}
        saveConfig(cfg)
        message = "Watch list cleared."
    end
    refresh()
end

if arcadeos then
    arcadeos.setTitle("Factory Dashboard")
    arcadeos.setMenus({
        { label = "Page", items = {
            { id = "HOME", label = "Home" }, { id = "POWER", label = "Power" },
            { id = "ITEMS", label = "Items" }, { id = "MACHINES", label = "Machines" },
        } },
        { label = "Items", items = {
            { id = "watch", label = "Watch an item..." }, { id = "clear", label = "Stop watching all..." },
            "-", { id = "refresh", label = "Refresh now" }, { id = "exit", label = "Exit" },
        } },
    })
end

findMonitor()
redraw()
local timer = os.startTimer(REFRESH)

while true do
    local ev, a, b, c = os.pullEvent()
    if ev == "timer" and a == timer then
        refresh()
        timer = os.startTimer(REFRESH)
    elseif ev == "monitor_touch" and a == monName then
        local hit = V.hit(layout, b, c)
        if hit then
            setPage(hit)
        elseif page == "ITEMS" and (layout.maxScroll or 0) > 0 then
            -- Tap the top half of the list to go up a page, the bottom half to go down.
            local room = (layout.listBottom or 3) - (layout.listTop or 3) + 1
            local mid = (layout.listTop + layout.listBottom) / 2
            if c < mid then scroll = math.max(0, scroll - room)
            else scroll = scroll + room
                if scroll > layout.maxScroll then scroll = 0 end
            end
            redraw()
        end
    elseif ev == "monitor_resize" and a == monName then
        if not cfg.scale then scale = V.autoScale(mon) end
        redraw()
    elseif ev == "peripheral" or ev == "peripheral_detach" then
        findMonitor()
        refresh()
    elseif ev == "term_resize" then
        drawPanel()
    elseif ev == "key" then
        if a == keys.left then step(-1)
        elseif a == keys.right then step(1)
        elseif a == keys.up then scroll = math.max(0, scroll - 1); redraw()
        elseif a == keys.down then scroll = math.min(layout.maxScroll or 0, scroll + 1); redraw()
        end
    elseif ev == "char" then
        local ch = a:lower()
        if ch == "q" then break
        elseif ch == "r" then message = nil; refresh()
        elseif ch == "+" or ch == "=" then changeScale(1)
        elseif ch == "-" then changeScale(-1)
        elseif ch == "a" then addWatch()
        elseif ch == "d" then clearWatch()
        elseif ch >= "1" and ch <= "4" then setPage(V.PAGES[tonumber(ch)])
        end
    elseif ev == "arcadeos_menu" then
        if a == "exit" then break
        elseif a == "watch" then addWatch()
        elseif a == "clear" then clearWatch()
        elseif a == "refresh" then refresh()
        else setPage(a) end
    end
end

if mon then
    mon.setBackgroundColor(colors.black)
    mon.clear()
end
term.setBackgroundColor(colors.black)
term.clear()
term.setCursorPos(1, 1)
