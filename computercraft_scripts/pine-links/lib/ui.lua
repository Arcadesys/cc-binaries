-- Pine Links' screens: two big heading lines, the course, then big buttons.
local big = require("lib.big")
local ui = {}

-- Buttons for a phase. Rows count from the top of the button area; a shot in the air uses
-- one row, so the course gets the rest.
function ui.layout(w, h, phase)
  local rowH, _, sceneY = big.metrics(h)
  local moving = phase == "SIMULATE" or phase == "SHOT_PLAYBACK"
  local out = {rows = moving and 1 or 3, rowH = rowH}
  local startY = math.max(1, h - rowH * out.rows + 1)
  out.startY = startY
  if w < 39 or h < 19 then
    out.small = true
    out[1] = {id = "quit", label = "QUIT", x = 1, y = math.max(1, h - rowH + 1), w = w, h = math.min(h, rowH)}
    return out
  end
  -- items: {id, label, share of the width}; tall: how many rows high.
  local function row(r, items, tall)
    local total, room, x = 0, w - (#items - 1), 1
    for _, it in ipairs(items) do total = total + (it[3] or 1) end
    for i, it in ipairs(items) do
      local bw = i == #items and w - x + 1 or math.floor(room * (it[3] or 1) / total)
      out[#out + 1] = {id = it[1], label = it[2], x = x, y = startY + (r - 1) * rowH, w = bw, h = rowH * (tall or 1)}
      x = x + bw + 1
    end
  end
  local function zone(id) out[#out + 1] = {id = id, zone = true, x = 1, y = sceneY, w = w, h = math.max(1, startY - sceneY)} end

  if phase == "TITLE" then
    row(1, {{"club_prev", "<"}, {"club_next", ">"}}, 2)
    row(3, {{"start", "START", 2}, {"help", "HELP"}})
  elseif phase == "SCORECARD" then
    row(1, {{"restart", "PLAY AGAIN"}}, 2)
    row(3, {{"quit", "QUIT"}})
  elseif phase == "PAUSED" then
    row(1, {{"start", "RESUME"}, {"restart", "RESTART"}})
    row(2, {{"help", "HELP"}})
    row(3, {{"quit", "QUIT"}})
  elseif phase == "HELP" then
    row(1, {{"start", "BACK TO GAME"}}, 2)
    row(3, {{"restart", "RESTART"}, {"quit", "QUIT"}})
  elseif moving then
    row(1, {{"skip", "SKIP", 2}, {"pause", "MENU"}})
    zone("skip")
  else
    -- AIM: tap the course left or right of centre to swing the aim that way (the further
    -- out, the bigger the turn), tap along the POWER bar, then SWING. The club's name
    -- counts as part of the > button.
    out[1] = {id = "power", label = "", slider = true, x = 1, y = startY, w = w, h = rowH}
    row(2, {{"club_prev", "<", 5}, {"club_name", "", 12}, {"club_next", ">", 5}, {"aim_cup", "AIM CUP", 14}})
    row(3, {{"swing", "SWING", 2}, {"view", "VIEW"}, {"pause", "MENU"}})
    zone("aim")
  end
  return out
end

local function ascii(s) return (tostring(s):gsub("\226\128\148", "-"):gsub("[\128-\255]", "")) end
local function writeAt(t, x, y, s, fg, bg, maxW)
  s = ascii(s)
  local w, h = t.getSize()
  if y < 1 or y > h or x > w then return end
  local n = math.min(maxW or #s, w - x + 1)
  s = s:sub(1, math.max(0, n))
  t.setCursorPos(x, y); t.setTextColor(fg); t.setBackgroundColor(bg)
  t.write(s .. string.rep(" ", math.max(0, n - #s)))
end

local function metres(m) return m < 10 and ("%.1fM"):format(m) or ("%dM"):format(math.floor(m + .5)) end
local function count(n, word) return n .. " " .. word .. (n == 1 and "" or "S") end

-- The two heading lines: the score, then the one thing that matters now.
function ui.heading(view)
  local phase = view.phase
  local score = "PAR 3  " .. count(view.strokes or 0, "STROKE")
  if phase == "TITLE" then return "PINE LINKS", "MASCOT: " .. require("lib.mascots").get(view.mascot or 1).name end
  if phase == "PAUSED" then return "PAUSED", score end
  if phase == "HELP" then return "HOW TO PLAY", "AIM, POWER, SWING" end
  if phase == "SCORECARD" then return "HOLE COMPLETE", ascii(view.scoreLabel or ""):upper() end
  if phase == "SIMULATE" or phase == "SHOT_PLAYBACK" then
    return score, view.club and view.club.id == "putter" and "BALL ROLLING..." or "BALL IN THE AIR..."
  end
  local fc = view.forecast
  if not fc then return score, metres(view.toCup or 0) .. " TO CUP" end
  if fc.penalty then return score, {"OUT OF BOUNDS!"} end
  if fc.finish.phase == "finished" then return score, "GOES IN THE CUP!" end
  if fc.finish.lie == "sand" then return score, "LANDS IN SAND!" end
  local verb = view.club and view.club.id == "putter" and "STOPS " or "LANDS "
  local far = metres(require("lib.golf").distanceToCup(fc.finish))
  return score, {verb .. far .. " FROM CUP", "MISSES BY " .. far}
end

local help = {"1. TAP THE GRASS LEFT OR RIGHT TO AIM", "2. TAP THE POWER BAR", "3. TAP SWING",
  "KEYS", "ARROWS AIM AND POWER    Q/E CLUB", "SPACE SWING   A AIM AT CUP   F FINE", "TAB VIEW   S SKIP   P MENU", "R RESTART   BACKSPACE QUIT"}

function ui.draw(t, view, buttons)
  local w, h = t.getSize()
  local white, black, gold = colors.white, colors.black, colors.yellow
  local phase = view.phase
  if buttons.small then
    t.setBackgroundColor(black); t.clear()
    writeAt(t, 1, 1, "PINE LINKS", black, gold, w)
    writeAt(t, 1, 2, "RESIZE TO 39x19", white, black, w)
    writeAt(t, 1, 3, "TO PLAY OR QUIT", white, black, w)
    local b = buttons[1]
    big.box(t, b.x, b.y, b.w, b.h, b.label, white, colors.red)
    t.setCursorPos(1, h)
    return
  end
  local _, _, sceneY = big.metrics(h)
  local startY = buttons.startY
  big.heading(t, w, h, ui.heading(view))

  if phase == "HELP" then
    for y = sceneY, startY - 1 do writeAt(t, 1, y, "", white, black, w) end
    big.list(t, sceneY, w, startY - sceneY, help, 4)
  elseif phase == "DIAGNOSTIC" then
    writeAt(t, 1, sceneY, "INPUT: " .. tostring(view.lastInput or "Ready") .. " | " .. tostring(view.message or ""), gold, black, w)
  else
    local top = sceneY + big.notice(t, sceneY, w, view.notice and ascii(view.notice))
    if phase == "SCORECARD" then
      local lines = {count(view.strokes or 0, "STROKE"), "PAR 3"}
      if (view.penalties or 0) > 0 then lines[#lines + 1] = count(view.penalties, "PENALTY"):gsub("YS$", "IES") end
      local tall = startY - sceneY >= #lines * 4 + 1 and w >= 60 and 4 or 2
      local bw = math.min(tall * 14, w)
      local x = math.floor((w - bw) / 2) + 1
      top = math.max(top, sceneY + math.floor((startY - sceneY - #lines * tall) / 2))
      for i, line in ipairs(lines) do big.box(t, x, top + (i - 1) * tall, bw, tall, line, black, white) end
    end
  end

  for y = startY, h do writeAt(t, 1, y, "", white, black, w) end
  for _, b in ipairs(buttons) do
    if b.id == "club_name" then b.label = tostring(view.club and view.club.name or "CLUB"):upper() end
  end
  big.even(buttons)
  for _, b in ipairs(buttons) do
    if b.slider then ui.drawPower(t, b, view)
    elseif b.zone then
      -- Aim chips on the course so the tap zones can be seen.
      if b.id == "aim" then
        local ch, cw = 2, 11
        if h >= 36 then ch, cw = 4, 23 end
        local y = b.y + b.h - ch
        big.box(t, 1, y, cw, ch, "< AIM", black, white, {edge = true})
        big.box(t, w - cw + 1, y, cw, ch, "AIM >", black, white, {edge = true})
      end
    elseif b.id == "club_name" then
      big.box(t, b.x, b.y, b.w, b.h, b.label, gold, black, {cap = b.cap})
    elseif b.id == "quit" then big.box(t, b.x, b.y, b.w, b.h, b.label, white, colors.red, {cap = b.cap})
    else
      local main = b.id == "swing" or b.id == "start" or b.id == "restart" and phase == "SCORECARD"
      big.box(t, b.x, b.y, b.w, b.h, b.label, black, main and colors.lime or white, {edge = b.y + b.h - 1 < h, cap = b.cap})
    end
  end
  t.setCursorPos(1, h)
end

-- How far a tap on the course turns the aim: up to MAX_TURN degrees at the edge.
ui.MAX_TURN = 20
function ui.aimTurn(fx) return (math.max(0, math.min(1, fx)) - .5) * 2 * ui.MAX_TURN end
-- Full-width POWER bar: black up to the power set, white beyond, with the number on it.
function ui.drawPower(t, b, view)
  local power = view.power or 0
  local filled = math.floor(power / 100 * b.w + .5)
  local label = ("POWER %d%%"):format(math.floor(power + .5))
  if view.fine then label = {label .. " FINE", label} end
  big.box(t, b.x, b.y, b.w, b.h, label, colors.black, colors.white,
    {left = true, edge = true, dark = function(col) return col < filled end})
end

ui.writeAt = writeAt
return ui
