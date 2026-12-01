-- cc-binaries installer. Pick what this computer is for:
--
--   wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/install.lua
--
-- or name it straight away:   ... install.lua factory | turtle | arcade | casino | disco
--
-- After that the computer checks for updates every time it starts (at most a
-- few seconds; it starts anyway when GitHub can't be reached), and `install`
-- shows the menu again. Other commands:
--   install update        update now
--   install list          what can be installed
--   install <role> [job]  for example: install casino cashier
--   install arcade <program ...> [options]   one cabinet game (cc-arcade/get.lua)
--   --base URL            install from a fork or branch (and keep updating from it)
--   --no-run              don't start the program after installing
--
-- What each role installs is in install/roles/*.json, and install/index.json
-- lists every file with its size and checksum (built by install/build.py). The
-- installer downloads everything first, checks every file, and only then writes
-- anything, so a failed or half-cached download changes nothing.
local MARKER = "-- cc-binaries installer."
local STARTUP_MARK = "-- Written by the cc-binaries installer."
local REPO = "Arcadesys/cc-binaries"
local RAW = "https://raw.githubusercontent.com/" .. REPO
local MAIN = RAW .. "/main"
local STATE = "/.install.json"
local HOME = "/cc/install.lua"
local ARCADE = "/arcade"
-- Old names still work.
local OLD_IDS = { genie = "factory", fm = "factory", turtleos = "turtle", wallpapers = "wallpaper" }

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
        elseif a == "--no-run" then opts.noRun = true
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
    term.write((" " .. text .. (" "):rep(w)):sub(1, w))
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
            term.write((footer or "Tap a choice or type its number. Q quits."):sub(1, w)); plain()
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

local function ask(question)
    fg(colors.yellow); print(question); plain()
    write("> ")
    return read()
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
-- newest commit on main, pinned so every file is the same version; when GitHub's
-- API won't say (it allows 60 asks an hour per server), main with a cache-buster.
local function source(state, quick)
    local custom = opts.base or (state and state.base)
    if custom then return { base = custom, custom = true } end
    local sha = fetch("https://api.github.com/repos/" .. REPO .. "/commits/main", quick and 4 or 8,
        { Accept = "application/vnd.github.sha" })
    sha = sha and sha:match("^%s*(%x+)%s*$")
    if sha and #sha == 40 then return { base = RAW .. "/" .. sha, sha = sha } end
    return { base = MAIN, bust = true }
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

-- Download what changed, check it all, then write it. Returns the number of
-- files written, or nil and why. Nothing on disk changes unless it all worked.
-- show(text) reports progress; tries = attempts per file.
local function apply(index, holder, state, src, show, tries)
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
    local need = 0
    for _, g in ipairs(got) do need = need + #g[2] - (fs.exists(g[1]) and fs.getSize(g[1]) or 0) end
    for _, dest in ipairs(stale) do if fs.exists(dest) and not fs.isDir(dest) then need = need - fs.getSize(dest) end end
    local free = fs.getFreeSpace("/")
    if need > free then
        return nil, ("Not enough disk space: needs %dK more, %dK free."):format(math.ceil(need / 1024), math.floor(free / 1024))
    end
    for _, dest in ipairs(stale) do if fs.exists(dest) and not fs.isDir(dest) then fs.delete(dest) end end
    for _, g in ipairs(got) do
        fs.makeDir(fs.getDir(g[1]))
        local h = fs.open(g[1], "wb")
        if not h then return nil, "Cannot write " .. g[1] end
        h.write(g[2]); h.close()
    end
    local record = {}
    for dest, f in pairs(files) do record[dest] = { size = f.size, sum = f.sum } end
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
    writeJSON(ARCADE .. "/.get.json", {
        base = src.custom and src.base or MAIN, programs = programs, boot = boot,
        startup = boot ~= nil, monitor = old.monitor, catalog = catalog,
    })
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
        say("Attach one, then type:  cd /arcade  house setup " .. role .. " <modem> <host-id>")
        return false
    end
    local host
    if role ~= "host" then
        host = saved and saved.host
        for _ = 1, 3 do
            if host then break end
            host = tonumber(ask("HOUSE BANK COMPUTER ID? (type id on the bank computer to see it)"))
        end
        if not host then
            say("No house bank ID given. Later, type:  cd /arcade  house setup " .. role .. " " .. modem .. " <host-id>", colors.yellow)
            return false
        end
    end
    local old = shell.dir(); shell.setDir(ARCADE)
    local ok, err = pcall(shell.run, "house", "setup", role, modem, host and tostring(host) or nil)
    shell.setDir(old)
    if not ok then say(tostring(err), colors.red) return false end
    return true, host
end

---------------------------------------------------------------- start
local function start(state)
    local s = state.start
    if not s then return end
    if s.arcade then
        local saved = readJSON(ARCADE .. "/.get.json") or {}
        local catalog = saved.catalog or {}
        local pick = saved.boot and catalog[saved.boot] and saved.boot or s.arcade
        local p = catalog[pick] or { entry = pick .. ".lua" }
        shell.setDir(ARCADE)
        if saved.monitor and p.monitor ~= false then shell.run(p.entry, "--monitor", saved.monitor)
        else shell.run(p.entry) end
        return
    end
    shell.setDir(s.dir or "/")
    shell.run(s.run, table.unpack(s.args or {}))
end

---------------------------------------------------------------- state
-- The saved state, moved over from the older installer's /.install.json.
local function loadState()
    local state = readJSON(STATE)
    if state and state.profile and not state.role_key then
        local map = { genie = "factory", arcade = "arcade", disco = "disco", casino = "casino" }
        state = { role_key = map[state.profile], job = state.role, host = state.host, base = state.base, auto = true }
    end
    return state
end
local function saveState(state) writeJSON(STATE, state) end

---------------------------------------------------------------- commands
local function external(role, extra)
    local e = role.external
    local list = { "run", (opts.base or MAIN) .. "/" .. e.run }
    for _, a in ipairs(extra or {}) do list[#list + 1] = a end
    if not e.dir then list[#list + 1] = "--base"; list[#list + 1] = (opts.base or MAIN) .. (e.base or "") end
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
        if (r.more == true) == more then
            list[#list + 1] = { key = key, title = r.title, line = r.line, color = r.color or "lightGray", order = r.order or 99 }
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
    local state = { files = saved and saved.files or {}, auto = not saved or saved.auto ~= false, host = saved and saved.host }
    local _, y = term.getCursorPos()
    local function show(text) term.setCursorPos(1, y); term.clearLine(); term.write(text:sub(1, (term.getSize()))) end
    local n, err = apply(index, holder, state, src, show, 4)
    print()
    if not n then
        say("INSTALL STOPPED", colors.red)
        say(err)
        say("Nothing was changed. Try again in a minute.", colors.yellow)
        error("", 0)
    end
    for _, p in ipairs(role.remove or {}) do if fs.exists(p) then fs.delete(p) end end
    if role.label and not os.getComputerLabel() then
        os.setComputerLabel((turtle and "Turtle " or "Computer ") .. os.getComputerID())
    end
    if holder.arcade then arcadeState(index, holder, src) end
    if holder.house then
        local _, host = houseSetup(holder.house, saved)
        state.host = host or state.host
    end
    state.role_key, state.job = roleKey, role.jobs and jobKey or nil
    state.title = role.title .. (role.jobs and (": " .. holder.title) or "")
    state.start, state.aliases, state.hold = holder.start, role.aliases, role.holdUpdatesWhile
    state.base = src.custom and src.base or nil
    saveState(state)
    writeStartup()
    aliases(state)
    title("DONE: " .. state.title, colors.lime)
    say(holder.done or role.done or "Installed.")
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
        local v = fetch(MAIN .. "/install/version.txt?t=" .. stamp(), quick and 5 or 20)
        v = v and v:match("^%s*(%x+)%s*$")
        if not v then return "Offline. Starting anyway." end
        if v == state.version then return "Up to date (version " .. v .. ")." end
    end
    local src = source(state, quick)
    local index, err = getIndex(src, quick and 5 or 20)
    if not index and src.sha then
        src = { base = MAIN, bust = true }
        index, err = getIndex(src, quick and 5 or 20)
    end
    if not index then return "Offline (" .. tostring(err) .. "). Starting anyway." end
    if index.version == state.version then return "Up to date (version " .. index.version .. ")." end
    local holder = holderFor(index, state.role_key, state.job)
    if not holder then return "Update skipped: this role is no longer offered." end
    local _, y = term.getCursorPos()
    local function show(text) term.setCursorPos(1, y); term.clearLine(); term.write(text:sub(1, (term.getSize()))) end
    local n, why = apply(index, holder, state, src, show, quick and 2 or 4)
    term.setCursorPos(1, y); term.clearLine()
    if not n then return "Update skipped: " .. why end
    state.start, state.aliases = holder.start, index.roles[state.role_key].aliases
    if holder.arcade then arcadeState(index, holder, src) end
    saveState(state)
    return ("Updated %d file%s to version %s."):format(n, n == 1 and "" or "s", index.version)
end

local function held(state)
    for _, p in ipairs(state.hold or {}) do if fs.exists(p) then return true end end
    return false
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
    sleep(1)
    clear()
    start(state)
    return
end

if command == "help" or command == "list" or command == "--help" then
    say("cc-binaries installer", colors.yellow)
    say("  install            pick what this computer is for")
    say("  install factory    factory dashboard and storage genie")
    say("  install turtle     TurtleOS jobs (on a turtle)")
    say("  install arcade     Pine games, free play")
    say("  install casino     games that cost credits and pay iron")
    say("  install disco      3D wallpapers on every monitor")
    say("  install update     update now")
    say("More: vault, wallpaper, game, cc-factory, screensaver", colors.lightGray)
    say("Use --base URL for a fork or branch.", colors.lightGray)
    return
end

if not http then error("HTTP is off. Turn it on in the server's ComputerCraft settings.", 0) end

local saved = loadState()

if command == "update" then
    if not saved or not saved.role_key then error("Nothing to update yet. Type install and pick what this computer is for.", 0) end
    if not saved.version then
        -- Installed by the older installer: reinstall the same role and job, no questions.
        local src = source(saved, false)
        local index, err = getIndex(src, 20)
        if not index then error("Could not read the file list: " .. tostring(err), 0) end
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

title("CC-BINARIES INSTALLER", colors.yellow)
say("Reading the list of programs...")
local src = source(saved, false)
local index, err = getIndex(src, 20)
if not index and src.sha then
    src = { base = MAIN, bust = true }
    index, err = getIndex(src, 20)
end
if not index then error("Could not read the list of programs: " .. tostring(err), 0) end

local roleKey = command and (OLD_IDS[command] or command)
if not roleKey then
    local list = choices(index, false)
    list[#list + 1] = { key = "more", title = "MORE", line = "Single programs and older tools", color = "lightGray" }
    roleKey = menu("WHAT IS THIS COMPUTER FOR?", list)
    if roleKey == "more" then roleKey = menu("MORE PROGRAMS", choices(index, true)) end
    if not roleKey then say("Cancelled."); return end
end
if not index.roles[roleKey] then error("Unknown choice: " .. roleKey .. ". Type: install list", 0) end
-- Reinstalling the same role keeps its job unless one is named.
installRole(index, src, roleKey, words[2], saved)
