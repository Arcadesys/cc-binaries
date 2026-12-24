-- Pocket To-Do: a small home screen for the pocket computer that always shows
-- what to do next. Made for a 26 x 20 pocket screen; works on any computer.
--
--   todo                 open it
--   todo add <text>      add a task at the end
--   todo next <text>     add a task to do next
--   todo list            print the tasks
--
-- Everything is saved in /.todo.json. Every button shows its key, and every
-- meaning is in words or a mark, never only in a colour.

local SAVE = "/.todo.json"
local HERE = fs.getDir(shell.getRunningProgram() or "")
local args = { ... }

---------------------------------------------------------------- saved data
local data

local function load()
    data = nil
    if fs.exists(SAVE) then
        local f = fs.open(SAVE, "r")
        local ok, v = pcall(textutils.unserializeJSON, f.readAll())
        f.close()
        if ok and type(v) == "table" then data = v end
    end
    data = data or {}
    data.tasks = data.tasks or {}
    data.done = data.done or {}
    data.apps = data.apps or {}
end

local function save()
    local f = fs.open(SAVE .. ".new", "w")
    f.write(textutils.serializeJSON(data))
    f.close()
    if fs.exists(SAVE) then fs.delete(SAVE) end
    fs.move(SAVE .. ".new", SAVE)
end

