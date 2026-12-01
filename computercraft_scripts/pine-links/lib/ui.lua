local ui = {}

local function button(id, label, x, y, w, h)
  return { id = id, label = label, x = x, y = y, w = w, h = h }
end

-- Control targets occupy three character rows wherever the display allows it.
function ui.layout(w, h, phase)
  local out = {}
  local rowH = h < 24 and 2 or math.max(1, math.min(3, math.floor(h / 5)))
  -- Keep the same three-row action grid on smaller monitors; labels shorten
  -- naturally inside the narrower cells, so every touch action remains present.
  local cols = w >= 24 and 4 or 2
  local gap = 1
  local cellW = math.floor((w - gap * (cols - 1)) / cols)
  local rows = 3
  local startY = math.max(1, h - rowH * rows + 1)
  local function add(row, col, id, label, span)
    local x = (col - 1) * (cellW + gap) + 1
    local width = math.min(w - x + 1, cellW * (span or 1) + gap * ((span or 1) - 1))
    out[#out + 1] = button(id, label, x, startY + (row - 1) * rowH, width, rowH)
  end

  out.rows=rows
  if w < 39 or h < 19 then
    add(3,1,"quit","QUIT",cols)
    return out
  end

  -- Touch first: tap the course left or right of centre to swing the aim that way (the
  -- further out, the bigger the turn), tap along the POWER slider to set power, then
  -- SWING. Values are shown on the targets themselves; HELP lives in the MENU.
  local sceneH = math.max(1, startY - 5)
  local function zone(id) out[#out + 1] = { id = id, zone = true, x = 1, y = 5, w = w, h = sceneH } end
  if phase == "TITLE" then
    add(1,1,"club_prev","< MASCOT",cols/2); add(1,cols/2+1,"club_next","MASCOT >",cols/2)
    add(2, 1, "start", "START", cols)
    add(3, 1, "help", "HELP", cols)
  elseif phase == "SCORECARD" then
    add(2, 1, "restart", "PLAY AGAIN", cols)
    add(3, 1, "quit", "QUIT", cols)
  elseif phase == "HELP" or phase == "PAUSED" then
    add(1, 1, "start", "RESUME", cols)
    add(2, 1, "help", phase == "HELP" and "CONTROLS" or "HELP", cols/2); add(2, cols/2+1, "restart", "RESTART", cols/2)
    add(3, 1, "quit", "QUIT", cols)
  elseif phase == "SIMULATE" or phase == "SHOT_PLAYBACK" then
    add(3, 1, "skip", "SKIP", cols)
    zone("skip")
  else
    -- AIM: power slider, club picker, then SWING; the course itself turns the aim.
    out[#out + 1] = button("power", "", 1, startY, w, rowH); out[#out].slider = true
    if cols == 4 then
      add(2, 1, "club_prev", "< CLUB", 1); add(2, 2, "club_name", "", 1); add(2, 3, "club_next", "CLUB >", 1); add(2, 4, "aim_cup", "AIM AT CUP", 1)
      add(3, 1, "swing", "SWING", 2); add(3, 3, "view", "VIEW", 1); add(3, 4, "pause", "MENU", 1)
    else
      add(2, 1, "club_prev", "< CLUB", 1); add(2, 2, "club_next", "CLUB >", 1)
      add(3, 1, "swing", "SWING", 1); add(3, 2, "pause", "MENU", 1)
    end
    zone("aim")
  end
  return out
end

local function ascii(s) return (tostring(s):gsub("\226\128\148", "-"):gsub("[\128-\255]", "")) end
local function writeAt(t, x, y, s, fg, bg, maxW)
  s = ascii(s)
  if y < 1 or y > select(2, t.getSize()) or x > select(1, t.getSize()) then return end
  local w = math.min(maxW or #s, select(1, t.getSize()) - x + 1)
  s = tostring(s):sub(1, math.max(0, w))
  t.setCursorPos(x, y)
  t.setTextColor(fg); t.setBackgroundColor(bg)
  t.write(s .. string.rep(" ", math.max(0, w - #s)))
end

function ui.draw(t, view, buttons, sceneRows)
  local w, h = t.getSize()
  local white, black = colors.white, colors.black
  local bright = colors.yellow

  local rowY = math.max(1, h - math.min(3, math.floor(h / 5)) * 3 + 1)
  if view.phase == "TITLE" then
    local m=require("lib.mascots").get(view.mascot or 1)
    writeAt(t,1,4,"CHOOSE YOUR MASCOT: "..m.name,colors.yellow,colors.black,w)
  elseif view.message and view.phase ~= "HELP" and view.phase ~= "PAUSED" then
    writeAt(t, 1, 4, view.message, colors.yellow, colors.black, w)
  end
  for i = 1, #buttons do
    local b = buttons[i]
    if b.slider then ui.drawPower(t, b, view)
    elseif not b.zone then
      local label = b.label
      if b.id=='view' then label=({tee='VIEW: TEE',overview='VIEW: 3D',map='VIEW: MAP'})[view.view] or 'VIEW' end
      if b.id=='club_name' then label=tostring(view.club and view.club.name or "CLUB"):upper() end
      local fg, bg = black, white
      if b.id == "swing" or b.id == "start" or b.id == "restart" and view.phase == "SCORECARD" then fg, bg = black, colors.lime end
      if b.id == "club_name" then fg, bg = black, colors.yellow end
      if b.id == "quit" then fg, bg = white, colors.red end
      for yy = b.y, math.min(h, b.y + b.h - 1) do
        writeAt(t, b.x, yy, string.rep(" ", b.w), fg, bg, b.w)
      end
      local labelX=b.x+math.max(0,math.floor((b.w-#label)/2))
      local labelY=b.y+math.floor((b.h-1)/2)
      writeAt(t,labelX,labelY,label,fg,bg,math.min(#label,b.w))
    end
  end
  -- Aim chips on the course so the tap zones can be seen.
  if view.phase == "AIM" and w >= 39 and h >= 19 then
    for _, b in ipairs(buttons) do
      if b.zone then
        local midY = b.y + math.floor(b.h / 2)
        writeAt(t, b.x, midY, " < AIM ", black, white, 7)
        writeAt(t, b.x + b.w - 7, midY, " AIM > ", black, white, 7)
      end
    end
  end
  if view.phase == "DIAGNOSTIC" then
    writeAt(t, 1, 4, "INPUT: "..tostring(view.lastInput or "Ready").." | 10 Hz target", bright, black, w)
  end
  if w < 39 or h < 19 then
    writeAt(t,1,4,'RESIZE TO 39 x 19',bright,black,w)
    writeAt(t,1,5,'or enlarge monitor wall',white,black,w)
    return
  end
  if view.phase == "SCORECARD" then
    local lines={"HOLE COMPLETE", "MAROVITZ 3  |  PAR 3",
      string.upper(view.scoreLabel or view.scoreName or ""),
      "STROKES: "..tostring(view.strokes or 0).."  PENALTIES: "..tostring(view.penalties or 0)}
    local panelW=math.min(35,w-4)
    local x=math.floor((w-panelW)/2)+1
    for i,line in ipairs(lines) do
      writeAt(t,x,5+i,string.rep(" ",panelW),black,white,panelW)
      writeAt(t,x+math.max(0,math.floor((panelW-#line)/2)),5+i,line,black,white,math.min(#line,panelW))
    end
  end
  if view.phase == "HELP" then
    writeAt(t, 1, 4, "TAP the course left/right to aim, the", bright, black, w)
    writeAt(t, 1, 5, "POWER bar to set power, then SWING.", white, black, w)
    writeAt(t, 1, 8, "Keys: ARROWS aim/power  Q/E club  A cup", white, black, w)
    writeAt(t, 1, 6, "SPACE swing   TAB view   F fine adjust", white, black, w)
    writeAt(t, 1, 7, "P menu  H help  R restart  Backspace quit", white, black, w)
  end
  if view.phase == "PAUSED" then writeAt(t, 1, 4, "PAUSED  |  Choose RESUME, RESTART or QUIT", bright, black, w) end
  t.setCursorPos(1, h)
end

-- How far a tap on the course turns the aim: up to MAX_TURN degrees at the edge.
ui.MAX_TURN = 20
function ui.aimTurn(fx) return (math.max(0, math.min(1, fx)) - .5) * 2 * ui.MAX_TURN end
-- Full-width POWER slider: name and value on top, a track with a marker below.
function ui.drawPower(t, b, view)
  local power = view.power or 0
  for yy = b.y, b.y + b.h - 1 do writeAt(t, b.x, yy, string.rep(" ", b.w), colors.black, colors.white, b.w) end
  local label = string.format("TAP TO SET POWER: %d%%", math.floor(power + .5))
  writeAt(t, b.x + 1, b.y, "SOFT", colors.black, colors.white, 4)
  writeAt(t, b.x + b.w - 5, b.y, "HARD", colors.black, colors.white, 4)
  writeAt(t, b.x + math.max(0, math.floor((b.w - #label) / 2)), b.y, label, colors.black, colors.white, #label)
  local inner = b.w - 2; local track = b.y + b.h - 1
  local mark = 1 + math.floor(power / 100 * (inner - 1) + .5)
  writeAt(t, b.x + 1, track, string.rep("-", inner), colors.gray, colors.white, inner)
  writeAt(t, b.x + mark - 1, track, "[#]", colors.white, colors.black, 3)
end

ui.writeAt = writeAt
return ui
