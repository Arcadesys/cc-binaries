-- Factory Manager: shows power, storage, machines and alerts on an attached
-- monitor, while this computer's own screen stays a keyboard control panel.
--
-- Install with factory-manager/install.lua, then run `fm` (the computer also
-- starts it at boot). The monitor opens on a Pine3D view of the factory
-- (Pine3D ships in vendor/). Tap it to see the text pages; the 3D button
-- brings it back. The VAULT page is the Storage Vault show (its files are
-- installed in vault/), and the FIND button at the top of every page opens
-- the "Do you have...?" search.
local dir = fs.getDir(shell.getRunningProgram())
local function load(name)
    local fn, err = loadfile("/" .. fs.combine(dir, name .. ".lua"), nil, _ENV)
    if not fn then error(err, 0) end
    return fn()
end
local data = load("data")
local V = load("view")
local V3 = load("view3d")
local Search = load("search")
local Genie = load("genie")
V.init(data)

local CONFIG = "/.factory-manager"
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
local pine, pineWhy = V3.loadPine({ fs.combine(dir, "vendor") })
if not pine then
    -- Without Pine3D there is no 3D page.
    V.PAGES = V.TEXT_PAGES
end
local page, scroll = nil, 0
local mon, monName, scale
local scene
local state = data.collect(peripheral, cfg)
local layout = {}
local message = pine and nil or pineWhy

-- Pages drawn with Pine3D: the factory view and the Storage Vault.
local PINE_PAGES = { ["3D"] = true }
local function has3D() return pine ~= nil and mon ~= nil and mon.isColor() end

---------------------------------------------------------------- Storage Vault page
-- The Storage Vault app's files, loaded from vault/ with their own require.
local vaultLib, vaultWhy
local function loadVault()
    if vaultLib ~= nil then return vaultLib end
    local vdir = "/" .. fs.combine(dir, "vault")
    if not fs.exists(fs.combine(vdir, "vault.lua")) then
        vaultLib, vaultWhy = false, "Vault files missing. Run the installer again."
        return false
    end
    local env = setmetatable({}, { __index = _ENV })
    env.require, env.package = require("cc.require").make(env, vdir)
    local ok, lib = pcall(env.require, "vault")
    if ok and type(lib) == "table" then
        vaultLib = { vault = lib, scene = env.require("scene") }
    else
        vaultLib, vaultWhy = false, "Vault failed to load: " .. tostring(lib)
    end
    return vaultLib
