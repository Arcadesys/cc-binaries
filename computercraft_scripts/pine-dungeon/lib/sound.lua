-- Speaker cues for Pine Dungeon. A cue is a list of {delayMs, instrument, volume, pitch}; play()
-- queues it and tick() (run every frame) sounds what is due, so audio never sleeps the event
-- loop. No speaker, or one that errors, is silence rather than a crash.
local Sound = {}
Sound.__index = Sound

local STEP = {{0, "basedrum", 0.35, 0}}
local HIT = {{0, "snare", 0.9, 10}, {0, "basedrum", 0.8, 6}}
local KILL = {{0, "snare", 1, 10}, {0, "basedrum", 1, 6}, {90, "bell", 0.8, 19}}
local CUES = {
  start = {{0, "pling", 0.9, 12}, {120, "pling", 0.9, 16}, {240, "pling", 0.9, 19}},
  step = STEP, step_moss = STEP, step_gravel = STEP, step_sculk = STEP,
  turn = {{0, "hat", 0.3, 16}},
  blocked = {{0, "bass", 0.6, 4}},
  locked = {{0, "bass", 0.8, 6}, {90, "bass", 0.8, 3}},
  door = {{0, "bass", 0.9, 8}, {120, "bass", 0.9, 12}, {240, "chime", 0.7, 19}},
  key = {{0, "bell", 0.9, 18}, {90, "bell", 0.9, 23}},
  chest = {{0, "chime", 0.9, 12}, {100, "chime", 0.9, 16}, {200, "chime", 0.9, 19}},
  vault = {{0, "chime", 1, 12}, {100, "chime", 1, 16}, {200, "chime", 1, 19}, {300, "bell", 1.2, 24},
    {450, "bell", 1.2, 19}, {600, "bell", 1.2, 24}},
  apple = {{0, "harp", 0.9, 12}, {90, "harp", 0.9, 16}, {180, "harp", 0.9, 19}, {270, "harp", 1, 24}},
  hit = HIT, hit_k = HIT, hit_c = HIT, hit_W = HIT,
  whiff = {{0, "hat", 0.5, 22}, {40, "hat", 0.3, 24}},
  kill = KILL, kill_k = KILL, kill_c = KILL,
  hurt = {{0, "bass", 1, 2}, {0, "snare", 0.8, 4}},
  spike = {{0, "snare", 1, 18}, {0, "hat", 0.9, 24}},
  clank = {{0, "iron_xylophone", 0.5, 6}},
  arrow = {{0, "hat", 0.8, 20}, {120, "snare", 0.8, 14}},
  hiss = {{0, "hat", 0.8, 6}, {120, "hat", 0.8, 8}, {240, "hat", 0.9, 10}, {360, "hat", 1, 12}},
  explode = {{0, "basedrum", 1.5, 0}, {0, "bass", 1.5, 0}, {0, "snare", 1.2, 2}, {120, "basedrum", 1.2, 0}},
  fizzle = {{0, "hat", 0.6, 12}, {100, "hat", 0.5, 8}, {200, "hat", 0.4, 4}},
  alert_z = {{0, "didgeridoo", 0.6, 6}},
  alert_k = {{0, "xylophone", 0.6, 14}},
  alert_W = {{0, "didgeridoo", 1, 0}},
  heartbeat = {{0, "basedrum", 1, 0}, {180, "basedrum", 0.8, 0}},
  slam = {{0, "basedrum", 1.5, 0}, {0, "bass", 1.2, 2}},
  boom = {{0, "didgeridoo", 1.5, 0}, {0, "basedrum", 1.5, 0}, {0, "bass", 1.5, 0}, {100, "didgeridoo", 1.2, 2}},
  boom_miss = {{0, "didgeridoo", 0.8, 0}, {100, "didgeridoo", 0.6, 2}},
  warn = {{0, "cow_bell", 1, 18}, {200, "cow_bell", 1, 18}},
  roar = {{0, "didgeridoo", 1.5, 4}, {200, "didgeridoo", 1.5, 1}, {400, "didgeridoo", 1.2, 0}},
  coin = {{0, "pling", 0.8, 19}, {80, "pling", 0.8, 24}},
  steak = {{0, "bit", 0.7, 14}, {80, "bit", 0.7, 18}},
  heal = {{0, "harp", 0.9, 14}, {100, "harp", 0.9, 19}, {200, "harp", 0.9, 23}},
  descend = {{0, "bass", 0.9, 12}, {150, "bass", 0.9, 8}, {300, "bass", 0.9, 4}},
  champion = {{0, "bell", 1.2, 12}, {110, "bell", 1.2, 16}, {220, "bell", 1.2, 19}, {330, "bell", 1.2, 24},
    {520, "chime", 1, 24}},
  win = {{0, "bell", 1, 12}, {130, "bell", 1, 16}, {260, "bell", 1, 19}, {390, "bell", 1, 24},
    {650, "bell", 1, 19}, {780, "bell", 1.2, 24}},
  lose = {{0, "bass", 1, 12}, {300, "bass", 1, 8}, {600, "bass", 1, 4}, {900, "bass", 1.2, 0}},
}

