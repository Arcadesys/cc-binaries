-- Pine Tube, sound only (listen.lua). Run: python3 pocket-todo/tests/run.py [OUT_DIR]
local LISTEN = "/src/pocket-todo/listen.lua"

local function shot(name)
    _G.__shots = _G.__shots or {}
    local w, h = __screen.getSize()
    local cells = {}
    for y = 1, h do for x = 1, w do
        local c = __screen.cells[y * 1000 + x] or { " ", 1, 32768 }
        cells[#cells + 1] = { string.byte(c[1]), c[2], c[3] }
    end end
    _G.__shots[#_G.__shots + 1] = { name = name, w = w, h = h, cells = cells }
end
local function has(word)
    return function()
        assert(__screen.text():find(word, 1, true), "no " .. word .. " on screen:\n" .. __screen.text())
    end
end
local function char(c) return { "char", c } end
local function write(path, data) local f = fs.open(path, "wb"); f.write(data); f.close() end

-- A pretend speaker: takes up to two buffers, then says it is full until emptied.
local function speaker()
    local sp = { got = 0, calls = 0, queued = 0, stopped = false }
    _G.__devices = { back = { types = { "speaker" }, methods = {
        playAudio = function(samples)
            if sp.queued >= 2 then return false end
            sp.queued = sp.queued + 1; sp.calls = sp.calls + 1; sp.got = sp.got + #samples
            return true
        end,
        stop = function() sp.stopped = true end,
    } } }
    _G.__sp = sp
    return sp
end
local function empty() return function() _G.__sp.queued = 0; os.queueEvent("speaker_audio_empty", "back") end end

local function songs()
    fs.makeDir("/pinetube/videos")
    -- A sound-only .tube (make_tube.py --sound-only): no frames, 40,000 sound bytes.
    write("/pinetube/videos/zebra.tube", "PINETUBE 1\n2 2 1 0 40000\nZebra Song\n" .. ("U"):rep(40000))
    -- A video .tube: 3 frames of 4 x 2 (39 + 4 bytes each), then 6,000 sound bytes.
    write("/pinetube/videos/lego.tube", "PINETUBE 1\n4 2 10 3 6000\nFell in Love with a Girl\n" .. ("F"):rep(3 * 43) .. ("S"):rep(6000))
    -- A plain DFPWM file dropped on the root: it moves into the folder.
    write("/apple_jam.dfpwm", ("A"):rep(12000))
end

return {
    { "lists .tube and .dfpwm songs A-Z, plays one to the end, picks up dropped files", function(T)
        songs()
        local sp = speaker()
        T.ok(shell.run(LISTEN), "listen ran")
        T.ok(fs.exists("/pinetube/videos/apple_jam.dfpwm"), "dfpwm moved in")
        -- 40,000 bytes = 320,000 samples, in 16 KB pieces: 3 calls.
        T.eq(sp.got, 320000, "every sample of Zebra Song")
        T.ok(sp.stopped, "speaker stopped at the end")
    end, script = {
        has("PINE TUBE: SOUND"), has("1 apple jam"), has("2 Fell in Love"), has("3 Zebra Song"),
        function() shot("9-listen-list") end,
        char("3"), char("o"),
        has("PLAYING"), has("Zebra Song"),
        function() shot("10-listen-playing") end,
        empty(), empty(),
        has("PINE TUBE: SOUND"),
        char("b"),
    } },
    { "a video .tube plays only its sound, skipping the frames; S stops", function(T)
        songs()
        local sp = speaker()
        T.ok(shell.run(LISTEN), "listen ran")
        T.eq(sp.got, 48000, "6,000 sound bytes, no frame bytes")
    end, script = {
        char("2"), char("o"), has("PLAYING"), has("/ 0:01"),
        char("s"), has("PINE TUBE: SOUND"), char("b"),
    } },
    { "no speaker: says so; F without a converter saves the link for make_tube.py", function(T)
        _G.__answers = { "https://youtu.be/fTdWYjp9cjA" }
        T.ok(shell.run(LISTEN), "listen ran")
        local f = fs.open("/pinetube/requests.txt", "r"); local got = f.readAll(); f.close()
        T.eq(got, "https://youtu.be/fTdWYjp9cjA\n", "request saved")
    end, script = {
        has("NO SPEAKER"), has("No songs yet"),
        function() shot("11-listen-empty") end,
        char("f"), has("SAVED"), has("--sound-only"), { "key", keys.enter },
        char("b"),
    } },
}
