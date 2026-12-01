-- loot_provider.lua
-- Listens on the wireless network for item requests.
-- Pulls the item from Refined Storage (Advanced Peripherals RS Bridge)
-- and drops it into a chest.
--
-- Hardware:
--   * Computer with an RS Bridge attached (any side)
--   * A wireless modem on another side
--   * A chest touching the RS Bridge block (see CONFIG.output)
--   * Optional: a monitor for a live log
--
-- Request:  { type = "request", item = "minecraft:diamond", count = 16 }
-- Reply:    { ok = true/false, item = "...", delivered = n, requested = n,
--             error = "...", matches = { ... } }

local CONFIG = {
  protocol        = "loot",
  reply_protocol  = "loot_reply",

  -- Where the chest sits, as seen from the RS Bridge block.
  -- Use: "north", "south", "east", "west", "up", "down".
  -- (The computer already uses one face, so pick a free one.)
  -- Change it without editing this file:  set loot.output east
  output          = settings.get("loot.output") or "north",

  -- Use this instead if the chest hangs on a wired modem network.
  -- Example: "minecraft:chest_3".  set loot.peripheral minecraft:chest_3
  output_peripheral = settings.get("loot.peripheral"),

  max_per_request = settings.get("loot.max") or 256,  -- safety cap per request
  allow           = nil,   -- e.g. { 4, 17 } to allow only those computer IDs
  monitor_scale   = 1.5,   -- bigger text on the monitor
}

---------------------------------------------------------------------------
-- Setup
---------------------------------------------------------------------------

local bridge = peripheral.find("rs_bridge")
if not bridge then
  error("No RS Bridge found. Attach one to this computer.", 0)
end

local modem = peripheral.find("modem", function(_, m) return m.isWireless() end)
if not modem then
  error("No wireless modem found. Attach one to this computer.", 0)
end
rednet.open(peripheral.getName(modem))
rednet.host(CONFIG.protocol, "provider")

local mon = peripheral.find("monitor")
if mon then
  mon.setTextScale(CONFIG.monitor_scale)
  mon.setBackgroundColor(colors.black)
  mon.setTextColor(colors.white)
  mon.clear()
  mon.setCursorPos(1, 1)
end

---------------------------------------------------------------------------
-- Logging (terminal + monitor)
---------------------------------------------------------------------------

local function log(text, color)
  print(text)
  if mon then
    mon.setTextColor(color or colors.white)
    local _, h = mon.getSize()
    local _, y = mon.getCursorPos()
    if y > h then
      mon.scroll(1)
      y = h
    end
    mon.setCursorPos(1, y)
    mon.write(text)
    mon.setCursorPos(1, y + 1)
  end
end

---------------------------------------------------------------------------
-- Storage helpers
---------------------------------------------------------------------------

local function amountOf(item)
  return item.amount or item.count or 0
end

-- Returns a list of matching items, exact id match first.
local function findItems(query)
  query = query:lower()
  local ok, items = pcall(bridge.listItems)
  if not ok or type(items) ~= "table" then
    return nil, "Could not read storage"
  end

  local exact, partial = {}, {}
  for _, item in ipairs(items) do
    local name = (item.name or ""):lower()
    local display = (item.displayName or ""):lower()
    if name == query or display == query then
      exact[#exact + 1] = item
    elseif name:find(query, 1, true) or display:find(query, 1, true) then
      partial[#partial + 1] = item
    end
  end

  if #exact > 0 then return exact end
  return partial
end

local function exportToChest(name, count)
  local filter = { name = name, count = count }
  if CONFIG.output_peripheral then
    return bridge.exportItemToPeripheral(filter, CONFIG.output_peripheral)
  end
  return bridge.exportItem(filter, CONFIG.output)
end

---------------------------------------------------------------------------
-- Request handling
---------------------------------------------------------------------------

local function allowed(sender)
  if not CONFIG.allow then return true end
  for _, id in ipairs(CONFIG.allow) do
    if id == sender then return true end
  end
  return false
end

local function handle(sender, msg)
  if type(msg) ~= "table" then
    return { ok = false, error = "Bad request" }
  end

  if msg.type == "ping" then
    return { ok = true, error = nil }
  end

  if msg.type ~= "request" or type(msg.item) ~= "string" or msg.item == "" then
    return { ok = false, error = "Send { type='request', item=..., count=... }" }
  end

  if not allowed(sender) then
    return { ok = false, error = "Not on the allow list" }
  end

  local count = math.floor(tonumber(msg.count) or 1)
  if count < 1 then count = 1 end
  if count > CONFIG.max_per_request then count = CONFIG.max_per_request end

  local matches, err = findItems(msg.item)
  if not matches then
    return { ok = false, error = err }
  end
  if #matches == 0 then
    return { ok = false, error = "No match for " .. msg.item }
  end
  if #matches > 1 then
    local names = {}
    for i = 1, math.min(#matches, 8) do
      names[i] = matches[i].name
    end
    return { ok = false, error = "More than one match", matches = names }
  end

  local item = matches[1]
  local want = math.min(count, amountOf(item))
  if want < 1 then
    return { ok = false, item = item.name, requested = count,
             delivered = 0, error = "Out of stock" }
  end

  local ok, delivered, exportErr = pcall(exportToChest, item.name, want)
  if not ok then
    return { ok = false, item = item.name, requested = count,
             delivered = 0, error = tostring(delivered) }
  end

  delivered = delivered or 0
  if delivered < 1 then
    return { ok = false, item = item.name, requested = count, delivered = 0,
             error = exportErr or "Chest full or not reachable" }
  end

  return { ok = delivered >= count, item = item.name, requested = count,
           delivered = delivered,
           error = delivered < count and "Partial delivery" or nil }
end

---------------------------------------------------------------------------
-- Main loop
---------------------------------------------------------------------------

log("Loot provider online", colors.lime)
log("ID " .. os.getComputerID() .. "  protocol: " .. CONFIG.protocol, colors.lightGray)

while true do
  local sender, msg = rednet.receive(CONFIG.protocol)
  local ok, reply = pcall(handle, sender, msg)
  if not ok then
    reply = { ok = false, error = "Provider error: " .. tostring(reply) }
  end

  if type(msg) == "table" and msg.type == "request" then
    if reply.delivered and reply.delivered > 0 then
      log("#" .. sender .. " got " .. reply.delivered .. "x " .. tostring(reply.item), colors.lime)
    else
      log("#" .. sender .. " failed: " .. tostring(reply.error), colors.orange)
    end
  end

  rednet.send(sender, reply, CONFIG.reply_protocol)
end
