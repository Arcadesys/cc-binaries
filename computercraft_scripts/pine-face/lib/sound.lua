-- Speaker cues for Pine Face. A cue is a list of {delayMs, instrument, volume, pitch}; play()
-- queues it and tick() (run every frame) sounds what is due, so audio never sleeps the event
-- loop. No speaker, or one that errors, is silence rather than a crash.
local Sound = {}
Sound.__index = Sound

local CUES = {
  start = {{0, "pling", 1, 12}, {100, "pling", 1, 16}, {200, "pling", 1, 19}, {300, "pling", 1, 24}},
  fire = {{0, "bit", 0.9, 22}, {40, "bit", 0.7, 16}, {80, "bit", 0.5, 10}},
  fire_far = {{0, "bit", 0.25, 18}},
  hit = {{0, "snare", 1, 8}, {0, "bass", 1, 4}},
  lock = {{0, "pling", 0.8, 14}, {60, "pling", 0.8, 21}},
  hitmark = {{0, "xylophone", 0.9, 24}},
  block = {{0, "iron_xylophone", 1, 20}, {0, "hat", 0.8, 24}},
  tag = {{0, "bell", 1, 19}, {80, "bell", 1, 24}, {160, "chime", 1, 24}},
  tagged = {{0, "bass", 1, 10}, {150, "bass", 1, 6}, {300, "bass", 1, 2}},
  tag_far = {{0, "pling", 0.3, 12}},
  spawn = {{0, "harp", 0.8, 14}, {90, "harp", 0.8, 19}},
  power = {{0, "bit", 1, 12}, {50, "bit", 1, 16}, {100, "bit", 1, 19}, {150, "bit", 1, 24}, {200, "pling", 1, 24}},
  power_far = {{0, "bit", 0.4, 12}, {80, "bit", 0.4, 19}},
  power_back = {{0, "chime", 0.7, 19}, {120, "chime", 0.7, 24}},
  power_end = {{0, "bit", 0.8, 16}, {80, "bit", 0.8, 10}},
  heal = {{0, "chime", 0.9, 12}, {70, "chime", 0.9, 16}, {140, "chime", 0.9, 19}},
  streak = {{0, "bell", 1, 12}, {90, "bell", 1, 19}, {180, "bell", 1, 24}, {270, "pling", 1, 24}},
  win = {{0, "bell", 1, 12}, {130, "bell", 1, 16}, {260, "bell", 1, 19}, {390, "bell", 1, 24},
    {650, "bell", 1, 19}, {780, "bell", 1.2, 24}},
  lose = {{0, "bass", 1, 12}, {300, "bass", 1, 8}, {600, "bass", 1, 4}, {900, "bass", 1.2, 0}},
}

-- Minecraft's own sounds, layered on the notes: {delayMs, sound id, volume, pitch 0.5-2}.
-- They come with the game, so they cost no disk space. A speaker plays one of these at a
-- time and none while the host is talking; a missed one is simply skipped.
local SAMPLES = {
  fire = {{0, "entity.snowball.throw", 0.8, 1.4}},
  hit = {{0, "entity.player.hurt", 0.8, 1.2}},
  block = {{0, "item.shield.block", 1, 1}},
  tag = {{0, "entity.experience_orb.pickup", 1, 1.2}},
  tagged = {{0, "entity.player.death", 0.8, 1.2}},
  spawn = {{0, "entity.enderman.teleport", 0.7, 1.4}},
  power = {{0, "block.beacon.power_select", 1, 1.4}},
  power_back = {{0, "block.beacon.activate", 0.7, 1.6}},
  heal = {{0, "entity.generic.drink", 0.9, 1.3}},
  streak = {{0, "entity.player.levelup", 0.8, 1.6}},
  win = {{300, "entity.player.levelup", 1, 1}},
}

-- The casino host's lines (cc-arcade/voice/host/), when the arcade is installed beside
-- this game and a speaker is attached. Clips are fetched once and kept on disk if there is room.
local VOICE = {
  start = "face/start",
  tag = "face/tag",
  tagged = "face/tagged",
  win = "face/win",
  lose = "host/lose",
}

local MAX_QUEUE = 64

-- options.speaker: a speaker (or fake); options.host: a casino host (casino/voice.lua).
-- With neither given, the first speaker found and the shared host are used.
function Sound.new(options)
  options = options or {}
  local speaker = options.speaker
  local host = options.host
  if speaker == nil and host == nil then
    local found, voice = pcall(require, "casino.voice")
    if found and type(voice) == "table" and voice.host then
      local made, h = pcall(voice.host)
      if made then host = h end
    end
  end
  if speaker == nil and peripheral and peripheral.find then speaker = peripheral.find("speaker") end
  local self = setmetatable({speaker = speaker or nil, queue = {}, samples = {}, host = host or nil}, Sound)
  if self.host and self.host.preload then
    local lines = {}
    for _, line in pairs(VOICE) do lines[#lines + 1] = line end
    pcall(self.host.preload, self.host, lines)
  end
  return self
end

function Sound:play(cue, offsetMs)
  local line = VOICE[cue]
  if line and self.host then pcall(self.host.say, self.host, line, {now = true}) end
  local notes = CUES[cue]
  if not self.speaker or not notes then return end
  local at = os.epoch("utc") + (offsetMs or 0)
  if self.speaker.playSound then
    for _, s in ipairs(SAMPLES[cue] or {}) do
      if #self.samples < MAX_QUEUE then self.samples[#self.samples + 1] = {at = at + s[1], s[2], s[3], s[4]} end
    end
  end
  for _, n in ipairs(notes) do
    if #self.queue >= MAX_QUEUE then return end
    self.queue[#self.queue + 1] = {at = at + n[1], n[2], n[3], n[4]}
  end
end

function Sound:tick(now)
  if self.host then pcall(self.host.tick, self.host) end
  now = now or os.epoch("utc")
  if #self.samples > 0 then
    local later = {}
    for _, q in ipairs(self.samples) do
      if q.at <= now then pcall(self.speaker.playSound, q[1], q[2], q[3]) else later[#later + 1] = q end
    end
    self.samples = later
  end
  if #self.queue == 0 then return end
  local waiting = {}
  for _, q in ipairs(self.queue) do
    if q.at <= now then pcall(self.speaker.playNote, q[1], q[2], q[3]) else waiting[#waiting + 1] = q end
  end
  self.queue = waiting
end

-- Pass every event here: the host needs its downloads and speaker_audio_empty.
function Sound:event(...)
  if self.host then pcall(self.host.event, self.host, ...) end
end

Sound.cues = CUES
Sound.samples = SAMPLES
Sound.voice = VOICE
return Sound
