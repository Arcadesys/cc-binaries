-- Speaker cues: every note is playable, play-by-play reaches the speaker, and no speaker is silence.
local Sound = require("lib.sound")
local App = require("lib.app")

local INSTRUMENTS = {harp = true, basedrum = true, snare = true, hat = true, bass = true, flute = true, bell = true,
  guitar = true, chime = true, xylophone = true, iron_xylophone = true, cow_bell = true, didgeridoo = true, bit = true,
  banjo = true, pling = true}
for name, notes in pairs(Sound.cues) do
  for _, n in ipairs(notes) do
    assert(n[1] >= 0 and INSTRUMENTS[n[2]] and n[3] > 0 and n[3] <= 3 and n[4] >= 0 and n[4] <= 24, "bad note in cue " .. name)
  end
end

local function recorder()
  local heard = {}
  return {playNote = function(instrument, volume, pitch) heard[#heard + 1] = instrument .. ":" .. pitch; return true end}, heard
end

-- Notes wait for their time, then drain; an unknown cue is ignored.
local speaker, heard = recorder()
local s = Sound.new({speaker = speaker})
s:play("step"); s:play("nonsense")
s:tick(0); assert(#heard == 0, "notes sounded before their time")
s:tick(math.huge); assert(#heard == #Sound.cues.step and #s.queue == 0)

-- A speaker that throws never reaches the game.
local noisy = Sound.new({speaker = {playNote = function() error("speaker unplugged") end}})
noisy:play("step"); noisy:tick(math.huge)

-- No speaker: silent no-ops.
local mute = Sound.new({}); mute.speaker = nil
mute:play("step"); mute:tick(math.huge)

-- Playing the dungeon makes the right noises. Each scene is an empty floor 1 room plus what it needs.
local sp, said
local function scene(x, z, facing, monsters)
  sp, said = recorder()
  local app = App.new({sound = Sound.new({speaker = sp})})
  app.state.monsters = monsters or {}
  app.state.player.x, app.state.player.z, app.state.player.facing = x, z, facing
  return app
end
local function zombie(x, z) return {x = x, z = z, kind = "z", hp = 2, maxHp = 2} end
local function heardCue(app, name)
  local want = {}
  for i, n in ipairs(Sound.cues[name]) do want[i] = n[2] .. ":" .. n[4] end
  app.sound:tick(math.huge)
  for i = 1, #said - #want + 1 do
    local ok = true
    for j = 1, #want do if said[i + j - 1] ~= want[j] then ok = false; break end end
    if ok then return true end
  end
  return false
end

local walker = scene(2, 2, "east")
walker:action("forward"); assert(heardCue(walker, "step"), "no footstep")
walker:action("turn_left"); assert(heardCue(walker, "turn"), "no turn tick")
walker:action("attack"); assert(heardCue(walker, "whiff"), "no whiff")
local wall = scene(2, 2, "west")
wall:action("forward"); assert(heardCue(wall, "blocked"), "no wall bump")
local victim = scene(2, 2, "east", {zombie(3, 2)})
victim:action("attack"); assert(heardCue(victim, "kill"), "no kill sound")
local struck = scene(2, 2, "east", {{x = 3, z = 2, kind = "k", hp = 3, maxHp = 3}})
struck:action("attack"); assert(heardCue(struck, "hit"), "no hit sound")
local hurt = scene(2, 2, "north", {zombie(3, 2)})
hurt:action("wait"); assert(heardCue(hurt, "hurt"), "no hurt sound")
local loot = scene(2, 2, "east")
loot.state.items["2:3"] = "$"
loot:action("forward"); assert(heardCue(loot, "coin"), "no coin sound")
local dead = scene(2, 2, "north", {zombie(3, 2)})
dead.state.player.hp = 1
dead:action("wait"); assert(dead.state.phase == "lost" and heardCue(dead, "lose"), "no defeat sound")

-- The new dungeon features each have their own sound.
local function room(monsters)
  local app = scene(2, 2, "east", monsters)
  local st = app.state; st.items = {}
  for z = 2, st.height - 1 do for x = 2, st.width - 1 do st.tiles[z][x] = "." end end
  return app
end
local door = room(); door.state.tiles[2][3] = "+"
door:action("forward"); assert(heardCue(door, "locked"), "no locked rattle")
door.state.player.keys = 1; door:action("forward"); assert(heardCue(door, "door"), "no door creak")
local keyed = room(); keyed.state.items["2:3"] = "="
keyed:action("forward"); assert(heardCue(keyed, "key"), "no key jingle")
local chest = room(); chest.state.items["2:3"] = "&"
chest:action("forward"); assert(heardCue(chest, "chest"), "no chest sound")
local spiked = room(); spiked.state.tiles[2][3] = "^"
if not require("lib.world").spikesUp(spiked.state) then spiked:action("wait") end
spiked:action("forward"); assert(heardCue(spiked, "spike"), "no spike sound")
local hiss = room({{x = 3, z = 2, kind = "c", hp = 2, maxHp = 2}})
hiss:action("turn_left"); assert(heardCue(hiss, "hiss"), "no creeper hiss")
hiss:action("wait"); assert(heardCue(hiss, "explode"), "no explosion")
local archer = room({{x = 6, z = 2, kind = "k", hp = 3, maxHp = 3}})
archer:action("wait"); assert(heardCue(archer, "arrow"), "no arrow")
local weak = room({zombie(2, 3)}); weak.state.player.hp = 4
weak:action("wait"); assert(heardCue(weak, "heartbeat"), "no low-hearts heartbeat")
local moss = room(); moss.state.floor = 2
moss:action("forward"); assert(heardCue(moss, "step_moss"), "no footstep on floor 2")

-- Minecraft's own sounds and the casino host ride along with the notes.
for name, list in pairs(Sound.samples) do
  assert(Sound.cues[name], "sample for unknown cue " .. name)
  for _, s in ipairs(list) do
    assert(s[1] >= 0 and s[2]:match("^[a-z_]+%.[a-z_%.]+$") and s[3] > 0 and s[4] >= 0.5 and s[4] <= 2, "bad sample in " .. name)
  end
end
do
  local said, sounds, ticks, events = {}, {}, 0, 0
  local host = {preload = function() end, say = function(_, line) said[#said + 1] = line end,
    tick = function() ticks = ticks + 1 end, event = function() events = events + 1 end}
  local speaker = {playNote = function() return true end, playSound = function(id) sounds[#sounds + 1] = id; return true end}
  local s = Sound.new({speaker = speaker, host = host})
  for cue, line in pairs(Sound.voice) do
    assert(Sound.cues[cue], "voice for unknown cue " .. cue)
    s:play(cue); assert(said[#said] == line, "host should say " .. line)
  end
  for cue in pairs(Sound.samples) do s:play(cue) end
  local before = #s.samples
  local soon = os.epoch("utc") + 1300 -- every sample due, none stale yet
  s:tick(soon); assert(#sounds == 1 and #s.samples == before - 1, "one sample per speaker tick")
  for _ = 1, 200 do s:tick(soon) end
  assert(ticks > 0 and #s.samples == 0 and #sounds > 1, "samples and host ticked")
  s:event("speaker_audio_empty"); assert(events == 1, "events reach the host")
  -- An older speaker with no playSound still plays the notes.
  local old = Sound.new({speaker = {playNote = function() return true end}, host = host})
  for cue in pairs(Sound.samples) do old:play(cue) end
  old:tick(math.huge); assert(#old.samples == 0)
  -- A sample that could not play for a long while is dropped rather than played late.
  local late = Sound.new({speaker = speaker, host = host})
  late:play("vault"); late:tick(os.epoch("utc") + 5000); assert(#late.samples == 0, "stale samples dropped")
  -- A host that throws never reaches the game.
  local bad = function() error("host broke") end
  local rough = Sound.new({speaker = speaker, host = {say = bad, tick = bad, event = bad, preload = bad}})
  for cue in pairs(Sound.voice) do rough:play(cue) end
  rough:tick(math.huge); rough:event("x")
end

return true
