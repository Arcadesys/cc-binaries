-- cc-binaries installer. Pick what this computer is for:
--
--   wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/release/install.lua
--
-- or name it straight away:   ... install.lua factory | turtle | arcade | casino | disco | theater
--
-- After that the computer checks for updates every time it starts (at most a
-- few seconds; it starts anyway when GitHub can't be reached), and `install`
-- shows the menu again. Other commands:
--   install               the admin menu (or, the first time, what to install)
--   install update        update now
--   install list          what can be installed
--   install <role> [job]  for example: install casino cashier
--   install arcade <program ...> [options]   one cabinet game (cc-arcade/get.lua)
--   --base URL            install from a fork or branch (and keep updating from it)
--   --early               follow main: every new change as soon as it is merged
--   --no-run              don't start the program after installing (and don't ask
--                         what an arcade cabinet plays: it keeps the menu)
--   --game NAME|menu      an arcade or casino cabinet plays only this game, in attract
--                         mode (a silent demo until someone taps), or the menu
--
-- What each role installs is in install/roles/*.json, and install/index.json
-- lists every file with its size and checksum (built by install/build.py). The
-- installer downloads everything first, checks every file, and only then writes
-- anything, so a failed or half-cached download changes nothing.
local MARKER = "-- cc-binaries installer."
local STARTUP_MARK = "-- Written by the cc-binaries installer."
local REPO = "Arcadesys/cc-binaries"
local RAW = "https://raw.githubusercontent.com/" .. REPO
-- Two channels. "release" is for everyone and moves only when a version is published.
-- "main" gets every change as soon as it is merged: `--early`, or the admin menu.
local function branchURL(channel) return RAW .. "/" .. (channel == "main" and "main" or "release") end
local STATE = "/.install.json"
local HOME = "/cc/install.lua"
local ARCADE = "/arcade"
-- The files an update replaced, so the admin menu (or two quick crashes) can go back.
local PREV = "/.install-prev"
-- Old names still work.
local OLD_IDS = { genie = "factory", fm = "factory", turtleos = "turtle", wallpapers = "wallpaper",
    tube = "theater", pinetube = "theater" }

local args = { ... }
local words, opts = {}, {}
do
    local i = 1
    while i <= #args do
        local a = args[i]
        if a == "--base" then
            i = i + 1
            if not args[i] or args[i]:sub(1, 2) == "--" then error("--base needs a URL", 0) end
            opts.base = args[i]:gsub("/+$", "")
        elseif a == "--early" then opts.early = true
        elseif a == "--no-run" then opts.noRun = true
        elseif a == "--game" then
            i = i + 1
            if not args[i] or args[i]:sub(1, 2) == "--" then error("--game needs a game name, or menu", 0) end
            opts.game = args[i]:lower()
        else words[#words + 1] = a end
        i = i + 1
    end
end
local command = words[1] and words[1]:lower()

---------------------------------------------------------------- screen
-- Big, plain and high contrast: black text on bright blocks, one number per
-- choice, every choice spelled out in words (colour is never the only cue).
local color = term.isColor()
local function fg(c) term.setTextColor(color and c or (c == colors.black and colors.black or colors.white)) end
local function bg(c) term.setBackgroundColor(color and c or (c == colors.black and colors.black or colors.white)) end
local function plain() bg(colors.black); fg(colors.white) end
local function clear() plain(); term.clear(); term.setCursorPos(1, 1) end
local function say(text, c) plain(); if c then fg(c) end; print(text); plain() end
local function band(y, text, back, front)
    local w = term.getSize()
    term.setCursorPos(1, y); bg(back); fg(front or colors.black)
    -- A narrow screen (a pocket computer) drops the margin before it drops letters.
    local pad = #text < w and " " or ""
    term.write((pad .. text .. (" "):rep(w)):sub(1, w))
    plain()
end
local function title(text, back)
    clear(); band(1, text, back or colors.yellow); term.setCursorPos(1, 3)
end
local function named(c) return type(c) == "string" and colors[c] or c or colors.white end

-- choices: { {key=, title=, line=, color=}, ... }. Returns the chosen key, or nil.
local function menu(heading, choices, footer)
    while true do
        clear()
        local w, h = term.getSize()
        band(1, heading, colors.black, colors.yellow)
        local each = math.max(1, math.min(3, math.floor((h - 3) / #choices)))
        local spots, y = {}, 3
        for n, c in ipairs(choices) do
            local back = named(c.color)
            band(y, n .. "  " .. c.title, back)
            if each >= 2 then band(y + 1, "   " .. (c.line or ""), back) end
            spots[#spots + 1] = { y, y + math.min(each, 2) - 1, c.key }
            y = y + each
        end
        if y <= h then
            term.setCursorPos(1, h); fg(colors.lightGray)
            footer = footer or (w < 41 and "Tap, or type a number." or "Tap a choice or type its number. Q quits.")
            term.write(footer:sub(1, w)); plain()
        end
        while true do
            local e, a, _, yy = os.pullEvent()
            if e == "mouse_click" then
                for _, s in ipairs(spots) do if yy >= s[1] and yy <= s[2] then clear(); return s[3] end end
            elseif e == "char" then
                if a:lower() == "q" then clear(); return nil end
                local n = tonumber(a)
                if n and choices[n] then clear(); return choices[n].key end
            elseif e == "key" and a == keys.backspace then clear(); return nil
            elseif e == "term_resize" then break end
        end
    end
end

local function ask(question, mask)
    fg(colors.yellow); print(question); plain()
    write("> ")
    return read(mask)
end

local function anyKey()
    say("")
    say("Press any key, or tap.", colors.lightGray)
    while true do
        local e, k = os.pullEvent()
        if e == "char" or e == "mouse_click" or e == "monitor_touch" then return end
        if e == "key" and (k == keys.enter or k == keys.numPadEnter) then return end
    end
end

---------------------------------------------------------------- files
local function readJSON(path)
    if not fs.exists(path) or fs.isDir(path) then return nil end
    local f = fs.open(path, "r"); local ok, v = pcall(textutils.unserializeJSON, f.readAll()); f.close()
    return ok and type(v) == "table" and v or nil
end
local function writeJSON(path, v)
    local f = fs.open(path, "w"); f.write(textutils.serializeJSON(v)); f.close()
end
local function readText(path)
    if not fs.exists(path) or fs.isDir(path) then return nil end
    local f = fs.open(path, "r"); local s = f.readAll(); f.close(); return s
end

-- Adler-32, the checksum install/build.py writes into index.json.
local function adler32(s)
    local a, b = 1, 0
    for i = 1, #s, 4096 do
        local chunk = { s:byte(i, math.min(i + 4095, #s)) }
        for j = 1, #chunk do
            a = (a + chunk[j]) % 65521
            b = (b + a) % 65521
        end
    end
    return b * 65536 + a
end

---------------------------------------------------------------- network
-- One GET with a time limit, so a slow GitHub can't hang the computer.
local function fetch(url, timeout, headers)
    if not http then return nil, "HTTP is off in this server's ComputerCraft settings" end
    local ok, err = pcall(http.request, { url = url, binary = true, headers = headers })
    if not ok then return nil, tostring(err) end
    local timer = os.startTimer(timeout or 20)
    while true do
        local e, a, b, c = os.pullEvent()
        if e == "http_success" and a == url then
            os.cancelTimer(timer)
            local body = b.readAll(); b.close()
            return body or ""
        elseif e == "http_failure" and a == url then
            os.cancelTimer(timer)
            if type(c) == "table" and c.close then c.close() end
            return nil, tostring(b or "request failed")
        elseif e == "timer" and a == timer then
            return nil, "GitHub didn't answer within " .. (timeout or 20) .. " seconds"
        end
    end
end

-- Where files come from. With a chosen --base, exactly that. Otherwise the
-- newest commit on the computer's channel, pinned so every file is the same version;
-- when GitHub's API won't say (it allows 60 asks an hour per server), the branch
-- itself with a cache-buster.
local function channelOf(state) return opts.early and "main" or state and state.channel or "release" end
local function home(state) return branchURL(channelOf(state)) end
local function source(state, quick)
    local custom = opts.base or (state and state.base)
    if custom then return { base = custom, custom = true } end
    local sha = fetch("https://api.github.com/repos/" .. REPO .. "/commits/" .. channelOf(state), quick and 4 or 8,
        { Accept = "application/vnd.github.sha" })
    sha = sha and sha:match("^%s*(%x+)%s*$")
    if sha and #sha == 40 then return { base = RAW .. "/" .. sha, sha = sha, home = home(state) } end
    return { base = home(state), bust = true, home = home(state) }
end

local function stamp() return tostring(os.epoch and os.epoch("utc") or os.clock()) end

local function getIndex(src, timeout)
    local url = src.base .. "/install/index.json" .. (src.bust and ("?t=" .. stamp()) or "")
    local text, err = fetch(url, timeout)
    if not text then return nil, err end
    local ok, index = pcall(textutils.unserializeJSON, text)
    if not ok or type(index) ~= "table" or not index.roles or not index.version then
        return nil, "the file list from GitHub is not readable"
    end
    return index
end

local function fileURL(src, index, path)
    return src.base .. "/" .. path .. (src.bust and ("?v=" .. index.version) or "")
end

---------------------------------------------------------------- install
local function holderFor(index, roleKey, jobKey)
    local role = index.roles[roleKey]
    if not role then return nil end
    if role.jobs then
        for _, j in ipairs(role.jobs) do if j.key == jobKey then return j, role end end
        return nil, role
    end
    return role, role
end

-- ComputerCraft charges every file and every folder at least 500 bytes.
local function charge(size) return math.max(500, size) end
local function spent(path)
    if not fs.exists(path) then return 0 end
    if not fs.isDir(path) then return charge(fs.getSize(path)) end
    local n = 500
    for _, name in ipairs(fs.list(path)) do n = n + spent(fs.combine(path, name)) end
    return n
end
-- What the folders for these files will cost, under root ("" or PREV).
local function newFolders(dests, root)
    local seen, n = {}, 0
    for _, dest in ipairs(dests) do
        local d = fs.getDir(root .. dest)
        while d ~= "" and d ~= ".." and not seen[d] do
            seen[d] = true
            if not fs.exists(d) then n = n + 500 end
            d = fs.getDir(d)
        end
    end
    return n
end

-- The biggest things on this computer that the install would neither replace nor
-- remove, so a full disk can be cleared by hand. ours = paths it replaces or removes.
local function biggest(ours)
    local folders, list = {}, {}
    for dest in pairs(ours) do
        local top = dest:match("^/([^/]+)/")
        if top then folders[top] = true end
    end
    local function size(path)
        if not fs.isDir(path) then return ours["/" .. path] and 0 or charge(fs.getSize(path)) end
        local n = 0
        for _, name in ipairs(fs.list(path)) do n = n + size(fs.combine(path, name)) end
        return n
    end
    local function add(path)
        if fs.isReadOnly(path) or fs.getDrive(path) ~= fs.getDrive("/") then return end
        local n = size(path)
        if n >= 5000 then list[#list + 1] = { "/" .. path, n } end
    end
    for _, name in ipairs(fs.list("/")) do
        if folders[name] and fs.isDir(name) then
            for _, inner in ipairs(fs.list(name)) do add(fs.combine(name, inner)) end
        elseif "/" .. name ~= PREV then add(name) end
    end
    table.sort(list, function(a, b) return a[2] > b[2] end)
    return list
end

-- Download what changed, check it all, then write it. Returns the number of
-- files written, or nil and why. Nothing on disk changes unless it all fits.
-- When it doesn't fit, also returns the biggest other things on the disk; when
-- writing itself fails partway, "partway" instead.
-- show(text) reports progress; tries = attempts per file.
-- backup = keep the replaced files in PREV, so this update can be taken back.
local function apply(index, holder, state, src, show, tries, backup)
    local files, order = {}, {}
    for _, p in ipairs(holder.packages) do
        for _, f in ipairs(index.packages[p] or {}) do
            if not files[f.dest] then files[f.dest] = f; order[#order + 1] = f.dest end
        end
    end
    local have = state.files or {}
    local todo = {}
    for _, dest in ipairs(order) do
        local f, h = files[dest], have[dest]
        if not (h and h.sum == f.sum and h.size == f.size and fs.exists(dest)) then todo[#todo + 1] = f end
    end
    local got, waits = {}, { 3, 8, 15 }
    for n, f in ipairs(todo) do
        local data, err
        for try = 1, tries do
            data, err = fetch(fileURL(src, index, f.src), 30)
            if data and (#data ~= f.size or adler32(data) ~= f.sum) then
                data, err = nil, "it doesn't match the file list (GitHub may still be updating)"
            end
            if data then break end
            if try < tries then
                show(("%d/%d %s: trying again"):format(n, #todo, f.src))
                sleep(waits[try] or 15)
            end
        end
        if not data then return nil, f.src .. ": " .. tostring(err) end
        got[#got + 1] = { f.dest, data }
        show(("%d/%d %s"):format(n, #todo, f.src))
    end
    local stale = {}
    for dest in pairs(have) do if not files[dest] then stale[#stale + 1] = dest end end
    local record, dests = {}, {}
    for dest, f in pairs(files) do record[dest] = { size = f.size, sum = f.sum } end
    -- Room for the files, their folders, and the lists saved after them (STATE, .get.json).
    local need = charge(#textutils.serializeJSON(record)) - spent(STATE) + 4000
    if holder.arcade then need = need + #textutils.serializeJSON(index.arcade) end
    local full, growth = 0, {}
    for n, g in ipairs(got) do
        dests[n] = g[1]
        full = full + charge(#g[2])
        growth[g] = charge(#g[2]) - spent(g[1])
        need = need + growth[g]
    end
    need = need + newFolders(dests, "")
    for _, dest in ipairs(stale) do if fs.exists(dest) and not fs.isDir(dest) then need = need - spent(dest) end end
    -- The older saved version goes either way: a new backup or a new role replaces it.
    local free = fs.getFreeSpace("/") + (#got > 0 and spent(PREV) or 0)
    if need > free then
        local ours = { [STATE] = true, [ARCADE .. "/.get.json"] = true }
        for dest in pairs(files) do ours[dest] = true end
        for _, dest in ipairs(stale) do ours[dest] = true end
        return nil, ("Not enough disk space: needs %dK more, %dK free."):format(math.ceil(need / 1024), math.floor(free / 1024)), biggest(ours)
    end
    if #got > 0 and fs.exists(PREV) then fs.delete(PREV) end
    if backup and #got > 0 then
        -- Keeping the old files costs the new files' full size. No room: no backup.
        local kept = { "/state.json" }
        for _, list in ipairs({ dests, stale }) do for _, dest in ipairs(list) do kept[#kept + 1] = dest end end
        -- Its state.json is about the size of STATE, .get.json and the added files' names.
        local lists = spent(STATE) + spent(ARCADE .. "/.get.json") * 2 + #textutils.serializeJSON(dests)
        local extra = newFolders(kept, PREV) + newFolders(dests, "") + lists + 8000
        if full + extra <= fs.getFreeSpace("/") then
            local prev = { version = state.version, files = state.files, start = state.start, aliases = state.aliases,
                get = readText(ARCADE .. "/.get.json"), added = {} }
            local function keep(dest)
                fs.makeDir(fs.getDir(PREV .. dest))
                fs.move(dest, PREV .. dest)
            end
            for _, g in ipairs(got) do
                if fs.exists(g[1]) and not fs.isDir(g[1]) then keep(g[1]) else prev.added[#prev.added + 1] = g[1] end
            end
            for _, dest in ipairs(stale) do if fs.exists(dest) and not fs.isDir(dest) then keep(dest) end end
            writeJSON(PREV .. "/state.json", prev)
        end
    end
    for _, dest in ipairs(stale) do if fs.exists(dest) and not fs.isDir(dest) then fs.delete(dest) end end
    -- Files that shrink go first, so the disk is never fuller than at the end.
    table.sort(got, function(a, b)
        if growth[a] ~= growth[b] then return growth[a] < growth[b] end
        return a[1] < b[1]
    end)
    for _, g in ipairs(got) do
        local h
        local ok, err = pcall(function()
            fs.makeDir(fs.getDir(g[1]))
            if fs.exists(g[1]) then fs.delete(g[1]) end
            h = assert(fs.open(g[1], "wb"))
            h.write(g[2])
        end)
        if h then pcall(h.close) end
        if not ok then return nil, "Cannot write " .. g[1] .. ": " .. tostring(err), "partway" end
    end
    state.files, state.version = record, index.version
    return #got
end

-- The Pine Arcade menu and `get boot` read /arcade/.get.json.
local function arcadeState(index, holder, src)
    local old = readJSON(ARCADE .. "/.get.json") or {}
    local catalog, programs = {}, {}
    for _, p in ipairs(holder.packages) do
        local name = p:match("^arcade/(.+)$")
        if name and index.arcade[name] then catalog[name] = index.arcade[name] end
    end
    for _, n in ipairs(holder.arcade) do programs[#programs + 1] = n end
    local boot = old.boot and catalog[old.boot] and old.boot or nil
    if boot and catalog[boot].now then boot = catalog[boot].now end -- the game was renamed
    writeJSON(ARCADE .. "/.get.json", {
        base = src.custom and src.base or src.home, programs = programs, boot = boot,
        startup = boot ~= nil, monitor = old.monitor, catalog = catalog,
    })
end

local function walk(dir, out)
    for _, name in ipairs(fs.list(dir)) do
        local p = fs.combine(dir, name)
        if fs.isDir(p) then walk(p, out) else out[#out + 1] = "/" .. p end
    end
    return out
end

local function canGoBack() return fs.exists(PREV .. "/state.json") end

-- Put back the files the last update replaced. Returns the version now on disk.
local function rollback(state)
    local prev = readJSON(PREV .. "/state.json")
    if not prev then return nil, "No earlier version is saved." end
    for _, dest in ipairs(prev.added or {}) do if fs.exists(dest) then fs.delete(dest) end end
    for _, p in ipairs(walk(PREV, {})) do
        local dest = p:sub(#PREV + 1)
        if dest ~= "/state.json" then
            if fs.exists(dest) then fs.delete(dest) end
            fs.makeDir(fs.getDir(dest))
            fs.move(p, dest)
        end
    end
    if prev.get then local f = fs.open(ARCADE .. "/.get.json", "w"); f.write(prev.get); f.close() end
    state.skip = state.version
    state.version, state.files = prev.version, prev.files
    state.start, state.aliases = prev.start or state.start, prev.aliases
    state.crashes = nil
    fs.delete(PREV)
    return prev.version
end

local function writeStartup()
    local old = readText("/startup.lua")
    if old and old:sub(1, #STARTUP_MARK) ~= STARTUP_MARK then
        local bak, n = "/startup.lua.bak", 2
        while fs.exists(bak) do bak = "/startup.lua.bak" .. n; n = n + 1 end
        fs.move("/startup.lua", bak)
        say("Your old startup.lua is saved as " .. bak, colors.lightGray)
    elseif old then
        fs.delete("/startup.lua")
    end
    local f = fs.open("/startup.lua", "w")
    f.write(STARTUP_MARK .. " Change it with: install\nshell.run(\"" .. HOME .. "\", \"boot\")\n")
    f.close()
end

local function aliases(state)
    if not shell then return end
    shell.setAlias("install", HOME)
    for name, path in pairs(state.aliases or {}) do shell.setAlias(name, path) end
end

-- Runs the program; returns whether it ended without an error, and the error.
local function run(...)
    local last, pe = nil, _G.printError
    _G.printError = function(...)
        local parts = { ... }
        for i = 1, select("#", ...) do parts[i] = tostring(parts[i]) end
        last = table.concat(parts, " ")
        return pe(...)
    end
    local ok, ran = pcall(shell.run, ...)
    _G.printError = pe
    if not ok then return false, tostring(ran) end
    return ran, last
end

---------------------------------------------------------------- casino house
local function wiredModem()
    for _, n in ipairs(peripheral.getNames()) do
        if peripheral.hasType(n, "modem") then
            local ok, wireless = pcall(peripheral.call, n, "isWireless")
            if ok and wireless == false then return n end
        end
    end
end

-- Join the house network as role, unless this computer already has.
local function houseSetup(role, saved)
    if fs.exists("/house-config.json") then
        say("Already set up for the house (/house-config.json kept).", colors.lightGray)
        return true, saved and saved.host
    end
    local modem = wiredModem()
    if not modem then
        say("No wired modem found.", colors.yellow)
        say("Attach one, then type:  cd /arcade  house setup " .. role .. " <modem>")
        return false
    end
    -- The house bank advertises itself on the wired network, so nobody types its ID.
    -- Setup finds it now if it is running, or the computer finds it at first use.
    local host = role ~= "host" and saved and saved.host or nil
    if role == "cashier" then
        say("The cashier finds its RS Bridge and the bin or chest", colors.yellow)
        say("players use by itself. Put a wired modem on each.", colors.yellow)
    end
    local old = shell.dir(); shell.setDir(ARCADE)
    local ok, err = run("house", "setup", role, modem, host and tostring(host) or nil)
    shell.setDir(old)
    if not ok then say("House setup stopped: " .. tostring(err), colors.red) return false end
    return true, host
end

---------------------------------------------------------------- admin PIN
-- Keeps players out of the admin menu. It is not a lock on the computer:
-- anyone can still hold Ctrl+T at boot.
local function pinHash(pin) return adler32("cc-binaries pin:" .. tostring(pin)) end

local function pinOK(state)
    if not state or not state.pin then return true end
    for _ = 1, 3 do
        if pinHash(ask("ADMIN PIN?", "*")) == state.pin then return true end
        say("Wrong PIN.", colors.red)
    end
    return false
end

local function askNewPin(prompt)
    local pin = ask(prompt, "*")
    if not pin or pin == "" then return nil end
    if ask("Type it again:", "*") ~= pin then say("They don't match. No PIN set.", colors.yellow); return false end
    return pinHash(pin)
end

-- A cabinet shows every game (the Pine Arcade menu) or is one game in attract mode: a
-- silent demo with TOUCH TO PLAY until someone taps. The choice is the boot game in
-- .get.json, the same one the Pine Arcade menu's START AT BOOT sets.
local function pickCabinetGame()
    local saved = readJSON(ARCADE .. "/.get.json")
    if not saved or not saved.catalog then return end
    local list = { { key = "menu", title = "EVERY GAME", line = "The Pine Arcade menu: players pick", color = "yellow" } }
    for _, n in ipairs(saved.programs or {}) do
        local p = saved.catalog[n]
        if p and p.kind == "game" then
            list[#list + 1] = { key = n, title = p.title:upper(), line = "Only this game: a silent demo until someone taps", color = "lime" }
        end
    end
    if #list < 3 then return end
    local pick = opts.game
    if pick and saved.catalog[pick] and saved.catalog[pick].now then pick = saved.catalog[pick].now end
    if pick and pick ~= "menu" and not (saved.catalog[pick] and saved.catalog[pick].kind == "game") then
        say("No game called " .. pick .. " here. This cabinet keeps the menu.", colors.yellow)
        pick = "menu"
    end
    if not pick and opts.noRun then return end
    pick = pick or menu("WHAT DOES THIS CABINET PLAY?", list, "Tap a choice. Q keeps the Pine Arcade menu.")
    if pick == "menu" or not pick then saved.boot = nil else saved.boot = pick end
    saved.startup = saved.boot ~= nil
    writeJSON(ARCADE .. "/.get.json", saved)
    if saved.boot then return "This cabinet plays only " .. saved.catalog[saved.boot].title .. ", in attract mode until someone taps." end
end

---------------------------------------------------------------- start
local function start(state)
    local s = state.start
    if not s then return true end
    if s.arcade then
        local saved = readJSON(ARCADE .. "/.get.json") or {}
        local catalog = saved.catalog or {}
        local pick = saved.boot and catalog[saved.boot] and saved.boot or s.arcade
        local p = catalog[pick] or { entry = pick .. ".lua" }
        shell.setDir(ARCADE)
        -- A game at boot is a cabinet: attract mode (a silent demo until someone taps).
        if p.kind == "game" and fs.exists(ARCADE .. "/attract.lua") then
            if saved.monitor then return run("attract.lua", pick, "--monitor", saved.monitor) end
            return run("attract.lua", pick)
        end
        if saved.monitor and p.monitor ~= false then return run(p.entry, "--monitor", saved.monitor) end
        return run(p.entry)
    end
    shell.setDir(s.dir or "/")
    return run(s.run, table.unpack(s.args or {}))
end

---------------------------------------------------------------- state
-- The saved state, moved over from the older installer's /.install.json.
local function loadState()
    local state = readJSON(STATE)
    if state and state.profile and not state.role_key then
        local map = { genie = "factory", arcade = "arcade", disco = "disco", casino = "casino" }
        state = { role_key = map[state.profile], job = state.role, host = state.host, base = state.base, auto = true }
    end
    -- Computers from before there was a release branch followed main, and still do.
    if state and not state.channel then state.channel = "main" end
    return state
end
local function saveState(state) writeJSON(STATE, state) end

---------------------------------------------------------------- questions
-- A role's "ask" list: settings it needs, like Pine Tube's converter address.
-- Each is asked once (Enter skips); the admin menu can change it later (force).
local function askSetting(q, force)
    local now = settings.get(q.setting)
    if now ~= nil and not force then return end
    say("")
    say(q.question, colors.yellow)
    if q.hint then say(q.hint, colors.lightGray) end
    if q.example then say("Like: " .. q.example, colors.lightGray) end
    say(now and ("Now: " .. tostring(now) .. ". Enter keeps it.") or "Enter skips it for now.", colors.lightGray)
    write("> ")
    local answer = (read() or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if answer == "" then return end
    if q.check then
        -- An address: add http:// if missing, drop a trailing slash, then knock.
        if not answer:find("://", 1, true) then answer = "http://" .. answer end
        answer = answer:gsub("/+$", "")
        say("Checking " .. answer .. " ...", colors.lightGray)
        local body, err = fetch(answer .. q.check, 5)
        if body and body:find(q.expect or "", 1, true) then
            say("Found it.", colors.lime)
        else
            if err and err:find("didn't answer", 1, true) then err = "no answer in 5 seconds" end
            say("Couldn't reach it: " .. tostring(err or "wrong answer"), colors.orange)
            say("Saved anyway. Is the converter running?", colors.yellow)
            say("Does the server's http.rules allow it?", colors.yellow)
        end
    end
    settings.set(q.setting, answer)
    settings.save()
    say("Saved: " .. answer, colors.lime)
end

---------------------------------------------------------------- commands
local function external(role, extra)
    local e = role.external
    local from = opts.base or home(loadState())
    local list = { "run", from .. "/" .. e.run }
    for _, a in ipairs(extra or {}) do list[#list + 1] = a end
    if not e.dir then list[#list + 1] = "--base"; list[#list + 1] = from .. (e.base or "") end
    local old = shell.dir()
    if e.dir then fs.makeDir(e.dir); shell.setDir(e.dir) end
    local ok, result = pcall(shell.run, "wget", table.unpack(list))
    shell.setDir(old)
    if not ok or not result then error("The " .. e.run .. " installer stopped. Check that HTTP is on, then try again.", 0) end
    say(role.done or "Done.", colors.lime)
end

local function choices(index, more)
    local list = {}
    for key, r in pairs(index.roles) do
        local inMore = r.more == true
        -- On a pocket computer: roles made for pockets come first, turtle jobs are left out.
        if pocket and r.pocket then inMore = false end
        if pocket and r.needs == "turtle" then inMore = nil end
        if inMore == more then
            local order = pocket and r.pocket and 0 or r.order or 99
            list[#list + 1] = { key = key, title = r.title, line = r.line, color = r.color or "lightGray", order = order }
        end
    end
    table.sort(list, function(a, b) if a.order ~= b.order then return a.order < b.order end return a.title < b.title end)
    return list
end

-- Install (or reinstall) a role. saved: the previous state, for its answers.
local function installRole(index, src, roleKey, jobKey, saved)
    local role = index.roles[roleKey]
    if role.needs == "turtle" and not turtle then error(role.title .. " runs on turtles. Run this on a turtle.", 0) end
    if role.external then external(role, { table.unpack(words, 2) }); return end
    if role.jobs and not jobKey then
        local list = {}
        for _, j in ipairs(role.jobs) do list[#list + 1] = { key = j.key, title = j.title, line = j.line, color = j.color } end
        jobKey = menu(role.question or (role.title .. ": WHICH JOB?"), list)
        if not jobKey then say("Cancelled."); return end
    end
    local holder = holderFor(index, roleKey, jobKey)
    if not holder then error("Unknown " .. role.title .. " job: " .. tostring(jobKey), 0) end
    title("INSTALLING " .. role.title .. (role.jobs and (": " .. holder.title) or ""), named(role.color))
    say("Version " .. index.version .. (src.custom and (" from " .. src.base) or ""), colors.lightGray)
    -- Files this installer put here before stay tracked, so a new role removes the old one's.
    local state = { files = saved and saved.files or {}, auto = not saved or saved.auto ~= false,
        host = saved and saved.host, pin = saved and saved.pin }
    local _, y = term.getCursorPos()
    local function show(text) term.setCursorPos(1, y); term.clearLine(); term.write(text:sub(1, (term.getSize()))) end
    local n, err, extra = apply(index, holder, state, src, show, 4)
    print()
    if not n then
        say("INSTALL STOPPED", colors.red)
        say(err)
        if type(extra) == "table" then
            say("Nothing was changed.", colors.yellow)
            if extra[1] then
                say("")
                say("The biggest other things on this computer:")
                for i = 1, math.min(3, #extra) do say(("  %dK  %s"):format(math.ceil(extra[i][2] / 1024), extra[i][1])) end
                say("To delete one you don't need, type:", colors.yellow)
                say("  rm " .. extra[1][1])
            end
        elseif extra == "partway" then say("Only part of it was written. Install it again.", colors.yellow)
        else say("Nothing was changed. Try again in a minute.", colors.yellow) end
        error("", 0)
    end
    if fs.exists(PREV) then fs.delete(PREV) end -- a backup of another role's files is no use
    for _, p in ipairs(role.remove or {}) do if fs.exists(p) then fs.delete(p) end end
    if role.label and not os.getComputerLabel() then
        os.setComputerLabel((turtle and "Turtle " or "Computer ") .. os.getComputerID())
    end
    if holder.arcade then arcadeState(index, holder, src) end
    local cabinet = holder.pickGame and pickCabinetGame()
    local note
    if holder.house then
        local was = readJSON("/house-config.json")
        if was and was.role ~= holder.house then
            -- A new casino job: join the house again in the new role, same bank.
            if fs.exists("/house-config.json.old") then fs.delete("/house-config.json.old") end
            fs.move("/house-config.json", "/house-config.json.old")
            say("This computer was a house " .. tostring(was.role) .. ". Old settings: /house-config.json.old", colors.lightGray)
            saved = saved or {}
            saved.host = saved.host or was.host
        end
        local joined, host = houseSetup(holder.house, saved)
        state.host = host or state.host
        -- No pairing step: the computer finds the house bank and joins it by itself.
    end
    for _, q in ipairs(role.ask or {}) do askSetting(q) end
    if role.offerPin and not state.pin and not (saved and saved.role_key == roleKey) then
        say("")
        local pin = askNewPin("ADMIN PIN? Keeps players out of the admin menu. Press Enter for none.")
        if pin then state.pin = pin; say("PIN set.", colors.lime) end
    end
    state.role_key, state.job = roleKey, role.jobs and jobKey or nil
    state.title = role.title .. (role.jobs and (": " .. holder.title) or "")
    state.start, state.aliases, state.hold = holder.start, role.aliases, role.holdUpdatesWhile
    state.ask = role.ask
    state.base = src.custom and src.base or nil
    state.channel = channelOf(saved)
    saveState(state)
    writeStartup()
    aliases(state)
    title("DONE: " .. state.title, colors.lime)
    say(cabinet or holder.done or role.done or "Installed.")
    if note then say(note, colors.yellow) end
    say("")
    say("It checks for updates each time it starts.", colors.yellow)
    say("To change it later, type: install", colors.yellow)
    if opts.noRun then return end
    say("Starting in 3 seconds...", colors.lightGray)
    sleep(3)
    clear()
    start(state)
end

-- Bring an installed computer up to date. quick = the check at boot.
-- Returns a one-line report.
local function update(state, quick)
    -- First a 12-byte check, so an up-to-date computer starts at once.
    if not (opts.base or state.base) then
        local v = fetch(home(state) .. "/install/version.txt?t=" .. stamp(), quick and 5 or 20)
        v = v and v:match("^%s*(%x+)%s*$")
        if not v then return "Offline. Starting anyway." end
        if v == state.version then return "Up to date (version " .. v .. ")." end
        if v == state.skip then return "Staying on version " .. tostring(state.version) .. " (" .. v .. " was taken back)." end
    end
    local src = source(state, quick)
    local index, err = getIndex(src, quick and 5 or 20)
    if not index and src.sha then
        src = { base = home(state), bust = true, home = home(state) }
        index, err = getIndex(src, quick and 5 or 20)
    end
    if not index then return "Offline (" .. tostring(err) .. "). Starting anyway." end
    if index.version == state.version then return "Up to date (version " .. index.version .. ")." end
    if index.version == state.skip then
        return "Staying on version " .. tostring(state.version) .. " (" .. index.version .. " was taken back)."
    end
    local holder = holderFor(index, state.role_key, state.job)
    if not holder then return "Update skipped: this role is no longer offered." end
    local _, y = term.getCursorPos()
    local function show(text) term.setCursorPos(1, y); term.clearLine(); term.write(text:sub(1, (term.getSize()))) end
    local n, why = apply(index, holder, state, src, show, quick and 2 or 4, true)
    term.setCursorPos(1, y); term.clearLine()
    if not n then return "Update skipped: " .. why end
    state.start, state.aliases = holder.start, index.roles[state.role_key].aliases
    state.ask = index.roles[state.role_key].ask
    state.skip, state.crashes = nil, nil
    if holder.arcade then arcadeState(index, holder, src) end
    saveState(state)
    return ("Updated %d file%s to version %s."):format(n, n == 1 and "" or "s", index.version)
end

local function held(state)
    for _, p in ipairs(state.hold or {}) do if fs.exists(p) then return true end end
    return false
end

---------------------------------------------------------------- picking a role
local function readIndex(saved)
    title("CC-BINARIES INSTALLER", colors.yellow)
    say("Reading the list of programs...")
    local src = source(saved, false)
    local index, err = getIndex(src, 20)
    if not index and src.sha then
        src = { base = home(saved), bust = true, home = home(saved) }
        index, err = getIndex(src, 20)
    end
    if not index then error("Could not read the list of programs: " .. tostring(err), 0) end
    return index, src
end

local function chooseRole(index)
    local list = choices(index, false)
    list[#list + 1] = { key = "more", title = "MORE", line = "Single programs and older tools", color = "lightGray" }
    local key = menu("WHAT IS THIS COMPUTER FOR?", list)
    if key == "more" then key = menu("MORE PROGRAMS", choices(index, true)) end
    return key
end

-- Pick (or use the named) role and install it. Returns false if cancelled.
local function pickAndInstall(saved, roleKey, jobKey)
    local index, src = readIndex(saved)
    roleKey = roleKey and (OLD_IDS[roleKey] or roleKey) or chooseRole(index)
    if not roleKey then say("Cancelled."); return false end
    if not index.roles[roleKey] then error("Unknown choice: " .. roleKey .. ". Type: install list", 0) end
    installRole(index, src, roleKey, jobKey, saved)
    return true
end

---------------------------------------------------------------- admin menu
local function info(state)
    title("ABOUT THIS COMPUTER", colors.lightBlue)
    say("Is a:       " .. (state.title or state.role_key))
    say("Version:    " .. tostring(state.version or "older installer"))
    say("From:       " .. (state.base or "GitHub, " .. channelOf(state)))
    say("Updates:    " .. (state.auto == false and "OFF" or "ON, at every start"))
    say("Go back to: " .. (canGoBack() and tostring((readJSON(PREV .. "/state.json") or {}).version) or "nothing saved"))
    say("Admin PIN:  " .. (state.pin and "set" or "none"))
    say("Computer:   " .. os.getComputerID() .. (os.getComputerLabel() and (", " .. os.getComputerLabel()) or ""))
    say(("Disk free:  %dK"):format(math.floor(fs.getFreeSpace("/") / 1024)))
    anyKey()
end

-- Every file this installer put here, its startup.lua and its state. Settings stay.
local function removeAll(state)
    local sure = menu("REMOVE EVERYTHING?", {
        { key = "no", title = "NO, KEEP IT", line = "Go back to the admin menu", color = "lime" },
        { key = "yes", title = "YES, REMOVE IT", line = "Delete " .. (state.title or "it") .. " and the installer", color = "red" },
    })
    if sure ~= "yes" then return false end
    for dest in pairs(state.files or {}) do if fs.exists(dest) then fs.delete(dest) end end
    for _, d in ipairs({ ARCADE .. "/.get.json", PREV, STATE, HOME }) do if fs.exists(d) then fs.delete(d) end end
    local startup = readText("/startup.lua")
    if startup and startup:sub(1, #STARTUP_MARK) == STARTUP_MARK then fs.delete("/startup.lua") end
    for _, d in ipairs({ "/cc", ARCADE, "/factory-manager", "/wallpapers", "/turtleos", "/pinetube" }) do
        if fs.isDir(d) and #walk(d, {}) == 0 then fs.delete(d) end
    end
    title("REMOVED", colors.lime)
    say("Settings files (like /house-config.json) are kept.")
    say("To install again:", colors.yellow)
    say("wget run " .. home(state) .. "/install.lua")
    return true
end

-- Returns "start" (go on and start the program), "done" (a new install already
-- started it, or it was removed) or "quit".
local function admin(state, fromBoot)
    if not pinOK(state) then say("No admin menu without the PIN.", colors.red); return fromBoot and "start" or "quit" end
    while true do
        local list = {
            { key = "update", title = "UPDATE NOW", line = "Get the newest version", color = "lightBlue" },
            { key = "role", title = "CHANGE WHAT IT IS", line = "Now: " .. (state.title or state.role_key), color = "yellow" },
        }
        if state.role_key == "casino" then
            list[#list + 1] = { key = "job", title = "CHANGE CASINO JOB", line = "Cabinet, race wall, kiosk, cashier, bank", color = "lime" }
        end
        for n, q in ipairs(state.ask or {}) do
            local now = settings.get(q.setting)
            list[#list + 1] = { key = "ask" .. n, title = "SET " .. (q.title or q.setting),
                line = "Now: " .. (now ~= nil and tostring(now) or "not set"), color = "cyan" }
        end
        -- One button, three settings: on (releases), off, every change (main).
        local early = not state.base and channelOf(state) == "main"
        list[#list + 1] = { key = "auto",
            title = state.auto == false and "UPDATES ARE OFF" or early and "UPDATES: EVERY CHANGE" or "UPDATES ARE ON",
            line = state.auto == false and "Never checks. Tap to change" or early and "Newest first, may have bugs. Tap to change"
                or "Finished versions, at every start. Tap to change", color = "white" }
        if canGoBack() then
            list[#list + 1] = { key = "back", title = "GO BACK TO LAST VERSION",
                line = "Version " .. tostring((readJSON(PREV .. "/state.json") or {}).version), color = "orange" }
        end
        list[#list + 1] = { key = "pin", title = state.pin and "CHANGE ADMIN PIN" or "SET ADMIN PIN",
            line = "Keeps players out of this menu", color = "lightGray" }
        list[#list + 1] = { key = "info", title = "INFO", line = "Version, disk space, computer ID", color = "lightGray" }
        list[#list + 1] = { key = "remove", title = "REMOVE EVERYTHING", line = "Asks first", color = "red" }
        local pick = menu("ADMIN: " .. (state.title or state.role_key), list,
            fromBoot and "Tap a choice or type its number. Q starts it." or "Tap a choice or type its number. Q quits.")
        if not pick then return fromBoot and "start" or "quit" end
        if pick == "update" then
            title("UPDATING " .. (state.title or state.role_key:upper()), colors.lightBlue)
            local ok, report = pcall(update, state, false)
            say(ok and report or ("Update skipped: " .. tostring(report)))
            anyKey()
        elseif pick == "role" or pick == "job" then
            local ok, err = pcall(pickAndInstall, state, pick == "job" and "casino" or nil)
            if ok and err ~= false then return "done" end
            if not ok and err ~= "" then say(tostring(err), colors.red) end
            anyKey()
            state = loadState() or state
        elseif pick:match("^ask%d+$") then
            local q = state.ask[tonumber(pick:sub(4))]
            title(q.title or q.setting, colors.cyan)
            askSetting(q, true)
            anyKey()
        elseif pick == "auto" then
            if state.auto ~= false and not state.base and channelOf(state) == "main" then
                state.channel, state.skip = "release", nil
            elseif state.auto ~= false then state.auto = false
            else
                state.auto = true
                if not state.base then state.channel, state.skip = "main", nil end
            end
            opts.early = nil
            saveState(state)
        elseif pick == "back" then
            title("GOING BACK", colors.orange)
            local v, err = rollback(state)
            saveState(state)
            say(v and ("Back on version " .. v .. ". Updates skip the version that was taken back.") or err)
            anyKey()
        elseif pick == "pin" then
            clear()
            local pin = askNewPin("NEW ADMIN PIN? Press Enter for no PIN.")
            if pin ~= false then
                state.pin = pin or nil
                saveState(state)
                say(pin and "PIN set." or "No PIN now.", colors.lime)
                sleep(1)
            end
        elseif pick == "info" then info(state)
        elseif pick == "remove" then
            if removeAll(state) then return "done" end
        end
    end
end

---------------------------------------------------------------- main
if command == "boot" then
    local state = loadState()
    if not state or not state.role_key then
        say("Nothing installed yet. Type: install", colors.yellow)
        return
    end
    aliases(state)
    title("STARTING " .. (state.title or state.role_key:upper()), colors.lightBlue)
    if state.auto == false then say("Updates are off. Type install to turn them on.", colors.lightGray)
    elseif held(state) then say("A job is running, so no update now.", colors.lightGray)
    else
        say("Checking for updates...")
        local ok, report = pcall(update, state, true)
        say(ok and report or ("Update skipped: " .. tostring(report)), colors.lightGray)
    end
    -- Two seconds to open the admin menu.
    local _, h = term.getSize()
    band(h, "Press A for the admin menu", colors.white)
    local timer, wants = os.startTimer(2), false
    while true do
        local e, a = os.pullEvent()
        if e == "timer" and a == timer then break end
        if e == "char" and a:lower() == "a" then wants = true; break end
    end
    if wants then
        os.cancelTimer(timer)
        if admin(state, true) == "done" then return end
        state = loadState()
        if not state then return end
    end
    clear()
    while true do
        local began = os.clock()
        local ok, err = start(state)
        if ok then
            if state.crashes then state.crashes = nil; saveState(state) end
            return
        end
        -- Ctrl+T, or an error long after starting, is not the update's fault.
        if err == "Terminated" or os.clock() - began > 60 then return end
        state.crashes = (state.crashes or 0) + 1
        saveState(state)
        if state.crashes < 2 or not canGoBack() then return end
        title("GOING BACK TO THE LAST VERSION", colors.orange)
        say("The new version stopped with an error twice:")
        say(tostring(err), colors.lightGray)
        local v = rollback(state)
        saveState(state)
        say("Back on version " .. tostring(v) .. ". Starting it again.", colors.yellow)
        sleep(3)
        clear()
    end
end

if command == "help" or command == "list" or command == "--help" then
    say("cc-binaries installer", colors.yellow)
    say("  install            admin menu (or pick what to install)")
    say("  install factory    factory dashboard and storage genie")
    say("  install turtle     TurtleOS jobs (on a turtle)")
    say("  install arcade     Every game, free play")
    say("  install casino     games that cost credits and pay iron")
    say("  install disco      3D wallpapers on every monitor")
    say("  install theater    YouTube as a 3D cinema (Pine Tube)")
    say("  install pocket     to-do list for a pocket computer")
    say("  install update     update now")
    say("More: vault, wallpaper, game, cc-factory, screensaver", colors.lightGray)
    say("Use --early for every new change right away.", colors.lightGray)
    say("Use --base URL for a fork or branch.", colors.lightGray)
    return
end

if not http then error("HTTP is off. Turn it on in the server's ComputerCraft settings.", 0) end

local saved = loadState()

if command == "update" then
    if not saved or not saved.role_key then error("Nothing to update yet. Type install and pick what this computer is for.", 0) end
    if not saved.version then
        -- Installed by the older installer: reinstall the same role and job, no questions.
        local index, src = readIndex(saved)
        installRole(index, src, saved.role_key, saved.job, saved)
        return
    end
    title("UPDATING " .. (saved.title or saved.role_key:upper()), colors.lightBlue)
    say(update(saved, false))
    say("Restart to use it: hold Ctrl+R.", colors.yellow)
    return
end

-- Old one-liner: `install arcade <program ...>` installs those cabinet games with get.lua.
if command == "arcade" and #words > 1 then
    external({ external = { run = "cc-arcade/get.lua" }, done = "Done." }, { table.unpack(words, 2) })
    return
end

local installed = saved and saved.role_key and saved.version
if installed and (not command or command == "admin") then
    admin(saved, false)
    return
end
if installed and not pinOK(saved) then error("Wrong PIN. Nothing was changed.", 0) end
-- Reinstalling the same role keeps its job unless one is named.
if command == "admin" then command = nil end
pickAndInstall(saved, command, words[2])
