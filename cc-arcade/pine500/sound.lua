-- Pine 500's sounds, in the manner of an eighties arcade racer: one buzzing engine note, a
-- squeal when the tyres slide, a chirp under braking, and short beeps and thumps for the
-- rest. One clear sound per thing, so each can be told apart without looking. All of it is
-- note blocks played live; nothing is taken from any game. Notes wait in a queue the frame
-- loop plays, so sound never sleeps the game. No speaker means silence.
local M={}
local CUES={ -- {ms to wait, instrument, volume, pitch 0-24}
 count={{0,'bit',1,12}},
 green={{0,'bit',1.2,24},{100,'bit',1.2,24}},
 crash={{0,'basedrum',2,2},{0,'snare',2,4},{80,'snare',1.6,2},{160,'basedrum',1.4,0},{260,'snare',1,0},{380,'snare',.6,0}},
 crash_far={{0,'basedrum',.5,4},{60,'snare',.4,6}},
 hit={{0,'snare',1.4,8},{0,'basedrum',1.2,8}},
 wall={{0,'snare',1.2,14},{60,'snare',.8,10}},
 tap={{0,'basedrum',.8,14}},
 lap={{0,'bit',.8,12},{90,'bit',.8,19}},
 last={{0,'bit',1,12},{90,'bit',1,19},{180,'bit',1,12},{270,'bit',1,24}},
 yellow={{0,'bit',.9,18},{140,'bit',.9,12},{280,'bit',.9,18}},
 left={{0,'pling',1,8},{110,'pling',1,3}},    -- two notes down
 right={{0,'pling',1,15},{110,'pling',1,22}}, -- two notes up
 back={{0,'bit',.8,7},{90,'bit',.8,12},{180,'bit',.8,19}},
 win={{0,'bit',1,12},{130,'bit',1,16},{260,'bit',1,19},{390,'bit',1,24},{650,'bit',1,19},{780,'bit',1.2,24}},
 home={{0,'bit',1,12},{160,'bit',1,12},{320,'bit',1,19}},
}
-- What the tyres are doing, played for as long as they do it: two notes in turn.
-- high warble: sliding. Falling, lower chirp with a hiss: braking. Soft rumble: grass.
local TYRES={
 skid={{'flute',.8,23},{'flute',.8,21}},
 brake={{'flute',.6,12,8},{'hat',.7,4}},
 grass={{'basedrum',.5,4},{'snare',.3,0}},
}
-- Minecraft's own sounds on top (a speaker plays one of these at a time).
local SAMPLE={crash={'entity.generic.explode',1,1.1},wall={'block.anvil.land',.4,1.6},hit={'block.anvil.land',.5,1.2}}
function M.new(speaker)
 speaker=speaker or (peripheral and peripheral.find and peripheral.find('speaker'))
 local queue,engineAt,beat,tyreAt,turn={},0,0,0,0
 local self={}
 function self:play(name)
  if not speaker then return end
  local now=os.epoch('utc')
  if #queue<48 then for _,n in ipairs(CUES[name] or {}) do queue[#queue+1]={now+n[1],n[2],n[3],n[4]} end end
  local s=SAMPLE[name]
  if s and speaker.playSound then pcall(speaker.playSound,s[1],s[2],s[3]) end
 end
 -- pace: 0 (standing) to 1 (flat out), or nil for no engine.
 function self:engine(pace)
  if not speaker or not pace then return end
  local now=os.epoch('utc')
  if now<engineAt then return end
  engineAt=now+100; beat=beat+1
  pcall(speaker.playNote,'bit',.35,math.floor(math.max(0,math.min(1,pace))*14+.5)+beat%2)
 end
 -- kind: 'skid', 'brake', 'grass' or nil. Braking falls in pitch with the pace.
 function self:tyres(kind,pace)
  local notes=TYRES[kind]
  if not speaker or not notes then return end
  local now=os.epoch('utc')
  if now<tyreAt then return end
  tyreAt=now+100; turn=turn%2+1
  local n=notes[turn]
  pcall(speaker.playNote,n[1],n[2],n[3]+math.floor((n[4] or 0)*math.max(0,math.min(1,pace or 0))+.5))
 end
 function self:tick()
  if not speaker then return end
  local now=os.epoch('utc')
  for i=#queue,1,-1 do
   local q=queue[i]
   if q[1]<=now then table.remove(queue,i); pcall(speaker.playNote,q[2],q[3],q[4]) end
  end
 end
 return self
end
return M
