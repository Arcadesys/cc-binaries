-- turtleos/strategies/crafter/autocraft.lua
-- One Autocrafter for every grid recipe. A Crafting Turtle that never
-- moves: it watches a chest, and crafts any of its patterns as soon as
-- the chest holds enough for one.
--
-- The turtle's patterns live in /autocraft.json, one per line:
--
--   {"name":"Obsidian","pattern":"EEE|E E|EEE","key":{"E":"mysticalagriculture:obsidian_essence"}}
--
--   pattern : the crafting grid as in JEI, rows split by "|", a space
--             for an empty cell. A list of rows works too.
--   key     : what each letter is: an item id, a tag ("#c:ingots/iron"),
--             or a list of either.
--   keep    : letters for tools that survive the craft, like an Infusion
--             Crystal. One goes in, and it goes back to the input chest.
--   compress / into / tiers : a short way to write a compressing chain.
--             {"name":"Cobble","compress":"minecraft:cobblestone",
--              "into":"allthecompressed:cobblestone","tiers":4}
--             makes cobblestone_1x from 9 cobblestone, 2x from 9 1x...
--
-- The same file also holds the sides: input (default front), output
-- (default bottom) and buffer (default top: an EMPTY chest, connected to
-- nothing; every item passes through it, because a turtle can't pick
-- one item out of a chest). The buffer must be top, front or bottom.
--
-- A result that is an ingredient of another pattern goes back into the
-- input chest, so chains run on their own (inferium -> supremium,
-- cobblestone -> 4x). Everything else goes to the output chest.
-- Infusion Crystals only ever go back to the input chest.
--
-- Ready-made configurations (CONFIGS): COMPRESSOR, ESSENCE, ESSENCE
-- TIER-UPS, OBSIDIAN or MY OWN. The first start asks which; "autocraft
-- setup" asks again; the TurtleOS job has it as the "Makes" option.
--
-- Commands (also runs without TurtleOS):
--   autocraft              craft until Ctrl+T (asks what it makes, once)
--   autocraft setup        pick a ready-made configuration
--   autocraft list         the patterns on this turtle
--   autocraft add          paste one line of JSON: a pattern, a list of
--                          patterns, or a whole /autocraft.json
--   autocraft learn        lay one recipe out in the turtle's grid; it
--                          crafts it once and saves the pattern
--   autocraft load SET [words] [1x-9x]   add ready-made patterns
--   autocraft remove       pick a pattern to delete
--   autocraft sides INPUT OUTPUT [BUFFER]

local CONFIG = "/autocraft.json"
local PRESETS = "/turtleos/autocraft_presets.json"
local OLD_RECIPES = "/recipes.lua" -- the old Autocrafter's file, read once
local GRID = { 1, 2, 3, 5, 6, 7, 9, 10, 11 }
local IN_GRID = {}
for _, s in ipairs(GRID) do IN_GRID[s] = true end
local SIDES = { top = true, bottom = true, front = true, back = true, left = true, right = true }
local NEAR = { top = "Up", bottom = "Down", front = "" } -- buffer sides a turtle can suck from

---------------------------------------------------------------- files

local function readFile(path)
    if not fs.exists(path) then return nil end
    local h = fs.open(path, "r")
    if not h then return nil end
    local text = h.readAll()
    h.close()
    return text
end

local function decode(text)
    if type(text) ~= "string" then return nil, "empty" end
    local ok, v = pcall(textutils.unserializeJSON, text)
    if not ok or v == nil then return nil, "not valid JSON" end
    return v
end

local function presets()
    local v = decode(readFile(PRESETS))
    return type(v) == "table" and v or {}
end

-- A preset pattern as it goes into /autocraft.json.
local function clean(p)
    local copy = {}
    for k, v in pairs(p) do
        if k ~= "for" and k ~= "extra" then copy[k] = v end
    end
    return copy
end

