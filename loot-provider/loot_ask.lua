-- loot_ask.lua
-- Test client for loot_provider.
-- Usage: loot_ask <item> [count]
-- Example: loot_ask diamond 16

local args = { ... }
if #args < 1 then
  print("Usage: loot_ask <item> [count]")
  return
end

local modem = peripheral.find("modem", function(_, m) return m.isWireless() end)
if not modem then
  error("No wireless modem found.", 0)
end
rednet.open(peripheral.getName(modem))

local provider = rednet.lookup("loot", "provider")
if not provider then
  error("No loot provider answered.", 0)
end

rednet.send(provider, {
  type = "request",
  item = args[1],
  count = tonumber(args[2]) or 1,
}, "loot")

local _, reply = rednet.receive("loot_reply", 5)
if not reply then
  print("No reply from provider #" .. provider)
elseif reply.delivered and reply.delivered > 0 then
  print("Delivered " .. reply.delivered .. "x " .. tostring(reply.item))
  if reply.error then print("Note: " .. reply.error) end
else
  print("Failed: " .. tostring(reply.error))
  if reply.matches then
    for _, name in ipairs(reply.matches) do print("  " .. name) end
  end
end
