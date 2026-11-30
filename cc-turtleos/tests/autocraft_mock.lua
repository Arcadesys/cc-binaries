-- Autocrafter check with mock chests and a mock crafting turtle. turtlesim
-- has no turtle.craft, so this runs in plain Lua 5.2+ from cc-turtleos/:
--   lua tests/autocraft_mock.lua
-- Mock CC environment for autocraft.lua
local MAX = 64
CRYSTAL_NAME = "mysticalagriculture:infusion_crystal"
local function newChest(size) return { size = size or 27, items = {} } end
local chests = { front = newChest(), top = newChest(), bottom = newChest() }
local tslots, sel = {}, 1
local function addTo(list, size, name, n, first)
  local order = {}
  if first then order[#order+1] = first end
  for i=1,size do if i ~= first then order[#order+1]=i end end
  for _, i in ipairs(order) do
    if n == 0 then break end
    local s = list[i]
    if not s then local k = math.min(n, MAX); list[i] = {name=name,count=k}; n=n-k
    elseif s.name == name and s.count < MAX then local k = math.min(n, MAX-s.count); s.count=s.count+k; n=n-k end
  end
  return n
end
local function wrapChest(side)
  local c = chests[side]
  local p = {}
  function p.list() local o={} for k,v in pairs(c.items) do o[k]={name=v.name,count=v.count} end return o end
  function p.getItemDetail(slot) local s=c.items[slot]; return s and {name=s.name,count=s.count,tags={["mysticalagriculture:infusion_crystals"]=s.name==CRYSTAL_NAME}} end
  function p.pushItems(to, slot, limit)
    local dst = chests[to]; assert(dst, "bad target "..tostring(to))
    local s = c.items[slot]; if not s then return 0 end
    local n = math.min(limit or s.count, s.count)
    local left = addTo(dst.items, dst.size, s.name, n)
    local moved = n-left; s.count=s.count-moved; if s.count==0 then c.items[slot]=nil end
    return moved
  end
  return p
end
peripheral = { wrap = function(side) if chests[side] then return wrapChest(side) end end,
  getName = function() return "top" end }
local function firstItem(c) for i=1,c.size do if c.items[i] then return i end end end
local function suck(side, n)
  local c = chests[side]; local i = firstItem(c); if not i then return false end
  local s = c.items[i]; local k = math.min(n or MAX, s.count)
  local left = addTo(tslots, 16, s.name, k, sel)
  s.count = s.count-(k-left); if s.count==0 then c.items[i]=nil end
  return k-left > 0
end
local function drop(side, n)
  local s = tslots[sel]; if not s then return false end
  local c = chests[side]; local k = math.min(n or s.count, s.count)
  local left = addTo(c.items, c.size, s.name, k)
  s.count = s.count-(k-left); if s.count==0 then tslots[sel]=nil end
  return k-left > 0
end
-- Recipes the mock "game" knows: { cells = {slot = name}, out, count, tool }.
-- A tool (Infusion Crystal) stays in its cell, as in Minecraft.
local CRYSTAL = "mysticalagriculture:infusion_crystal"
local GAME = {
  { cells = {}, out = "minecraft:obsidian", count = 8 },
  { cells = { [2]="mysticalagriculture:inferium_essence", [5]="mysticalagriculture:inferium_essence",
              [7]="mysticalagriculture:inferium_essence", [10]="mysticalagriculture:inferium_essence",
              [6]=CRYSTAL }, out = "mysticalagriculture:prudentium_essence", count = 1, tool = 6 },
}
for _, r in ipairs({1,2,3,5,7,9,10,11}) do GAME[1].cells[r] = "mysticalagriculture:obsidian_essence" end
local function craft(limit)
  for _, g in ipairs(GAME) do
    local ok = true
    for i=1,16 do local s=tslots[i]
      if g.cells[i] then if not s or s.name~=g.cells[i] then ok=false end
      elseif s then ok=false end
    end
    if ok then
      local n = limit or 64
      for i in pairs(g.cells) do if i ~= g.tool then n = math.min(n, tslots[i].count) end end
      for i in pairs(g.cells) do if i ~= g.tool then tslots[i].count=tslots[i].count-n; if tslots[i].count==0 then tslots[i]=nil end end end
      addTo(tslots, 16, g.out, n*g.count, sel)
      return true
    end
  end
  return false
end
turtle = {
  craft = craft,
  select = function(i) sel=i return true end,
  getSelectedSlot = function() return sel end,
  getItemCount = function(i) return tslots[i] and tslots[i].count or 0 end,
  getItemDetail = function(i) local s=tslots[i]; return s and {name=s.name,count=s.count,tags={["mysticalagriculture:infusion_crystals"]=s.name==CRYSTAL_NAME}} end,
  suck = function(n) return suck("front",n) end,
  suckUp = function(n) return suck("top",n) end,
  drop = function(n) return drop("front",n) end,
  dropUp = function(n) return drop("top",n) end,
  dropDown = function(n) return drop("bottom",n) end,
}
fs = { exists = function(p) return p=="/recipes.lua" and USER_RECIPES ~= nil end }
local realLoadfile = loadfile
loadfile = function(p, m, env) return load(USER_RECIPES, "recipes", m, env) end

local function total(c, name) local n=0 for _,s in pairs(c.items) do if s.name==name then n=n+s.count end end return n end

local function run(label, setupFn, opts, waits)
  for _,c in pairs(chests) do c.items = {} end
  tslots = {}; sel = 1
  setupFn(chests)
  package.loaded["autocraft"] = nil
  local job = dofile("turtleos/strategies/crafter/autocraft.lua")
  local stop, waited = false, 0
  local ctx = { status=function() end, log=function(t) print("  log: "..t) end,
    count=function(k,n) print("  count "..k.." +"..n) end,
    stopping=function() return stop end,
    wait=function(s,l) waited=waited+1 print("  wait: "..l); if waited>=(waits or 1) then stop=true end end }
  local o = {recipe=job.options[1].default, batch=8, wait=10}
  for k,v in pairs(opts or {}) do o[k]=v end
  print("== "..label.." (recipe="..o.recipe..")")
  local ok, res = pcall(job.run, o, ctx)
  print("  result:", ok, res)
  print(string.format("  input essence=%d  output obsidian=%d  buffer items=%s  turtle empty=%s",
    total(chests.front,"mysticalagriculture:obsidian_essence"), total(chests.bottom,"minecraft:obsidian"),
    tostring(next(chests.top.items)~=nil), tostring(next(tslots)==nil)))
  return job
end

run("inferium + 1 crystal -> prudentium", function(c)
  c.front.items[1] = {name="mysticalagriculture:inferium_essence", count=64}
  c.front.items[2] = {name="mysticalagriculture:inferium_essence", count=55}
  c.front.items[9] = {name=CRYSTAL_NAME, count=1}
end, {batch=16})
print(string.format("  crystal back in input=%s  prudentium out=%d", tostring(total(chests.front, CRYSTAL_NAME)==1), total(chests.bottom,"mysticalagriculture:prudentium_essence")))
run("inferium, no crystal", function(c) c.front.items[1] = {name="mysticalagriculture:inferium_essence", count=64} end)
local job = run("100 essence, batch 8", function(c)
  c.front.items[3] = {name="mysticalagriculture:obsidian_essence", count=64}
  c.front.items[7] = {name="mysticalagriculture:obsidian_essence", count=36}
  c.front.items[1] = {name="minecraft:dirt", count=5}
end, {recipe="Obsidian (MA)"})
print("choices:", table.concat(job.options[1].choices, " | "))
run("7 essence: not enough", function(c) c.front.items[1]={name="mysticalagriculture:obsidian_essence",count=7} end, {recipe="Obsidian (MA)"})
USER_RECIPES = [[return { { name = "Bad shape", pattern = { "EE", "EE" }, key = { E = "mysticalagriculture:obsidian_essence" } }, { name="Broken", pattern={"X"}, key={} } }]]
run("wrong user recipe", function(c) c.front.items[1]={name="mysticalagriculture:obsidian_essence",count=64} end, {recipe="Bad shape"})
run("every recipe", function(c) c.front.items[1]={name="mysticalagriculture:obsidian_essence",count=64} end, {recipe="Every recipe", batch=64})
USER_RECIPES = nil
USER_RECIPES = "return {"
run("syntax error in recipes.lua", function(c) end, {}, 1)
turtle.craft = nil
run("no crafting table", function(c) end)
