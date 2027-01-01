-- BUILD: works backwards from something you want and makes what's missing.
--
-- Ask for 4 Steel Casings and it looks in storage, then in the recipe book
-- (recipes.lua, from Mekanism's and Minecraft's own recipe files) for how to make
-- whatever isn't there, all the way down: steel casing <- steel ingots + osmium +
-- glass, steel ingot <- iron + enriched carbon (INFUSE), enriched carbon <- coal
-- (ENRICH), glass <- sand (SMELT). Then each round it starts every step whose
-- ingredients are in storage now: grid recipes in the Crafter, the rest in the
-- Mekanism factories (and furnaces for smelting). Results come back into storage,
-- and the next round carries on from there.
--
-- An order is "have at least N of this item in storage"; it is DONE when storage
-- holds N. Nothing is ever taken below what a pattern keeps, and essences always
-- keep a full stack (64) behind.
--
-- No screen, no keys here: process.lua draws it. Everything is plain tables so the
-- tests can run it outside Minecraft.
local B = {}

local engine -- set by B.setup (engine.lua), to move items and run the Crafter

function B.setup(eng) engine = eng end

-- An essence (Mystical Agriculture and friends) always keeps 64 in storage.
B.ESSENCE_KEEP = 64
local MAX_DEPTH = 12
B.PENDING_SECONDS = 120

---------------------------------------------------------------- the book

