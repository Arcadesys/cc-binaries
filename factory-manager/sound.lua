-- Factory Manager: sound cues through a speaker, if one is attached.
--
--   ask      "Would you like one?"  (tap a search result you narrowed down to)
--   success  chest opens, a bright little jingle  (the item arrived)
--   fail     two low notes  (nothing was sent)
--
-- Each cue plays a sound file if there is one, else a built-in sound:
--   sounds/ask.dfpwm       the spoken question (ships with Factory Manager)
--   sounds/success.dfpwm   your own fanfare; drop a file in to replace the jingle
-- Files are DFPWM audio (48 kHz, mono), the format CC:Tweaked speakers play.
-- `sound = false` in /.factory-manager turns every cue off.
--
-- Cues are short and block for about a second. Nothing here can break the
-- dashboard: every call is wrapped, so a missing speaker is just silence.
local M = {}

-- Wait without losing events. A plain sleep() throws away every event that
-- is not its own timer, which would eat the dashboard's refresh timer and
-- freeze the screen. Anything else that arrives is put back afterwards.
local function waitUntil(done)
    local stash = {}
    while true do
        local ev = table.pack(os.pullEventRaw())
        if ev[1] == "terminate" then error("Terminated", 0) end
        if done(ev) then break end
        stash[#stash + 1] = ev
    end
    for _, ev in ipairs(stash) do os.queueEvent(table.unpack(ev, 1, ev.n)) end
end

local function pause(seconds)
    local id = os.startTimer(seconds)
    waitUntil(function(ev) return ev[1] == "timer" and ev[2] == id end)
end

local function speaker()
    local ok, sp = pcall(peripheral.find, "speaker")
    if ok then return sp end
    return nil
end

-- Play a .dfpwm file. Returns true if it played.
local function clip(sp, path)
    if not path or not fs.exists(path) or fs.isDir(path) then return false end
    local ok, dfpwm = pcall(require, "cc.audio.dfpwm")
    if not ok or not dfpwm then return false end
    local decoder = dfpwm.make_decoder()
    local h = fs.open(path, "rb")
    if not h then return false end
    while true do
        local chunk = h.read(16 * 1024)
        if not chunk then break end
        local buffer = decoder(chunk)
        while not sp.playAudio(buffer) do
            waitUntil(function(ev) return ev[1] == "speaker_audio_empty" end)
        end
    end
    h.close()
    return true
end

local function note(sp, instrument, pitch, volume)
    sp.playNote(instrument, volume or 1, pitch)
end

-- Run a cue safely. `play(sp)` does the sounds.
local function cue(cfg, play)
    if cfg and cfg.sound == false then return false end
    local sp = speaker()
    if not sp then return false end
    local ok = pcall(play, sp)
    return ok
end

-- "Would you like one?" Falls back to a two-note question if the file is gone.
function M.ask(cfg, dir)
    return cue(cfg, function(sp)
        if clip(sp, fs.combine(dir, "sounds/ask.dfpwm")) then return end
        note(sp, "flute", 12)
        pause(0.14)
        note(sp, "flute", 17)
    end)
end

-- The chest opens and an original rising jingle plays as the item lands.
function M.success(cfg, dir)
    return cue(cfg, function(sp)
        pcall(sp.playSound, "minecraft:block.chest.open", 1, 1)
        pause(0.3)
        if clip(sp, (cfg and cfg.successClip) or fs.combine(dir, "sounds/success.dfpwm")) then return end
        for _, pitch in ipairs({ 6, 10, 13, 18 }) do
            note(sp, "harp", pitch)
            pause(0.11)
        end
        note(sp, "bell", 18)
        note(sp, "chime", 22)
        note(sp, "bell", 24)
        pause(0.3)
    end)
end

-- Nothing was sent: two low notes going down.
function M.fail(cfg, dir)
    return cue(cfg, function(sp)
        note(sp, "bass", 8)
        pause(0.15)
        note(sp, "bass", 3)
    end)
end

return M