-- Minecraft's own sounds, layered on the notes: {delayMs, sound id, volume, pitch 0.5-2}.
-- They come with the game, so they cost no disk space. A speaker plays one of these per
-- tick (and none while the host is talking), so tick() sends at most one at a time and the
-- rest follow on the next ticks; the order is kept.
local SAMPLES = {
  start = {{300, "ambient.cave", 0.8, 1}},
  step = {{0, "block.stone.step", 0.6, 1}},
  step_moss = {{0, "block.moss.step", 0.8, 1}},
  step_gravel = {{0, "block.gravel.step", 0.7, 1}},
  step_sculk = {{0, "block.sculk.step", 0.8, 1}},
  blocked = {{0, "block.stone.hit", 0.6, 0.8}},
  locked = {{0, "block.chest.locked", 1, 1}},
  door = {{0, "block.iron_door.open", 1, 1}},
  key = {{0, "entity.item.pickup", 1, 0.8}},
  chest = {{0, "block.chest.open", 1, 1}},
  vault = {{0, "block.chest.open", 1, 1}, {300, "entity.player.levelup", 1, 1}},
  apple = {{0, "entity.generic.eat", 1, 1}, {300, "entity.player.levelup", 1, 1.2}},
  hit = {{0, "entity.player.attack.strong", 1, 1}, {250, "entity.zombie.hurt", 1, 1}},
  hit_k = {{0, "entity.player.attack.strong", 1, 1}, {250, "entity.skeleton.hurt", 1, 1}},
  hit_c = {{0, "entity.player.attack.strong", 1, 1}, {250, "entity.creeper.hurt", 1, 1}},
  hit_W = {{0, "entity.player.attack.strong", 1, 1}, {250, "entity.warden.hurt", 1, 1}},
  whiff = {{0, "entity.player.attack.sweep", 0.7, 1.2}},
  kill = {{0, "entity.zombie.death", 1, 1}},
  kill_k = {{0, "entity.skeleton.death", 1, 1}},
  kill_c = {{0, "entity.creeper.death", 1, 1}},
  hurt = {{0, "entity.player.hurt", 1, 1}},
  spike = {{0, "enchant.thorns.hit", 1, 1}},
  clank = {{0, "block.piston.extend", 0.4, 1.4}},
  arrow = {{0, "entity.skeleton.shoot", 1, 1}, {250, "entity.arrow.hit_player", 1, 1}},
  hiss = {{0, "entity.creeper.primed", 1, 1}},
  explode = {{0, "entity.generic.explode", 1, 1}},
  fizzle = {{0, "block.fire.extinguish", 0.7, 1.2}},
  alert_z = {{0, "entity.zombie.ambient", 1, 1}},
  alert_k = {{0, "entity.skeleton.ambient", 1, 1}},
  alert_W = {{0, "entity.warden.sniff", 1, 1}},
  heartbeat = {{0, "entity.warden.heartbeat", 1, 1}},
  slam = {{0, "entity.warden.attack_impact", 1, 1}},
  boom = {{0, "entity.warden.sonic_boom", 1, 1}},
  boom_miss = {{0, "entity.warden.sonic_boom", 0.5, 0.8}},
  warn = {{0, "entity.warden.angry", 1, 1}},
  roar = {{0, "entity.warden.roar", 1, 1}},
  coin = {{0, "entity.experience_orb.pickup", 0.8, 1.2}},
  steak = {{0, "entity.generic.eat", 1, 1}},
  heal = {{0, "entity.generic.drink", 1, 1}},
  descend = {{0, "block.ladder.step", 1, 0.8}, {500, "ambient.cave", 0.8, 1}},
  champion = {{300, "ui.toast.challenge_complete", 1, 1}, {1200, "block.end_portal.spawn", 0.8, 1}},
  win = {{300, "ui.toast.challenge_complete", 1, 1}},
  lose = {{0, "entity.player.death", 1, 1}},
}

-- The casino host's lines (cc-arcade/voice/host/), when the arcade is installed beside
-- this game and a speaker is attached. Clips are fetched once and kept on disk if there is room.
local VOICE = {
  start = "dungeon/start",
  descend = "dungeon/descend",
  champion = "dungeon/champion",
  win = "dungeon/win",
  lose = "dungeon/lose",
  vault = "host/bigwin",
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
    -- One sample per tick: the speaker refuses a second one in the same game tick.
    -- A sample more than 1.5 s late no longer matches the screen: drop it.
    local fresh = {}
    for _, q in ipairs(self.samples) do if q.at > now - 1500 then fresh[#fresh + 1] = q end end
    self.samples = fresh
    local first, pick = nil, nil
    for i, q in ipairs(self.samples) do
      if q.at <= now and (not first or q.at < first.at) then first, pick = q, i end
    end
    if pick then
      table.remove(self.samples, pick)
      pcall(self.speaker.playSound, first[1], first[2], first[3])
    end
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
