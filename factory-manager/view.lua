-- Factory Manager: draws the summary on a monitor (or any term-like object).
--
-- Built for low vision: black background, white text, one fact per line,
-- every status spelled out in words (OK / LOW / FULL / WORKING / IDLE) so
-- nothing depends on color, bars that show the amount by their length, and
-- touch buttons as tall and wide as the screen allows.
local data -- set by init

local V = {}
V.PAGES = { "3D", "VAULT", "STATUS", "POWER", "ITEMS", "MACHINES" }
V.TEXT_PAGES = { "STATUS", "POWER", "ITEMS", "MACHINES" }

local C = {
    bg = colors.black, fg = colors.white,
    head = colors.white, headText = colors.black,
    barFill = colors.white, barEmpty = colors.gray,
    warn = colors.yellow, ok = colors.lime,
    btn = colors.white, btnText = colors.black, btnOn = colors.yellow,
}

function V.init(dataModule) data = dataModule end

-- Largest text scale that still leaves room for the dashboard.
V.SCALES = { 5, 4.5, 4, 3.5, 3, 2.5, 2, 1.5, 1, 0.5 }
V.MIN_W, V.MIN_H = 26, 12

function V.autoScale(mon)
    for _, s in ipairs(V.SCALES) do
        mon.setTextScale(s)
        local w, h = mon.getSize()
        if w >= V.MIN_W and h >= V.MIN_H then return s end
    end
    mon.setTextScale(0.5)
    return 0.5
end

local function color(t, c)
    if t.isColor and t.isColor() then return c end
    -- Plain monitors only show black and white.
    if c == colors.black or c == colors.gray then return colors.black end
    return colors.white
end

local function put(t, x, y, s, fg, bg)
    t.setCursorPos(x, y)
    t.setTextColor(color(t, fg or C.fg))
    t.setBackgroundColor(color(t, bg or C.bg))
    t.write(s)
end

local function fit(s, w)
    s = tostring(s)
    if #s > w then return s:sub(1, math.max(0, w - 1)) .. "." end
    return s
end