-- Ready-made configurations: what a turtle is for. Picking one replaces
-- the turtle's patterns with these preset sets (sides stay).
local CONFIGS = {
    { key = "compressor", title = "COMPRESSOR", line = "All The Compressed blocks, 1x to 4x", sets = { "compress" } },
    { key = "essence", title = "ESSENCE", line = "Essence into items, and up to Supremium", sets = { "essence", "tiers" } },
    { key = "tiers", title = "ESSENCE TIER-UPS", line = "Inferium up to Supremium only", sets = { "tiers" } },
    { key = "obsidian", title = "OBSIDIAN", line = "Obsidian Essence into Obsidian", sets = { "obsidian" } },
    { key = "own", title = "MY OWN", line = "Start empty: paste or learn patterns", sets = {} },
}

local function configNamed(key)
    for _, c in ipairs(CONFIGS) do
        if c.key == key or c.title == key then return c end
    end
end

local function configPatterns(key)
    local list, p = {}, presets()
    for _, set in ipairs(configNamed(key).sets) do
        for _, pat in ipairs(p[set] and p[set].patterns or {}) do
            if not pat.extra then list[#list + 1] = clean(pat) end
        end
    end
    return list
end

local function starter()
    local list = configPatterns("tiers")
    for _, pat in ipairs(configPatterns("obsidian")) do list[#list + 1] = pat end
    return list
end

-- The old Autocrafter's /recipes.lua: a Lua list in the same shape.
local function oldRecipes()
    if not fs.exists(OLD_RECIPES) then return {} end
    local fn = loadfile(OLD_RECIPES, "t", {})
    local ok, list = pcall(fn or error)
    if not ok or type(list) ~= "table" then return {} end
    local out = {}
    for _, r in ipairs(list) do
        if type(r) == "table" and r.name and r.pattern and r.key then
            out[#out + 1] = { name = r.name, pattern = r.pattern, key = r.key, keep = r.keep }
        end
    end
    return out
end

-- Returns the config table and a problem with the file, if any.
local function loadConfig()
    local text = readFile(CONFIG)
    local cfg, err
    if text then
        cfg, err = decode(text)
        if type(cfg) ~= "table" then
            cfg, err = nil, CONFIG .. " is " .. (err or "not a config")
        end
    end
    if not cfg then
        cfg = { patterns = starter() }
        for _, r in ipairs(oldRecipes()) do cfg.patterns[#cfg.patterns + 1] = r end
    end
    if cfg[1] then cfg = { patterns = cfg } end -- a bare list of patterns
    -- CC decodes "[]" as textutils.empty_json_array, which can't be added to.
    local list = {}
    for _, pat in ipairs(type(cfg.patterns) == "table" and cfg.patterns or {}) do list[#list + 1] = pat end
    cfg.patterns = list
    cfg.input = SIDES[cfg.input] and cfg.input or "front"
    cfg.output = SIDES[cfg.output] and cfg.output or "bottom"
    cfg.buffer = NEAR[cfg.buffer] and cfg.buffer or "top"
    return cfg, err
end

-- One pattern per line, so the file is easy to read and edit.
local function saveConfig(cfg)
    local enc = textutils.serializeJSON
    local lines = { "{" }
    for _, k in ipairs({ "config", "input", "output", "buffer" }) do
        if type(cfg[k]) == "string" then lines[#lines + 1] = ("  %q: %q,"):format(k, cfg[k]) end
    end
    for _, k in ipairs({ "wait", "batch" }) do
        if tonumber(cfg[k]) then lines[#lines + 1] = ("  %q: %d,"):format(k, cfg[k]) end
    end
    lines[#lines + 1] = '  "patterns": ['
    for i, p in ipairs(cfg.patterns) do
        lines[#lines + 1] = "    " .. enc(p) .. (i < #cfg.patterns and "," or "")
    end
    lines[#lines + 1] = "  ]"
    lines[#lines + 1] = "}"
    local h = fs.open(CONFIG, "w")
    h.write(table.concat(lines, "\n") .. "\n")
    h.close()
end

-- Switch the turtle to a ready-made configuration. Returns its patterns.
local function applyConfig(key)
    local c = configNamed(key)
    local cfg = loadConfig()
    cfg.patterns = configPatterns(c.key)
    cfg.config = c.key
    saveConfig(cfg)
    return cfg.patterns
end

---------------------------------------------------------------- patterns

local function rows(pattern)
    if type(pattern) == "table" then return pattern end
    if type(pattern) ~= "string" then return nil end
    local out = {}
    for line in (pattern .. "|"):gmatch("([^|]*)|") do out[#out + 1] = line end
    return out
end

-- Turn one pattern from the file into recipes the turtle can craft:
-- { name, cells = { {slot, key} }, key, keep }. A compress line becomes
-- one recipe per tier. Returns the list, or nil and a problem.
local function expand(p)
    if type(p) ~= "table" then return nil, "is not a pattern" end
    local name = type(p.name) == "string" and p.name or "?"
    if p.compress then
        if type(p.compress) ~= "string" or type(p.into) ~= "string" then
            return nil, name .. ": compress needs \"compress\" and \"into\""
        end
        local tiers = math.max(1, math.min(9, math.floor(tonumber(p.tiers) or 4)))
        local out, from = {}, p.compress
        if p.base then
            out[#out + 1] = { compress = from, into = p.into, name = name .. " block" }
            from = p.into
        end
        for n = 1, tiers do
            local into = p.into .. "_" .. n .. "x"
            out[#out + 1] = { compress = from, into = into, name = name .. " " .. n .. "x" }
            from = into
        end
        for i, c in ipairs(out) do
            local cells = {}
            for _, s in ipairs(GRID) do cells[#cells + 1] = { slot = s, key = "X" } end
            out[i] = { name = c.name, cells = cells, key = { X = c.compress }, makes = c.into }
        end
        return out
    end
    local grid = rows(p.pattern)
    if not grid or #grid == 0 or #grid > 3 then return nil, name .. ": needs a pattern of 1 to 3 rows" end
    if type(p.key) ~= "table" then return nil, name .. ": needs a key" end
    local cells = {}
    for r, line in ipairs(grid) do
        if type(line) ~= "string" or #line > 3 then return nil, name .. ": rows are up to 3 cells" end
        for c = 1, #line do
            local ch = line:sub(c, c)
            if ch ~= " " then
                if p.key[ch] == nil then return nil, name .. ": no key for '" .. ch .. "'" end
                cells[#cells + 1] = { slot = (r - 1) * 4 + c, key = ch }
            end
        end
    end
    if #cells == 0 then return nil, name .. ": the pattern is empty" end
    return { { name = name, cells = cells, key = p.key, keep = type(p.keep) == "string" and p.keep or "" } }
end

local function kept(recipe, letter)
    return recipe.keep and recipe.keep:find(letter, 1, true) ~= nil
end

-- Does an item (name plus a way to read its tags) fit a key entry?
local function fits(spec, name, tags)
    if type(spec) == "table" then
        for _, s in ipairs(spec) do
            if fits(s, name, tags) then return true end
        end
        return false
    end
    if type(spec) ~= "string" then return false end
    if spec:sub(1, 1) ~= "#" then return spec == name end
    local t = tags()
    return t[spec:sub(2)] == true
end

local function isCrystal(name)
    return type(name) == "string" and name:find("infusion_crystal", 1, true) ~= nil
end

---------------------------------------------------------------- crafting

-- A crafter for one config. ctx: the TurtleOS job context.
local function newCrafter(cfg, recipes, ctx)
    local input = peripheral.wrap(cfg.input)
    local output = peripheral.wrap(cfg.output)
    local buffer = peripheral.wrap(cfg.buffer)
    local suffix = NEAR[cfg.buffer]
    local suck, drop = turtle["suck" .. suffix], turtle["drop" .. suffix]
    local batch = math.max(1, math.min(64, tonumber(cfg.batch) or 8))
    local wait = math.max(1, tonumber(cfg.wait) or 10)
    local self = {}

    -- Empty the buffer chest into `dest`. True if it ended up empty.
    local function flush(dest)
        for slot in pairs(buffer.list()) do buffer.pushItems(dest, slot) end
        return next(buffer.list()) == nil
    end

    -- Send turtle `slot` to `dest` through the buffer.
    local function send(slot, dest)
        turtle.select(slot)
        drop()
        while not flush(dest) and not ctx.stopping() do
            ctx.wait(wait, (dest == cfg.output and "Output" or "Input") .. " chest is full")
        end
    end

    -- Everything in the turtle and the buffer back to the input chest.
    function self.tidy()
        flush(cfg.input)
        for slot = 1, 16 do
            if turtle.getItemCount(slot) > 0 then
                turtle.select(slot)
                drop()
                flush(cfg.input)
            end
        end
        turtle.select(1)
    end

    -- Is this item an ingredient of any pattern? Then results go back.
    local function needed(name, tags)
        for _, r in ipairs(recipes) do
            for letter, spec in pairs(r.key) do
                if not kept(r, letter) and fits(spec, name, tags) then return true end
            end
        end
        return false
    end

    -- Slots in the input chest that fit a key entry, and their total.
    local function slotsFor(spec, items, tagCache)
        local out, total = {}, 0
        for slot, item in pairs(items) do
            local tags = function()
                if not tagCache[slot] then
                    local d = input.getItemDetail(slot)
                    tagCache[slot] = d and d.tags or {}
                end
                return tagCache[slot]
            end
            if fits(spec, item.name, tags) then
                out[#out + 1] = slot
                total = total + item.count
            end
        end
        table.sort(out)
        return out, total
    end

    -- How many crafts the input chest has room for right now.
    local function possible(r, items, tagCache)
        local uses = {}
        for _, c in ipairs(r.cells) do uses[c.key] = (uses[c.key] or 0) + 1 end
        local n = math.huge
        for letter, count in pairs(uses) do
            local _, total = slotsFor(r.key[letter], items, tagCache)
            if kept(r, letter) then
                if total < count then return 0 end
            else
                n = math.min(n, math.floor(total / count))
            end
        end
        return n == math.huge and 0 or n
    end

    -- Fill the grid for `n` crafts. Returns how many every cell has.
    local function fill(r, n)
        local tagCache = {}
        local filled = n
        for _, c in ipairs(r.cells) do
            local tool = kept(r, c.key)
            local need = tool and 1 or n
            for _, slot in ipairs((slotsFor(r.key[c.key], input.list(), tagCache))) do
                if need <= 0 then break end
                local moved = input.pushItems(cfg.buffer, slot, need) or 0
                if moved > 0 then
                    turtle.select(c.slot)
                    suck(moved)
                    need = need - moved
                end
            end
            local have = turtle.getItemCount(c.slot)
            if have == 0 then return nil, "couldn't get the items for it" end
            if not tool then filled = math.min(filled, have) end
        end
        for slot = 1, 16 do
            if not IN_GRID[slot] and turtle.getItemCount(slot) > 0 then
                return nil, "the buffer chest must start empty"
            end
        end
        return filled
    end

    -- One try at a recipe. True if it crafted.
    local function try(r, items)
        local n = math.min(batch, possible(r, items, {}))
        if n <= 0 then return false end
        ctx.status("Crafting " .. r.name)
        local got, why = fill(r, n)
        local crafted = false
        if not got then
            ctx.log(r.name .. ": " .. why)
        elseif turtle.craft(got) then
            crafted = true
            ctx.count(r.name, got)
            for slot = 1, 16 do
                local d = turtle.getItemDetail(slot, true)
                if d then
                    local tags = function() return d.tags or {} end
                    local home = isCrystal(d.name) or needed(d.name, tags)
                    send(slot, home and cfg.input or cfg.output)
                end
            end
        else
            ctx.log(r.name .. " didn't craft. Check its pattern in JEI.")
            r.broken = true
        end
        self.tidy()
        return crafted
    end

    -- One pass over every pattern. Returns crafted?, patterns still working.
    function self.round()
        local crafted, working = false, 0
        if next(buffer.list()) and not flush(cfg.input) then
            ctx.wait(wait, "Input chest is full")
            return false, #recipes
        end
        for _, r in ipairs(recipes) do
            if ctx.stopping() then break end
            if not r.broken then
                working = working + 1
                if try(r, input.list()) then crafted = true end
            end
        end
        return crafted, working
    end

    self.wait = wait
    return self
end

-- Every recipe in the config, and the problems found.
local function recipesOf(cfg)
    local out, problems = {}, {}
    for i, p in ipairs(cfg.patterns) do
        local list, err = expand(p)
        if list then
            for _, r in ipairs(list) do out[#out + 1] = r end
        else
            problems[#problems + 1] = "#" .. i .. " " .. err
        end
    end
    return out, problems
end

-- What's missing around the turtle, or nil.
local function missing(cfg)
    if type(turtle) ~= "table" or type(turtle.craft) ~= "function" then
        return "This turtle has no crafting table. Craft a turtle with a crafting table."
    end
    local function inv(side)
        local p = peripheral.wrap(side)
        return p and p.list and p.pushItems
    end
    if not inv(cfg.input) then return "No INPUT chest (" .. cfg.input .. ")." end
    if not inv(cfg.buffer) then return "No empty BUFFER chest (" .. cfg.buffer .. ")." end
    if not inv(cfg.output) then return "No OUTPUT chest (" .. cfg.output .. ")." end
end

local function run(ctx, opts)
    local pick = opts and opts.config and configNamed(opts.config)
    if pick then
        local cfg = loadConfig()
        if cfg.config ~= pick.key then
            applyConfig(pick.key)
            ctx.log("Set up as " .. pick.title)
        end
    end
    local cfg, fileErr = loadConfig()
    if fileErr then error(fileErr .. ". Fix it with: edit " .. CONFIG, 0) end
    local why = missing(cfg)
    if why then error(why, 0) end
    local recipes, problems = recipesOf(cfg)
    for _, p in ipairs(problems) do ctx.log(p) end
    if #recipes == 0 then error("No patterns. Add some: autocraft load tiers, or autocraft add", 0) end
    local crafter = newCrafter(cfg, recipes, ctx)
    crafter.tidy()
    while not ctx.stopping() do
        local crafted, working = crafter.round()
        if working == 0 and not ctx.stopping() then
            error("No pattern crafted. Check them with: autocraft list", 0)
        end
        if not crafted and not ctx.stopping() then ctx.wait(crafter.wait, "Waiting for items") end
    end
    crafter.tidy()
    return "Stopped"
end

local job = {
    title = "Autocrafter",
    summary = "Crafts any saved pattern when it can",
    description = "Needs a Crafting Turtle. Watches a chest, and whenever it holds enough for one of the turtle's patterns, crafts it. Patterns live in /autocraft.json. Ready-made sets: essence tier-ups, obsidian, Mystical Agriculture essence and All The Compressed blocks. Add your own by pasting JSON (autocraft add) or by showing it once (autocraft learn).",
    setup = {
        "1. Craft a turtle with a crafting table. It needs no fuel and never moves.",
        "2. INPUT chest in FRONT. Pipe or export ingredients into it.",
        "3. An EMPTY chest ON TOP. Connect nothing to it.",
        "4. OUTPUT chest BELOW. Pipe results out of it.",
        "5. Pick what it makes: COMPRESSOR, ESSENCE, ESSENCE TIER-UPS or OBSIDIAN, or Saved patterns for your own.",
        "To add your own, exit to the shell: autocraft add (paste JSON) or autocraft learn.",
        "See them with: autocraft list",
    },
    options = {
        { key = "config", label = "Makes", type = "choice", default = "Saved patterns",
          choices = { "Saved patterns", "COMPRESSOR", "ESSENCE", "ESSENCE TIER-UPS", "OBSIDIAN" } },
    },
    repeats = true,
    run = function(opts, ctx) return run(ctx, opts) end,
}

-- Loaded by TurtleOS (require passes the module name): be a job.
local MODULE = ...
if type(MODULE) == "string" and MODULE:find("strategies", 1, true) then return job end

---------------------------------------------------------------- program

local W, H = term.getSize()

local function show(title, lines, color)
    term.setBackgroundColor(colors.black)
    term.clear()
    term.setCursorPos(1, 1)
    term.setBackgroundColor(color or colors.blue)
    term.setTextColor(colors.white)
    term.clearLine()
    term.write(" " .. title)
    term.setBackgroundColor(colors.black)
    local y = 3
    for _, l in ipairs(lines) do
        local text, c = l, colors.white
        if type(l) == "table" then text, c = l[1], l[2] end
        term.setTextColor(c)
        for part in tostring(text):gmatch("[^\n]+") do
            while #part > 0 and y <= H do
                term.setCursorPos(2, y)
                term.write(part:sub(1, W - 2))
                part = part:sub(W - 1)
                y = y + 1
            end
        end
    end
    term.setTextColor(colors.white)
    term.setCursorPos(1, math.min(y + 1, H))
end

local function say(text, color)
    term.setTextColor(color or colors.white)
    print(text)
    term.setTextColor(colors.white)
end

local function ask(question)
    say(question, colors.yellow)
    term.write("> ")
    return read()
end

local function listCmd()
    local cfg, err = loadConfig()
    if err then say(err, colors.red) end
    say(("%d patterns. In: %s  Out: %s  Buffer: %s"):format(#cfg.patterns, cfg.input, cfg.output, cfg.buffer), colors.yellow)
    local _, problems = recipesOf(cfg)
    local lines = {}
    for i, p in ipairs(cfg.patterns) do
        local extra = p.compress and (" 1x-" .. (p.tiers or 4) .. "x") or ""
        lines[#lines + 1] = ("%2d %s%s"):format(i, tostring(p.name or "?"), extra)
    end
    textutils.pagedPrint(table.concat(lines, "\n"))
    for _, p in ipairs(problems) do say(p, colors.red) end
end

-- Add patterns to the config. Returns how many.
local function addAll(list)
    local cfg = loadConfig()
    local n = 0
    for _, p in ipairs(list) do
        local ok, err = expand(p)
        if ok then
            -- Same name replaces the old one.
            local at = #cfg.patterns + 1
            for i, q in ipairs(cfg.patterns) do
                if q.name == p.name then at = i end
            end
            cfg.patterns[at] = p
            n = n + 1
        else
            say(err, colors.red)
        end
    end
    if n > 0 then saveConfig(cfg) end
    return n
end

local function addCmd()
    show("AUTOCRAFT: ADD", {
        "Paste one line of JSON:",
        { "a pattern, a [list], or a whole", colors.lightGray },
        { "/autocraft.json to copy a turtle.", colors.lightGray },
    })
    local v, err = decode(read())
    if type(v) ~= "table" then say("That isn't JSON: " .. tostring(err), colors.red) return end
    if v.patterns then
        local cfg = loadConfig()
        local yes = ask(("Replace all %d patterns and the sides? y/n"):format(#cfg.patterns))
        if yes:lower():sub(1, 1) ~= "y" then say("Nothing changed.") return end
        local new = { patterns = {}, input = v.input, output = v.output, buffer = v.buffer, wait = v.wait, batch = v.batch }
        for k, val in pairs(new) do cfg[k] = val end
        saveConfig(cfg)
        say(("Saved. %d patterns now."):format(addAll(v.patterns)), colors.lime)
        return
    end
    local list = v[1] and v or { v }
    say(("Added %d. See them: autocraft list"):format(addAll(list)), colors.lime)
end

local function learnCmd()
    if not (turtle and turtle.craft) then say("This needs a Crafting Turtle.", colors.red) return end
    local letters, used, key, count, lines = "ABCDEFGHI", {}, {}, 0, {}
    for r = 1, 3 do
        local line = ""
        for c = 1, 3 do
            local d = turtle.getItemDetail((r - 1) * 4 + c)
            if d then
                if not used[d.name] then
                    count = count + 1
                    used[d.name] = letters:sub(count, count)
                    key[used[d.name]] = d.name
                end
                line = line .. used[d.name]
            else
                line = line .. " "
            end
        end
        lines[r] = line
    end
    local pattern = table.concat(lines, "|")
    if count == 0 then
        show("AUTOCRAFT: LEARN", {
            "Put ONE of each ingredient in the",
            "turtle's grid, in the recipe's shape:",
            { "the left 3x3 of its inventory.", colors.yellow },
            "Then run: autocraft learn",
        })
        return
    end
    for s = 1, 16 do
        if not IN_GRID[s] and turtle.getItemCount(s) > 0 then
            say("Empty the slots outside the 3x3 grid first.", colors.red)
            return
        end
    end
    turtle.select(16)
    if not turtle.craft(1) then say("That isn't a recipe. Check it in JEI.", colors.red) return end
    local made = turtle.getItemDetail(16, true)
    local default = made and (made.displayName or made.name) or "My recipe"
    local name = ask("Name it (Enter for " .. default .. "):")
    if name == "" then name = default end
    local p = { name = name, pattern = pattern, key = key }
    -- A tool still in the grid (an Infusion Crystal) is kept.
    for l, item in pairs(key) do
        if isCrystal(item) then p.keep = (p.keep or "") .. l end
    end
    addAll({ p })
    say("Saved " .. name .. ": " .. pattern, colors.lime)
    say("Take the crafted item from slot 16.", colors.lightGray)
end

local function loadCmd(args)
    local sets = presets()
    local set = args[2]
    if not set or not sets[set] then
        local lines = { { "autocraft load SET [words] [4x]", colors.yellow } }
        for _, k in ipairs({ "tiers", "obsidian", "essence", "compress" }) do
            if sets[k] then lines[#lines + 1] = { k .. ": " .. sets[k].about, colors.white } end
        end
        show("AUTOCRAFT: LOAD", lines)
        return
    end
    local words, tiers = {}, nil
    for i = 3, #args do
        local t = args[i]:match("^([1-9])x$")
        if t then tiers = tonumber(t) else words[args[i]:lower()] = true end
    end
    local list = {}
    for _, p in ipairs(sets[set].patterns) do
        local name = tostring(p.name):lower():gsub(" ", "_")
        local pick
        if next(words) then
            pick = words[name] or (words[p["for"] or ""] and not p.extra)
        else
            pick = not p.extra
        end
        if pick then
            local copy = clean(p)
            if tiers and copy.compress then copy.tiers = tiers end
            list[#list + 1] = copy
        end
    end
    if #list == 0 then say("Nothing in " .. set .. " matches those words.", colors.red) return end
    say(("Added %d patterns from %s."):format(addAll(list), set), colors.lime)
end

local function removeCmd(args)
    local cfg = loadConfig()
    local n = tonumber(args[2])
    if not n then
        listCmd()
        n = tonumber(ask("Number to remove (Enter to cancel):"))
    end
    if not n or not cfg.patterns[n] then say("Nothing removed.") return end
    local p = table.remove(cfg.patterns, n)
    saveConfig(cfg)
    say("Removed " .. tostring(p.name), colors.lime)
end

local function sidesCmd(args)
    local cfg = loadConfig()
    local i, o, b = args[2], args[3], args[4] or cfg.buffer
    if not (SIDES[i or ""] and SIDES[o or ""] and NEAR[b]) then
        say("autocraft sides INPUT OUTPUT [BUFFER]", colors.yellow)
        say("Sides: front back left right top bottom. The buffer must be top, front or bottom.")
        return
    end
    cfg.input, cfg.output, cfg.buffer = i, o, b
    saveConfig(cfg)
    say(("Input %s, output %s, buffer %s."):format(i, o, b), colors.lime)
end

-- A full-screen menu of coloured bands. Tap one or type its number.
local function pickConfig()
    while true do
        term.setBackgroundColor(colors.black)
        term.clear()
        term.setCursorPos(1, 1)
        term.setBackgroundColor(colors.yellow)
        term.setTextColor(colors.black)
        term.clearLine()
        term.write(" WHAT DOES THIS TURTLE MAKE?")
        local each = math.max(1, math.min(2, math.floor((H - 3) / #CONFIGS)))
        local BACK = { colors.orange, colors.green, colors.lightBlue, colors.purple, colors.gray }
        local spots = {}
        for n, c in ipairs(CONFIGS) do
            local y = 2 + (n - 1) * each + 1
            term.setBackgroundColor(BACK[n])
            term.setTextColor(colors.white)
            term.setCursorPos(1, y) term.clearLine() term.write(" " .. n .. "  " .. c.title)
            if each >= 2 then term.setCursorPos(1, y + 1) term.clearLine() term.write("    " .. c.line) end
            spots[#spots + 1] = { y, y + each - 1, c.key }
        end
        term.setBackgroundColor(colors.black)
        term.setTextColor(colors.white)
        while true do
            local e, a, _, yy = os.pullEvent()
            if e == "mouse_click" then
                for _, sp in ipairs(spots) do
                    if yy >= sp[1] and yy <= sp[2] then return sp[3] end
                end
            elseif e == "char" and CONFIGS[tonumber(a) or 0] then
                return CONFIGS[tonumber(a)].key
            elseif e == "term_resize" then
                W, H = term.getSize()
                break
            end
        end
    end
end

local function setupCmd()
    local key = pickConfig()
    local list = applyConfig(key)
    show("AUTOCRAFTER", {
        { "Set up as " .. configNamed(key).title, colors.lime },
        ("%d patterns."):format(#list),
        "",
        { "Add more: autocraft add", colors.lightGray },
        { "See them: autocraft list", colors.lightGray },
    })
end

-- The crafting screen: big, plain words, refreshed as it works.
local function runProgram()
    local made, total, now, last = {}, 0, "Starting", "-"
    local stopping = false
    -- Sleep, but Ctrl+T stops cleanly (the turtle puts items back first).
    local function pause(seconds)
        local timer = os.startTimer(seconds)
        while true do
            local ev = { os.pullEventRaw() }
            if ev[1] == "terminate" then stopping = true return end
            if ev[1] == "timer" and ev[2] == timer then return end
        end
    end
    local function draw()
        local cfg = loadConfig()
        show("AUTOCRAFTER", {
            { now, colors.yellow },
            "",
            { "Made: " .. total, colors.lime },
            "Last: " .. last,
            "",
            { ("In %s, out %s, buffer %s"):format(cfg.input, cfg.output, cfg.buffer), colors.lightGray },
            { "Hold Ctrl+T to stop.", colors.lightGray },
        })
    end
    local ctx = {
        status = function(t) now = t draw() end,
        log = function(t) last = t draw() end,
        count = function(name, n)
            made[name] = (made[name] or 0) + n
            total = total + n
            last = name .. " x" .. n
            draw()
        end,
        stopping = function() return stopping end,
        wait = function(seconds, label)
            now = label
            draw()
            pause(seconds)
        end,
    }
    -- First start: ask what this turtle makes.
    if not fs.exists(CONFIG) then applyConfig(pickConfig()) end
    -- Not set up yet: say what's missing, look again every 5 seconds.
    while true do
        local cfg, err = loadConfig()
        local why = err and (err .. ". Fix it: edit " .. CONFIG) or missing(cfg)
        if not why then break end
        show("AUTOCRAFTER: SET UP", {
            { why, colors.red },
            "",
            "INPUT chest in front, EMPTY chest",
            "on top, OUTPUT chest below.",
            { "Patterns: autocraft list", colors.lightGray },
            { "Hold Ctrl+T to stop.", colors.lightGray },
        })
        pause(5)
        if stopping then return end
    end
    draw()
    local ok, result = pcall(run, ctx)
    show(ok and "AUTOCRAFTER: STOPPED" or "AUTOCRAFTER: PROBLEM", {
        { tostring(result), ok and colors.white or colors.red },
        { "Made: " .. total, colors.lime },
    }, ok and colors.blue or colors.red)
end

local args = { ... }
local cmd = args[1]
if cmd == nil or cmd == "run" then
    runProgram()
elseif cmd == "list" then
    listCmd()
elseif cmd == "add" then
    addCmd()
elseif cmd == "learn" then
    learnCmd()
elseif cmd == "load" then
    loadCmd(args)
elseif cmd == "remove" then
    removeCmd(args)
elseif cmd == "setup" then
    setupCmd()
elseif cmd == "sides" then
    sidesCmd(args)
else
    say("autocraft [setup | list | add | learn | load | remove | sides]", colors.yellow)
end