end
if pine and not loadVault() then
    -- No vault files: leave the page out rather than show an error.
    local pages = {}
    for _, p in ipairs(V.PAGES) do if p ~= "VAULT" then pages[#pages + 1] = p end end
    V.PAGES = pages
end
PINE_PAGES.VAULT = true

local FRAME = 0.15 -- seconds between frames on the moving pages
local FOCUS_TIME = 30 -- seconds the vault stays on an item you searched for
local function now() return os.epoch("utc") / 1000 end
local vs = { flights = {}, shot = 1, started = 0 }
local focus -- { name, from, to } while showing a searched-for item

-- Factory Manager's reading, in the shape the vault expects.
local function vaultState(s)
    local st = s.storage
    local v = { items = {}, total = st.total or 0, fill = st.fill, online = st.online ~= false, why = st.why }
    for i, it in ipairs(st.items) do v.items[i] = { name = it.name, label = it.label, count = it.count } end
    -- An item you searched for always gets a tower, in the last spot if it
    -- isn't one of the biggest.
    if focus then
        local n = vaultLib.scene.towerMax
        for i, it in ipairs(v.items) do
            if it.name == focus.name and i > n then
                table.insert(v.items, n, table.remove(v.items, i))
                break
            end
        end
    end
    return v
end

-- New reading for the vault: towers, and cubes for what changed.
local function vaultLoad()
    if not vs.view then return end
    local t = now()
    local fresh = vaultLib.vault.compare(vaultState(state), vs.state)
    vs.state = fresh
    vs.view:load(fresh)
    for _, f in ipairs(vaultLib.scene.flights(vs.view:spots(), fresh.items, t, REFRESH)) do vs.flights[#vs.flights + 1] = f end
    for i = #vs.flights, 1, -1 do
        local f = vs.flights[i]
        if t > f.t0 + f.dur then table.remove(vs.flights, i) end
    end
end

local function drawVault()
    local w, h = mon.getSize()
    if not vs.view then
        vs.view = vaultLib.vault.new(mon, pine)
        vs.state = nil
        vaultLoad()
        vs.shots, vs.shot, vs.started = vaultLib.scene.shots(vs.state), 1, now()
    end
    local t = now()
    local shot, since, hint
    if focus and t < focus.to then
        shot, since = { kind = "item", name = focus.name }, t - focus.from
        hint = " FOUND IT   TAP THE PICTURE TO GO ON   TAP HERE FOR THE MENU"
    else
        if focus then focus = nil; vaultLoad() end
        if t - vs.started >= vaultLib.scene.shotTime then
            vs.shot = vs.shot + 1
            if vs.shot > #vs.shots then vs.shots, vs.shot = vaultLib.scene.shots(vs.state), 1 end
            vs.started = t
        end
        shot, since = vs.shots[vs.shot], t - vs.started
        hint = (" SHOT %d OF %d   TAP THE PICTURE: NEXT   TAP HERE: MENU"):format(vs.shot, #vs.shots)
    end
    vs.view:draw({ shot = shot, t = since, now = t, state = vs.state, fill = vs.state.fill, flights = vs.flights,
        shotIndex = vs.shot, shotCount = #vs.shots, hint = hint:sub(1, w) })
    local find = Search.drawButton(mon, 2)
    -- GET: the item this shot is about, or on the wide and drive shots the
    -- one you have the most of.
    local item
    if shot and shot.kind == "item" then item = vaultLib.scene.find(vs.state.items, shot.name) end
    item = item or (vs.state.items or {})[1]
    local get
    if item and state.storage.found then
        local label = item.label or data.prettyName(item.name)
        get = Search.drawGetButton(mon, 2, label, V3)
        item = { name = item.name, label = label, count = item.count }
    end
    return { vault = true, animate = true, find = find, get = get, getItem = get and item, menuRow = h }
end

-- The monitor size we last set. CC:Tweaked queues a monitor_resize event
-- after every setTextScale that changes the size, including the tries that
-- autoScale and the search screen make while picking a size. Those events
-- must not start another round of picking, or the monitor is resized and
-- redrawn every tick and the picture stutters.
local shownSize
-- True while the page was picked at start, not by a tap or a key.
local autoPage = false
local searchOpen, query = false, ""
-- The genie: "ask" (how many?) or "result" (granted / no can do) over the search.
local genieOpen, genieItem, genieText, genieOk, genieUntil
local voice = Genie.voice(dir)

local function applyScale()
    if not mon then return end
    if searchOpen then
        Search.pickScale(mon)
    elseif PINE_PAGES[page] then
        mon.setTextScale(cfg.scale3d or 0.5)
    elseif cfg.scale then
        mon.setTextScale(cfg.scale)
        scale = cfg.scale
    else
        scale = V.autoScale(mon)
    end
    shownSize = { mon.getSize() }
end

local function findMonitor()
    mon, monName, scene = nil, nil, nil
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
    if monName then mon = peripheral.wrap(monName) end
    vs.view = nil
    if not page or (PINE_PAGES[page] and not has3D()) then
        -- Open on the Storage Vault when there is storage to show, else the
        -- factory view. `start = "3d"` or `start = "text"` in the settings
        -- picks one.
        autoPage = true
        if not has3D() or cfg.start == "text" then page = "STATUS"
        elseif cfg.start ~= "3d" and state.storage.found and loadVault() then page = "VAULT"
        else page = "3D" end
    end
    applyScale()
end

local function clock()
    return textutils.formatTime(os.time(), cfg.clock24 or false)
end

local function drawMonitor()
    if not mon then return end
    if genieOpen then
        local ok, res
        if genieOpen == "ask" then ok, res = pcall(Genie.drawAsk, mon, genieItem, V3)
        else ok, res = pcall(Genie.drawResult, mon, genieOk, genieText, V3) end
        if ok then layout = res return end
        message = "Genie error: " .. tostring(res)
        genieOpen = nil
    end
    if searchOpen then
        local ok, res = pcall(Search.draw, mon, query, Search.find(state.storage.items, query), V3)
        if ok then layout = res return end
        message = "Search error: " .. tostring(res)
        searchOpen = false
        applyScale()
    end
    if page == "VAULT" then
        local ok, res = pcall(drawVault)
        if ok then
            layout = res
            return
        end
        message = "Vault error: " .. tostring(res)
        page, vs.view = "STATUS", nil
        applyScale()
    end
    if page == "3D" then
        if not scene then scene = V3.new(mon, pine) end
        local ok, res = pcall(scene.draw, scene, state, cfg)
        if ok then
            layout = res
            layout.find = Search.drawButton(mon, 1)
            return
        end
        -- If the 3D view fails, fall back to text so the wall still shows something.
        message = "3D view error: " .. tostring(res)
        page, scene = "STATUS", nil
        applyScale()
    end
    local ok, res = pcall(V.draw, mon, page, state, cfg, scroll, clock())
    if ok then
        layout = res
        layout.find = Search.drawButton(mon, 1)
    else message = "Draw error: " .. tostring(res) end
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
    line("FACTORY MANAGER", colors.yellow)
    line("")
    if mon then
        line("Monitor: " .. monName)
        if PINE_PAGES[page] then line("Text size: " .. tostring(cfg.scale3d or 0.5) .. " (3D)")
        else line("Text size: " .. tostring(scale) .. (cfg.scale and "" or " (auto)")) end
    else
        line("No monitor found.", colors.yellow)
        line("Attach one, it is found")
        line("automatically.")
    end
    line("Page: " .. tostring(page))
    line("")
    line("KEYS")
    line(" Left/Right  change page")
    line(" Up/Down     scroll items")
    line(" + or -      text size")
    line(" A  watch an item")
    line(" D  stop watching items")
    line(" R  refresh now")
    line(" F  do you have...? (search)")
    line("    GET on the search: the genie hands it out")
    line(" Q  quit")
    if message then line(""); line(message, colors.yellow) end
end

local animTimer
local setPage, ask
local function redraw()
    drawMonitor()
    drawPanel()
    -- The vault moves: keep a frame timer running while it is showing.
    if layout.animate and not animTimer then animTimer = os.startTimer(FRAME) end
end

local function refresh()
    state = data.collect(peripheral, cfg)
    -- The RS Bridge can show up after the computer starts (chunks still
    -- loading). Move to the vault then, unless someone picked a page.
    if autoPage and page == "3D" and cfg.start ~= "3d" and state.storage.found and has3D() and not searchOpen and loadVault() then
        page = "VAULT"
        applyScale()
    end
    vaultLoad()
    redraw()
end

---------------------------------------------------------------- search
local function openSearch()
    if not mon then return false end
    searchOpen, query = true, ""
    applyScale()
    redraw()
    return true
end

local function closeSearch()
    searchOpen = false
    applyScale()
    redraw()
end

-- Show the best match: the vault lights up its tower, or the item list.
local function showFound()
    local res = Search.find(state.storage.items, query)
    if not res.best then return false end
    local it = res.best
    message = ("YES: %s, %s"):format(it.label, Search.commas(it.count))
    searchOpen = false
    if has3D() and vaultLib then
        local t = now()
        focus = { name = it.name, from = t, to = t + FOCUS_TIME }
        if page ~= "VAULT" then
            page, scroll = "VAULT", 0
        end
        applyScale()
        vaultLoad()
        redraw()
    else
        applyScale()
        setPage("ITEMS")
    end
    return true
end

-- GET: the genie asks how many of the best match, then the RS Bridge hands
-- them out into the chest (Genie.target).
local function say(line) if voice then pcall(voice.say, voice, Genie.LINES[line], { now = true }) end end
local function openGenie(pick)
    local res = pick and { best = pick } or Search.find(state.storage.items, query)
    if not res.best then
        genieOpen, genieOk, genieText = "result", false, "Nothing called \"" .. query .. "\" in storage."
        genieUntil = now() + 8
        say("none")
    else
        genieItem = { name = res.best.name, label = res.best.label, count = res.best.count, countText = Search.commas(res.best.count) }
        genieOpen = "ask"
        say("wish")
    end
    redraw()
end
local function grant(n)
    local item = genieItem
    local bridge = state.storage.found and state.storage.name or nil
    local target = Genie.target(peripheral, bridge, cfg)
    local moved, why = Genie.give(peripheral, bridge, item.name, math.min(n, item.count or n), target)
    if moved then
        genieOk, genieText = true, ("%d %s in the chest."):format(moved, tostring(item.label))
        message = ("GENIE: gave %d %s (%s)"):format(moved, tostring(item.label), target)
        say("granted")
    else
        genieOk, genieText = false, why
        message = "GENIE: " .. tostring(why)
        say("none")
    end
    genieOpen, genieUntil = "result", now() + 8
    redraw()
end
local function closeGenie()
    genieOpen, genieItem = nil, nil
    redraw()
end

local function searchKey(value)
    local action
    query, action = Search.press(query, value)
    if action == "close" then closeSearch()
    elseif action == "show" then if not showFound() then redraw() end
    elseif action == "get" then openGenie()
    else redraw() end
end

-- Search from the computer's keyboard when there is no monitor.
local function askSearch()
    local q = ask("Do you have...?\nType a name (empty to cancel)")
    if q and q ~= "" then
        local res = Search.find(state.storage.items, q)
        local a = Search.answer(res)
        message = a and (a[1] .. ": " .. a[2] .. (res.best and (", " .. Search.commas(res.best.count)) or " " .. a[3])) or nil
    end
    drawPanel()
end

function setPage(p)
    autoPage = false
    if PINE_PAGES[p] and not has3D() then
        message = mon and pineWhy or "No monitor attached."
        if mon and not mon.isColor() then message = "3D needs an Advanced Monitor." end
        drawPanel()
        return
    end
    if p ~= page then
        page, scroll = p, 0
        applyScale()
    end
    redraw()
end

local function step(d)
    for i, p in ipairs(V.PAGES) do
        if p == page then
            setPage(V.PAGES[(i - 1 + d) % #V.PAGES + 1])
            return
        end
    end
    setPage(V.PAGES[1])
end

local function changeScale(d)
    if not mon then return end
    local list = V.SCALES
    if PINE_PAGES[page] then
        -- On the 3D pages the size sets how sharp the picture is.
        local cur = cfg.scale3d or 0.5
        local idx = 1
        for i, s in ipairs(list) do if s == cur then idx = i end end
        idx = math.max(1, math.min(#list, idx - d))
        cfg.scale3d = list[idx]
    else
        local idx = 1
        for i, s in ipairs(list) do if s == scale then idx = i end end
        idx = math.max(1, math.min(#list, idx - d)) -- list runs large to small
        cfg.scale = list[idx]
    end
    saveConfig(cfg)
    applyScale()
    redraw()
end

function ask(prompt)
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


findMonitor()
redraw()
local timer = os.startTimer(REFRESH)

while true do
    local ev, a, b, c = os.pullEvent()
    if voice then pcall(voice.event, voice, ev, a, b); pcall(voice.tick, voice) end
    if genieOpen == "result" and genieUntil and now() > genieUntil then closeGenie() end
    if ev == "timer" and a == timer then
        refresh()
        timer = os.startTimer(REFRESH)
    elseif ev == "monitor_touch" and a == monName and genieOpen == "result" then
        closeGenie()
    elseif ev == "monitor_touch" and a == monName and genieOpen == "ask" then
        local hit = Genie.hit(layout, b, c)
        if hit == "CLOSE" then closeGenie()
        elseif hit and genieItem and (genieItem.count or 0) >= 1 then grant(hit) end
    elseif ev == "timer" and a == animTimer then
        animTimer = nil
        if not searchOpen and layout.animate then
            drawMonitor()
            if layout.animate then animTimer = os.startTimer(FRAME) end
        end
    elseif ev == "monitor_touch" and a == monName and searchOpen then
        local hit = Search.hit(layout, b, c)
        if hit then searchKey(hit) end
    elseif ev == "monitor_touch" and a == monName and layout.find
        and b >= layout.find[1] and b <= layout.find[3] and c >= layout.find[2] and c <= layout.find[4] then
        openSearch()
    elseif ev == "monitor_touch" and a == monName and layout.get
        and b >= layout.get[1] and b <= layout.get[3] and c >= layout.get[2] and c <= layout.get[4] then
        -- GET on the vault: the genie asks how many of the item on screen.
        openGenie(layout.getItem)
    elseif ev == "monitor_touch" and a == monName and layout.vault then
        if c >= layout.menuRow then
            focus = nil
            setPage("STATUS")
        else
            -- next shot (and stop showing a searched-for item)
            if focus then focus = nil; vaultLoad() else vs.shot = vs.shot % #vs.shots + 1 end
            vs.started = now()
            redraw()
        end
    elseif ev == "monitor_touch" and a == monName then
        if layout.tapAll then
            setPage("STATUS")
        else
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
        end
    elseif ev == "monitor_resize" and a == monName then
        -- Only a real change (blocks added or removed) needs a new text size;
        -- the events from our own setTextScale calls are ignored.
        local w, h = mon.getSize()
        if not (shownSize and shownSize[1] == w and shownSize[2] == h) then
            applyScale()
            redraw()
        end
    elseif ev == "peripheral" or ev == "peripheral_detach" then
        findMonitor()
        refresh()
    elseif ev == "term_resize" then
        drawPanel()
    elseif (ev == "key" or ev == "char") and genieOpen == "result" then
        if ev == "key" then closeGenie() end
    elseif ev == "key" and genieOpen then
        if a == keys.backspace or a == keys.enter then closeGenie() end
    elseif ev == "char" and genieOpen == "ask" then
        local n = ({ ["1"] = 1, ["2"] = 8, ["3"] = 16, ["4"] = 64 })[a]
        if n then grant(n) end
    elseif ev == "key" and searchOpen then
        if a == keys.backspace then searchKey("DEL")
        elseif a == keys.enter then searchKey("SHOW")
        end
    elseif ev == "char" and searchOpen then
        if a == " " then searchKey("SPACE")
        elseif a:match("%w") then searchKey(a:upper()) end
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
        elseif ch == "f" then if not openSearch() then askSearch() end
        elseif ch == "a" then addWatch()
        elseif ch == "d" then clearWatch()
        elseif tonumber(ch) and V.PAGES[tonumber(ch)] then setPage(V.PAGES[tonumber(ch)])
        end
    end
end

if mon then
    mon.setTextScale(1)
    mon.setBackgroundColor(colors.black)
    mon.clear()
end
term.setBackgroundColor(colors.black)
term.clear()
term.setCursorPos(1, 1)
print("Factory Manager stopped.")
print("Type fm to start it again.")
