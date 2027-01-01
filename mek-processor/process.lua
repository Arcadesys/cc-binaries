-- Mekanism Processing: feeds the Mekanism factories from the RS network.
--
-- Wire the computer, an RS Bridge and one of each Mekanism factory together with
-- wired modems (right-click each modem so it turns red). The factories send their
-- results back into storage (engine.collect asks Mekanism what is in the outputs).
-- This program finds the bridge and the factories by itself, then keeps feeding
-- them what your patterns say: an item, and what to do with it.
--
--   process              run (the screen; also what starts on boot)
--   process list         the patterns
--   process load [N]     add a ready-made pattern (no N = show the list)
--   process add          paste a pattern as JSON (one line), see engine.lua
--   process remove N     delete pattern N
--   process off N / on N stop or restart pattern N
--   process smelt [KEEP]     every smeltable dust into ingots;  process smelt off
--   process factories    what it found on the network
--   process build ITEM [N]   make N more of ITEM, crafting and enriching what's missing
--   process plan ITEM [N]    what BUILD would do, without doing it
--   process builds           the build orders;  process cancel N  drops one
--   process unclog       pull short piles that can never finish out of the factories now
local dir = fs.getDir(shell and shell.getRunningProgram() or "mek-processor/process.lua")
package.path = "/" .. dir .. "/?.lua;" .. package.path
local engine = require("engine")
local presets = require("presets")
local build = require("build")
build.setup(engine)

-- The recipe book (recipes.lua, about 250 KB): loaded the first time it's needed.
local book
local function getBook()
    if book == nil then
        book = build.load("/" .. dir .. "/recipes.lua") or false
    end
    return book or nil
end

local CONFIG = "/process.json"
local SAVED = { "name", "process", "item", "tag", "pattern", "key", "keep", "max", "makes", "off" }

---------------------------------------------------------------- config

