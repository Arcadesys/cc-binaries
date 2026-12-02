-- Factory Manager: "Do you have...?" search.
--
-- A FIND button with a magnifying glass sits at the top of every monitor page.
-- Tapping it opens a search screen: a search bar, the answer, and an on-screen
-- keyboard laid out like the Pine Wordle one (QWERTY rows, DEL on the third
-- row). The answer updates as you type and is spelled out in big letters:
-- YES or NO, the item's name and how many you have. SHOW jumps to the Storage
-- Vault with that item's tower lit up.
--
-- Built for low vision: black on white and black on yellow only, keys as big
-- as the screen allows, and every answer is a word, not a color.
local S = {}

---------------------------------------------------------------- matching
-- Names are cleaned once and remembered, so typing stays quick on a network
-- with thousands of item types.
local cache, cached = {}, 0
local function norm(s)
    s = tostring(s or "")
    local v = cache[s]
    if v then return v end
    v = s:lower():gsub("^[%w_]+:", ""):gsub("[^%w]+", " "):gsub("^ +", ""):gsub(" +$", "")
    if cached > 20000 then cache, cached = {}, 0 end
    cache[s], cached = v, cached + 1
    return v
end
S.norm = norm

-- Best match for query among items ({name, label, count}).
-- Returns { best = item or nil, total = number of matches, others = {...} }.
-- An exact name beats a name that starts with the words, which beats one that
-- has them somewhere; then the item you have most of wins.
function S.find(items, query)
    local q = norm(query)
    local out = { best = nil, total = 0, others = {}, query = q }
    if q == "" then return out end
    local hits = {}
    for _, it in ipairs(items or {}) do
        local label, id = norm(it.label), norm(it.name)
        local score = 0
        if label == q or id == q then score = 3
        elseif label:sub(1, #q) == q or id:sub(1, #q) == q then score = 2
        elseif label:find(q, 1, true) or id:find(q, 1, true) then score = 1
        else
            -- every typed word somewhere in the name ("ingot iron")
            local all = true
            for word in q:gmatch("%S+") do
                if not (label:find(word, 1, true) or id:find(word, 1, true)) then all = false break end
            end
            if all then score = 1 end
        end
        if score > 0 then hits[#hits + 1] = { it = it, score = score } end
    end
    table.sort(hits, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        if a.it.count ~= b.it.count then return a.it.count > b.it.count end
        return tostring(a.it.label) < tostring(b.it.label)
    end)
    out.total = #hits
    if hits[1] then out.best = hits[1].it end
    for i = 2, math.min(4, #hits) do out.others[#out.others + 1] = hits[i].it end
    return out
end

-- 48210 -> "48,210"
function S.commas(n)
    local s = tostring(math.floor(tonumber(n) or 0))
    while true do
        local k
        s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
        if k == 0 then break end
    end
    return s
end

-- What the answer says, as plain lines: { big word, name, count line }.
function S.answer(res)
    if res.query == "" then return nil end
    if not res.best then return { "NO", "Nothing called", '"' .. res.query .. '"' } end
    local it = res.best
    return { "YES", tostring(it.label or it.name), S.commas(it.count) .. " in storage" }
end

---------------------------------------------------------------- keyboard
-- The Pine Wordle rows, plus a row for space, clear, show and get (the genie).
S.ROWS = { "QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM<" }
S.LAST = { { "SPACE", 3 }, { "CLEAR", 3 }, { "SHOW", 3 }, { "GET", 3 } }

-- Text size for the search screen: the largest that fits the keyboard.
S.SCALES = { 5, 4.5, 4, 3.5, 3, 2.5, 2, 1.5, 1, 0.5 }
function S.pickScale(mon)
    for _, s in ipairs(S.SCALES) do
        mon.setTextScale(s)
        local w, h = mon.getSize()
        if w >= 36 and h >= 22 then return s end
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

-- Key rectangles for a w x h screen: { {x1,y1,x2,y2,value}, ... } and the
-- top row of the keyboard.
function S.keyLayout(w, h)
    local kh = h >= 30 and 3 or (h >= 22 and 2 or 1)
    local gap = kh > 1 and 1 or 0
    local rows = #S.ROWS + 1
    local top = h - (rows * kh + (rows - 1) * gap) + 1
    local kw = math.max(2, math.floor((w - 1) / 10))
    local keys = {}
    for r, row in ipairs(S.ROWS) do
        local n = #row
        local x = 1 + math.floor((w - n * kw) / 2) + math.floor(kw / 2) * (r - 1) - (r == 3 and math.floor(kw / 2) or 0)
        local y = top + (r - 1) * (kh + gap)
        for i = 1, n do
            local ch = row:sub(i, i)
            local value = ch == "<" and "DEL" or ch
            local x1 = x + (i - 1) * kw
            local x2 = x1 + kw - 2
            if value == "DEL" then x2 = math.min(w, x1 + 2 * kw - 2) end
            keys[#keys + 1] = { x1, y, math.min(w, x2), y + kh - 1, value }
        end
    end
    local y = top + #S.ROWS * (kh + gap)
    local units = 0
    for _, k in ipairs(S.LAST) do units = units + k[2] end
    local x = 1
    for i, k in ipairs(S.LAST) do
        local x2 = (i == #S.LAST) and w or (x + math.floor(w * k[2] / units) - 2)
        keys[#keys + 1] = { x, y, x2, y + kh - 1, k[1] }
        x = x2 + 2
    end
    return keys, top
end

-- The whole search screen. Returns the layout for hit testing.
function S.draw(t, query, res, V3)
    local w, h = t.getSize()
    fill(t, 1, 1, w, h, colors.black)
    -- title bar with a close button
    local close = " X CLOSE "
    fill(t, 1, 1, w, 1, colors.yellow)
    put(t, 2, 1, ("DO YOU HAVE...?"):sub(1, math.max(1, w - #close - 2)), colors.black, colors.yellow)
    local cx = w - #close + 1
    put(t, cx, 1, close, colors.white, colors.black)
    -- search bar
    fill(t, 1, 3, w, 3, colors.white)
    local shown = query .. "_"
    if #shown > w - 4 then shown = shown:sub(-(w - 4)) end
    put(t, 2, 3, "> " .. shown, colors.black, colors.white)

    local keys, kTop = S.keyLayout(w, h)
    -- the answer, between the bar and the keyboard
    local a = S.answer(res)
    local y, bottom = 5, kTop - 2
    if not a then
        put(t, 2, y, ("Type a name on the keys below."):sub(1, w - 2), colors.white, colors.black)
    else
        local word = a[1]
        local bg = colors.white
        if word == "YES" then bg = colors.white else bg = colors.yellow end
        if V3 and bottom - y + 1 >= 9 then
            -- big YES / NO on a light plate
            local bw = V3.bigWidth(word, 1) + 2
            fill(t, 2, y, 1 + bw, y + 6, bg)
            V3.bigText(t, 3, y + 1, word, colors.black, bg, 1)
            local tx = bw + 4
            put(t, tx, y + 2, a[2]:sub(1, math.max(1, w - tx)), colors.white, colors.black)
            put(t, tx, y + 4, a[3]:sub(1, math.max(1, w - tx)), colors.white, colors.black)
            y = y + 8
        else
            put(t, 2, y, " " .. word .. " ", colors.black, bg)
            put(t, 7, y, a[2]:sub(1, math.max(1, w - 7)), colors.white, colors.black)
            if y + 1 <= bottom then put(t, 7, y + 1, a[3]:sub(1, math.max(1, w - 7)), colors.white, colors.black) end
            y = y + 3
        end
        if res.total > 1 and y <= bottom then
            local names = {}
            for _, it in ipairs(res.others) do names[#names + 1] = tostring(it.label or it.name) end
            local more = ("Also: %s"):format(table.concat(names, ", "))
            if res.total > #res.others + 1 then more = more .. (" and %d more"):format(res.total - #res.others - 1) end
            put(t, 2, y, more:sub(1, w - 2), colors.white, colors.black)
        end
    end
    -- keys: black letters on white, SHOW and GET on yellow
    for _, k in ipairs(keys) do
        local bg = (k[5] == "SHOW" or k[5] == "GET") and colors.yellow or colors.white
        fill(t, k[1], k[2], k[3], k[4], bg)
        local label = k[5]
        local kw = k[3] - k[1] + 1
        if #label > kw then label = label:sub(1, kw) end
        put(t, k[1] + math.floor((kw - #label) / 2), k[2] + math.floor((k[4] - k[2]) / 2), label, colors.black, bg)
    end
    return { search = true, keys = keys, close = { cx, 1, w, 1 } }
end

-- What a touch at x,y means: a key value, "CLOSE", or nil.
function S.hit(layout, x, y)
    local c = layout.close
    if c and x >= c[1] and x <= c[3] and y >= c[2] and y <= c[4] then return "CLOSE" end
    for _, k in ipairs(layout.keys or {}) do
        if x >= k[1] and x <= k[3] and y >= k[2] and y <= k[4] then return k[5] end
    end
    return nil
end

-- Apply a key to the query. Returns the new query and an action
-- ("close" / "show") or nil.
function S.press(query, value)
    if value == "CLOSE" then return query, "close" end
    if value == "SHOW" then return query, "show" end
    if value == "GET" then return query, "get" end
    if value == "DEL" then return query:sub(1, -2) end
    if value == "CLEAR" then return "" end
    if value == "SPACE" then
        if query ~= "" and query:sub(-1) ~= " " then return query .. " " end
        return query
    end
    if #query < 30 then return query .. value end
    return query
end

---------------------------------------------------------------- FIND button
-- A magnifying glass drawn in screen cells, black on yellow.
S.GLASS = { ".###...", "#...#..", "#...#..", ".###...", "....##.", ".....##" }

-- Draw the FIND button at the top-right. Big (glass + word) when the screen
-- has room, else one row reading FIND. Returns its rectangle.
function S.drawButton(t, top)
    local w, h = t.getSize()
    top = top or 1
    if w >= 60 and h >= 30 then
        local bw, bh = 11, 9
        local x1, y1 = w - bw, top
        fill(t, x1, y1, x1 + bw - 1, y1 + bh - 1, colors.yellow)
        for r, line in ipairs(S.GLASS) do
            for c = 1, #line do
                if line:sub(c, c) == "#" then put(t, x1 + 1 + c, y1 + r - 1 + 0, " ", colors.black, colors.black) end
            end
        end
        put(t, x1 + 3, y1 + bh - 2, "FIND", colors.black, colors.yellow)
        return { x1, y1, x1 + bw - 1, y1 + bh - 1 }
    end
    local label = " FIND "
    local x1 = math.max(1, w - #label + 1)
    put(t, x1, top, label, colors.black, colors.yellow)
    return { x1, top, w, top }
end

-- GET button for the Storage Vault page, top left: the genie hands out some
-- of `label`. Black on white, the genie's colours. On a big monitor it is a
-- block with GET in big letters and the item's name under it; on a small one,
-- one line. V3 is view3d (for the big letters), or nil.
function S.drawGetButton(t, top, label, V3)
    local w, h = t.getSize()
    top = top or 1
    label = tostring(label or ""):upper()
    if w >= 60 and h >= 30 and V3 then
        local bw, bh = 15, 9
        local x1, y1 = 2, top
        fill(t, x1, y1, x1 + bw - 1, y1 + bh - 1, colors.white)
        local gw = V3.bigWidth("GET", 1)
        V3.bigText(t, x1 + math.floor((bw - gw) / 2), y1 + 1, "GET", colors.black, colors.white, 1)
        local name = label:sub(1, bw - 2)
        put(t, x1 + math.floor((bw - #name) / 2), y1 + bh - 2, name, colors.black, colors.white)
        return { x1, y1, x1 + bw - 1, y1 + bh - 1 }
    end
    -- Leave room for FIND on the right.
    local text = (" GET " .. label .. " "):sub(1, math.max(6, w - 8))
    put(t, 1, top, text, colors.black, colors.white)
    return { 1, top, #text, top }
end

return S
