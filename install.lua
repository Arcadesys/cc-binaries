-- cc-binaries installer.
--   wget run https://raw.githubusercontent.com/Arcadesys/cc-binaries/main/install.lua
--
-- With an Advanced Monitor attached, the menu opens on the monitor in big
-- text. Tap PREV and NEXT to look through the programs, tap INSTALL to
-- install the one on screen, tap X to quit. On the computer's own screen:
-- arrow keys or the mouse, Enter to install, Q to quit.
--
-- Or skip the menu and name a program. Options after the name go to that
-- program's own installer:
--   install fm
--   install arcade pineslots --startup
--   install list              show every program
--
-- Options:
--   --base URL   fetch the list and the programs from a fork or branch
--   --term       use the computer's own screen even if a monitor is attached
--
-- The list of programs lives in projects.lua. Add a program there and it
-- shows up here.
local DEFAULT_BASE = "https://raw.githubusercontent.com/Arcadesys/cc-binaries/main"

local args = { ... }
local base, choice, forwarded, forceTerm = DEFAULT_BASE, nil, {}, false
do
    local i = 1
    while i <= #args do
        local arg = args[i]
        if arg == "--base" then
            i = i + 1
            if not args[i] or args[i]:sub(1, 2) == "--" then error("--base needs a URL", 0) end
            base = args[i]
        elseif arg == "--term" and not choice then
            forceTerm = true
        elseif not choice then
            choice = arg:lower()
        else
            forwarded[#forwarded + 1] = arg
        end
        i = i + 1
    end
end
base = base:gsub("/+$", "")

---------------------------------------------------------------- download
local function fetch(url)
    if not http then return nil, "HTTP is turned off on this server." end
    local err
    for try = 1, 3 do
        local h, e = http.get(url, nil, true)
        if h then
            local data = h.readAll()
            h.close()
            if data and #data > 0 then return data end
            e = "empty file"
        end
        err = e or "no answer"
        if try < 3 then sleep(try) end
    end
    return nil, tostring(err) .. "\n" .. url
end

local function loadProjects()
    local data, err = fetch(base .. "/projects.lua")
    if not data then error("Could not download the program list.\n" .. tostring(err), 0) end
    local fn, e = load(data, "=projects.lua", "t", {})
    if not fn then error("The program list is broken: " .. tostring(e), 0) end
    local ok, list = pcall(fn)
    if not ok or type(list) ~= "table" or #list == 0 then
        error("The program list is empty or broken.", 0)
    end
    return list
end

local function isInstalled(p)
    return p.dir ~= nil and fs.exists(p.dir)
end

---------------------------------------------------------------- run one
-- Runs a program's own installer. Returns true, or false and a reason.
local TEMP = "/.cc-binaries-run.lua"
local function runProject(p, extra)
    local code, err = fetch(base .. "/" .. p.path)
    if not code then return false, "Could not download " .. p.path .. "\n" .. tostring(err) end

    local command = {}
    for _, a in ipairs(extra or {}) do command[#command + 1] = a end
    if p.directory and #command > 0 then
        return false, p.name .. " does not take options."
    end
    if not p.directory then
        command[#command + 1] = "--base"
        command[#command + 1] = base .. (p.subbase or "")
    end

    if p.directory then
        if fs.exists(p.directory) then
            if not fs.isDir(p.directory) then return false, p.directory .. " is not a folder." end
            if #fs.list(p.directory) > 0 then
                print(p.directory .. " already has files.")
                print("The installer will overwrite its modules. Continue? [y/N]")
                local answer = read()
                if not answer or answer:lower() ~= "y" then return false, "Cancelled." end
            end
        else
            fs.makeDir(p.directory)
        end
    end

    local f = fs.open(TEMP, "wb")
    if not f then return false, "Could not write " .. TEMP end
    f.write(code)
    f.close()

    local oldDir = shell.dir()
    if p.directory then shell.setDir(p.directory) end
    local ok = shell.run(TEMP, table.unpack(command))
    if p.directory then shell.setDir(oldDir) end
    if fs.exists(TEMP) then fs.delete(TEMP) end
    if not ok then return false, "The installer stopped. Check the lines above." end
    return true
end

---------------------------------------------------------------- list
local function printList(projects)
    for _, p in ipairs(projects) do
        print(("%-12s %s"):format(p.id, p.name))
    end
    print("")
    print("Install one:  install <id> [options]")
    print("For details, run install with no name.")
end

---------------------------------------------------------------- screens
-- An Advanced Monitor if there is one, else the computer's own screen.
local function pickScreen()
    if not forceTerm then
        for _, name in ipairs(peripheral.getNames()) do
            if peripheral.hasType(name, "monitor") then
                local m = peripheral.wrap(name)
                if m.isColor and m.isColor() then return m, name end
            end
        end
    end
    return term.current(), nil
end

-- The biggest text that still fits the menu.
local SCALES = { 3, 2.5, 2, 1.5, 1, 0.5 }
local function pickScale(mon)
    for _, s in ipairs(SCALES) do
        mon.setTextScale(s)
        local w, h = mon.getSize()
        if w >= 40 and h >= 16 then return s end
    end
    mon.setTextScale(0.5)
    return 0.5
end

local function put(t, x, y, s, fg, bg)
    t.setCursorPos(x, y)
    t.setTextColor(fg)
    t.setBackgroundColor(bg)
    t.write(s)
end

local function fill(t, x1, y1, x2, y2, bg)
    local w = x2 - x1 + 1
    if w < 1 then return end
    for y = y1, y2 do put(t, x1, y, (" "):rep(w), colors.black, bg) end
end

local function wrap(text, width)
    local lines, line = {}, ""
    width = math.max(8, width)
    for word in tostring(text):gmatch("%S+") do
        if #line > 0 and #line + 1 + #word > width then
            lines[#lines + 1] = line
            line = word
        else
            line = (#line > 0) and (line .. " " .. word) or word
        end
    end
    if #line > 0 then lines[#lines + 1] = line end
    return lines
end

---------------------------------------------------------------- the menu
-- Draws one program per page, plus a list of all of them when the screen is
-- wide. Returns the touch areas: { x1, y1, x2, y2, action, index }.
local function draw(t, projects, sel)
    local w, h = t.getSize()
    local color = t.isColor()
    -- Without color: yellow becomes white, so text is still black on light.
    local function c(x) if color or x == colors.black or x == colors.white then return x end return colors.white end
    local YELLOW, WHITE, BLACK = c(colors.yellow), colors.white, colors.black
    local hits = {}
    local p = projects[sel]
    local installed = isInstalled(p)

    fill(t, 1, 1, w, h, BLACK)

    -- title bar
    fill(t, 1, 1, w, 1, YELLOW)
    put(t, 2, 1, ("CC-BINARIES INSTALLER"):sub(1, math.max(1, w - 14)), BLACK, YELLOW)
    local count = ("%d/%d"):format(sel, #projects)
    local close = " X "
    put(t, w - #close - #count - 1, 1, count, BLACK, YELLOW)
    put(t, w - #close + 1, 1, close, WHITE, BLACK)
    hits[#hits + 1] = { w - #close + 1, 1, w, 1, "quit" }

    -- buttons along the bottom
    local kh = h >= 20 and 3 or (h >= 12 and 2 or 1)
    local top = h - kh + 1
    local a, b = math.floor(w / 4), math.floor(w * 3 / 4)
    local buttons = {
        { 1, a, "< PREV", WHITE, "prev" },
        { a + 2, b, installed and "UPDATE" or "INSTALL", YELLOW, "go" },
        { b + 2, w, "NEXT >", WHITE, "next" },
    }
    for _, bt in ipairs(buttons) do
        fill(t, bt[1], top, bt[2], h, bt[4])
        local label = bt[3]
        local bw = bt[2] - bt[1] + 1
        if #label > bw then label = label:sub(1, bw) end
        put(t, bt[1] + math.floor((bw - #label) / 2), top + math.floor((kh - 1) / 2), label, BLACK, bt[4])
        hits[#hits + 1] = { bt[1], top, bt[2], h, bt[5] }
    end

    -- the list of every program, when there is room
    local listW = 0
    if w >= 52 and h >= 14 then
        listW = 24
        for i, q in ipairs(projects) do
            local y = 2 + i
            if y >= top - 2 then break end
            local on = (i == sel)
            local mark = isInstalled(q) and "*" or " "
            local text = (on and "> " or "  ") .. q.name
            text = text .. (" "):rep(math.max(0, listW - 2 - #text)) .. mark
            if on then
                put(t, 1, y, text:sub(1, listW), BLACK, WHITE)
            else
                put(t, 1, y, text:sub(1, listW), WHITE, BLACK)
            end
            hits[#hits + 1] = { 1, y, listW, y, "pick", i }
        end
        put(t, 1, top - 1, "* = installed", WHITE, BLACK)
    end

    -- the program on this page
    local x0 = listW > 0 and (listW + 2) or 2
    local pw = w - x0
    local y, limit = 3, top - 2
    fill(t, x0 - 1, y, w, y, WHITE)
    put(t, x0, y, p.name:sub(1, pw), BLACK, WHITE)
    y = y + 2

    local function line(text, fg, bg)
        if y > limit then return end
        put(t, x0, y, text:sub(1, pw), fg, bg or BLACK)
        y = y + 1
    end
    local function lines(text, fg)
        for _, l in ipairs(wrap(text, pw)) do line(l, fg) end
    end
    lines(p.blurb, WHITE)
    y = y + 1
    if p.needs and #p.needs > 0 then
        line("YOU NEED", YELLOW)
        for _, n in ipairs(p.needs) do lines("- " .. n, WHITE) end
        y = y + 1
    end
    if installed then
        line((" INSTALLED  " .. (p.dir or "")), BLACK, WHITE)
    else
        line("NOT INSTALLED YET", WHITE)
    end
    line("Runs on: " .. (p.runs or "computer"), WHITE)
    if installed and p.after then
        y = y + 1
        lines("NEXT: " .. p.after, WHITE)
    end
    if p.example then
        y = y + 1
        lines("Options: " .. p.example, WHITE)
    end
    return hits
end

local function hitTest(hits, x, y)
    for _, hit in ipairs(hits) do
        if x >= hit[1] and x <= hit[3] and y >= hit[2] and y <= hit[4] then return hit end
    end
    return nil
end

local function waitAny()
    while true do
        local ev = os.pullEvent()
        if ev == "key" or ev == "monitor_touch" or ev == "mouse_click" then return end
    end
end

-- Install the program on screen. With a monitor, the installer's own lines
-- appear on the monitor too, so everything stays in one place.
local function go(p, screen, onMonitor)
    local previous
    if onMonitor then
        screen.setTextScale(1)
        previous = term.redirect(screen)
    end
    term.setBackgroundColor(colors.black)
    term.setTextColor(colors.white)
    term.clear()
    term.setCursorPos(1, 1)
    print("Installing " .. p.name .. "...")
    print("")
    local ok, why = runProject(p, {})
    print("")
    if ok then
        print("DONE: " .. p.name)
        if p.after then print("Next: " .. p.after) end
    else
        print("STOPPED: " .. p.name)
        if why then print(why) end
    end
    print("")
    print("Tap or press a key to go back.")
    waitAny()
    if previous then term.redirect(previous) end
end

local function menu(projects)
    local screen, monName = pickScreen()
    local onMonitor = monName ~= nil
    if onMonitor then pickScale(screen) end
    local sel, hits = 1, {}
    local shownW, shownH = 0, 0
    local function redraw()
        hits = draw(screen, projects, sel)
        shownW, shownH = screen.getSize()
    end
    redraw()

    local function step(n)
        sel = ((sel - 1 + n) % #projects) + 1
        redraw()
    end

    while true do
        local ev, a, x, y = os.pullEvent()
        local action, index
        if ev == "monitor_touch" and onMonitor and a == monName then
            local hit = hitTest(hits, x, y)
            if hit then action, index = hit[5], hit[6] end
        elseif ev == "mouse_click" and not onMonitor then
            local hit = hitTest(hits, x, y)
            if hit then action, index = hit[5], hit[6] end
        elseif ev == "key" then
            if a == keys.left or a == keys.up then action = "prev"
            elseif a == keys.right or a == keys.down then action = "next"
            elseif a == keys.enter or a == keys.numPadEnter then action = "go"
            elseif a == keys.q then action = "quit" end
        elseif ev == "char" then
            local n = tonumber(a)
            if a:lower() == "q" then action = "quit"
            elseif n and projects[n] then action, index = "pick", n end
        elseif ev == "monitor_resize" or ev == "term_resize" then
            -- Choosing a text size queues these events too. Only act when the
            -- size really differs from what is on screen, or this never ends.
            local w, h = screen.getSize()
            if w ~= shownW or h ~= shownH then
                if onMonitor then pickScale(screen) end
                redraw()
            end
        end

        if action == "quit" then
            screen.setBackgroundColor(colors.black)
            screen.setTextColor(colors.white)
            screen.clear()
            screen.setCursorPos(1, 1)
            if onMonitor then
                term.clear()
                term.setCursorPos(1, 1)
            end
            print("Closed the installer.")
            return
        elseif action == "prev" then step(-1)
        elseif action == "next" then step(1)
        elseif action == "pick" and index then sel = index; redraw()
        elseif action == "go" then
            go(projects[sel], screen, onMonitor)
            if onMonitor then pickScale(screen) end
            redraw()
        end
    end
end

---------------------------------------------------------------- start
if not http then error("HTTP is turned off. Enable it in the server's ComputerCraft settings.", 0) end

print("Loading the program list...")
local projects = loadProjects()

if choice == "list" or choice == "help" or choice == "--help" then
    printList(projects)
    return
end

if choice then
    local selected
    for _, p in ipairs(projects) do
        if p.id == choice then selected = p end
    end
    if not selected then
        -- the list first, so the message is the last thing on a small screen
        printList(projects)
        print("")
        error("No program called " .. choice .. ".", 0)
    end
    print("Opening " .. selected.name .. " installer...")
    local ok, why = runProject(selected, forwarded)
    if not ok then error(why or "The installer stopped.", 0) end
    if selected.after then print("Next: " .. selected.after) end
    return
end

menu(projects)
