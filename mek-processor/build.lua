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

-- For unclogging: function(process, item) -> the smallest pile any recipe of that
-- factory takes of item as its main input (3 for raw ore in an Enriching Factory),
-- or nil when the book has no recipe for it there.
function B.minIn(book)
    local min = {}
    for _, r in ipairs(book.recipes or {}) do
        local first = r.i and r.i[1]
        if first and r.v ~= "crafting" then
            local per = min[r.v] or {}
            min[r.v] = per
            local items = first[1]:sub(1, 1) == "#" and (book.tags[first[1]:sub(2)] or {}) or { first[1] }
            for _, it in ipairs(items) do
                if not per[it] or first[2] < per[it] then per[it] = first[2] end
            end
        end
    end
    return function(process, item)
        return min[process] and min[process][item] or nil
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

-- Sends n of item into the factories of a process, spread over them like the
-- patterns are. Returns how many went.
function B.feed(state, process, item, n)
    local names = state.factories[process] or {}
    local furnaces = state.furnaces or {}
    local sent = 0
    for _, target in ipairs(names) do
        if sent >= n then break end
        if not (engine.refuses(state, target, item) or (process == "smelting" and engine.wontSmelt(item))) then
            local slot = furnaces[target] and 1 or nil
            local moved = state.mover.send(item, n - sent, target, slot)
            if moved > 0 then
                state.snap.counts[item] = (state.snap.counts[item] or 0) - moved
                sent = sent + moved
            end
        end
    end
    return sent
end

-- Runs the step's ingredients through its factory, as many runs as storage has
-- ingredients for (one batch per factory at most). Returns runs started, or nil
-- and why not.
local function runMachine(state, step)
    local r = step.recipe
    local names = state.factories[r.v] or {}
    if #names == 0 then return nil, "NO " .. engine.BY_KEY[r.v].label end
    local list = B.perRun(step)
    local runs = math.min(step.runs, (tonumber(state.batch) or 16) * #names)
    for _, pair in ipairs(list) do
        runs = math.min(runs, math.floor(realFree(state, pair[1]) / pair[2]))
    end
    -- The chemical: some of its item goes in with the first batch.
    local chemItem, chemPer
    if step.chem then
        local best
        for _, u in ipairs(step.chem.items) do
            if not u.missing and (not best or u[2] > best[2]) then best = u end
        end
        if not best then return 0 end
        chemItem, chemPer = best[1], best[2] / step.runs
        -- Not without its chemical: the items would sit in the factory unused.
        runs = math.min(runs, math.floor(realFree(state, chemItem) / chemPer))
    end
    if runs <= 0 then return 0 end
    local fed = 0
    for k, pair in ipairs(list) do
        local moved = B.feed(state, r.v, pair[1], runs * pair[2])
        if k == 1 then fed = math.floor(moved / pair[2]) end
        state.feeds[r.v] = state.feeds[r.v] or {}
        state.feeds[r.v][pair[1]] = true
    end
    if chemItem then
        state.feeds[r.v][chemItem] = true
        local n = math.min(realFree(state, chemItem), math.ceil(chemPer * runs))
        if n > 0 then B.feed(state, r.v, chemItem, n) end
    end
    return fed
end

-- A grid step in the Crafter (engine.craft does the filling and pulsing).
local function runCrafter(state, step)
    if #(state.crafters or {}) == 0 then return nil, "NO CRAFTER" end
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
            order.doing, order.missing, order.why = {}, {}, nil
            for _, item in ipairs(plan.missingList) do
                order.missing[#order.missing + 1] = { item, plan.missing[item] }
            end
            if order.have >= order.target then
                order.done, order.status = true, "DONE"
            else
                for _, step in ipairs(plan.steps) do
                    local r = step.recipe
                    local ran, why
                    if r.v == "crafting" then ran, why = runCrafter(state, step)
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