local function pad(s, w)
    s = fit(s, w)
    return s .. (" "):rep(w - #s)
end

-- left text and right text on one line, right-aligned value
local function row(t, y, w, left, right, rfg)
    right = right or ""
    local lw = w - #right - 1
    put(t, 1, y, pad(" " .. left, math.max(0, lw)))
    put(t, math.max(1, w - #right), y, right .. " ", rfg or C.fg)
end

-- A bar whose length shows the amount. The percent is written next to it
-- too, so the bar is a second cue, not the only one.
local function bar(t, y, w, frac)
    local inner = w - 2
    local n = math.floor(inner * math.max(0, math.min(1, frac or 0)) + 0.5)
    put(t, 1, y, " ")
    if n > 0 then put(t, 2, y, (" "):rep(n), C.fg, C.barFill) end
    if inner - n > 0 then put(t, 2 + n, y, ("-"):rep(inner - n), colors.lightGray, C.barEmpty) end
    put(t, w, y, " ")
end

local function pct(f) return ("%d%%"):format(math.floor((f or 0) * 100 + 0.5)) end

local function header(t, w, title, now)
    local right = now or ""
    put(t, 1, 1, pad(" " .. title, w - #right - 1) .. right .. " ", C.headText, C.head)
end

-- Bottom row of page buttons. Returns rects {x1,y1,x2,y2,page}.
local function navbar(t, w, h, page)
    local bh = h >= 18 and 3 or 1
    local y1 = h - bh + 1
    local n = #V.PAGES
    local rects = {}
    local x = 1
    for i, name in ipairs(V.PAGES) do
        local x2 = (i == n) and w or math.floor(w * i / n)
        local bw = x2 - x + 1
        local on = name == page
        local label = name
        if bw < #label + 2 then label = name:sub(1, math.max(1, bw - 1)) end
        if on then label = ">" .. label:sub(1, math.max(1, bw - 2)) end
        local bg = on and C.btnOn or C.btn
        for y = y1, h do put(t, x, y, (" "):rep(bw), C.btnText, bg) end
        local lx = x + math.floor((bw - #label) / 2)
        put(t, lx, y1 + math.floor((bh - 1) / 2), label, C.btnText, bg)
        -- a one-column gap between buttons so they read as separate shapes
        if i < n then for y = y1, h do put(t, x2, y, " ") end end
        rects[#rects + 1] = { x, y1, x2, h, name }
        x = x2 + 1
    end
    return rects, y1 - 1
end

local function statusWord(fill, low)
    if fill == nil then return "--", C.fg end
    if fill < low then return "LOW", C.warn end
    return "OK", C.ok
end

local pages = {}

function pages.STATUS(t, w, bottom, s, cfg)
    local y = 3
    -- Leave a blank line between sections only when there is room, so the
    -- alerts still fit on small monitors.
    local gap = (bottom - y + 1) >= 12 and 2 or 1
    local function line(left, right, c)
        if y <= bottom then row(t, y, w, left, right, c) end
        y = y + 1
    end
    local function meter(f)
        if y <= bottom then bar(t, y, w, f) end
        y = y + gap
    end
    local fill = s.power.fill
    if #s.power.sources == 0 then
        line("POWER", "NOT FOUND"); y = y + gap - 1
    else
        local word, c = statusWord(fill, cfg.lowPower or 0.2)
        line("POWER " .. pct(fill), word, c); meter(fill)
    end
    local st = s.storage
    if not st.found then
        line("ITEMS", "NO BRIDGE"); y = y + gap - 1
    elseif st.online == false then
        local word = (st.why == "link" and "NOT LINKED") or (st.why == "power" and "NO POWER") or "OFFLINE"
        line("ITEMS", word, C.warn); y = y + gap - 1
    elseif st.fill then
        local full = st.fill >= (cfg.fullStorage or 0.9)
        line("STORAGE " .. pct(st.fill), full and "FULL" or "OK", full and C.warn or C.ok); meter(st.fill)
    else
        line("ITEMS " .. data.short(st.total), #st.items .. " KINDS"); y = y + gap - 1
    end
    local m = s.machines
    if #m.list == 0 then line("MACHINES", "NONE")
    else line("MACHINES", m.working .. " OF " .. #m.list .. " BUSY") end
    y = y + gap - 1
    if #s.alerts == 0 then
        line("ALERTS", "NONE", C.ok)
    else
        line("ALERTS", tostring(#s.alerts), C.warn)
        for _, a in ipairs(s.alerts) do
            if y > bottom then break end
            put(t, 1, y, pad(" ! " .. a.text, w), C.warn)
            y = y + 1
        end
    end
end

function pages.POWER(t, w, bottom, s, cfg)
    local y = 3
    if #s.power.sources == 0 then
        put(t, 1, y, pad(" No energy storage found.", w))
        put(t, 1, y + 2, pad(" Connect a cube or matrix", w))
        put(t, 1, y + 3, pad(" port with a wired modem.", w))
        return
    end
    for _, src in ipairs(s.power.sources) do
        if y + 1 > bottom then break end
        local word, c = statusWord(src.fill, cfg.lowPower or 0.2)
        row(t, y, w, fit(src.label, w - 12), pct(src.fill) .. " " .. word, c)
        bar(t, y + 1, w, src.fill)
        y = y + 3
    end
end

function pages.ITEMS(t, w, bottom, s, cfg, scroll)
    local y = 3
    local st = s.storage
    if not st.found then
        put(t, 1, y, pad(" No RS Bridge found.", w))
        return 0
    end
    local lines = {}
    for _, wch in ipairs(s.watch) do
        lines[#lines + 1] = { wch.label, data.short(wch.count) .. (wch.low and " LOW" or " OK"), wch.low and C.warn or C.ok }
    end
    if #lines > 0 then lines[#lines + 1] = { "", "" } end
    for _, it in ipairs(st.items) do lines[#lines + 1] = { it.label, data.short(it.count) } end
    local room = bottom - y + 1
    local maxScroll = math.max(0, #lines - room)
    scroll = math.max(0, math.min(scroll or 0, maxScroll))
    for i = 1, room do
        local l = lines[i + scroll]
        if not l then break end
        local right = l[2]
        row(t, y + i - 1, w, fit(l[1], w - #right - 3), right, l[3])
    end
    return maxScroll
end

function pages.MACHINES(t, w, bottom, s)
    local y = 3
    local list = s.machines.list
    if #list == 0 then
        put(t, 1, y, pad(" No machines found.", w))
        put(t, 1, y + 2, pad(" Mekanism machines on a", w))
        put(t, 1, y + 3, pad(" wired modem show here.", w))
        return
    end
    for i, m in ipairs(list) do
        if y > bottom then break end
        local c = m.state == "WORKING" and C.ok or C.fg
        row(t, y, w, fit(m.label, w - 10), m.state, c)
        y = y + 1
    end
end

-- Draw one page. Returns { buttons = rects, maxScroll = n, listTop, listBottom }.
function V.draw(t, page, s, cfg, scroll, now)
    local w, h = t.getSize()
    t.setBackgroundColor(color(t, C.bg))
    t.clear()
    header(t, w, page == "STATUS" and "FACTORY" or page, now)
    local rects, bottom = navbar(t, w, h, page)
    local maxScroll = (pages[page] or pages.STATUS)(t, w, bottom - 1, s, cfg or {}, scroll)
    return { buttons = rects, maxScroll = maxScroll or 0, listTop = 3, listBottom = bottom - 1 }
end

function V.hit(layout, x, y)
    for _, r in ipairs(layout.buttons or {}) do
        if x >= r[1] and x <= r[3] and y >= r[2] and y <= r[4] then return r[5] end
    end
    return nil
end

return V