local function clean(text)
    return ((text or ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

local function addTask(text, first)
    text = clean(text)
    if text == "" then return false end
    table.insert(data.tasks, first and 1 or #data.tasks + 1, { text = text, day = os.day() })
    save()
    return true
end

local function finish(i)
    local t = table.remove(data.tasks, i)
    if not t then return end
    table.insert(data.done, 1, { text = t.text, day = os.day() })
    while #data.done > 50 do table.remove(data.done) end
    save()
    return t
end

---------------------------------------------------------------- commands
local command = args[1] and args[1]:lower()
if command == "add" or command == "next" then
    load()
    if addTask(table.concat(args, " ", 2), command == "next") then
        print((command == "next" and "Next up: " or "Added: ") .. clean(table.concat(args, " ", 2)))
    else
        print("Usage: todo add <text>  or  todo next <text>")
    end
    return
elseif command == "list" then
    load()
    if #data.tasks == 0 then print("Nothing to do. todo add <text>") end
    for i, t in ipairs(data.tasks) do print(i .. " " .. t.text) end
    return
elseif command == "help" or command == "--help" then
    print("todo              open it")
    print("todo add <text>   add at the end")
    print("todo next <text>  do it next")
    print("todo list         print the tasks")
    return
end

---------------------------------------------------------------- drawing
local COLOR = term.isColor()
-- A plain pocket computer only has greys: every colour becomes one of them.
local GREY = { yellow = "white", lime = "white", orange = "lightGray", lightBlue = "lightGray",
    red = "gray", magenta = "lightGray", cyan = "lightGray", green = "gray", blue = "gray" }
local function C(name)
    if not COLOR and GREY[name] then name = GREY[name] end
    return colors[name]
end

local W, H = term.getSize()
local buttons, flash, flashUntil = {}, nil, 0

local function at(x, y, text, fg, bg)
    term.setCursorPos(x, y)
    if bg then term.setBackgroundColor(C(bg)) end
    if fg then term.setTextColor(C(fg)) end
    term.write(text)
end

local function fill(y, bg, from, to)
    from, to = from or 1, to or W
    if to < from then return end
    at(from, y, (" "):rep(to - from + 1), nil, bg)
end

local function clip(text, n)
    if #text <= n then return text end
    if n <= 3 then return text:sub(1, n) end
    return text:sub(1, n - 2) .. ".."
end

-- Splits text into lines of at most n characters, at spaces where it can.
local function wrap(text, n)
    local lines, line = {}, ""
    for word in text:gmatch("%S+") do
        while #word > n do
            if line ~= "" then lines[#lines + 1] = line; line = "" end
            lines[#lines + 1] = word:sub(1, n); word = word:sub(n + 1)
        end
        if line == "" then line = word
        elseif #line + 1 + #word <= n then line = line .. " " .. word
        else lines[#lines + 1] = line; line = word end
    end
    if line ~= "" then lines[#lines + 1] = line end
    return lines
end

local function clear()
    term.setBackgroundColor(colors.black); term.setTextColor(colors.white)
    term.clear(); term.setCursorPos(1, 1)
    buttons = {}
end

-- A button: a block from (x1, y1) to (x2, y2), its label centred.
local function button(x1, y1, x2, y2, label, bg, action, key)
    for y = y1, y2 do fill(y, bg, x1, x2) end
    local text = clip(label, x2 - x1 + 1)
    local mid = y1 + math.floor((y2 - y1) / 2)
    at(x1 + math.floor((x2 - x1 + 1 - #text) / 2), mid, text, "black", bg)
    buttons[#buttons + 1] = { x1 = x1, y1 = y1, x2 = x2, y2 = y2, action = action, key = key }
end

-- A row of buttons sharing the width, one blank column between them.
local function buttonRow(y1, y2, list)
    local n = #list
    local each = math.floor((W - (n - 1)) / n)
    local x = 1
    for i, b in ipairs(list) do
        local x2 = i == n and W or x + each - 1
        button(x, y1, x2, y2, b[1], b[2], b[3], b[4])
        x = x2 + 2
    end
end

local function band(text, right)
    fill(1, "yellow")
    at(2, 1, clip(text, W - 2), "black", "yellow")
    if right and #text + #right + 3 <= W then at(W - #right, 1, right, "black", "yellow") end
    term.setBackgroundColor(colors.black)
end

local function clock()
    return "Day " .. os.day() .. " " .. textutils.formatTime(os.time(), true)
end

-- A short message under the top bar, gone after a few seconds.
local function say(text) flash, flashUntil = text, os.clock() + 3 end

---------------------------------------------------------------- input
local function ask(heading, hint, default)
    clear()
    band(heading)
    local y = 3
    for _, line in ipairs(wrap(hint, W - 2)) do at(2, y, line, "white", "black"); y = y + 1 end
    at(2, y + 1, "Enter: save", "lightGray", "black")
    at(2, y + 2, "Empty: cancel", "lightGray", "black")
    fill(y + 4, "white"); fill(y + 5, "white"); fill(y + 6, "white")
    term.setCursorPos(2, y + 5)
    term.setBackgroundColor(colors.white); term.setTextColor(colors.black)
    local win = window.create(term.current(), 2, y + 5, W - 2, 1)
    win.setBackgroundColor(colors.white); win.setTextColor(colors.black); win.clear()
    local old = term.redirect(win)
    local ok, answer = pcall(read, nil, nil, nil, default)
    term.redirect(old)
    term.setBackgroundColor(colors.black); term.setTextColor(colors.white)
    if not ok then return nil end
    answer = clean(answer)
    return answer ~= "" and answer or nil
end

-- Two big buttons. Returns 1 or 2, or nil for Backspace.
local function choose(heading, question, one, two)
    while true do
        clear()
        band(heading)
        local y = 3
        for _, line in ipairs(wrap(question, W - 2)) do at(2, y, line, "white", "black"); y = y + 1 end
        local pick
        y = y + 1
        button(1, y, W, y + 2, "1  " .. one[1], one[2], function() pick = 1 end, "1")
        button(1, y + 4, W, y + 6, "2  " .. two[1], two[2], function() pick = 2 end, "2")
        at(2, H, "Backspace: go back", "lightGray", "black")
        local e, a, x, yy = os.pullEventRaw()
        if e == "terminate" then return nil end
        if e == "key" and (a == keys.backspace) then return nil end
        if e == "char" and (a == "1" or a == "2") then return tonumber(a) end
        if e == "mouse_click" then
            for _, b in ipairs(buttons) do
                if x >= b.x1 and x <= b.x2 and yy >= b.y1 and yy <= b.y2 then b.action() end
            end
            if pick then return pick end
        end
        if e == "term_resize" then W, H = term.getSize() end
    end
end

---------------------------------------------------------------- screens
local screen = "home"
local sel = { tasks = 1, done = 1, apps = 1 }
local top = { tasks = 1, done = 1, apps = 1 }
local running = true

local function newTask()
    local text = ask("NEW TASK", "What do you need to do?")
    if not text then return end
    local where = choose("NEW TASK", text, { "DO IT NEXT", "lime" }, { "ADD TO THE END", "lightGray" })
    if not where then return end
    addTask(text, where == 1)
    say(where == 1 and "Added. It's next." or "Added at the end.")
end

-- A list in rows y1..y2. Returns nothing; taps on a row select it.
local function list(kind, items, y1, y2, label)
    local rows = y2 - y1 + 1
    if sel[kind] > #items then sel[kind] = #items end
    if sel[kind] < 1 then sel[kind] = 1 end
    if sel[kind] < top[kind] then top[kind] = sel[kind] end
    if sel[kind] > top[kind] + rows - 1 then top[kind] = sel[kind] - rows + 1 end
    if top[kind] < 1 then top[kind] = 1 end
    for r = 0, rows - 1 do
        local i = top[kind] + r
        local y = y1 + r
        local item = items[i]
        if item then
            local text = label(i, item)
            if i == sel[kind] then
                fill(y, "white")
                at(1, y, ">" .. clip(text, W - 1), "black", "white")
            else
                at(2, y, clip(text, W - 1), "white", "black")
            end
            buttons[#buttons + 1] = { x1 = 1, y1 = y, x2 = W, y2 = y, action = function() sel[kind] = i end }
        end
    end
    if top[kind] > 1 then at(W, y1, "^", "yellow", "black") end
    if top[kind] + rows - 1 < #items then at(W, y2, "v", "yellow", "black") end
end

local function move(i, j)
    if not data.tasks[i] or not data.tasks[j] then return end
    data.tasks[i], data.tasks[j] = data.tasks[j], data.tasks[i]
    sel.tasks = j
    save()
end

local draw = {}

function draw.home()
    band("NEXT UP", clock())
    local y = 3
    if flash then at(2, 2, clip(flash, W - 2), "lime", "black") end
    local first = data.tasks[1]
    if not first then
        at(2, 4, "Nothing to do!", "white", "black")
        at(2, 6, "Add what you want to", "lightGray", "black")
        at(2, 7, "do next in your world.", "lightGray", "black")
        button(1, 9, W, 11, "A  ADD A TASK", "lime", newTask, "a")
    else
        -- The next task, big and plain: black on white, wrapped.
        local lines = wrap(first.text, W - 2)
        local most = math.max(1, H - 14)
        if #lines > most then lines[most] = clip(lines[most] .. " " .. lines[most + 1], W - 2); for k = #lines, most + 1, -1 do lines[k] = nil end end
        fill(y, "white")
        for k, line in ipairs(lines) do fill(y + k, "white"); at(2, y + k, line, "black", "white") end
        fill(y + #lines + 1, "white")
        y = y + #lines + 3
        local half = math.floor((W - 1) / 2)
        button(1, y, half, y + 2, "D DONE", "lime", function()
            local t = finish(1)
            if t then say("Done: " .. t.text) end
        end, "d")
        button(half + 2, y, W, y + 2, "L LATER", "lightGray", function()
            if #data.tasks > 1 then
                table.insert(data.tasks, table.remove(data.tasks, 1))
                save()
                say("Moved to the end.")
            else
                say("It's the only task.")
            end
        end, "l")
        y = y + 4
        if #data.tasks > 1 and y < H - 1 then
            at(2, y, "THEN:", "lightGray", "black")
            for i = 2, #data.tasks do
                local yy = y + i - 1
                if yy > H - 2 then break end
                if yy == H - 2 and i < #data.tasks then
                    at(2, yy, "+" .. (#data.tasks - i + 1) .. " more (T)", "lightGray", "black")
                    break
                end
                at(2, yy, clip(i .. " " .. data.tasks[i].text, W - 2), "white", "black")
            end
        end
    end
    buttonRow(H, H, {
        { "A ADD", "lightGray", newTask, "a" },
        { "T TASKS", "lightGray", function() screen = "tasks" end, "t" },
        { "P APPS", "lightGray", function() screen = "apps" end, "p" },
    })
end

function draw.tasks()
    band("TASKS: " .. #data.tasks, clock())
    if #data.tasks == 0 then
        at(2, 3, "No tasks. Press A to add.", "white", "black")
    else
        list("tasks", data.tasks, 2, H - 6, function(i, t) return i .. " " .. t.text end)
    end
    -- A still adds here (no room for its button).
    buttons[#buttons + 1] = { x1 = 0, y1 = 0, x2 = -1, y2 = -1, action = newTask, key = "a" }
    local s = sel.tasks
    buttonRow(H - 4, H - 4, {
        { "D DONE", "lime", function() local t = finish(s); if t then say("Done: " .. t.text) end end, "d" },
        { "T TOP", "lightGray", function()
            if data.tasks[s] and s > 1 then table.insert(data.tasks, 1, table.remove(data.tasks, s)); sel.tasks = 1; save() end
        end, "t" },
        { "E EDIT", "lightGray", function()
            local t = data.tasks[s]
            if not t then return end
            local text = ask("EDIT TASK", "Change it, then Enter.", t.text)
            if text then t.text = text; save() end
        end, "e" },
    })
    buttonRow(H - 2, H - 2, {
        { "U UP", "lightGray", function() move(s, s - 1) end, "u" },
        { "J DOWN", "lightGray", function() move(s, s + 1) end, "j" },
        { "X DEL", "orange", function()
            local t = data.tasks[s]
            if not t then return end
            if choose("DELETE?", t.text, { "DELETE IT", "orange" }, { "KEEP IT", "lightGray" }) == 1 then
                table.remove(data.tasks, s); save(); say("Deleted.")
            end
        end, "x" },
    })
    buttonRow(H, H, {
        { "F FINISHED", "lightGray", function() screen = "done" end, "f" },
        { "B BACK", "white", function() screen = "home" end, "b" },
    })
end

function draw.done()
    band("FINISHED: " .. #data.done, clock())
    if #data.done == 0 then
        at(2, 3, "Nothing finished yet.", "white", "black")
    else
        list("done", data.done, 2, H - 4, function(_, t) return "[x] " .. t.text end)
    end
    local s = sel.done
    buttonRow(H - 2, H - 2, {
        { "R REDO IT", "lightGray", function()
            local t = table.remove(data.done, s)
            if t then addTask(t.text, true); say("Back on top: " .. t.text) end
        end, "r" },
        { "C CLEAR ALL", "orange", function()
            if #data.done > 0 and choose("CLEAR FINISHED?", "Forget all " .. #data.done .. " finished tasks?",
                { "CLEAR THEM", "orange" }, { "KEEP THEM", "lightGray" }) == 1 then
                data.done = {}; save()
            end
        end, "c" },
    })
    buttonRow(H, H, { { "B BACK", "white", function() screen = "tasks" end, "b" } })
end

---------------------------------------------------------------- apps
-- Programs this pocket can open. Ones that are installed show up by themselves.
local KNOWN = {
    { name = "Factory", path = "/factory-manager/fm.lua" },
    { name = "Storage vault", path = "/storage-vault/vault.lua" },
    { name = "Pine Arcade", path = "/arcade/pinearcade.lua", dir = "/arcade" },
    { name = "Pine Words", path = "/arcade/pinewords.lua", dir = "/arcade" },
}

local function appList()
    local out = {}
    local listen = "/" .. fs.combine(HERE, "listen.lua")
    if fs.exists(listen) then out[#out + 1] = { name = "Pine Tube (sound)", cmd = listen } end
    for _, a in ipairs(KNOWN) do
        if fs.exists(a.path) then out[#out + 1] = { name = a.name, cmd = a.path, dir = a.dir } end
    end
    for i, a in ipairs(data.apps) do out[#out + 1] = { name = a.name, cmd = a.cmd, custom = i } end
    out[#out + 1] = { name = "Where am I? (GPS)", cmd = "gps locate", wait = true }
    if fs.exists("/cc/install.lua") then out[#out + 1] = { name = "Install / update", cmd = "/cc/install.lua" } end
    out[#out + 1] = { name = "Shell (quit to-do)", quit = true }
    return out
end

local function openApp(a)
    if a.quit then running = false; return end
    clear()
    local old = shell.dir()
    if a.dir then shell.setDir(a.dir) end
    local ok, ran = pcall(shell.run, a.cmd)
    shell.setDir(old)
    if not ok then printError(ran) end
    -- Stay on its screen after an error, or for a quick answer like GPS.
    if a.wait or not ok or not ran then
        print("")
        term.setTextColor(C("yellow"))
        print("Any key: back to TO-DO")
        term.setTextColor(colors.white)
        while true do
            local e = os.pullEventRaw()
            if e == "key" or e == "mouse_click" or e == "terminate" then break end
        end
    end
    W, H = term.getSize()
end

function draw.apps()
    band("APPS", clock())
    local apps = appList()
    list("apps", apps, 2, H - 4, function(i, a) return i .. " " .. a.name end)
    local s = sel.apps
    buttonRow(H - 2, H - 2, {
        { "O OPEN", "lime", function() if apps[s] then openApp(apps[s]) end end, "o" },
        { "N NEW", "lightGray", function()
            local name = ask("NEW APP", "Its name, like: Ore map")
            if not name then return end
            local cmd = ask("NEW APP", "The command to run, like: /maps/ore.lua")
            if not cmd then return end
            data.apps[#data.apps + 1] = { name = name, cmd = cmd }
            save()
        end, "n" },
        { "X DEL", "orange", function()
            local a = apps[s]
            if a and a.custom then table.remove(data.apps, a.custom); save(); say("Removed " .. a.name)
            else say("Only apps you added.") end
        end, "x" },
    })
    buttonRow(H, H, { { "B BACK", "white", function() screen = "home" end, "b" } })
    if flash then fill(H - 3, "black"); at(2, H - 3, clip(flash, W - 2), "lime", "black") end
end

---------------------------------------------------------------- main loop
local function render()
    W, H = term.getSize()
    if flash and os.clock() > flashUntil then flash = nil end
    clear()
    draw[screen]()
end

local function press(b)
    b.action()
    render()
end

load()
local tick = os.startTimer(5)
render()
while running do
    local e, a, x, y = os.pullEventRaw()
    if e == "terminate" then break end
    if e == "timer" and a == tick then
        tick = os.startTimer(5)
        render()
    elseif e == "term_resize" then
        render()
    elseif e == "mouse_click" then
        for _, b in ipairs(buttons) do
            if x >= b.x1 and x <= b.x2 and y >= b.y1 and y <= b.y2 then press(b); break end
        end
    elseif e == "file_transfer" then
        -- Dragged-in files: songs go to Pine Tube's folder, the rest to /.
        local names = {}
        for _, file in pairs(a.getFiles()) do
            local name = fs.getName(file.getName())
            local dir = (name:match("%.tube$") or name:match("%.dfpwm$")) and "/pinetube/videos" or "/"
            fs.makeDir(dir)
            local out = fs.open(fs.combine(dir, name), "wb")
            if out then
                while true do
                    local chunk = file.read(8192)
                    if not chunk or not pcall(out.write, chunk) then break end
                end
                out.close()
                names[#names + 1] = name
            end
        end
        say("Saved " .. table.concat(names, ", "))
        render()
    elseif e == "mouse_scroll" and sel[screen] then
        sel[screen] = sel[screen] + a
        render()
    elseif e == "char" then
        local k = a:lower()
        if k == "q" and screen == "home" then break end
        local num = tonumber(k)
        if num and sel[screen] and screen ~= "home" then
            sel[screen] = num == 0 and 10 or num
            render()
        else
            for _, b in ipairs(buttons) do
                if b.key == k then press(b); break end
            end
        end
    elseif e == "key" then
        if a == keys.up and sel[screen] then sel[screen] = sel[screen] - 1; render()
        elseif a == keys.down and sel[screen] then sel[screen] = sel[screen] + 1; render()
        elseif (a == keys.enter or a == keys.numPadEnter) and screen == "apps" then
            local apps = appList()
            if apps[sel.apps] then openApp(apps[sel.apps]) end
            if running then render() end
        elseif a == keys.backspace and screen ~= "home" then
            screen = screen == "done" and "tasks" or "home"
            render()
        end
    end
end

term.setBackgroundColor(colors.black); term.setTextColor(colors.white)
term.clear(); term.setCursorPos(1, 1)
print("To-do closed. Type todo to open it.")