local function load()
    local cfg
    if fs.exists(CONFIG) then
        local f = fs.open(CONFIG, "r"); local s = f.readAll(); f.close()
        cfg = textutils.unserializeJSON(s)
    end
    cfg = type(cfg) == "table" and cfg or {}
    local ok = {}
    for _, p in ipairs(type(cfg.patterns) == "table" and cfg.patterns or {}) do
        local good = engine.check(p)
        if good then ok[#ok + 1] = good end
    end
    cfg.patterns = ok
    local builds = {}
    for _, b in ipairs(type(cfg.builds) == "table" and cfg.builds or {}) do
        if type(b) == "table" and type(b.item) == "string" and tonumber(b.target) then
            builds[#builds + 1] = { item = b.item, target = math.floor(tonumber(b.target)), name = b.name, more = b.more }
        end
    end
    cfg.builds = builds
    return cfg
end

local function save(cfg)
    local out = { batch = cfg.batch, wait = cfg.wait, patterns = {}, builds = {} }
    for _, b in ipairs(cfg.builds or {}) do
        if not b.done then
            out.builds[#out.builds + 1] = { item = b.item, target = b.target, name = b.name, more = b.more }
        end
    end
    for _, p in ipairs(cfg.patterns) do
        local copy = {}
        for _, k in ipairs(SAVED) do copy[k] = p[k] end
        out.patterns[#out.patterns + 1] = copy
    end
    local f = fs.open(CONFIG, "w"); f.write(textutils.serializeJSON(out)); f.close()
end

local function addPattern(cfg, p)
    local good, why = engine.check(p)
    if not good then return nil, why end
    -- One dust smelter is enough: a new one replaces the old one.
    local at = #cfg.patterns + 1
    for i, q in ipairs(cfg.patterns) do if good.dusts and q.dusts then at = i; break end end
    cfg.patterns[at] = good
    save(cfg)
    return good
end

-- The dust smelter: every smeltable dust into ingots, keeping some of each. keep =
-- nil turns it off. Returns the pattern (nil if it was never on).
local function dustSmelter(cfg) for _, p in ipairs(cfg.patterns) do if p.dusts then return p end end end
local function setDustSmelter(cfg, keep)
    local p = dustSmelter(cfg)
    if not p and keep then
        return addPattern(cfg, { name = "Dust to ingots", process = "smelting", tag = "c:dusts", keep = keep })
    end
    if not p then return nil end
    if keep then p.keep, p.off, p.status = keep, nil, "WAITING" else p.off, p.status = true, "OFF" end
    save(cfg)
    return p
end

local function fromPreset(which)
    local n = tonumber(which)
    if n then return presets[n] end
    for _, q in ipairs(presets) do
        if which and q.name:lower():find(tostring(which):lower(), 1, true) then return q end
    end
end

---------------------------------------------------------------- screen

local STATUS_COLOR = {
    WORKING = colors.lime, NOTHING = colors.lightGray, FULL = colors.yellow,
    ["NO FACTORY"] = colors.red, ["AT MAX"] = colors.cyan, OFF = colors.lightGray, WAITING = colors.white,
    ["NO CRAFTER"] = colors.red, ["NO REDSTONE"] = colors.red, CANT = colors.orange, CLEARED = colors.yellow,
}

local function amount(n)
    local s = tostring(math.floor(n))
    while true do
        local k
        s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
        if k == 0 then return s end
    end
end

-- The status in words: the long form when it fits in w, else the short one.
local function statusWords(p, w)
    local s = p.status or "WAITING"
    local long, short = s, s
    if s == "WORKING" then
        long = p.process == "crafting" and ("WORKING  crafted " .. amount(p.moved or 0)) or ("WORKING  fed " .. amount(p.moved or 0))
    elseif s == "NOTHING" then
        short = p.dusts and "NO DUST TO SMELT" or "NOTHING TO DO"
        long = short .. (p.keep > 0 and ("  keeps " .. amount(p.keep)) or p.dusts and "" or "  none in storage")
    elseif s == "FULL" then long, short = "FACTORY FULL", "FULL"
    elseif s == "AT MAX" then
        long = "AT MAX  stops at " .. amount(p.max or 0) .. (p.makes and (" " .. engine.pretty(p.makes)) or "")
    elseif s == "NO FACTORY" then long = "NO " .. engine.BY_KEY[p.process].machine:upper() .. " FOUND"
    elseif s == "NO CRAFTER" then long = "NO CRAFTER FOUND"
    elseif s == "NO REDSTONE" then long, short = "PUT A REDSTONE RELAY ON THE CRAFTER", "NO REDSTONE"
    elseif s == "CANT" then long, short = "CAN'T CRAFT THAT  items sent back", "CAN'T CRAFT"
    elseif s == "CLEARED" then long, short = "CRAFTER CLEARED  other items sent back", "CLEARED" end
    if #long + 2 <= w then return long end
    return short
end

-- A build order's second line: words, text colour, background.
local function buildWords(b, w)
    local s = b.status or "WAITING"
    if s == "DONE" then return "  DONE", colors.lime end
    if s == "WORKING" then
        local parts, seen = {}, {}
        for _, d in ipairs(b.doing or {}) do
            if not seen[d[1]] then seen[d[1]] = true; parts[#parts + 1] = d.label or engine.pretty(d[1]) end
        end
        return "  MAKING " .. table.concat(parts, ", "), colors.lime
    end
    if s == "NEEDS" then
        local parts = {}
        for _, m in ipairs(b.missing or {}) do parts[#parts + 1] = amount(m[2]) .. " " .. (m.label or engine.pretty(m[1])) end
        return " NEEDS " .. table.concat(parts, ", "), colors.black, colors.orange
    end
    if s == "STUCK" then
        local why = b.why or "STUCK"
        if why == "NO REDSTONE" then why = "PUT A REDSTONE RELAY ON THE CRAFTER" end
        if why:sub(1, 3) == "NO " and why ~= "NO CRAFTER" and why ~= "NO REDSTONE" then why = why .. " FACTORY FOUND" end
        return " " .. why, colors.white, colors.red
    end
    if s == "NO BOOK" then return " RECIPE BOOK MISSING: install again", colors.white, colors.red end
    if b.turtle then return "  WAITING for the crafting turtle", colors.white end
    return "  WAITING for the factories", colors.white
end

-- A mover that knows the slots of the machines found.
local function moverFor(found, b, log)
    return engine.mover(b, log, engine.layouts(found, peripheral))
end

local function fit(s, w) s = tostring(s); if #s > w then return s:sub(1, math.max(1, w)) end return s end

local function line(t, y, text, fg, bg)
    local w = t.getSize()
    t.setCursorPos(1, y)
    t.setBackgroundColor(bg or colors.black)
    t.setTextColor(fg or colors.white)
    t.write(fit(text, w) .. (" "):rep(math.max(0, w - #text)))
end

-- "1 Raw Iron  ENRICH  keep 64", shortened to fit: a cut-off word reads worse than none.
local function title(i, p, w)
    local head = (i <= 9 and tostring(i) or " ") .. " " .. p.name
    local what = "  " .. engine.BY_KEY[p.process].label
    local keep = (p.keep > 0 and ("  keep " .. amount(p.keep)) or "") .. (p.max and ("  max " .. amount(p.max)) or "")
    if #head + #what + #keep <= w then return head .. what .. keep end
    if #head + #what <= w then return head .. what end
    return head
end

-- Draws the status on t. view.help adds the key help at the bottom (computer screen).
-- Returns which pattern is on each row, for taps.
local function draw(t, view)
    local w, h = t.getSize()
    local rows = {}
    t.setBackgroundColor(colors.black); t.clear()
    line(t, 1, " MEKANISM PROCESSING", colors.black, colors.white)
    local y = 2
    if not view.bridge then
        line(t, y, " NO RS BRIDGE FOUND", colors.white, colors.red); y = y + 1
        line(t, y, "Put a wired modem on it, turn it red", colors.white); y = y + 1
    else
        -- Every factory type should be there; name any that is missing.
        local missing = {}
        for _, p in ipairs(engine.PROCESSES) do
            if not view.factories[p.key] then missing[#missing + 1] = p.label end
        end
        if #missing == 0 then
            local ok = "Storage OK   All 9 factories found"
            line(t, y, #ok <= w and ok or "All 9 factories OK", colors.white)
        else
            line(t, y, " MISSING: " .. table.concat(missing, " "), colors.black, colors.orange)
        end
        y = y + 1
        local n = 0
        for _ in pairs(view.furnaces or {}) do n = n + 1 end
        if n > 0 and view.fuelOK == false then
            line(t, y, " NO FUEL: put coal or charcoal in storage", colors.black, colors.orange); y = y + 1
        elseif n > 0 then
            line(t, y, n .. (n == 1 and " furnace" or " furnaces") .. " smelting too", colors.white); y = y + 1
        end
    end
    y = y + 1
    local bottom = view.help and h - 1 or h
    for i, b in ipairs(view.builds or {}) do
        if y + 1 > bottom then break end
        local head = "BUILD " .. (b.name or engine.pretty(b.item))
        local count = "  " .. amount(math.min(b.have or 0, b.target)) .. " / " .. amount(b.target)
        line(t, y, #head + #count <= w and head .. count or head, colors.black, colors.white)
        local words, fg, bg = buildWords(b, w)
        line(t, y + 1, words, fg, bg)
        rows[y], rows[y + 1] = -i, -i
        y = y + 2
    end
    if #(view.builds or {}) > 0 then y = y + 1 end
    if #view.patterns == 0 then
        line(t, y, "No patterns yet.", colors.yellow); y = y + 1
        if view.help then line(t, y, "Press P to add one.", colors.yellow) end
    end
    for i, p in ipairs(view.patterns) do
        if y + 1 > bottom then
            line(t, bottom, "+ more: make the screen bigger", colors.lightGray); break
        end
        line(t, y, title(i, p, w), colors.white)
        line(t, y + 1, "  " .. statusWords(p, w), STATUS_COLOR[p.status or "WAITING"] or colors.white)
        rows[y], rows[y + 1] = i, i
        y = y + 2
    end
    if view.help then
        line(t, h, w >= 50 and " 1-9 ON/OFF  S DUST  B BUILD  P ADD  D DEL  Q QUIT" or " S DUST  B BUILD  P ADD  D DEL  Q QUIT", colors.black, colors.yellow)
    end
    return rows
end

-- Biggest text that still fits the patterns on a monitor.
local function sizeMonitor(mon, rows)
    if not mon.setTextScale then return end
    for _, scale in ipairs({ 3, 2.5, 2, 1.5, 1, 0.5 }) do
        mon.setTextScale(scale)
        local w, h = mon.getSize()
        if (w >= 24 and h >= rows) or scale == 0.5 then return end
    end
end

---------------------------------------------------------------- menus (computer screen)

local BANDS = { colors.yellow, colors.lightBlue, colors.lime, colors.orange, colors.pink,
    colors.cyan, colors.white, colors.magenta, colors.lightGray }

-- A question and up to 10 choices as bright bands with black text (the tenth is
-- key 0). Returns the choice's number, or nil for any other key.
local function choose(question, choices, note)
    local t = term.current()
    local w, h = t.getSize()
    t.setBackgroundColor(colors.black); t.clear()
    line(t, 1, " " .. question, colors.black, colors.white)
    local each = math.max(1, math.min(2, math.floor((h - 3) / math.max(1, #choices))))
    local y = 3
    for i, c in ipairs(choices) do
        line(t, y, " " .. (i == 10 and 0 or i) .. "  " .. c[1], colors.black, c.color or BANDS[(i - 1) % #BANDS + 1])
        if each == 2 and c[2] then line(t, y + 1, "    " .. c[2], colors.white) end
        y = y + each
    end
    line(t, h, " " .. (note or "Press a number. Any other key: back"), colors.lightGray)
    local _, ch = os.pullEvent("char")
    local n = tonumber(ch)
    if n == 0 then n = 10 end
    if n and choices[n] then return n end
    return nil
end

-- A question answered by typing. Returns the text typed.
local function ask(question, hint)
    local t = term.current()
    t.setBackgroundColor(colors.black); t.clear()
    line(t, 1, " " .. question, colors.black, colors.white)
    line(t, 3, hint or "", colors.yellow)
    t.setCursorPos(1, 5); t.setTextColor(colors.white); t.write("> ")
    return read() or ""
end

local function notice(text, color)
    local t = term.current()
    local _, h = t.getSize()
    t.setBackgroundColor(colors.black); t.clear()
    line(t, 1, " MEKANISM PROCESSING", colors.black, colors.white)
    line(t, 4, " " .. text, colors.black, color or colors.lime)
    line(t, h, " Press any key", colors.lightGray)
    os.pullEvent("char")
end

local function askKeep(label)
    return tonumber((ask("KEEP HOW MANY " .. label:upper() .. "?",
        "Storage keeps this many. Enter = use them all"):gsub("[^%d]", ""))) or 0
end

-- The turtle Autocrafter's recipes (installed beside this program), for the Crafter:
-- every grid pattern that doesn't keep a tool in the grid.
local function autocrafterRecipes()
    local path = "/" .. dir .. "/autocraft_presets.json"
    if not fs.exists(path) then return {} end
    local f = fs.open(path, "r"); local data = textutils.unserializeJSON(f.readAll()); f.close()
    -- The two induction sets share recipes: list each name once.
    local list, seen = {}, {}
    for _, set in pairs(type(data) == "table" and data or {}) do
        for _, p in ipairs(type(set) == "table" and set.patterns or {}) do
            local id = tostring(p.name) .. "|" .. tostring(p.makes)
            if p.pattern and p.key and p.keep == nil and not p.stock and not (p.makes and seen[id]) then
                seen[id] = true
                list[#list + 1] = p
            end
        end
    end
    table.sort(list, function(a, b) return tostring(a.name) < tostring(b.name) end)
    return list
end

-- P, 3: find an Autocrafter recipe by name, for the Crafter.
local function recipeMenu(cfg)
    local all = autocrafterRecipes()
    local text = ask("WHICH RECIPE?", "Type part of its name, then Enter"):lower()
    local found = {}
    for _, r in ipairs(all) do
        if #found < 9 and tostring(r.name):lower():find(text, 1, true) then found[#found + 1] = r end
    end
    if #found == 0 then notice("NO RECIPE MATCHES \"" .. text:upper() .. "\"", colors.orange); return end
    local list = {}
    for _, r in ipairs(found) do
        -- The ingredients in words, not the letter grid.
        local seen, parts = {}, {}
        for _, item in pairs(r.key) do
            if not seen[item] then seen[item] = true; parts[#parts + 1] = engine.pretty(item) end
        end
        table.sort(parts)
        list[#list + 1] = { r.name, table.concat(parts, " + ") }
    end
    local n = choose("WHICH ONE?", list)
    if not n then return end
    local r = found[n]
    local p = addPattern(cfg, { name = r.name, process = "crafting", pattern = r.pattern, key = r.key,
        keep = askKeep("of each ingredient") })
    if p then notice("ADDED: " .. p.name .. "  CRAFT") end
end

-- P: an item from storage and what to do with it, or a ready-made pattern.
-- A maximum for pat: stop once storage holds this many of what it makes. Sets
-- pat.max and pat.makes. false = backed out.
local function askMax(pat, snap)
    local guess = engine.guessResult(pat.item, pat.process)
    local n = choose("STOP AT A MAXIMUM?", {
        { "NO LIMIT", "Process everything (after keep)" },
        { "STOP AT 64" }, { "STOP AT 256" }, { "STOP AT 1,024" }, { "STOP AT 4,096" },
        { "TYPE A NUMBER" },
    })
    if not n then return false end
    if n == 1 then return true end
    local max = ({ nil, 64, 256, 1024, 4096 })[n]
    if n == 6 then
        max = tonumber((ask("STOP AT HOW MANY?", "Of the result, in storage"):gsub("[^%d]", "")))
        if not max or max <= 0 then return true end
    end
    -- Which item counts toward it: the usual result, or one picked from storage.
    local makes = guess
    if guess then
        local c = choose("COUNT WHICH ITEM?", {
            { snap.labels[guess] or engine.pretty(guess), "Stops at " .. amount(max) .. " in storage" },
            { "ANOTHER ITEM", "Pick it from storage" },
        })
        if not c then return false end
        if c == 2 then makes = nil end
    end
    if not makes then
        local text = ask("WHAT DOES IT MAKE?", "Type part of its name, then Enter")
        local _, h = term.getSize()
        local found = engine.search(snap, text, math.min(9, math.floor((h - 3) / 2)))
        local list = {}
        for _, name in ipairs(found) do
            list[#list + 1] = { snap.labels[name] or engine.pretty(name), amount(snap.counts[name]) .. " in storage" }
        end
        local k = #list > 0 and choose("WHICH ONE COUNTS?", list)
        if not k then notice("NOT FOUND: no maximum set", colors.orange); return true end
        makes = found[k]
    end
    pat.max, pat.makes = max, makes
    return true
end

local function addMenu(cfg, snap)
    local how = choose("ADD A PATTERN", {
        { "PICK AN ITEM FROM STORAGE", "Then pick what the factory does" },
        { "READY-MADE", "Raw ores, dusts, alloy, gravel, ..." },
        { "AUTOCRAFTER RECIPE (Crafter)", "Clay, sand, essence, obsidian, ..." },
    })
    if how == 3 then return recipeMenu(cfg) end
    if how == 2 then
        local list = {}
        for _, p in ipairs(presets) do list[#list + 1] = { p.name .. "  " .. engine.BY_KEY[p.process].label, p.about } end
        local n = choose("READY-MADE PATTERNS", list)
        if n then
            local p = addPattern(cfg, presets[n])
            if p then notice("ADDED: " .. p.name) end
        end
        return
    end
    if how ~= 1 then return end
    if not snap then notice("NO RS BRIDGE: can't see storage", colors.red); return end
    local text = ask("WHICH ITEM?", "Type part of its name, then Enter")
    local _, h = term.getSize()
    local found = engine.search(snap, text, math.min(9, math.floor((h - 3) / 2)))
    if #found == 0 then notice("NOTHING IN STORAGE MATCHES \"" .. text:upper() .. "\"", colors.orange); return end
    local list = {}
    for _, name in ipairs(found) do
        list[#list + 1] = { (snap.labels[name] or engine.pretty(name)), amount(snap.counts[name]) .. " in storage" }
    end
    local n = choose("WHICH ONE?", list)
    if not n then return end
    local item = found[n]
    local label = snap.labels[item] or engine.pretty(item)
    local procs = {}
    for _, p in ipairs(engine.PROCESSES) do procs[#procs + 1] = { p.label .. "  (" .. p.machine .. ")" } end
    procs[10] = { "CRAFT  (Crafter)", color = colors.white }
    local k = choose("WHAT SHOULD BE DONE?", procs)
    if not k then return end
    local pat = { item = item, name = label, keep = 0 }
    if k == 10 then
        local shapes = {}
        for _, sh in ipairs(engine.SHAPES) do shapes[#shapes + 1] = { sh.label, sh.about } end
        local sh = choose("HOW MANY " .. label:upper() .. " IN THE GRID?", shapes)
        if not sh then return end
        pat.process, pat.shape = "crafting", engine.SHAPES[sh].key
    else
        pat.process = engine.PROCESSES[k].key
    end
    pat.keep = askKeep(label)
    if pat.process ~= "crafting" and not askMax(pat, snap) then return end
    local p = addPattern(cfg, pat)
    if p then notice("ADDED: " .. p.name .. "  " .. engine.BY_KEY[p.process].label) end
end

-- S: smelt every dust into ingots.
local function smeltMenu(cfg)
    local on = dustSmelter(cfg)
    local list = {
        { "SMELT ALL OF IT", "Every dust a furnace can smelt" },
        { "KEEP 64 OF EACH", "Smelt the rest" },
        { "KEEP 256 OF EACH", "Smelt the rest" },
    }
    if on and not on.off then list[4] = { "TURN IT OFF", "Dusts stay in storage" } end
    local n = choose("SMELT EVERY DUST INTO INGOTS?", list)
    if not n then return end
    setDustSmelter(cfg, ({ 0, 64, 256 })[n])
    notice(n == 4 and "DUST SMELTER OFF" or "DUST SMELTER ON", n == 4 and colors.orange or colors.lime)
end

-- What a build order should hold now: the pattern keeps (storage never goes below
-- them for a build either).
local function reserves(cfg)
    local r = {}
    for _, p in ipairs(cfg.patterns) do
        if p.item and not p.off and (p.keep or 0) > 0 then r[p.item] = math.max(r[p.item] or 0, p.keep) end
    end
    return r
end

-- The plan as lines on the screen: what gets made (white), what's missing (orange).
local function showPlan(title, plan, snap)
    local t = term.current()
    local w, h = t.getSize()
    t.setBackgroundColor(colors.black); t.clear()
    line(t, 1, " " .. title, colors.black, colors.white)
    local lines = build.describe(getBook(), snap, plan)
    local y = 3
    if #lines == 0 then
        line(t, y, " ALREADY IN STORAGE", colors.black, colors.lime); y = y + 1
    end
    for i, l in ipairs(lines) do
        if y > h - 2 then
            line(t, y - 1, " + " .. (#lines - i + 2) .. " more steps", colors.lightGray)
            break
        end
        if l.kind == "need" then line(t, y, " " .. l.text, colors.black, colors.orange)
        else line(t, y, " " .. l.text, colors.white) end
        y = y + 1
    end
    return lines
end

-- B: build something. Pick it from the recipe book, say how many more, see the
-- plan, start it.
local function buildMenu(cfg, snap)
    local bk = getBook()
    if not bk then notice("RECIPE BOOK MISSING: install again", colors.red); return end
    if not snap then notice("NO RS BRIDGE: can't see storage", colors.red); return end
    local text = ask("BUILD WHAT?", "Type part of its name, then Enter")
    if text:gsub("%s", "") == "" then return end
    local _, h = term.getSize()
    local found = build.find(bk, snap, text, math.min(9, math.floor((h - 3) / 2)))
    if #found == 0 then notice("NO RECIPE FOR \"" .. text:upper() .. "\"", colors.orange); return end
    local list = {}
    for _, item in ipairs(found) do
        list[#list + 1] = { build.label(bk, snap, item), amount(snap.counts[item] or 0) .. " in storage" }
    end
    local n = choose("WHICH ONE?", list)
    if not n then return end
    local item = found[n]
    local label = build.label(bk, snap, item)
    local k = choose("HOW MANY MORE " .. label:upper() .. "?", {
        { "1" }, { "2" }, { "4" }, { "8" }, { "16" }, { "64" }, { "TYPE A NUMBER" },
    })
    if not k then return end
    local more = ({ 1, 2, 4, 8, 16, 64 })[k]
    if k == 7 then
        more = tonumber((ask("HOW MANY MORE?", "On top of what storage has"):gsub("[^%d]", "")))
        if not more or more <= 0 then return end
    end
    local target = (snap.counts[item] or 0) + more
    local plan = build.plan({ book = bk, snap = snap, reserve = reserves(cfg) }, item, target)
    local t = term.current()
    local _, hh = t.getSize()
    showPlan("BUILD " .. amount(more) .. " " .. label:upper(), plan, snap)
    local missing = #plan.missingList > 0
    line(t, hh, missing and " 1 START (waits for what's missing)  other key: back"
        or " 1 START   any other key: back", colors.black, colors.yellow)
    local _, ch = os.pullEvent("char")
    if ch ~= "1" then return end
    for i = #cfg.builds, 1, -1 do if cfg.builds[i].done then table.remove(cfg.builds, i) end end
    cfg.builds[#cfg.builds + 1] = { item = item, target = target, name = label, more = more }
    save(cfg)
    notice("BUILDING " .. amount(more) .. " " .. label)
end

-- D: delete a build order or a pattern.
local function deleteMenu(cfg)
    if #cfg.patterns == 0 and #cfg.builds == 0 then return end
    local list, what = {}, {}
    for i, b in ipairs(cfg.builds) do
        if #list < 9 then
            list[#list + 1] = { "BUILD " .. (b.name or engine.pretty(b.item)), color = colors.white }
            what[#list] = { builds = i }
        end
    end
    for i, p in ipairs(cfg.patterns) do
        if #list < 9 then
            list[#list + 1] = { p.name .. "  " .. engine.BY_KEY[p.process].label }
            what[#list] = { patterns = i }
        end
    end
    local n = choose("DELETE WHICH ONE?", list)
    if n then
        local w = what[n]
        if w.builds then
            local b = table.remove(cfg.builds, w.builds)
            save(cfg)
            notice("STOPPED BUILDING: " .. (b.name or engine.pretty(b.item)), colors.orange)
        else
            local p = table.remove(cfg.patterns, w.patterns)
            save(cfg)
            notice("DELETED: " .. p.name, colors.orange)
        end
    end
end

---------------------------------------------------------------- commands

local function say(text, color)
    if term.isColor() and color then term.setTextColor(color) end
    print(text)
    term.setTextColor(colors.white)
end

local function showPatterns(cfg)
    say(#cfg.patterns .. " patterns", colors.yellow)
    for i, p in ipairs(cfg.patterns) do
        say(i .. " " .. p.name .. "  " .. engine.BY_KEY[p.process].label
            .. (p.keep > 0 and ("  keep " .. amount(p.keep)) or "") .. (p.max and ("  max " .. amount(p.max)) or "")
            .. (p.off and "  (OFF)" or ""))
    end
end

local function command(args)
    local cfg = load()
    local verb = args[1]
    if verb == "list" then
        showPatterns(cfg)
    elseif verb == "load" then
        if not args[2] then
            for i, p in ipairs(presets) do say(i .. " " .. p.name, colors.yellow); say("   " .. p.about) end
            say("Type: process load NUMBER", colors.yellow)
            return
        end
        local p = fromPreset(table.concat(args, " ", 2))
        local c = p and addPattern(cfg, p)
        if c then say("Added: " .. c.name, colors.lime) else say("No such preset", colors.red) end
    elseif verb == "add" then
        say("Paste one pattern (or a list) as JSON, then Enter:", colors.yellow)
        local v = textutils.unserializeJSON(read() or "")
        if type(v) ~= "table" then say("That isn't JSON", colors.red); return end
        local added = 0
        for _, p in ipairs((#v > 0) and v or { v }) do
            local good, why = addPattern(cfg, p)
            if good then added = added + 1 else say(why, colors.red) end
        end
        say("Added " .. added .. " patterns", colors.lime)
    elseif verb == "remove" or verb == "off" or verb == "on" then
        local n = tonumber(args[2])
        local p = n and cfg.patterns[n]
        if not p then say("Which one? process " .. verb .. " NUMBER", colors.red); showPatterns(cfg); return end
        if verb == "remove" then table.remove(cfg.patterns, n); say("Removed: " .. p.name, colors.lime)
        else p.off = (verb == "off") or nil; say(p.name .. ": " .. verb:upper(), colors.lime) end
        save(cfg)
    elseif verb == "max" then
        local n, m = tonumber(args[2]), tonumber(args[3])
        local p = n and cfg.patterns[n]
        if not p or not m then say("process max NUMBER AMOUNT  (0 = no limit)", colors.red); showPatterns(cfg); return end
        if m <= 0 then p.max, p.makes = nil, nil
        else
            p.max = math.floor(m)
            p.makes = p.makes or (p.item and engine.guessResult(p.item, p.process)) or nil
        end
        save(cfg)
        say(p.name .. ": " .. (p.max and ("max " .. amount(p.max) .. (p.makes and (" " .. engine.pretty(p.makes)) or "")) or "no limit"), colors.lime)
    elseif verb == "smelt" then
        local word = (args[2] or "0"):lower()
        local keep = tonumber(word)
        if not keep and word ~= "off" then say("process smelt [KEEP]  or  process smelt off", colors.red); return end
        setDustSmelter(cfg, keep and math.max(0, math.floor(keep)))
        say(keep and ("Dust smelter ON" .. (keep > 0 and (", keeps " .. amount(keep) .. " of each dust") or "")) or "Dust smelter OFF", colors.lime)
    elseif verb == "factories" or verb == "machines" then
        local found = engine.discover(peripheral)
        say("RS Bridge: " .. (found.bridge or "NOT FOUND"), found.bridge and colors.lime or colors.red)
        for _, p in ipairs(engine.PROCESSES) do
            local list = found.factories[p.key] or {}
            say(p.label .. ": " .. (#list > 0 and table.concat(list, ", ") or "NONE"), #list > 0 and colors.white or colors.red)
        end
        local fl = {}
        for name, kind in pairs(found.furnaces) do fl[#fl + 1] = name .. " (" .. kind .. ")" end
        table.sort(fl)
        say("FURNACES: " .. (#fl > 0 and table.concat(fl, ", ") or "none"))
        say("CRAFTER: " .. (#found.crafters > 0 and table.concat(found.crafters, ", ") or "none"))
        say("REDSTONE RELAY: " .. (#found.relays > 0 and table.concat(found.relays, ", ") or "none"))
    elseif verb == "empty" then
        -- Takes everything finished out of every factory now, and says what it saw.
        local found = engine.discover(peripheral)
        local b = found.bridge and peripheral.wrap(found.bridge)
        if not b then say("RS Bridge: NOT FOUND", colors.red); return end
        local mover = moverFor(found, b, function(why) say(why, colors.red) end)
        local state = { patterns = cfg.patterns, factories = found.factories, furnaces = found.furnaces,
            mover = mover, snap = engine.snapshot(b), wrap = peripheral.wrap }
        local back, report = engine.collect(state)
        for _, r in ipairs(report) do
            local how = r.mekanism and "outputs" or (r.slots and "slots" or "CAN'T SEE INSIDE")
            say(r.name, colors.yellow)
            say("  sees " .. r.sees .. " (" .. how .. "), " .. r.back .. " back", r.back > 0 and colors.lime or colors.white)
        end
        say(back .. " items back into storage", back > 0 and colors.lime or colors.white)
    elseif verb == "build" or verb == "plan" then
        -- process build steel casing 4   /   process plan mekanism:steel_casing 4
        local n = tonumber(args[#args])
        local words = table.concat(args, " ", 2, n and #args - 1 or #args)
        local bk = getBook()
        if not bk then say("Recipe book missing: install again", colors.red); return end
        local found = engine.discover(peripheral)
        local b = found.bridge and peripheral.wrap(found.bridge)
        local snap = b and engine.snapshot(b) or { counts = {}, labels = {}, tags = {} }
        if not b then say("No RS Bridge: planning as if storage were empty", colors.orange) end
        local hits = build.find(bk, snap, words, 5)
        if words == "" or #hits == 0 then say("No recipe for \"" .. words .. "\". process " .. verb .. " NAME [N]", colors.red); return end
        local item = hits[1]
        for _, h in ipairs(hits) do if h == words then item = h end end
        local label = build.label(bk, snap, item)
        local more = math.max(1, math.floor(n or 1))
        local target = (snap.counts[item] or 0) + more
        local plan = build.plan({ book = bk, snap = snap, reserve = reserves(cfg) }, item, target)
        say((verb == "plan" and "Plan: " or "Building ") .. more .. " " .. label .. " (" .. item .. ")", colors.yellow)
        for _, l in ipairs(build.describe(bk, snap, plan)) do
            say("  " .. l.text, l.kind == "need" and colors.orange or colors.white)
        end
        if verb == "build" then
            cfg.builds[#cfg.builds + 1] = { item = item, target = target, name = label, more = more }
            save(cfg)
            say("Added. It runs when process is running.", colors.lime)
        end
    elseif verb == "builds" then
        say(#cfg.builds .. " build orders", colors.yellow)
        for i, b in ipairs(cfg.builds) do
            say(i .. " " .. (b.name or b.item) .. ": have " .. amount(b.target) .. " in storage")
        end
    elseif verb == "cancel" then
        local n = tonumber(args[2])
        local b = n and cfg.builds[n]
        if not b then say("Which one? process cancel NUMBER", colors.red); return end
        table.remove(cfg.builds, n)
        save(cfg)
        say("Stopped building: " .. (b.name or b.item), colors.lime)
    elseif verb == "unclog" then
        -- Short piles that can never finish (2 raw iron in an enricher): out, now.
        local bk = getBook()
        local found = engine.discover(peripheral)
        local b = found.bridge and peripheral.wrap(found.bridge)
        if not b then say("RS Bridge: NOT FOUND", colors.red); return end
        if not bk then say("Recipe book missing: install again", colors.red); return end
        local state = { factories = found.factories, furnaces = found.furnaces, wrap = peripheral.wrap,
            mover = moverFor(found, b, function(why) say(why, colors.red) end), snap = engine.snapshot(b),
            minIn = build.minIn(bk), unclogNow = true, memory = {} }
        local back, report = engine.unclog(state)
        for _, r in ipairs(report) do
            say(r.name .. ": " .. r.had .. " " .. engine.pretty(r.item) .. " (needs " .. r.per .. "), " .. r.n .. " back",
                r.n > 0 and colors.lime or colors.orange)
        end
        say(back .. " items back into storage", back > 0 and colors.lime or colors.white)
    else
        say("process, process list, load, add, remove N, off N, on N, max N AMOUNT, smelt [KEEP], factories, empty,", colors.yellow)
        say("  build NAME [N], plan NAME [N], builds, cancel N, unclog", colors.yellow)
    end
end

---------------------------------------------------------------- running

local function run()
    local cfg = load()
    local batch, wait = tonumber(cfg.batch) or 16, tonumber(cfg.wait) or 5
    local found, mover, bridge, snap = { factories = {}, count = 0, crafters = {}, relays = {}, furnaces = {} }, nil, nil, nil
    -- What the furnaces taught us (items a Smoker won't take, ...), kept between rounds.
    local memory = { refuse = {}, seen = {} }
    -- BUILD's memory (what is on its way) and what it gave the factories last round.
    local buildMemory, feeds = {}, {}
    local minIn
    local fuelOK = true
    local pulse
    local function rediscover()
        found = engine.discover(peripheral)
        local b = found.bridge and peripheral.wrap(found.bridge)
        if b ~= bridge then bridge = b; mover = b and engine.mover(b, function() end) end
        if mover then mover.layouts = engine.layouts(found, peripheral) end
        -- Redstone for the Crafter: the computer's own side, or the Redstone Relays found.
        pulse = engine.pulser({ redstone = redstone, wrap = peripheral.wrap, sleep = sleep, relays = found.relays })
    end
    rediscover()
    local monitorRows = {}
    local function screens()
        local view = { bridge = found.bridge, factories = found.factories, patterns = cfg.patterns, help = true,
            furnaces = found.furnaces, fuelOK = fuelOK, builds = cfg.builds }
        draw(term.current(), view)
        view.help = false
        for _, name in ipairs(peripheral.getNames()) do
            if peripheral.getType(name) == "monitor" then
                local mon = peripheral.wrap(name)
                sizeMonitor(mon, 4 + 2 * #cfg.patterns + 2 * #cfg.builds + (#cfg.builds > 0 and 1 or 0))
                monitorRows[name] = draw(mon, view)
            end
        end
    end
    local function toggle(n)
        local p = cfg.patterns[n]
        if not p then return end
        p.off = not p.off or nil
        p.status = p.off and "OFF" or "WAITING"
        save(cfg); screens()
    end
    local rounds = 0
    local timer = os.startTimer(0)
    screens()
    while true do
        local ev, a, b, c = os.pullEvent()
        if ev == "timer" and a == timer then
            rounds = rounds + 1
            if rounds % 6 == 0 then rediscover() end
            snap = bridge and engine.snapshot(bridge) or nil
            if snap then
                local bk = getBook()
                if bk and not minIn then minIn = build.minIn(bk) end
                local state = { patterns = cfg.patterns, factories = found.factories,
                    mover = mover, snap = snap, batch = batch,
                    crafters = found.crafters, pulse = pulse, wrap = peripheral.wrap,
                    furnaces = found.furnaces, memory = memory, minIn = minIn, feeds = feeds,
                    hold = build.holds(cfg.builds) }
                engine.round(state)
                fuelOK = state.fuel ~= false
                if #cfg.builds > 0 and bk then
                    local wasDone = {}
                    for i, o in ipairs(cfg.builds) do wasDone[i] = o.done end
                    local bstate = { book = bk, orders = cfg.builds, memory = buildMemory, snap = snap,
                        factories = found.factories, furnaces = found.furnaces, mover = mover, batch = batch,
                        crafters = found.crafters, pulse = pulse, wrap = peripheral.wrap, clock = os.clock,
                        reserve = reserves(cfg), feeds = {} }
                    -- Furnace memory (items a furnace refuses) is shared with the patterns.
                    bstate.memory.refuse = memory.refuse
                    build.round(bstate)
                    feeds = bstate.feeds
                    local changed = false
                    for i, o in ipairs(cfg.builds) do
                        if o.done and not wasDone[i] then changed = true end
                        for _, d in ipairs(o.doing or {}) do d.label = build.label(bk, snap, d[1]) end
                        for _, m in ipairs(o.missing or {}) do m.label = build.label(bk, snap, m[1]) end
                    end
                    if changed then save(cfg) end
                elseif #cfg.builds > 0 then
                    for _, o in ipairs(cfg.builds) do o.status = "NO BOOK" end
                end
            end
            screens()
            timer = os.startTimer(wait)
        elseif ev == "peripheral" or ev == "peripheral_detach" then
            rediscover(); screens()
        elseif ev == "char" then
            local n = tonumber(a)
            if a == "q" or a == "Q" then break
            elseif a == "p" or a == "P" then
                -- Menus wait for keys only, so the round timer may be lost: restart it.
                addMenu(cfg, snap or (bridge and engine.snapshot(bridge))); screens()
                timer = os.startTimer(0)
            elseif a == "b" or a == "B" then
                buildMenu(cfg, (bridge and engine.snapshot(bridge)) or snap); screens()
                timer = os.startTimer(0)
            elseif a == "s" or a == "S" then
                smeltMenu(cfg); screens()
                timer = os.startTimer(0)
            elseif a == "d" or a == "D" then
                deleteMenu(cfg); screens()
                timer = os.startTimer(0)
            elseif n then
                toggle(n)
            end
        elseif ev == "monitor_touch" then
            -- Tap a pattern on the monitor to turn it on or off.
            local rows = monitorRows[a]
            if rows and rows[c] then toggle(rows[c]) end
        end
    end
    term.setBackgroundColor(colors.black); term.clear(); term.setCursorPos(1, 1)
    say("Mekanism Processing stopped. Type f to start it again.", colors.yellow)
end

local args = { ... }
if #args == 0 then run() else command(args) end
