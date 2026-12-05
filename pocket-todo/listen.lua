-- Pine Tube, sound only: plays the sound of Pine Tube videos and songs on a
-- pocket computer's speaker. No picture, so it fits a pocket.
--
--   listen              the list of songs
--   listen <number>     play one
--
-- Songs on this pocket: .tube files (from pinetube/tools/make_tube.py, with
-- --sound-only for small ones) and .dfpwm files. Drag them onto the pocket's
-- screen: they move into /pinetube/videos. With a converter set
-- (setting pinetube.server), F finds and plays any YouTube link live.
-- Without one, F saves the link in /pinetube/requests.txt for make_tube.py.

local DIR = "/pinetube/videos"
local REQUESTS = "/pinetube/requests.txt"
local CHUNK = 16 * 1024 -- DFPWM bytes per speaker call: 131,072 samples, the most it takes
local RATE = 6000       -- DFPWM bytes a second (48 kHz, one bit a sample)
local args = { ... }

---------------------------------------------------------------- songs
local function collect()
    for _, d in ipairs({ "/", "/pinetube", "/" .. shell.dir() }) do
        if fs.isDir(d) then
            for _, n in ipairs(fs.list(d)) do
                local p = fs.combine(d, n)
                if (n:match("%.tube$") or n:match("%.dfpwm$")) and not fs.isDir(p) then
                    fs.makeDir(DIR)
                    local to = fs.combine(DIR, n)
                    if p ~= to then
                        if fs.exists(to) then fs.delete(to) end
                        fs.move(p, to)
                    end
                end
            end
        end
    end
end

-- A song's title and where its sound starts and ends (bytes), from the file's head.
local function inspect(path)
    if path:match("%.dfpwm$") then
        local name = fs.getName(path):gsub("%.dfpwm$", ""):gsub("[-_]+", " ")
        return { path = path, title = name, from = 0, bytes = fs.getSize(path) }
    end
    local f = fs.open(path, "rb")
    if not f then return nil end
    local head = f.read(400)
    f.close()
    if type(head) ~= "string" then return nil end
    local line2 = head:match("^PINETUBE 1\n([^\n]*)\n")
    local title = head:match("^PINETUBE 1\n[^\n]*\n([^\n]*)\n")
    if not line2 or not title then return nil end
    local w, h, n, ab, rate = line2:match("^(%d+) (%d+) %d+ (%d+) (%d+) ?(%d*)$")
    if not w then return nil end
    rate = tonumber(rate) or 48000 -- lower rates (from make_tube.py) are stretched back
    local headBytes = #("PINETUBE 1\n" .. line2 .. "\n" .. title .. "\n")
    local frameBytes = 13 * 3 + math.ceil(tonumber(w) * tonumber(h) / 2)
    return { path = path, title = title, from = headBytes + tonumber(n) * frameBytes, bytes = tonumber(ab), rate = rate }
end

