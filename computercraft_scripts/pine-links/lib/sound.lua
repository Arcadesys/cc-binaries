-- Speaker cues for Pine Links. A cue is a list of {delayMs, instrument, volume, pitch}; play()
-- queues it and tick() (run every frame) sounds what is due, so audio never sleeps the event
-- loop. No speaker, or one that errors, is silence rather than a crash.
local Sound = {}
Sound.__index = Sound

local CUES = {
  start = {{0, "harp", 1, 12}, {120, "harp", 1, 16}, {240, "harp", 1, 19}, {360, "harp", 1.2, 24}},
  tick = {{0, "hat", 0.4, 20}},
  swing = {{0, "snare", 0.8, 22}, {0, "iron_xylophone", 0.8, 24}, {30, "hat", 0.6, 24}},
  putt = {{0, "hat", 0.7, 16}, {0, "xylophone", 0.5, 12}},
  land = {{0, "basedrum", 0.6, 4}},
  green = {{0, "hat", 0.6, 14}, {70, "hat", 0.4, 18}},
  sand = {{0, "snare", 0.5, 4}, {40, "hat", 0.4, 8}},
  ob = {{0, "bass", 1, 10}, {150, "bass", 1, 6}, {300, "bass", 1, 2}},
  cup = {{0, "basedrum", 0.8, 14}, {80, "bell", 1, 19}, {200, "bell", 1, 24}},
  finish = {{0, "bell", 1, 16}, {140, "bell", 1, 19}},
  cheer = {{0, "bell", 1, 12}, {110, "bell", 1, 16}, {220, "bell", 1, 19}, {330, "bell", 1.2, 24},
    {520, "chime", 1, 24}, {640, "chime", 1, 24}},
}

-- Minecraft's own sounds, layered on the notes: {delayMs, sound id, volume, pitch 0.5-2}.
-- They come with the game, so they cost no disk space. A speaker plays one of these at a
-- time and none while the host is talking; a missed one is simply skipped.
local SAMPLES = {
  swing = {{0, "entity.player.attack.sweep", 0.8, 1.4}},
  putt = {{0, "block.wood.hit", 0.6, 1.8}},
  land = {{0, "block.grass.step", 1, 1}},
  sand = {{0, "block.sand.step", 1, 1}},
  ob = {{0, "entity.generic.splash", 1, 1}},
  cup = {{0, "entity.item.pickup", 1, 0.8}},
  cheer = {{300, "entity.firework_rocket.blast", 1, 1}, {700, "entity.firework_rocket.twinkle", 1, 1}},
}

-- The casino host's lines (cc-arcade/voice/host/), when the arcade is installed beside
-- this game and a speaker is attached. Clips are fetched once and kept on disk if there is room.
local VOICE = {
  start = "links/start",
  cheer = "links/cheer",
  finish = "links/finish",
  ob = "links/ob",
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
