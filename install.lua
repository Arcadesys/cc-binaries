-- cc-binaries installer. Pick what this computer is for:
--
--   wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/install.lua
--
-- or name it straight away:
--
--   ... install.lua arcade     Pine Arcade games (free play anywhere)
--   ... install.lua disco      Pine Wallpapers on every colour monitor
--   ... install.lua genie      Storage genie: the RS dashboard that hands out items
--   ... install.lua casino     Casino: every game costs credits and pays out iron
--
-- Afterwards `install update` brings this computer up to date the same way.
-- Older ids still work: fm, turtleos, factory, screensaver, wallpapers, and
-- `arcade <program ...> [options]` for one cabinet game (passed to cc-arcade/get.lua).
--
-- Every download comes from one exact version of the repository (the newest
-- commit on main when the install starts), so a half-updated GitHub cache can't
-- mix old and new files. Use --base URL to install from a fork or branch instead.
local MARKER = "-- cc-binaries installer."
local REPO = "Arcadesys/cc-binaries"
local DEFAULT_BASE = "https://raw.githubusercontent.com/" .. REPO .. "/main"
local STATE = "/.install.json"

local args = { ... }
local base, choice, forwarded, custom = DEFAULT_BASE, nil, {}, false
local i = 1
while i <= #args do
    local arg = args[i]
    if arg == "--base" then
        i = i + 1
        if not args[i] or args[i]:sub(1, 2) == "--" then error("--base needs a URL", 0) end
        base, custom = args[i], true
    elseif not choice then
        choice = arg:lower()
    else
        forwarded[#forwarded + 1] = arg
    end
    i = i + 1
end
base = base:gsub("/+$", "")

---------------------------------------------------------------- screen
-- Big, plain and high contrast: black text on bright blocks, one number per
-- choice, and every choice spelled out in words (colour is never the only cue).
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
end

-- choices: { {key=, title=, line=, color=}, ... }. Returns the chosen key, or nil.
local function menu(title, choices, footer)
    while true do
        clear()
        local w, h = term.getSize()
        band(1, title, colors.black, colors.yellow)
        local room = h - 3
        local each = math.max(1, math.min(3, math.floor(room / #choices)))
        local spots = {}
        local y = 3
        for n, c in ipairs(choices) do
            local top = y
            local back = c.color or colors.white
            band(y, n .. "  " .. c.title, back)
            if each >= 2 then band(y + 1, "   " .. (c.line or ""), back) end
            if each >= 3 then band(y + 2, "", colors.black, colors.white) end
            spots[#spots + 1] = { top, top + math.min(each, 2) - 1, c.key }
            y = y + each
        end
        if y <= h then term.setCursorPos(1, h); plain(); fg(colors.lightGray); term.write((footer or "Tap a choice or type its number. Q quits."):sub(1, w)) end
        while true do
            local e, a, x, yy = os.pullEvent()
            if e == "mouse_click" then
                for _, s in ipairs(spots) do if yy >= s[1] and yy <= s[2] then clear(); return s[3] end end
            elseif e == "char" then
                if a:lower() == "q" then clear(); return nil end
                local n = tonumber(a)
                if n and choices[n] then clear(); return choices[n].key end
            elseif e == "key" and (a == keys.backspace) then clear(); return nil
            elseif e == "term_resize" then break end
        end
    end
end

local function ask(question)
    plain(); fg(colors.yellow); print(question); plain()
    write("> ")
    return read()
end

---------------------------------------------------------------- downloads
local function get(url, headers)
    local ok, h, err = pcall(http.get, url, headers)
    if not ok or not h then return nil, tostring(err or h or "request failed") end
    local body = h.readAll(); h.close()
    return body
end

-- The newest commit on main, so every file comes from the same version.
local function pin()
    if custom then return base end
    for _ = 1, 2 do
        local sha = get("https://api.github.com/repos/" .. REPO .. "/commits/main", { ["Accept"] = "application/vnd.github.sha" })
        sha = sha and sha:match("^%s*(%x+)%s*$")
        if sha and #sha == 40 then
            say("Version " .. sha:sub(1, 7), colors.lightGray)
            return "https://raw.githubusercontent.com/" .. REPO .. "/" .. sha
        end
        sleep(1)
    end
    say("Could not ask GitHub for the newest version. Using main.", colors.lightGray)
    return base
end

-- Run a project installer from the repository with arguments.
local function run(path, list)
    local command = { "run", base .. "/" .. path }
    for _, a in ipairs(list or {}) do command[#command + 1] = a end
    local ok, result = pcall(shell.run, "wget", table.unpack(command))
    if not ok or not result then error("The " .. path .. " installer stopped. Check that HTTP is on, then try again.", 0) end
end

local function readJSON(path)
    if not fs.exists(path) then return nil end
    local f = fs.open(path, "r"); local ok, v = pcall(textutils.unserializeJSON, f.readAll()); f.close()
    return ok and type(v) == "table" and v or nil
end
local function writeJSON(path, v) local f = fs.open(path, "w"); f.write(textutils.serializeJSON(v)); f.close() end

-- Keep a copy of this installer at /install.lua so `install update` works.
local function keepInstaller()
    if fs.exists("/install.lua") then
        local f = fs.open("/install.lua", "r"); local head = f.readLine() or ""; f.close()
        if head:sub(1, #MARKER) ~= MARKER then return end
    end
    local body = get(base .. "/install.lua")
    if body and body:sub(1, #MARKER) == MARKER then
        local f = fs.open("/install.lua", "w"); f.write(body); f.close()
    end
end

local function writeStartup(lines)
    if fs.exists("/startup.lua") then
        local f = fs.open("/startup.lua", "r"); local old = f.readAll(); f.close()
        if not old:find("Written by the cc-binaries installer", 1, true) then
            fs.delete("/startup.lua.bak"); fs.copy("/startup.lua", "/startup.lua.bak")
            say("Your old startup.lua is saved as startup.lua.bak", colors.lightGray)
        end
    end
    local f = fs.open("/startup.lua", "w")
    f.write("-- Written by the cc-binaries installer. Change it with: install\n" .. lines)
    f.close()
end

---------------------------------------------------------------- profiles
-- Every game, free play. Off the house network Slots, Jack and Box use a free-play meter
-- that refills itself, and the race runs practice races: no cards, credits or iron.
local ARCADE_GAMES = { "pinearcade", "pineball", "pinelinks", "pinelanes", "pinedungeon", "pineface", "wordle",
    "pineslots", "pinejack", "pinebox", "race" }

-- A wired modem on this computer, for the house network.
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
        return true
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
    local old = shell.dir(); shell.setDir("/arcade")
    local ok, err = pcall(shell.run, "house", "setup", role, modem, host and tostring(host) or nil)
    shell.setDir(old)
    if not ok then say(tostring(err), colors.red) return false end
    return true, host
end

local CASINO_ROLES = {
    { key = "cabinet", title = "GAME CABINET", line = "Slots, Jack, Box, race and arcade games", color = colors.yellow },
    { key = "wall", title = "RACE WALL", line = "The big race screen (8 x 6 monitors)", color = colors.orange },
    { key = "kiosk", title = "BETTING KIOSK", line = "Touch screen under the race wall", color = colors.lime },
    { key = "cashier", title = "CASHIER", line = "Iron in, credits on a card, iron out", color = colors.lightBlue },
    { key = "host", title = "HOUSE BANK", line = "The one computer that keeps the money", color = colors.white },
}

local PROFILES
PROFILES = {
    arcade = { title = "ARCADE", line = "Every game, free play. Tiny screens OK", color = colors.yellow,
        install = function()
            run("cc-arcade/get.lua", (function()
                local l = {}
                for _, g in ipairs(ARCADE_GAMES) do l[#l + 1] = g end
                l[#l + 1] = "--startup"; l[#l + 1] = "--base"; l[#l + 1] = base
                return l
            end)())
            return { done = "Reboots into the Pine Arcade menu. Every game is free: no card, no credits, no iron." }
        end },
    disco = { title = "DISCO", line = "3D wallpapers on every colour monitor", color = colors.magenta,
        install = function()
            return { done = "Every colour monitor dances. Tap one for the next scene.", run = function()
                run("wallpapers/install.lua", { "disco", "--base", base })
            end }
        end },
    genie = { title = "STORAGE GENIE", line = "RS dashboard; ask it for any item", color = colors.lightBlue,
        install = function()
            return { done = "FIND, then GET: the genie hands items into a chest.", run = function()
                run("factory-manager/install.lua", { "--yes", "--base", base })
            end }
        end },
    casino = { title = "CASINO", line = "Every game costs credits, pays out iron", color = colors.lime,
        install = function(saved)
            local role = saved and saved.role
            if not role then
                role = menu("CASINO: WHAT IS THIS COMPUTER?", CASINO_ROLES)
                if not role then return nil end
            end
            local result = { role = role }
            if role == "cabinet" then
                run("cc-arcade/get.lua", { "all", "--startup", "--base", base })
                local ok, host = houseSetup("station", saved)
                result.host = host
                result.done = ok and "Each game costs credits from the house card. Good games pay iron."
                    or "Games play free until it joins the house."
            elseif role == "wall" or role == "kiosk" then
                run("cc-arcade/get.lua", { "race", "--base", base })
                local ok, host = houseSetup(role == "wall" and "display" or "station", saved)
                result.host = host
                writeStartup(('shell.setDir("/arcade")\nshell.run("race", %q)\n'):format(role == "wall" and "display" or "station"))
                result.done = role == "wall" and "Reboots into the race wall." or "Reboots into the betting kiosk."
            else
                run("cc-arcade/get.lua", { "house", "--base", base })
                local ok, host = houseSetup(role, saved)
                result.host = host
                writeStartup(('shell.setDir("/arcade")\nshell.run("house", %q)\n'):format(role))
                result.done = role == "host" and "Reboots into the house bank. Press P on it to open the casino."
                    or "Reboots into the cashier."
            end
            return result
        end },
}
local ORDER = { "arcade", "disco", "genie", "casino" }

-- The older single-project installers, under MORE.
local MORE = {
    { key = "fm", title = "Factory Manager", line = "Same as the genie", path = "factory-manager/install.lua" },
    { key = "game", title = "One arcade game", line = "Pick a single game for a cabinet", path = "cc-arcade/get.lua" },
    { key = "wallpapers", title = "Pine Wallpapers", line = "One monitor, one scene at a time", path = "wallpapers/install.lua" },
    { key = "turtleos", title = "TurtleOS", line = "Turtle jobs (reboots the turtle)", path = "cc-turtleos/install.lua" },
    { key = "factory", title = "cc-factory", line = "Turtle automation in /cc-factory", path = "cc-factory/dist/factory.lua", directory = "/cc-factory" },
    { key = "screensaver", title = "Screensaver", line = "Idle screens", path = "cc-screensaver/install.lua", subbase = "/cc-screensaver" },
}

local function runMore(project, extra)
    local list = {}
    for _, a in ipairs(extra or {}) do list[#list + 1] = a end
    if project.directory then
        if #list > 0 then error("cc-factory does not accept installer options.", 0) end
        if fs.exists(project.directory) and #fs.list(project.directory) > 0 then
            say(project.directory .. " already has files. Overwrite its modules? [y/N]", colors.yellow)
            local answer = read()
            if not answer or answer:lower() ~= "y" then say("Cancelled."); return end
        end
        fs.makeDir(project.directory)
        local old = shell.dir(); shell.setDir(project.directory)
        local ok, err = pcall(run, project.path, {})
        shell.setDir(old)
        if not ok then error(err, 0) end
        say("Run: cd /cc-factory then turtle_os", colors.lime)
        return
    end
    list[#list + 1] = "--base"; list[#list + 1] = base .. (project.subbase or "")
    run(project.path, list)
end

---------------------------------------------------------------- main
if choice == "--help" or choice == "help" or choice == "list" then
    say("cc-binaries installer", colors.yellow)
    for _, k in ipairs(ORDER) do say(("  install %-7s %s"):format(k, PROFILES[k].line)) end
    say("  install update  bring this computer up to date")
    say("  more: fm, game, wallpapers, turtleos, factory, screensaver")
    say("Use --base URL for a fork or branch.", colors.lightGray)
    return
end
if not http then error("HTTP is off. Turn it on in the server's ComputerCraft settings.", 0) end

local saved = readJSON(STATE)
if choice == "update" then
    if not saved or not PROFILES[saved.profile] then
        error("Nothing to update yet. Run install and pick what this computer is for.", 0)
    end
    choice = saved.profile
    if saved.base and saved.base ~= "" then base, custom = saved.base, true end
else
    saved = nil
end

-- Old one-liner: `install arcade <program ...>` installs those cabinet games.
if choice == "arcade" and #forwarded > 0 then
    base = pin()
    runMore({ path = "cc-arcade/get.lua" }, forwarded)
    return
end

if not choice then
    local choices = {}
    for _, k in ipairs(ORDER) do
        local p = PROFILES[k]
        choices[#choices + 1] = { key = k, title = p.title, line = p.line, color = p.color }
    end
    choices[#choices + 1] = { key = "more", title = "MORE", line = "Single programs and turtle tools", color = colors.lightGray }
    choice = menu("WHAT IS THIS COMPUTER FOR?", choices)
    if not choice then say("Cancelled."); return end
    if choice == "more" then
        choice = menu("MORE PROGRAMS", MORE)
        if not choice then say("Cancelled."); return end
    end
end

local profile = PROFILES[choice]
if not profile then
    for _, p in ipairs(MORE) do
        if p.key == choice then base = pin(); runMore(p, forwarded); return end
    end
    error("Unknown choice: " .. choice .. ". Type: install list", 0)
end

clear()
band(1, "INSTALLING " .. profile.title, profile.color or colors.yellow)
term.setCursorPos(1, 3)
plain()
base = pin()
local result = profile.install(saved)
if not result then say("Cancelled."); return end
writeJSON(STATE, { profile = choice, role = result.role, host = result.host, base = custom and base or nil })
keepInstaller()
-- A clean last screen: what happened and how to update.
clear()
band(1, "DONE: " .. profile.title, colors.lime)
term.setCursorPos(1, 3)
say(result.done)
say("")
say("Update later: install update", colors.yellow)
-- Programs that take over the screen go last.
if result.run then
    say("Starting in 3 seconds...", colors.lightGray)
    sleep(3)
    result.run()
end
