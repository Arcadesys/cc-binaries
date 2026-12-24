-- Pine Words attract demo: never today's word. The demo plays an earlier day's puzzle and
-- solves it in four or five guesses, so passers-by see the tiles flip without a spoiler.
local M={}
local DAY=86400000
-- An earlier day's puzzle (never today's or a coming day's word): its date in UTC
-- milliseconds, its word, the list and today's word.
local function playDay()
 local rules=require('pinewords.rules')
 local list=rules.words
 local todayPuzzle=rules.daily(os.epoch('utc'))
 local today=todayPuzzle.word
 -- Days already played: puzzles 1 .. number-1 (the list repeats once it runs out).
 local past=math.min(#list,todayPuzzle.number-1)
 local pick
 for _=1,20 do
  pick=past>=1 and list[math.random(1,past)] or list[#list]
  if pick[2]~=today then break end
 end
 return rules.dayOf(pick[1])*DAY,pick[2],list,today
end
function M.run(ctx)
 local ms,word,list,today=playDay()
 local guesses={}
 local pool=require('pinewords.guesses'):gsub('[^%u]','')
 local count=math.random(3,4)
 while #guesses<count do
  -- Wrong guesses come from the accepted-guess list, not from the answers.
  local i=math.random(0,math.floor(#pool/5)-1)
  local w=pool:sub(i*5+1,i*5+5)
  if w:match('^%u%u%u%u%u$') and w~=word and w~=today then guesses[#guesses+1]=w end
 end
 guesses[#guesses+1]=word
 ctx.typing=table.concat(guesses,'\n')..'\n'
 require('pinewords.app').run({target=ctx.target,args={},now=function() return ms end,
  sound=ctx.silent,voice=ctx.quiet,button=function() end})
end
-- One letter every .3 seconds, ENTER after each word, then a pause while it flips.
function M.bot(ctx,now)
 if not ctx.typing then return end
 ctx.next=ctx.next or now+1.5
 if now<ctx.next then return end
 ctx.at=(ctx.at or 0)+1
 local c=ctx.typing:sub(ctx.at,ctx.at)
 if c=='' then ctx.typing=nil; return end
 if c=='\n' then ctx.next=now+3; return {{'key',keys.enter,false}} end
 ctx.next=now+.3
 return {{'char',c:lower()}}
end
return M
