-- Pine 500's sounds: an engine that follows your speed, and a cue for each thing that
-- happens to you. Notes wait in a queue the frame loop plays, so sound never sleeps the
-- game. No speaker means silence.
local M={}
local CUES={
 count={{0,'pling',1,12}},
 green={{0,'pling',1.2,24},{0,'snare',1,12},{80,'didgeridoo',1,8},{160,'didgeridoo',1,14},{240,'didgeridoo',1,20}},
 crash={{0,'basedrum',2,2},{0,'snare',2,4},{60,'basedrum',1.5,0},{120,'snare',1.2,8},{200,'hat',1,6},{330,'iron_xylophone',.8,4},{450,'iron_xylophone',.6,9}},
 crash_far={{0,'basedrum',.5,4},{60,'snare',.4,6}},
 hit={{0,'snare',1.4,10},{0,'basedrum',1,8}},
 wall={{0,'snare',1,16},{50,'hat',.8,10}},
 spin={{0,'flute',.7,22},{70,'flute',.7,20},{140,'flute',.6,18},{210,'flute',.5,16}},
 lap={{0,'bell',.8,12},{90,'bell',.8,16}},
 last={{0,'bell',1,12},{90,'bell',1,16},{180,'bell',1,19},{270,'bell',1,24}},
 yellow={{0,'bit',.9,18},{140,'bit',.9,12},{280,'bit',.9,18}},
 back={{0,'harp',.8,14},{90,'harp',.8,19}},
 win={{0,'bell',1,12},{130,'bell',1,16},{260,'bell',1,19},{390,'bell',1,24},{650,'bell',1,19},{780,'bell',1.2,24}},
 home={{0,'bell',1,12},{160,'bell',1,12},{320,'bell',1,19}},
}
-- Minecraft's own sounds on top (a speaker plays one of these at a time).
local SAMPLE={crash={'entity.generic.explode',1,1.1},wall={'block.anvil.land',.4,1.6},hit={'block.anvil.land',.5,1.2}}
function M.new(speaker)
 speaker=speaker or (peripheral and peripheral.find and peripheral.find('speaker'))
 local queue,engineAt,beat={},0,0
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
  engineAt=now+140; beat=beat+1
  pcall(speaker.playNote,'didgeridoo',.5,math.floor(math.max(0,math.min(23,2+pace*20))+.5)+beat%2)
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
