-- Speaker cues for Pine Ball. A cue is a list of {delayMs, instrument, volume, pitch}; play()
-- queues it and tick() (run every frame) sounds what is due, so audio never sleeps the event
-- loop. No speaker, or one that errors, is silence rather than a crash.
local Sound = {}
Sound.__index = Sound

local CUES = {
  playball = {{0, "bell", 1, 12}, {130, "bell", 1, 16}, {260, "bell", 1, 19}, {420, "bell", 1.2, 24}},
  pitch = {{0, "hat", 0.5, 6}, {70, "hat", 0.4, 12}},
  swing = {{0, "snare", 0.6, 20}, {40, "hat", 0.5, 24}},
  hit_weak = {{0, "basedrum", 0.8, 6}},
  hit_good = {{0, "basedrum", 1, 10}, {0, "snare", 0.9, 18}},
  hit_perfect = {{0, "basedrum", 1.2, 12}, {0, "snare", 1.2, 22}, {40, "bell", 1, 24}},
  foul = {{0, "bit", 0.7, 8}, {90, "bit", 0.7, 4}},
  strike = {{0, "basedrum", 1, 4}, {0, "hat", 1, 20}},
  ball = {{0, "hat", 0.5, 14}, {0, "bass", 0.5, 8}},
  strikeout = {{0, "basedrum", 1, 6}, {0, "bass", 1, 10}, {150, "bass", 1, 6}, {300, "bass", 1, 2}},
  walk = {{0, "pling", 0.8, 12}, {100, "pling", 0.8, 16}},
  single = {{0, "xylophone", 1, 14}, {100, "xylophone", 1, 19}},
  double = {{0, "xylophone", 1, 14}, {90, "xylophone", 1, 17}, {180, "xylophone", 1, 21}},
  triple = {{0, "xylophone", 1, 14}, {90, "xylophone", 1, 17}, {180, "xylophone", 1, 21}, {270, "xylophone", 1, 24}},
  homerun = {{0, "bell", 1.2, 12}, {110, "bell", 1.2, 16}, {220, "bell", 1.2, 19}, {330, "bell", 1.2, 24},
    {330, "basedrum", 1.2, 8}, {520, "chime", 1, 24}, {640, "chime", 1, 24}, {760, "chime", 1, 24}},
  out = {{0, "bass", 1, 8}, {120, "bass", 1, 4}},
  run = {{0, "pling", 1, 19}, {90, "pling", 1, 24}},
  error = {{0, "bit", 0.8, 12}, {120, "bit", 0.8, 9}, {240, "bit", 0.8, 6}},
  final = {{0, "bell", 1, 12}, {130, "bell", 1, 16}, {260, "bell", 1, 19}, {390, "bell", 1, 24},
    {650, "bell", 1, 19}, {780, "bell", 1.2, 24}},
}

-- Minecraft's own sounds, layered on the notes: {delayMs, sound id, volume, pitch 0.5-2}.
-- They come with the game, so they cost no disk space. A speaker plays one of these at a
-- time and none while the host is talking; a missed one is simply skipped.
local SAMPLES = {
  pitch = {{0, "entity.arrow.shoot", 0.5, 1.5}},
  hit_weak = {{0, "block.wood.hit", 1, 1.2}},
  hit_good = {{0, "entity.zombie.attack_wooden_door", 0.6, 1.6}},
  hit_perfect = {{0, "entity.zombie.attack_wooden_door", 1, 1.3}},
  foul = {{0, "block.wood.hit", 0.8, 0.8}},
  strike = {{0, "entity.item.pickup", 0.6, 0.6}},
  out = {{120, "entity.villager.no", 0.8, 1}},
  run = {{0, "entity.experience_orb.pickup", 0.8, 1}},
  homerun = {{250, "entity.firework_rocket.launch", 1, 1}, {900, "entity.firework_rocket.twinkle", 1, 1}},
  final = {{300, "entity.player.levelup", 1, 1}},
}

-- The casino host's lines (cc-arcade/voice/host/), when the arcade is installed beside
-- this game and a speaker is attached. Clips are fetched once and kept on disk if there is room.
local VOICE = {
  playball = "ball/playball",
  homerun = "ball/homerun",
  strikeout = "ball/strikeout",
  final = "ball/final",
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