-- Files dragged onto the screen while this runs (the shell isn't there to save them).
local function save(files)
    fs.makeDir(DIR)
    for _, file in pairs(files) do
        local name = fs.getName(file.getName())
        local out = fs.open(fs.combine(DIR, name), "wb")
        if out then
            while true do
                local chunk = file.read(8192)
                if not chunk then break end
                local ok = pcall(out.write, chunk)
                if not ok then break end -- out of disk space
            end
            out.close()
        end
    end
end

local function songs()
    collect()
    local list = {}
    if fs.isDir(DIR) then
        for _, n in ipairs(fs.list(DIR)) do
            local s = inspect(fs.combine(DIR, n))
            if s and s.bytes > 0 then list[#list + 1] = s end
        end
    end
    table.sort(list, function(a, b) return a.title:lower() < b.title:lower() end)
    return list
end

---------------------------------------------------------------- sources
-- A source: next() returns the next DFPWM bytes, false to wait, or nil at the end.
local function fileSource(song)
    local f = fs.open(song.path, "rb")
    local skip = song.from
    if f.seek then f.seek("set", skip); skip = 0 end
    while skip > 0 do local got = f.read(math.min(skip, CHUNK)); if not got then break end; skip = skip - #got end
    local left = song.bytes
    local stretch = math.max(1, math.floor(48000 / (song.rate or 48000) + .5))
    local chunk = math.floor(CHUNK / stretch) -- still at most 131,072 samples once stretched
    return {
        title = song.title, total = song.bytes, rate = song.rate,
        next = function()
            if left <= 0 then return nil end
            local got = f.read(math.min(chunk, left))
            if not got then left = 0; return nil end
            left = left - #got
            return got
        end,
        close = function() f.close() end,
    }
end

local function encode(s)
    return (s:gsub("[^%w%-%._~]", function(c) return ("%%%02X"):format(c:byte()) end))
end

local function getText(url)
    local r, err = http.get(url, nil, true)
    if not r then return nil, err end
    local body = r.readAll() or ""
    r.close()
    return body
end

-- Live from the converter: a tiny picture is asked for, only the sound is used.
local function liveSource(server, query, status)
    server = server:gsub("/+$", "")
    local info
    for _ = 1, 120 do
        local body, err = getText(("%s/load?q=%s&w=2&h=2&fps=1"):format(server, encode(query)))
        if not body then return nil, "Can't reach the converter: " .. tostring(err) end
        info = textutils.unserializeJSON(body) or {}
        if info.error or info.status == "error" then return nil, "Converter: " .. tostring(info.error) end
        if (info.audio_bytes or 0) >= RATE * 3 or info.done then break end
        status("CONVERTING... " .. math.floor((info.audio_bytes or 0) / RATE) .. "s ready")
        sleep(1)
    end
    if (info.audio_bytes or 0) == 0 then return nil, "That one has no sound." end
    local pos, done = 0, info.done
    return {
        title = info.title or query, total = done and info.audio_bytes or nil,
        next = function()
            local body = getText(("%s/audio?id=%s&from=%d&len=%d"):format(server, encode(tostring(info.id)), pos, CHUNK))
            if body and #body > 0 then pos = pos + #body; return body end
            if done then return nil end
            local i = textutils.unserializeJSON(getText(("%s/info?id=%s"):format(server, encode(tostring(info.id)))) or "") or {}
            done = i.done
            return false
        end,
        close = function() end,
    }
end

---------------------------------------------------------------- drawing
local COLOR = term.isColor()
local GREY = { yellow = "white", lime = "white", orange = "lightGray" }
local function C(name) if not COLOR and GREY[name] then name = GREY[name] end return colors[name] end
local W, H = term.getSize()
local buttons = {}

local function at(x, y, text, fg, bg)
    term.setCursorPos(x, y)
    term.setBackgroundColor(C(bg)); term.setTextColor(C(fg))
    term.write(text)
end
local function fill(y, bg, x1, x2) x1, x2 = x1 or 1, x2 or W; at(x1, y, (" "):rep(x2 - x1 + 1), "white", bg) end
local function clip(t, n) if #t <= n then return t end return t:sub(1, n - 2) .. ".." end
local function wrap(text, n)
    local lines, line = {}, ""
    for word in text:gmatch("%S+") do
        word = word:sub(1, n)
        if line == "" then line = word
        elseif #line + 1 + #word <= n then line = line .. " " .. word
        else lines[#lines + 1] = line; line = word end
    end
    if line ~= "" then lines[#lines + 1] = line end
    return lines
end
local function clear()
    term.setBackgroundColor(colors.black); term.setTextColor(colors.white); term.clear()
    buttons = {}
end
local function band(text) fill(1, "yellow"); at(2, 1, clip(text, W - 2), "black", "yellow") end
local function button(x1, y1, x2, y2, label, bg, key, action)
    for y = y1, y2 do fill(y, bg, x1, x2) end
    local t = clip(label, x2 - x1 + 1)
    at(x1 + math.floor((x2 - x1 + 1 - #t) / 2), y1 + math.floor((y2 - y1) / 2), t, "black", bg)
    buttons[#buttons + 1] = { x1 = x1, y1 = y1, x2 = x2, y2 = y2, key = key, action = action }
end
local function row(y1, y2, list)
    local each = math.floor((W - (#list - 1)) / #list)
    local x = 1
    for i, b in ipairs(list) do
        local x2 = i == #list and W or x + each - 1
        button(x, y1, x2, y2, b[1], b[2], b[3], b[4])
        x = x2 + 2
    end
end
-- Waits for a tap or a key on a button; other events go to other(e, ...).
local function pressed(e, a, x, y)
    if e == "mouse_click" then
        for _, b in ipairs(buttons) do
            if x >= b.x1 and x <= b.x2 and y >= b.y1 and y <= b.y2 then return b end
        end
    elseif e == "char" then
        for _, b in ipairs(buttons) do if b.key == a:lower() then return b end end
    end
end
local function mmss(sec) sec = math.floor(sec); return ("%d:%02d"):format(math.floor(sec / 60), sec % 60) end

---------------------------------------------------------------- player
-- Sound at a lower rate is stretched back to 48 kHz, smoothly between samples.
local function stretcher(rate)
    local k = math.floor(48000 / ((rate or 0) > 0 and rate or 48000) + .5)
    if k <= 1 then return function(s) return s end end
    local prev = 0
    return function(s)
        local out, n = {}, 0
        for i = 1, #s do
            local v = s[i]
            for j = 1, k do n = n + 1; out[n] = math.floor(prev + (v - prev) * j / k) end
            prev = v
        end
        return out
    end
end

local function play(source, speaker)
    local decoder = require("cc.audio.dfpwm").make_decoder()
    local stretch = stretcher(source.rate)
    local RATE = (source.rate or 48000) / 8 -- DFPWM bytes a second for this song
    local played, paused, stop, ended = 0, false, false, false
    local waiting                         -- samples the speaker had no room for
    local heard = 0                       -- seconds played so far (the speaker runs ahead)

    local function draw()
        clear()
        band(paused and "PAUSED" or "PLAYING")
        local lines = wrap(source.title, W - 2)
        local y = 3
        fill(y, "white")
        for k = 1, math.min(#lines, 5) do fill(y + k, "white"); at(2, y + k, lines[k], "black", "white") end
        y = y + math.min(#lines, 5) + 1
        fill(y, "white")
        y = y + 2
        local sec = math.min(heard, played / RATE)
        local time = mmss(sec) .. (source.total and (" / " .. mmss(source.total / RATE)) or "")
        at(2, y, time, "white", "black")
        if source.total and source.total > 0 then
            local bar = W - 4
            local n = math.floor(bar * math.min(1, sec * RATE / source.total))
            at(2, y + 1, "[" .. ("="):rep(n) .. ("-"):rep(bar - n) .. "]", "white", "black")
        end
        row(H - 4, H - 2, {
            { paused and "P PLAY" or "P PAUSE", "lime", "p", function() paused = not paused end },
            { "S STOP", "orange", "s", function() stop = true end },
        })
    end

    -- Hands the speaker sound until it is full.
    local function feed()
        while not paused and not stop and not ended do
            if not waiting then
                local bytes = source.next()
                if bytes == nil then ended = true; return end
                if bytes == false then return end
                played = played + #bytes
                waiting = stretch(decoder(bytes))
            end
            if not speaker.playAudio(waiting) then return end
            waiting = nil
        end
    end

    draw()
    feed()
    local tick = os.startTimer(1)
    while not stop do
        local e, a, x, y = os.pullEventRaw()
        if e == "terminate" then stop = true
        elseif e == "speaker_audio_empty" then
            feed()
            if ended and not waiting then break end
        elseif e == "timer" and a == tick then
            tick = os.startTimer(1)
            if not paused then heard = heard + 1 end
            feed() -- a live song that was still converting
            draw()
        else
            local b = pressed(e, a, x, y)
            if b then b.action(); if not paused then feed() end; draw() end
        end
    end
    if speaker.stop then speaker.stop() end
    source.close()
    return stop
end

---------------------------------------------------------------- list
local function ask(heading, hint)
    clear()
    band(heading)
    local y = 3
    for _, l in ipairs(wrap(hint, W - 2)) do at(2, y, l, "white", "black"); y = y + 1 end
    at(2, y + 1, "Enter: go. Empty: cancel", "lightGray", "black")
    fill(y + 3, "white"); fill(y + 4, "white"); fill(y + 5, "white")
    local win = window.create(term.current(), 2, y + 4, W - 2, 1)
    win.setBackgroundColor(colors.white); win.setTextColor(colors.black); win.clear()
    local old = term.redirect(win)
    local ok, answer = pcall(read)
    term.redirect(old)
    answer = ok and (answer or ""):gsub("^%s+", ""):gsub("%s+$", "") or ""
    return answer ~= "" and answer or nil
end

local function message(heading, text)
    clear()
    band(heading)
    local y = 3
    for _, l in ipairs(wrap(text, W - 2)) do at(2, y, l, "white", "black"); y = y + 1 end
    at(2, H, "Any key: back", "lightGray", "black")
    repeat local e = os.pullEventRaw() until e == "key" or e == "mouse_click" or e == "terminate"
end

local function findSong(speaker)
    local server = settings.get("pinetube.server")
    local q = ask("FIND A SONG", server and "A YouTube link or search words. It plays live from the converter."
        or "A YouTube link. It's saved for make_tube.py at home.")
    if not q then return end
    if not server then
        fs.makeDir("/pinetube")
        local f = fs.open(REQUESTS, "a"); f.write(q:gsub("[\r\n]", " ") .. "\n"); f.close()
        message("SAVED", "Saved in " .. REQUESTS .. ". Make it at home with make_tube.py --sound-only, then drag it onto this pocket.")
        return
    end
    if not speaker then message("NO SPEAKER", "This pocket has no speaker."); return end
    local source, err = liveSource(server, q, function(text)
        clear(); band("FIND A SONG"); at(2, 3, clip(text, W - 2), "white", "black")
    end)
    if not source then message("CAN'T PLAY IT", err) return end
    play(source, speaker)
end

local function main()
    local speaker = peripheral.find("speaker")
    local list = songs()
    local n = tonumber(args[1])
    if n and list[n] and speaker then play(fileSource(list[n]), speaker) end
    local sel, top = 1, 1
    while true do
        W, H = term.getSize()
        clear()
        band("PINE TUBE: SOUND")
        local y1, y2 = 2, H - 4
        if not speaker then
            at(2, 2, "NO SPEAKER: craft the", "orange", "black")
            at(2, 3, "pocket with a speaker.", "orange", "black")
            y1 = 4
        end
        if #list == 0 then
            for i, l in ipairs(wrap("No songs yet. Drag .tube or .dfpwm files onto this screen, or press F.", W - 2)) do
                at(2, y1 + i, l, "white", "black")
            end
        end
        sel = math.max(1, math.min(sel, #list))
        local rows = y2 - y1 + 1
        if sel < top then top = sel end
        if sel > top + rows - 1 then top = sel - rows + 1 end
        for r = 0, rows - 1 do
            local i, y = top + r, y1 + r
            local s = list[i]
            if s then
                local text = i .. " " .. s.title
                if i == sel then fill(y, "white"); at(1, y, ">" .. clip(text, W - 1), "black", "white")
                else at(2, y, clip(text, W - 1), "white", "black") end
                buttons[#buttons + 1] = { x1 = 1, y1 = y, x2 = W, y2 = y, action = function() sel = i end }
            end
        end
        local quit = false
        row(H - 2, H - 2, {
            { "O PLAY", "lime", "o", function()
                if not speaker then message("NO SPEAKER", "This pocket has no speaker.")
                elseif list[sel] then play(fileSource(list[sel]), speaker) end
            end },
            { "F FIND", "lightGray", "f", function() findSong(speaker); list = songs() end },
        })
        row(H, H, { { "B BACK", "white", "b", function() quit = true end } })
        local e, a, x, y = os.pullEventRaw()
        if e == "terminate" then return end
        local b = pressed(e, a, x, y)
        if b then b.action() end
        if quit then return end
        if e == "key" then
            if a == keys.up then sel = sel - 1 elseif a == keys.down then sel = sel + 1
            elseif a == keys.enter and list[sel] and speaker then play(fileSource(list[sel]), speaker)
            elseif a == keys.backspace then return end
        elseif e == "char" and tonumber(a) and list[tonumber(a)] then sel = tonumber(a)
        elseif e == "file_transfer" then
            save(a.getFiles())
            list = songs()
        elseif e == "mouse_scroll" then
            sel = sel + a
        end
    end
end

main()
term.setBackgroundColor(colors.black); term.setTextColor(colors.white)
term.clear(); term.setCursorPos(1, 1)
