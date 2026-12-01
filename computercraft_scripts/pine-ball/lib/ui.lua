-- Text HUD and touch targets. Four status rows on top, two button rows at the bottom.
-- Touch first: the field itself is the swing button (where you tap aims the hit), and in a
-- duel the pitcher taps the field to place the pitch. Choices are tiles to tap, not -/+.
-- Buttons are dark text on light colours (or white on red), and a chosen tile is marked
-- with > < as well as colour.
local bb = require("lib.baseball")
local ui = {}

local PITCH_NAMES = {"FASTBALL", "CHANGEUP", "CURVE L", "CURVE R"}
ui.PITCH_NAMES = PITCH_NAMES
ui.INNINGS = {1, 3, 5, 7, 9}

local function button(id, label, x, y, w, h, tone) return {id = id, label = label, x = x, y = y, w = w, h = h, tone = tone} end

-- The 3D view: rows 5 .. (h - two button rows).
function ui.scene(w, h)
  local rowH = h < 24 and 2 or 3
  return {x = 1, y = 5, w = w, h = math.max(1, h - 4 - rowH * 2)}
end

function ui.layout(w, h, phase, view)
  local out = {rowH = h < 24 and 2 or 3}
  local rowH = out.rowH
  if w < 39 or h < 19 then
    out[1] = button("quit", "QUIT", 1, h, w, 1, "stop"); out.small = true; return out
  end
  local startY = h - rowH * 2 + 1
  -- items: {id, label, span, tone}; cells share the width with a one-column gap.
  local function row(r, items)
    local cols = 0
    for _, it in ipairs(items) do cols = cols + (it[3] or 1) end
    local cellW = math.floor((w - (#items - 1)) / cols)
    local x = 1
    for i, it in ipairs(items) do
      local span = it[3] or 1
      local width = i == #items and (w - x + 1) or (cellW * span)
      out[#out + 1] = button(it[1], it[2], x, startY + (r - 1) * rowH, width, rowH, it[4])
      x = x + width + 1
    end
  end
  local function chosen(label, yes) return yes and (">" .. label .. "<") or label end
  local scene = ui.scene(w, h)
  -- An invisible target over the 3D view; input reports where in it the tap landed.
  local function field(id) out[#out + 1] = {id = id, zone = true, x = scene.x, y = scene.y, w = scene.w, h = scene.h} end
  local mode = view and view.mode or "cpu"
  if phase == "SETUP" then
    local items = {{"mode_cpu", chosen("VS CPU", mode == "cpu"), 2, mode == "cpu" and "pick" or "plain"},
      {"mode_duel", chosen("2 PLAYERS", mode == "duel"), 2, mode == "duel" and "pick" or "plain"}}
    local innings = view and view.innings or bb.DEFAULT_INNINGS
    for _, n in ipairs(ui.INNINGS) do items[#items + 1] = {"innings_" .. n, chosen(tostring(n), innings == n), 1, innings == n and "pick" or "plain"} end
    row(1, items)
    row(2, {{"start", "PLAY BALL  (" .. innings .. " INNINGS)", 3, "go"}, {"help", "HELP", 1, "plain"}})
  elseif phase == "FINAL" then
    row(1, {{"restart", "NEW SETUP", 1, "plain"}, {"quit", "QUIT", 1, "stop"}})
    row(2, {{"swing", "PLAY AGAIN", 1, "go"}})
  elseif phase == "HELP" or phase == "PAUSED" then
    row(1, {{"restart", "NEW GAME", 1, "plain"}, {"quit", "QUIT", 1, "stop"}})
    row(2, {{"start", "RESUME", 1, "go"}})
  elseif phase == "PITCH_SELECT" then
    local d = view and view.draft or {type = 1}
    local items = {}
    for n, name in ipairs(PITCH_NAMES) do items[#items + 1] = {"pitch_" .. n, chosen(name, d.type == n), 1, d.type == n and "pick" or "plain"} end
    row(1, items)
    row(2, {{"throw", "THROW " .. PITCH_NAMES[d.type or 1], 3, "go"}, {"pause", "MENU", 1, "plain"}})
    field("spot")
  else
    -- Batting: one tall SWING button and MENU; tapping the field swings too, aimed.
    out[#out + 1] = button("swing", phase == "INTRO" and "SKIP INTRO" or "SWING", 1, startY, w - 12, rowH * 2, "go")
    out[#out + 1] = button("pause", "MENU", w - 10, startY, 11, rowH * 2, "plain")
    field("tapswing")
  end
  return out
end

-- Where a field tap aims the swing: left/right thirds pull that way, the top third lifts,
-- the bottom third chops. fx, fy are 0..1 across the 3D view.
function ui.tapAim(fx, fy)
  return {x = fx < 1 / 3 and -1 or fx > 2 / 3 and 1 or 0, y = fy < 1 / 3 and 1 or fy > 2 / 3 and -1 or 0}
end
-- Where a field tap puts a duel pitch, in zone units, snapped to the keyboard's steps.
function ui.tapSpot(fx, fy)
  local lim, step = bb.PITCH_LOCATION_LIMIT, bb.PITCH_AIM_STEP
  local function snap(v) v = math.max(-lim, math.min(lim, v)); return math.floor(v / step + .5) * step end
  return snap((fx - .5) * 2 * lim), snap((.5 - fy) * 2 * lim)
end

local function ascii(s) return (tostring(s):gsub("[\128-\255]", "")) end
local function put(t, x, y, text, fg, bg, width)
  local w, h = t.getSize()
  if y < 1 or y > h or x > w then return end
  text = ascii(text)
  width = math.max(0, math.min(width or #text, w - x + 1))
  text = text:sub(1, width)
  t.setCursorPos(x, y); t.setTextColor(fg); t.setBackgroundColor(bg)
  t.write(text .. string.rep(" ", math.max(0, width - #text)))
end
ui.put = put

function ui.draw(t, view, buttons)
  local w, h = t.getSize()
  local black, white, gold = colors.black, colors.white, colors.yellow
  if buttons.small then
    t.setBackgroundColor(black); t.clear()
    put(t, 1, 1, "PINE BALL", black, gold, w); put(t, 1, 2, "RESIZE TO 39x19", white, black, w)
    put(t, 1, h, "QUIT", black, colors.lime, w)
    return
  end
  local b = view.board or {}
  local score = b.score or {light = 0, dark = 0}
  local bases = b.bases or {}
  local half = b.half == "bottom" and "BOT" or "TOP"
  local diamond = (bases.first and "1" or "-") .. (bases.second and "2" or "-") .. (bases.third and "3" or "-")
  local title = ("LIGHT %d  DARK %d | %s %d | B%d S%d O%d | %s"):format(score.light, score.dark, half, b.inning or 1,
    b.balls or 0, b.strikes or 0, b.outs or 0, diamond)
  if view.phase == "SETUP" then title = "PINE BALL | ROGERS BARK MUNICIPAL FIELD" end
  put(t, 1, 1, title, black, gold, w)
  local row2
  if view.phase == "SETUP" then
    row2 = ("%s | %d INNINGS"):format(view.mode == "duel" and "2-PLAYER DUEL" or "CPU PITCHES", view.innings)
  elseif view.batter then
    local roles = view.roles and (" | " .. view.roles.batter .. " BATS") or ""
    row2 = ("AB: %s #%d (%s)%s"):format(view.batter.name, view.batter.number, view.batter.bats, roles)
  end
  put(t, 1, 2, row2 or "", white, black, w)
  if view.flash then
    put(t, 1, 3, view.flash.label, view.flash.big and gold or white, black, w)
    put(t, 1, 4, view.flash.detail or "", white, black, w)
  else
    put(t, 1, 3, view.message or "", gold, black, w)
    local line4 = ""
    if view.phase == "PITCH_SELECT" and view.draft then
      line4 = ("TAP THE FIELD TO PLACE IT  X%+.2f Y%+.2f"):format(view.draft.x, view.draft.y)
    elseif view.phase ~= "SETUP" and view.phase ~= "FINAL" then
      local a = view.aim or {x = 0, y = 0}
      line4 = "TAP THE FIELD TO SWING - WHERE YOU TAP AIMS"
    end
    put(t, 1, 4, line4, white, black, w)
  end
  if view.phase == "HELP" then
    local lines = {"BATTER: tap the field (or SWING, or Space) just", "before the plate. Tap left/right of the field to",
      "pull that way, high to lift, low to chop.", "DUEL PITCHER: tap a pitch, tap the field, THROW."}
    for i, l in ipairs(lines) do put(t, 1, 4 + i, l, white, black, w) end
  elseif view.phase == "PAUSED" then
    put(t, 1, 5, "PAUSED | RESUME, NEW GAME OR QUIT", gold, black, w)
  end
  local tones = {go = {black, colors.lime}, plain = {black, white}, pick = {black, gold}, stop = {white, colors.red}}
  for _, btn in ipairs(buttons) do
    if not btn.zone then
      local tone = tones[btn.tone or "plain"] or tones.plain
      local fg, bg = tone[1], tone[2]
      for y = btn.y, math.min(h, btn.y + btn.h - 1) do put(t, btn.x, y, string.rep(" ", btn.w), fg, bg, btn.w) end
      put(t, btn.x + math.max(0, math.floor((btn.w - #btn.label) / 2)), btn.y + math.floor((btn.h - 1) / 2), btn.label, fg, bg, math.min(#btn.label, btn.w))
    end
  end
  t.setCursorPos(1, h)
end

return ui