-- The book, indexed once: by = { item = {recipes} }, plus tags, chem, names.
function B.index(book)
    if book.by then return book end
    book.by = {}
    for i, r in ipairs(book.recipes or {}) do
        r.id = i
        local list = book.by[r.o] or {}
        book.by[r.o] = list
        list[#list + 1] = r
    end
    book.tags = book.tags or {}
    book.chem = book.chem or {}
    book.names = book.names or {}
    return book
end

-- Loads recipes.lua from beside this file (or path). nil if missing.
function B.load(path)
    local ok, book = pcall(dofile, path)
    if ok and type(book) == "table" then return B.index(book) end
    return nil
end

-- Raw ore of any mod, by its ID: mekanism:raw_tin, alltheores:raw_osmium. Not a
-- block of it.
local function isRawOre(item)
    local id = tostring(item):match("^[%w_%.%-]+:(.+)$") or tostring(item)
    return id:match("^raw_.") ~= nil and not id:match("_block$") and not id:match("^raw_block")
end

-- For whole recipes and unclogging: function(process, item, snap) -> the smallest
-- pile any recipe of that factory takes of item as its main input (3 for raw ore in
-- an Enriching Factory), or nil when the book has no recipe for it there.
-- The book only lists Mekanism's and vanilla's items, so another mod's are matched
-- by the tags storage shows for them (snap), and any other raw ore counts as an
-- ordinary one.
function B.minIn(book)
    local min, tagMin, raw = {}, {}, {}
    local function least(t, k, n) if not t[k] or n < t[k] then t[k] = n end end
    for _, r in ipairs(book.recipes or {}) do
        local first = r.i and r.i[1]
        if first and r.v ~= "crafting" then
            local per = min[r.v] or {}
            min[r.v] = per
            local tag = first[1]:match("^#(.+)$")
            if tag then
                tagMin[r.v] = tagMin[r.v] or {}
                least(tagMin[r.v], tag, first[2])
                if tag:match("^c:raw_materials/") then least(raw, r.v, first[2]) end
            end
            for _, it in ipairs(tag and (book.tags[tag] or {}) or { first[1] }) do least(per, it, first[2]) end
        end
    end
    -- By tag: remembered, because storage forgets an item's tags once the last one
    -- is in a factory. false = looked, nothing.
    local known = {}
    local function byTag(process, item, snap)
        local tags = tagMin[process]
        if not tags then return nil end
        local mem = known[process] or {}
        known[process] = mem
        if mem[item] == nil and snap and snap.tags and snap.counts and (snap.counts[item] or 0) > 0 then
            local best
            for t, names in pairs(snap.tags) do
                local n = tags[(t:gsub("^#", ""):gsub("^.*/(c:)", "%1"))]
                if n and (not best or n < best) then
                    for _, name in ipairs(names) do if name == item then best = n; break end end
                end
            end
            mem[item] = best or false
        end
        return mem[item] or nil
    end
    return function(process, item, snap)
        return min[process] and min[process][item] or byTag(process, item, snap)
            or (isRawOre(item) and raw[process]) or nil
    end
end

-- Adds your own recipes (same shape as the book's) in front of the book's.
function B.addRecipes(book, list)
    for _, r in ipairs(list or {}) do
        if type(r) == "table" and type(r.o) == "string" and type(r.i) == "table" then
            r.n = tonumber(r.n) or 1
            r.v = r.v or "crafting"
            local by = book.by[r.o] or {}
            book.by[r.o] = by
            table.insert(by, 1, r)
        end
    end
end

-- What the screen calls an item.
function B.label(book, snap, item)
    return (snap and snap.labels and snap.labels[item]) or (book and book.names[item]) or engine.pretty(item)
end

---------------------------------------------------------------- storage view

-- How many of item storage may give up: an essence keeps 64, a pattern's keep is
-- kept too.
local function reserveOf(ctx, item)
    local r = ctx.reserve and ctx.reserve[item] or 0
    if tostring(item):find("essence", 1, true) then r = math.max(r, B.ESSENCE_KEEP) end
    return r
end

local function free(ctx, have, item)
    return math.max(0, (have[item] or 0) - reserveOf(ctx, item))
end

-- The items an ingredient can be: itself, or every item of a tag (the book's list
-- plus whatever storage says carries the tag), biggest pile first.
local function members(ctx, ing)
    if ing:sub(1, 1) ~= "#" then return { ing } end
    local tag = ing:sub(2)
    ctx.tagCache = ctx.tagCache or {}
    local all = ctx.tagCache[tag]
    if not all then
        local seen = {}
        all = {}
        if ctx.snap and ctx.snap.tags then
            for _, n in ipairs(engine.tagged(ctx.snap, tag)) do
                if not seen[n] then seen[n] = true; all[#all + 1] = n end
            end
        end
        for _, n in ipairs(ctx.book.tags[tag] or {}) do
            if not seen[n] then seen[n] = true; all[#all + 1] = n end
        end
        ctx.tagCache[tag] = all
    end
    local list = {}
    for i, n in ipairs(all) do list[i] = n end
    local order = {}
    for i, n in ipairs(list) do order[n] = i end
    table.sort(list, function(a, b)
        local fa, fb = free(ctx, ctx.have, a), free(ctx, ctx.have, b)
        if fa ~= fb then return fa > fb end
        return order[a] < order[b]
    end)
    return list
end

local function avail(ctx, ing)
    local n = 0
    for _, m in ipairs(members(ctx, ing)) do n = n + free(ctx, ctx.have, m) end
    return n
end

---------------------------------------------------------------- planning

local function usable(ctx, r, stack)
    if r.ch and #(ctx.book.chem[r.ch] or {}) == 0 then return false end
    if r.v ~= "crafting" and not engine.BY_KEY[r.v] then return false end
    for _, pair in ipairs(r.i) do
        -- Never make something out of what is being made (iron dust <- iron ingot
        -- <- iron dust).
        local all = true
        for _, m in ipairs(members(ctx, pair[1])) do
            if not stack[m] then all = false; break end
        end
        if all then return false end
    end
    return true
end

-- A quick guess at a recipe: the share of its ingredients storage has now.
local function guess(ctx, r, runs)
    local score = 0
    for _, pair in ipairs(r.i) do
        score = score + math.min(1, avail(ctx, pair[1]) / (pair[2] * runs))
    end
    return score / math.max(1, #r.i)
end

local makeWith

-- The recipe to make item with. With one choice, that one. With more, each is
-- planned out on a scratch copy and the one that leaves the least missing (then
-- the fewest steps) wins; deep down, where that would take too long, the one
-- whose ingredients storage has most of.
local function pick(ctx, item, runsFor, stack, depth)
    local choices = {}
    for _, r in ipairs(ctx.book.by[item] or {}) do
        if usable(ctx, r, stack) then choices[#choices + 1] = r end
    end
    if #choices <= 1 then return choices[1] end
    ctx.trials = ctx.trials or 0
    if ctx.trials >= 2 or (ctx.budget or 0) > 3000 then
        local best, bestScore
        for _, r in ipairs(choices) do
            local sc = guess(ctx, r, runsFor(r))
            if not bestScore or sc > bestScore then best, bestScore = r, sc end
        end
        return best
    end
    local best, bestMiss, bestSteps
    for _, r in ipairs(choices) do
        -- Plan it on a copy, then put everything back.
        local have, steps, missing, list, order = {}, ctx.steps, {}, {}, {}
        for k, v in pairs(ctx.have) do have[k] = v end
        for k, v in pairs(ctx.missing) do missing[k] = v end
        for k, v in ipairs(ctx.missingList) do list[k] = v end
        for k, v in pairs(ctx.missingOrder) do order[k] = v end
        local before = #steps
        ctx.trials = ctx.trials + 1
        makeWith(ctx, item, r, runsFor(r) * r.n, stack, depth)
        ctx.trials = ctx.trials - 1
        local miss = 0
        for k, v in pairs(ctx.missing) do miss = miss + 1000 + v - (missing[k] and (1000 + missing[k]) or 0) end
        local nsteps = #ctx.steps - before
        for i = #ctx.steps, before + 1, -1 do ctx.steps[i] = nil end
        ctx.have, ctx.missing, ctx.missingList, ctx.missingOrder = have, missing, list, order
        if not bestMiss or miss < bestMiss or (miss == bestMiss and nsteps < bestSteps) then
            best, bestMiss, bestSteps = r, miss, nsteps
        end
    end
    -- Every way leaves something missing: then this item itself is what's needed
    -- ("NEEDS 4 Osmium Ingot" says more than "NEEDS 1 Block of Osmium").
    if bestMiss and bestMiss > 0 and depth > 0 then return nil end
    return best
end

-- Which item of a tag to make when storage has too few of all of them: the first
-- one there is a recipe for.
local function toMake(ctx, ing, stack)
    for _, m in ipairs(members(ctx, ing)) do
        if not stack[m] then
            for _, r in ipairs(ctx.book.by[m] or {}) do
                if usable(ctx, r, stack) then return m end
            end
        end
    end
    return members(ctx, ing)[1]
end

local need

-- Which item gives a chemical, and how many. Enriched ones first (one enriched
-- carbon is worth 8 coal, and the Enriching Factory makes it 1 for 1), then the
-- smallest (an osmium ingot, not a block of osmium crafted for one compress): the
-- first that storage has or that can be made without anything missing.
local function chemPlan(ctx, r, runs, stack, depth)
    local total = r.ca * runs
    local list = {}
    for _, pv in ipairs(ctx.book.chem[r.ch] or {}) do list[#list + 1] = pv end
    table.sort(list, function(a, b)
        local ea, eb = a[1]:find("enriched", 1, true) ~= nil, b[1]:find("enriched", 1, true) ~= nil
        if ea ~= eb then return ea end
        return a[2] < b[2]
    end)
    for _, pv in ipairs(list) do
        local n = math.ceil(total / pv[2])
        local have, steps, missing, mlist, order = {}, #ctx.steps, {}, {}, {}
        for k, v in pairs(ctx.have) do have[k] = v end
        for k, v in pairs(ctx.missing) do missing[k] = v end
        for k, v in ipairs(ctx.missingList) do mlist[k] = v end
        for k, v in pairs(ctx.missingOrder) do order[k] = v end
        local got = need(ctx, pv[1], n, stack, depth + 1)
        local worse = false
        for k, v in pairs(ctx.missing) do if v ~= missing[k] then worse = true end end
        if not worse then return got end
        for i = #ctx.steps, steps + 1, -1 do ctx.steps[i] = nil end
        ctx.have, ctx.missing, ctx.missingList, ctx.missingOrder = have, missing, mlist, order
    end
    -- Nothing gives it: say the plainest one is needed.
    local pv = list[#list]
    if not pv then return {} end
    return need(ctx, pv[1], math.ceil(total / pv[2]), stack, depth + 1)
end

-- Gets n of an ingredient: from storage first, then by making the rest. Returns the
-- items it used, { {item, count} }.
need = function(ctx, ing, n, stack, depth)
    local used = {}
    for _, m in ipairs(members(ctx, ing)) do
        if n <= 0 then break end
        local f = free(ctx, ctx.have, m)
        if f > 0 then
            local take = math.min(f, n)
            ctx.have[m] = ctx.have[m] - take
            used[#used + 1] = { m, take }
            n = n - take
        end
    end
    if n <= 0 then return used end
    local item = toMake(ctx, ing, stack)
    local r = item and depth <= MAX_DEPTH and not stack[item]
        and pick(ctx, item, function(rr) return math.ceil(n / rr.n) end, stack, depth)
    if not r then
        item = item or ing
        ctx.missing[item] = (ctx.missing[item] or 0) + n
        if not ctx.missingOrder[item] then
            ctx.missingOrder[item] = true
            ctx.missingList[#ctx.missingList + 1] = item
        end
        used[#used + 1] = { item, n, missing = true }
        return used
    end
    makeWith(ctx, item, r, n, stack, depth)
    used[#used + 1] = { item, n, made = true }
    return used
end

-- Makes n of item with recipe r: its ingredients first, then the step itself.
makeWith = function(ctx, item, r, n, stack, depth)
    ctx.budget = (ctx.budget or 0) + 1
    local runs = math.ceil(n / r.n)
    stack[item] = true
    local step = { item = item, recipe = r, runs = runs, makes = runs * r.n, inputs = {}, depth = depth }
    for k, pair in ipairs(r.i) do
        local got = need(ctx, pair[1], pair[2] * runs, stack, depth + 1)
        step.inputs[k] = { ing = pair[1], per = pair[2], items = got }
    end
    if r.ch then
        step.chem = { items = chemPlan(ctx, r, runs, stack, depth) }
    end
    stack[item] = nil
    ctx.steps[#ctx.steps + 1] = step
    -- What's left over from the last run stays for later.
    ctx.have[item] = (ctx.have[item] or 0) + (runs * r.n - n)
end

-- How to get storage up to target of item.
--   ctx = { book, snap, pending = {item = n}, reserve = {item = n} }
-- Returns { item, target, have, steps = {...} (ingredients first), missing = {item = n},
-- missingList = {items in order} }.
function B.plan(ctx, item, target)
    ctx.have = {}
    for k, v in pairs(ctx.snap.counts) do ctx.have[k] = v end
    for k, v in pairs(ctx.pending or {}) do
        local n = type(v) == "table" and v.n or v
        ctx.have[k] = (ctx.have[k] or 0) + n
    end
    ctx.steps, ctx.missing, ctx.missingList, ctx.missingOrder = {}, {}, {}, {}
    local have = ctx.snap.counts[item] or 0
    local plan = { item = item, target = target, have = have }
    -- The goal itself counts what storage has, essence keep or not.
    local short = target - (ctx.have[item] or 0)
    if short > 0 then
        ctx.have[item] = 0
        local stack = {}
        local r = pick(ctx, item, function(rr) return math.ceil(short / rr.n) end, stack, 0)
        if r then
            need(ctx, item, short, stack, 0)
        else
            ctx.missing[item] = short
            ctx.missingList[1] = item
        end
    end
    plan.steps, plan.missing, plan.missingList = ctx.steps, ctx.missing, ctx.missingList
    return plan
end

-- A step's ingredients as one list per run: { {item, count per run} }, using the
-- items the plan picked (a tag's biggest pile).
function B.perRun(step)
    local list = {}
    for _, inp in ipairs(step.inputs) do
        local best
        for _, u in ipairs(inp.items) do
            if not u.missing and (not best or u[2] > best[2]) then best = u end
        end
        local item = best and best[1] or (inp.items[1] and inp.items[1][1])
        list[#list + 1] = { item, inp.per, ing = inp.ing }
    end
    return list
end

---------------------------------------------------------------- doing it

-- What storage can give up of item right now (pattern keeps and essence kept).
local function realFree(state, item)
    local ctx = { reserve = state.reserve }
    return free(ctx, state.snap.counts, item)
end

-- Is item one the ingredient ing ("mekanism:x" or "#c:tag") allows?
local function matches(state, ing, item)
    if ing == item then return true end
    if ing:sub(1, 1) ~= "#" then return false end
    for _, m in ipairs(members({ snap = state.snap, book = state.book, have = state.snap.counts }, ing)) do
        if m == item then return true end
    end
    return false
end

-- How much of chemical ch one item gives (enriched redstone: 80). nil if it doesn't.
local function gives(state, ch, item)
    for _, pv in ipairs(state.book.chem[ch] or {}) do
        if matches(state, pv[1], item) then return pv[2] end
    end
end

-- How much of chemical ch one of item uses up in a process.
local function uses(state, process, ch, item)
    for _, r in ipairs(state.book.recipes) do
        if r.v == process and r.ch == ch and matches(state, r.i[1][1], item) then return r.ca / r.i[1][2] end
    end
    return 0
end

-- Gets chemical r.ch into a machine for `runs` more runs. A machine has ONE tank: what
-- is left of another chemical (a little redstone) blocks the next (carbon), so once
-- nothing in the machine needs it, it is dumped. Returns how many runs it now has the
-- chemical for; 0 while it is still busy with another.
local function charge(state, target, inv, r, runs, chemItem, queue)
    local per = gives(state, r.ch, chemItem)
    if not per then return 0 end
    local c = engine.chemical(inv)
    local spare = realFree(state, chemItem)
    local function send(n)
        n = math.min(n, spare)
        local moved = n > 0 and state.mover.sendChemical(chemItem, n, target) or 0
        state.snap.counts[chemItem] = (state.snap.counts[chemItem] or 0) - moved
        return moved
    end
    -- It can't say what it holds: just send enough.
    if not c then return math.floor(send(math.ceil(r.ca * runs / per)) * per / r.ca) end
    local waiting = c.count > 0 and gives(state, r.ch, c.item) or nil
    if (c.amount > 0 and c.name ~= r.ch) or (c.count > 0 and not waiting) then
        if queue and queue.total > 0 then return 0 end
        if not c.dump() then return 0, "SET THE MACHINES TO PUBLIC" end
        -- Its slot still holds the old one: that goes into the tank, and out next round.
        if c.count > 0 and not waiting then return 0 end
        c.amount = 0
    end
    local have = c.amount + c.count * (waiting or 0)
    for _, it in ipairs(queue and queue.items or {}) do
        have = have - it.count * uses(state, r.v, r.ch, it.name)
    end
    local short = r.ca * runs - have
    if short > 0 then have = have + send(math.ceil(short / per)) * per end
    return math.max(0, math.min(runs, math.floor(have / r.ca)))
end

-- A machine is given about this many seconds of work at a time: less than
-- PENDING_SECONDS, so nothing on its way is forgotten and ordered twice.
local WORK_SECONDS = 100

-- Runs the step's ingredients through its factories, as many runs as storage has
-- ingredients for (one batch per factory at most). Returns runs started, or nil
-- and why not.
local function runMachine(state, step)
    local r = step.recipe
    local names = state.factories[r.v] or {}
    if #names == 0 then return nil, "NO " .. engine.BY_KEY[r.v].label end
    local furnaces = state.furnaces or {}
    local list = B.perRun(step)
    local main, per = list[1][1], list[1][2]
    local chemItem
    if step.chem then
        local best
        for _, u in ipairs(step.chem.items) do
            if not u.missing and (not best or u[2] > best[2]) then best = u end
        end
        if not best then return 0 end
        chemItem = best[1]
    end
    local feeds = state.feeds[r.v] or {}
    state.feeds[r.v] = feeds
    local left, fed, why = step.runs, 0, nil
    for _, target in ipairs(names) do
        local runs = math.min(left, tonumber(state.batch) or 16)
        for _, pair in ipairs(list) do
            runs = math.min(runs, math.floor(realFree(state, pair[1]) / pair[2]))
        end
        if runs <= 0 then break end
        local refused = engine.refuses(state, target, main) or (r.v == "smelting" and engine.wontSmelt(main))
        local inv = not furnaces[target] and state.wrap and state.wrap(target) or nil
        local queue = engine.queue(inv)
        if queue then
            local cap = queue.slots * math.min(64, math.max(1, math.floor(WORK_SECONDS * 20 / queue.ticks)))
            runs = math.min(runs, math.floor((cap - queue.total) / per))
        end
        if runs > 0 and not refused then
            for _, pair in ipairs(list) do feeds[pair[1]] = true end
            -- The chemical first: without it the ingredients would only sit there.
            if chemItem then
                feeds[chemItem] = true
                local ready, problem = charge(state, target, inv, r, runs, chemItem, queue)
                runs, why = ready, problem or why
            end
            if runs > 0 then
                local moved = 0
                local holding = per > 1 and engine.holding(inv, state.mover.layouts and state.mover.layouts[target]) or nil
                for k, pair in ipairs(list) do
                    local send = k == 1 and state.mover.send or state.mover.feed
                    local n = send(pair[1], runs * pair[2], target, furnaces[target] and 1 or nil, pair[2], k == 1 and holding or nil)
                    state.snap.counts[pair[1]] = (state.snap.counts[pair[1]] or 0) - n
                    if k == 1 then
                        -- Topping up a leftover finishes a recipe with less than per.
                        moved = holding and math.ceil(n / per) or math.floor(n / per)
                        if moved == 0 then break end
                    end
                end
                fed, left = fed + moved, left - moved
            end
        end
        if left <= 0 then break end
    end
    if fed == 0 and why then return nil, why end
    return fed
end

-- A grid step in the Crafter (engine.craft does the filling and pulsing).
local function runCrafter(state, step)
    -- No Crafter: a crafting turtle on the same network can do the grid recipes
    -- (its "goal" set); the factories carry on with their part.
    if #(state.crafters or {}) == 0 then return 0, nil, true end
    local r = step.recipe
    local cells = engine.grid(r.g)
    if not cells then return nil, "CAN'T" end
    -- Each letter gets the item the plan picked for it.
    local key = {}
    for ch, ing in pairs(r.k) do
        key[ch] = ing
        for _, inp in ipairs(step.inputs) do
            if inp.ing == ing then
                local best
                for _, u in ipairs(inp.items) do
                    if not u.missing and (not best or u[2] > best[2]) then best = u end
                end
                if best then key[ch] = best[1] end
            end
        end
    end
    local pat = { process = "crafting", cells = cells, key = key, keep = 0, limit = step.runs, name = step.item }
    engine.craft(state, pat)
    if pat.status == "WORKING" then return pat.moved end
    if pat.status == "NOTHING" then return 0 end
    return nil, pat.status
end

-- Moves pending along: what arrived in storage since last round is no longer on
-- its way. Old guesses are dropped after a while.
local function settle(state, mem, now)
    for item, p in pairs(mem.pending) do
        local before = mem.last[item]
        local nowCount = state.snap.counts[item] or 0
        if before and nowCount > before then p.n = p.n - (nowCount - before) end
        if p.n <= 0 or now - (p.t or now) > B.PENDING_SECONDS then mem.pending[item] = nil end
    end
end

-- One round for every order. state is engine.round's state plus:
--   book, orders = { {item, target, name} }, memory (kept between rounds), clock,
--   reserve = { item = n }.
-- Sets order.status (WORKING, WAITING, NEEDS, DONE, STUCK), order.doing (labels of
-- the steps started), order.missing (list of { item, n }), order.plan.
-- state.feeds: for each process, items the factories were given this round (so
-- engine.collect leaves them in).
function B.round(state)
    local mem = state.memory
    mem.pending = mem.pending or {}
    mem.last = mem.last or {}
    local now = state.clock and state.clock() or 0
    settle(state, mem, now)
    state.feeds = state.feeds or {}
    local started = 0
    for _, order in ipairs(state.orders or {}) do
        if not order.done then
            local pend = {}
            for k, v in pairs(mem.pending) do pend[k] = v.n end
            local ctx = { book = state.book, snap = state.snap, pending = pend, reserve = state.reserve }
            local plan = B.plan(ctx, order.item, order.target)
            order.plan = plan
            order.have = state.snap.counts[order.item] or 0
            order.doing, order.missing, order.why, order.turtle = {}, {}, nil, nil
            for _, item in ipairs(plan.missingList) do
                order.missing[#order.missing + 1] = { item, plan.missing[item] }
            end
            if order.have >= order.target then
                order.done, order.status = true, "DONE"
            else
                for _, step in ipairs(plan.steps) do
                    local r = step.recipe
                    local ran, why, turtle
                    if r.v == "crafting" then
                        ran, why, turtle = runCrafter(state, step)
                        order.turtle = order.turtle or turtle
                    else ran, why = runMachine(state, step) end
                    if ran and ran > 0 then
                        started = started + ran
                        local p = mem.pending[step.item] or { n = 0 }
                        p.n, p.t = p.n + ran * r.n, now
                        mem.pending[step.item] = p
                        order.doing[#order.doing + 1] = { step.item, ran * r.n, r.v }
                    elseif why then
                        order.why = why
                    end
                end
                if #order.doing > 0 then order.status = "WORKING"
                elseif order.why then order.status = "STUCK"
                elseif #order.missing > 0 then order.status = "NEEDS"
                else order.status = "WAITING" end
            end
        end
    end
    for item in pairs(mem.pending) do mem.last[item] = state.snap.counts[item] or 0 end
    return started
end

-- What the open orders are using, for the dust smelter to leave alone: { item = true },
-- nil with no open orders, or true (everything) before their first plan is worked out.
function B.holds(orders)
    local hold
    for _, order in ipairs(orders or {}) do
        if not order.done then
            if not order.plan then return true end
            hold = hold or {}
            hold[order.item] = true
            for _, step in ipairs(order.plan.steps) do
                hold[step.item] = true
                for _, inp in ipairs(step.inputs) do
                    for _, u in ipairs(inp.items) do hold[u[1]] = true end
                end
            end
        end
    end
    return hold
end

-- Every item with a recipe whose name or ID contains text, best matches first.
function B.find(book, snap, text, limit)
    -- "meka tool" finds the Meka-Tool: dashes and underscores count as spaces.
    text = tostring(text or ""):lower():gsub("[%-_]", " "):gsub("^%s+", ""):gsub("%s+$", "")
    local list = {}
    for item in pairs(book.by) do
        local label = B.label(book, snap, item):lower():gsub("[%-_]", " ")
        if text == "" or label:find(text, 1, true) or item:lower():gsub("[%-_]", " "):find(text, 1, true) then
            list[#list + 1] = { item = item, label = label, exact = (label == text) }
        end
    end
    table.sort(list, function(a, b)
        if a.exact ~= b.exact then return a.exact end
        -- Mekanism things first, then shorter names.
        local ma, mb = a.item:find("^mekanism") ~= nil, b.item:find("^mekanism") ~= nil
        if ma ~= mb then return ma end
        if #a.label ~= #b.label then return #a.label < #b.label end
        return a.item < b.item
    end)
    local out = {}
    for i = 1, math.min(#list, limit or #list) do out[i] = list[i].item end
    return out
end

-- The plan in words, one line each: { text, kind } with kind "make" or "need".
-- Steps of the same item and factory are added up.
function B.describe(book, snap, plan)
    local lines, at = {}, {}
    for _, step in ipairs(plan.steps) do
        local key = step.item .. "@" .. step.recipe.v
        if at[key] then
            at[key].n = at[key].n + step.makes
        else
            local l = { item = step.item, n = step.makes, v = step.recipe.v, kind = "make" }
            at[key] = l
            lines[#lines + 1] = l
        end
    end
    for _, l in ipairs(lines) do
        local how = l.v == "crafting" and "CRAFT" or engine.BY_KEY[l.v].label
        l.text = how .. " " .. l.n .. " " .. B.label(book, snap, l.item)
    end
    for _, item in ipairs(plan.missingList) do
        lines[#lines + 1] = { kind = "need", item = item, n = plan.missing[item],
            text = "NEED " .. plan.missing[item] .. " " .. B.label(book, snap, item) }
    end
    return lines
end

return B
