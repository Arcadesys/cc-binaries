-- Factory Manager: sound cues, with a fake speaker.
-- Run with: python3 factory-manager/tests/ccsim.py
local Sound = assert(loadfile("/src/factory-manager/sound.lua", nil, _ENV))()

local played
local function speaker()
    played = {}
    _G.__devices = { speaker_0 = { types = { "speaker" }, methods = {
        playNote = function(inst, vol, pitch) played[#played + 1] = ("note %s %d"):format(inst, pitch); return true end,
        playSound = function(name) played[#played + 1] = "sound " .. name; return true end,
        playAudio = function() played[#played + 1] = "audio"; return true end,
    } } }
end

return {
    { "no speaker: every cue is quietly skipped", function(T)
        _G.__devices = {}
        T.ok(not Sound.ask({}, "/factory-manager"), "ask")
        T.ok(not Sound.success({}, "/factory-manager"), "success")
        T.ok(not Sound.fail({}, "/factory-manager"), "fail")
    end },
    { "sound = false mutes everything", function(T)
        speaker()
        T.ok(not Sound.ask({ sound = false }, "/factory-manager"), "muted ask")
        T.ok(not Sound.success({ sound = false }, "/factory-manager"), "muted success")
        T.eq(#played, 0, "nothing played")
    end },
    { "ask plays the spoken clip when the file is there", function(T)
        speaker()
        T.ok(Sound.ask({}, "/src/factory-manager"), "played")
        T.eq(played[1], "audio", "the clip")
        T.eq(#played, 1, "just the clip")
    end },
    { "ask falls back to a two-note question without the file", function(T)
        speaker()
        T.ok(Sound.ask({}, "/nowhere"), "played")
        T.eq(played[1], "note flute 12", "first note")
        T.eq(played[2], "note flute 17", "second note, higher: a question")
    end },
    { "success: chest opens, then the jingle", function(T)
        speaker()
        T.ok(Sound.success({}, "/nowhere"), "played")
        T.eq(played[1], "sound minecraft:block.chest.open", "the chest")
        T.eq(played[2], "note harp 6", "arpeggio starts")
        T.eq(played[5], "note harp 18", "arpeggio tops out")
        T.eq(played[#played], "note bell 24", "ends on the bell")
    end },
    { "success plays your own file instead of the jingle", function(T)
        speaker()
        local h = fs.open("/mine.dfpwm", "wb")
        h.write(("\85"):rep(2000))
        h.close()
        T.ok(Sound.success({ successClip = "/mine.dfpwm" }, "/nowhere"), "played")
        T.eq(played[1], "sound minecraft:block.chest.open", "chest first")
        T.eq(played[2], "audio", "then the file")
        T.eq(#played, 2, "no built-in jingle on top")
    end },
    { "fail: two low notes going down", function(T)
        speaker()
        T.ok(Sound.fail({}, "/nowhere"), "played")
        T.eq(played[1], "note bass 8", "first")
        T.eq(played[2], "note bass 3", "lower")
    end },
    { "a speaker that errors never breaks the dashboard", function(T)
        _G.__devices = { speaker_0 = { types = { "speaker" }, methods = {
            playNote = function() error("boom") end,
            playSound = function() error("boom") end,
            playAudio = function() error("boom") end,
        } } }
        T.ok(not Sound.success({}, "/nowhere"), "returns false instead of raising")
    end },
}
