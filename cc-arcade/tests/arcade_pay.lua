-- Each arcade game asks for its credit when a new game starts, and stays put if refused.
-- Execute with: python3 cc-arcade/tools/test_contracts.py --suite tests/arcade_pay.lua
-- Loads each game's real lib/app.lua with sound and network stubbed; no rendering.
local count=0
local function check(v,msg) count=count+1; assert(v,msg) end
local function eq(a,b,msg) check(a==b,(msg or '')..': expected '..tostring(b)..', got '..tostring(a)) end
bit32=bit32 or load('return {bxor=function(a,b) return a~b end}')()
colors=colors or setmetatable({},{__index=function() return 1 end})
os.epoch=os.epoch or function() return 1 end
local basePath=package.path
local function load(folder)
 for name in pairs(package.loaded) do if name:match('^lib%.') then package.loaded[name]=nil end end
 package.path='../computercraft_scripts/'..folder..'/?.lua;'..basePath
 local App=require('lib.app')
 local paid,calls=false,0
 local coin=function() calls=calls+1; if paid then return true,'PAID 1 CREDIT' end return false,'INSERT HOUSE CARD: 1 CREDIT PER GAME' end
 local net={send=function() end,broadcast=function() end,open=function() end,isOpen=function() return true end,lookup=function() end,host=function() end}
 local app=App.new({coin=coin,sound={play=function() end,tick=function() end},rednet=net,find=function() end,now=function() return 0 end,solo=true})
 return app,function(v) paid=v end,function() return calls end
end
local function message(app) return app.message or (app.state and app.state.message) or app.notice or '' end

for _,g in ipairs({{'pine-ball','start','SETUP','INTRO'},{'pine-lanes','start','SETUP','MASCOTS'},{'pine-links','start','TITLE','AIM'}}) do
 local folder,action,before,after=g[1],g[2],g[3],g[4]
 local app,allow,calls=load(folder)
 eq(app.phase,before,folder..' opens on its title')
 app:action(action)
 eq(app.phase,before,folder..' stays on its title without a credit')
 check(message(app):find('INSERT HOUSE CARD'),folder..' tells the player why')
 allow(true); app:action(action)
 eq(app.phase,after,folder..' starts once paid'); eq(calls(),2,folder..' asked twice')
end

-- Pine Lanes: starting a new match from the final screen costs a credit too.
do
 local app,allow,calls=load('pine-lanes')
 app.phase='FINAL'; app:action('restart')
 eq(app.phase,'FINAL','Lanes rematch refused without a credit')
 allow(true); app:action('restart'); eq(app.phase,'AIM','Lanes rematch once paid')
end

-- Pine Dungeon is paid at launch; NEW GAME from its menu costs a credit.
do
 local app,allow,calls=load('pine-dungeon')
 local world=app.state; app.overlay='menu'
 app:action('new')
 check(app.state==world,'Dungeon keeps the current run without a credit')
 check(message(app):find('INSERT HOUSE CARD'),'Dungeon says why')
 allow(true); app:action('new')
 check(app.state~=world,'Dungeon starts a new run once paid')
end

-- Pine Face: the host's first START was paid at launch; the next one is charged.
do
 local app,allow,calls=load('pine-face')
 app.prepaid=true
 app:command('start'); eq(calls(),0,'First START uses the launch payment'); eq(app.session.phase,'play','Host game starts')
end
print('PASS arcade pay to play ('..count..' checks)')
