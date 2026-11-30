-- Autocrafter check with mock chests and a mock crafting turtle. turtlesim
-- has no turtle.craft, so this runs in plain Lua 5.2+ from cc-turtleos/:
--   lua tests/autocraft_mock.lua
-- Mock CC environment for autocraft.lua
local MAX = 64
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
  function p.getItemDetail(slot) local s=c.items[slot]; return s and {name=s.name,count=s.count,tags={}} end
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
-- real recipe the "game" knows: obsidian ring
local function craft(limit)
  local ring = {1,2,3,5,7,9,10,11}
  for i=1,16 do local s=tslots[i]
    local inRing=false for _,r in ipairs(ring) do if r==i then inRing=true end end
    if inRing then if not s or s.name~="mysticalagriculture:obsidian_essence" then return false end
    elseif s then return false end
  end
  local n = limit or 64
  for _,r in ipairs(ring) do n = math.min(n, tslots[r].count) end
  for _,r in ipairs(ring) do tslots[r].count=tslots[r].count-n; if tslots[r].count==0 then tslots[r]=nil end end
  addTo(tslots, 16, "minecraft:obsidian", n*8, sel)
  return true
end
turtle = {
  craft = craft,
  select = function(i) sel=i return true end,
  getSelectedSlot = function() return sel end,
  getItemCount = function(i) return tslots[i] and tslots[i].count or 0 end,
  getItemDetail = function(i) local s=tslots[i]; return s and {name=s.name,count=s.count} end,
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

local job = run("100 essence, batch 8", function(c)
  c.front.items[3] = {name="mysticalagriculture:obsidian_essence", count=64}
  c.front.items[7] = {name="mysticalagriculture:obsidian_essence", count=36}
  c.front.items[1] = {name="minecraft:dirt", count=5}
end)
print("choices:", table.concat(job.options[1].choices, " | "))
run("7 essence: not enough", function(c) c.front.items[1]={name="mysticalagriculture:obsidian_essence",count=7} end)
USER_RECIPES = [[return { { name = "Bad shape", pattern = { "EE", "EE" }, key = { E = "mysticalagriculture:obsidian_essence" } }, { name="Broken", pattern={"X"}, key={} } }]]
run("wrong user recipe", function(c) c.front.items[1]={name="mysticalagriculture:obsidian_essence",count=64} end, {recipe="Bad shape"})
run("every recipe", function(c) c.front.items[1]={name="mysticalagriculture:obsidian_essence",count=64} end, {recipe="Every recipe", batch=64})
USER_RECIPES = "return {"
run("syntax error in recipes.lua", function(c) end, {}, 1)
turtle.craft = nil
run("no crafting table", function(c) end)
