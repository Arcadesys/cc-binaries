-- Factory Manager: the 3D view, drawn with Pine3D on the monitor.
--
-- Three groups stand on a floor, left to right:
--   POWER     a glass column whose yellow fill rises with stored energy
--   STORAGE   the same for how full the item storage is
--   MACHINES  one block per machine: tall and green when working, short and
--             gray when idle (height is the cue, color is the second one)
-- Under each group a big blocky label (3x5 font, so it reads from across the
-- room even at the monitor's sharpest text size) gives the number and either
-- the group's name or, when something is wrong, LOW / FULL / OFF.
-- The camera swings slowly from side to side. Tap anywhere to switch to the
-- text pages.
local V3 = {}

V3.PINE_PATHS = { "/factory-manager/vendor" }

-- Load the Pine3D copy that ships in vendor/. Returns the library, or nil
-- and a reason.
function V3.loadPine(paths)
    for _, dir in ipairs(paths or V3.PINE_PATHS) do
        if fs.exists(fs.combine(dir, "Pine3D.lua")) and fs.exists(fs.combine(dir, "betterblittle.lua")) then
            local env = setmetatable({}, { __index = _ENV })
            env.require, env.package = require("cc.require").make(env, "/" .. dir)
            local ok, lib = pcall(env.require, "Pine3D")
            if ok and type(lib) == "table" then return lib end
            return nil, "Pine3D failed to load: " .. tostring(lib)
        end
    end
    return nil, "Pine3D missing. Run the installer again."
end

---------------------------------------------------------------- big font
-- 3 wide, 5 tall. "#" is a filled cell.
local FONT = {
    ["0"] = { "###", "# #", "# #", "# #", "###" }, ["1"] = { " # ", "## ", " # ", " # ", "###" },
    ["2"] = { "###", "  #", "###", "#  ", "###" }, ["3"] = { "###", "  #", " ##", "  #", "###" },
    ["4"] = { "# #", "# #", "###", "  #", "  #" }, ["5"] = { "###", "#  ", "###", "  #", "###" },
    ["6"] = { "###", "#  ", "###", "# #", "###" }, ["7"] = { "###", "  #", " # ", " # ", " # " },
    ["8"] = { "###", "# #", "###", "# #", "###" }, ["9"] = { "###", "# #", "###", "  #", "###" },
    A = { " # ", "# #", "###", "# #", "# #" }, B = { "## ", "# #", "## ", "# #", "## " },
    C = { "###", "#  ", "#  ", "#  ", "###" }, D = { "## ", "# #", "# #", "# #", "## " },
    E = { "###", "#  ", "## ", "#  ", "###" }, F = { "###", "#  ", "## ", "#  ", "#  " },
    G = { "###", "#  ", "# #", "# #", "###" }, H = { "# #", "# #", "###", "# #", "# #" },
    I = { "###", " # ", " # ", " # ", "###" }, J = { "  #", "  #", "  #", "# #", "###" },
    K = { "# #", "# #", "## ", "# #", "# #" }, L = { "#  ", "#  ", "#  ", "#  ", "###" },
    M = { "# #", "###", "###", "# #", "# #" }, N = { "## ", "# #", "# #", "# #", "# #" },
    O = { "###", "# #", "# #", "# #", "###" }, P = { "###", "# #", "###", "#  ", "#  " },
    Q = { "###", "# #", "# #", "###", "  #" }, R = { "## ", "# #", "## ", "# #", "# #" },
    S = { "###", "#  ", "###", "  #", "###" }, T = { "###", " # ", " # ", " # ", " # " },
    U = { "# #", "# #", "# #", "# #", "###" }, V = { "# #", "# #", "# #", "# #", " # " },
    W = { "# #", "# #", "###", "###", "# #" }, X = { "# #", "# #", " # ", "# #", "# #" },
    Y = { "# #", "# #", " # ", " # ", " # " }, Z = { "###", "  #", " # ", "#  ", "###" },
    ["%"] = { "# #", "  #", " # ", "#  ", "# #" }, ["/"] = { "  #", "  #", " # ", "#  ", "#  " },
    ["!"] = { " # ", " # ", " # ", "   ", " # " }, ["."] = { "   ", "   ", "   ", "   ", " # " },
    ["-"] = { "   ", "   ", "###", "   ", "   " }, ["?"] = { "###", "  #", " ##", "   ", " # " },
    [" "] = { "  ", "  ", "  ", "  ", "  " },
}
V3.FONT = FONT

function V3.bigWidth(s, g)
    g = g or 1
    local w = 0
    for i = 1, #s do
        local glyph = FONT[s:sub(i, i):upper()] or FONT["?"]
        w = w + #glyph[1] * g + (i < #s and g or 0)
    end
    return w
end

function V3.bigHeight(g) return 5 * (g or 1) end

-- Draw s at x,y with cells of size g. Filled cells use fg as background.
function V3.bigText(t, x, y, s, fg, bg, g)
    g = g or 1
    local W, H = t.getSize()
    for i = 1, #s do
        local glyph = FONT[s:sub(i, i):upper()] or FONT["?"]
        for row = 1, 5 do
            local line = glyph[row]
            for col = 1, #line do
                local on = line:sub(col, col) == "#"
                for dy = 0, g - 1 do
                    local yy = y + (row - 1) * g + dy
                    local xx = x + (col - 1) * g
                    if yy >= 1 and yy <= H and xx >= 1 and xx + g - 1 <= W then
                        t.setCursorPos(xx, yy)
                        t.setBackgroundColor(on and fg or bg)
                        t.write((" "):rep(g))
                    end
                end
            end
        end
        x = x + #glyph[1] * g + g
    end
end

---------------------------------------------------------------- labels
local function pct(f) return ("%d%%"):format(math.floor((f or 0) * 100 + 0.5)) end

-- What each group says: { value, word, warn }
function V3.labels(s, cfg)
    cfg = cfg or {}
    local out = {}
    -- power
    if #s.power.sources == 0 then
        out[1] = { "--", "POWER", false }
    else
        local low = s.power.fill < (cfg.lowPower or 0.2)
        out[1] = { pct(s.power.fill), low and "LOW" or "POWER", low }
    end
    -- storage
    local st = s.storage
    if not st.found then
        out[2] = { "--", "ITEMS", false }
    elseif st.online == false then
        out[2] = { "--", "OFF", true }
    elseif st.fill then
        local full = st.fill >= (cfg.fullStorage or 0.9)
        out[2] = { pct(st.fill), full and "FULL" or "ITEMS", full }
    else
        local d = st.total
        local short = d >= 1e6 and ("%dM"):format(math.floor(d / 1e6)) or d >= 1e3 and ("%dK"):format(math.floor(d / 1e3)) or tostring(d)
        out[2] = { short, "ITEMS", false }
    end
    -- machines
    local m = s.machines
    if #m.list == 0 then out[3] = { "--", "MACH", false }
    else out[3] = { m.working .. "/" .. #m.list, "BUSY", false } end
    return out
end

---------------------------------------------------------------- scene
local function box(pine, sx, sy, sz, c, top)
    local cube = pine.models:cube({ color = c, top = top or c })
    for _, p in ipairs(cube) do
        p.x1, p.y1, p.z1 = p.x1 * sx, (p.y1 + 0.5) * sy, p.z1 * sz
        p.x2, p.y2, p.z2 = p.x2 * sx, (p.y2 + 0.5) * sy, p.z2 * sz
        p.x3, p.y3, p.z3 = p.x3 * sx, (p.y3 + 0.5) * sy, p.z3 * sz
    end
    return cube
end
V3.box = box

V3.GROUP_Z = { -3.4, 0, 3.4 }
V3.TOWER_H = 2.0

-- Objects for one state. Exposed for tests.
function V3.buildObjects(pine, frame, s)
    local objs = {}
    local function add(model, x, y, z) objs[#objs + 1] = frame:newObject(model, x, y, z) end
    add(pine.models:plane({ color = colors.gray, size = 6 }), 0, 0, 0)
    local H = V3.TOWER_H
    local function tower(z, fill, c)
        -- dark glass case behind, bright fill in front so its height reads
        add(box(pine, 1.4, H, 1.4, colors.blue, colors.lightBlue), 0.15, 0, z)
        if fill and fill > 0.01 then add(box(pine, 1.5, H * math.min(1, fill), 1.5, c, c), 0, 0, z) end
    end
    tower(V3.GROUP_Z[1], s.power.fill, colors.yellow)
    tower(V3.GROUP_Z[2], s.storage.fill, colors.white)
    local list = s.machines.list
    local n = math.min(#list, 9)
    local cols = n <= 4 and 2 or 3
    for i = 1, n do
        local m = list[i]
        local r, c = math.floor((i - 1) / cols), (i - 1) % cols
        local working = m.state == "WORKING"
        local h = working and 1.0 or 0.35
        add(box(pine, 0.55, h, 0.55, working and colors.lime or colors.lightGray, working and colors.white or colors.gray),
            -0.4 + r * 0.8, 0, V3.GROUP_Z[3] - (cols - 1) * 0.4 + c * 0.8)
    end
    return objs
end

-- The camera swings slowly from side to side by this many degrees, so the
-- picture is never still.
V3.SWAY = 18

-- Camera `dist` away from the middle of the floor, turned `angle` degrees.
function V3.cameraAt(dist, rz, angle)
    local a = math.rad(angle or 0)
    return { x = -dist * math.cos(a), y = 3, z = -dist * math.sin(a), rotX = -90, rotY = angle or 0, rotZ = rz }
end

-- Pull the camera back until all three groups fit at every angle of the
-- swing, whatever the monitor's shape. Pine3D's vertical scale follows the
-- width, so wide, short monitors need the camera further away.
function V3.fitCamera(frame, pxW, pxH)
    local H, Z = V3.TOWER_H, V3.GROUP_Z
    local pts = {}
    for _, z in ipairs({ Z[1] - 0.8, Z[3] + 1.3 }) do
        for _, x in ipairs({ -0.8, 1.3 }) do
            pts[#pts + 1] = { x, 0, z }
            pts[#pts + 1] = { x, H, z }
        end
    end
    for dist = 8, 40 do
        for rz = -6, -20, -2 do
            local fits = true
            for _, ang in ipairs({ -V3.SWAY, 0, V3.SWAY }) do
                frame:setCamera(V3.cameraAt(dist, rz, ang))
                for _, p in ipairs(pts) do
                    local x, y, front = frame:map3dTo2d(p[1], p[2], p[3])
                    if not front or x < 2 or x > pxW - 2 or y < 2 or y > pxH - 3 then fits = false break end
                end
                if not fits then break end
            end
            if fits then
                V3.camera = { dist = dist, rz = rz }
                frame:setCamera(V3.cameraAt(dist, rz, 0))
                return V3.camera
            end
        end
    end
    V3.camera = { dist = 40, rz = -10 }
    frame:setCamera(V3.cameraAt(40, -10, 0))
    return V3.camera
end

-- Layout of the screen: scene on top, big labels below.
function V3.layout(W, H)
    local g = 1
    if W >= 150 and H >= 70 then g = 2 end
    local labelH = 2 * V3.bigHeight(g) + 3 * g
    local sceneH = math.max(4, H - labelH)
    return { g = g, sceneH = sceneH, labelY = sceneH + 1 + g, colW = math.floor(W / 3) }
end

function V3.new(mon, pine)
    local self = { mon = mon, pine = pine }
    local W, H
    local frame

    local function rebuild()
        W, H = mon.getSize()
        self.layout = V3.layout(W, H)
        local old = term.redirect(mon)
        local ok, err = pcall(function()
            frame = pine.newFrame(1, 1, W, self.layout.sceneH)
        end)
        term.redirect(old)
        if not ok then error(err, 0) end
        frame:setBackgroundColor(colors.black)
        frame:setFoV(60)
        self.cam = V3.fitCamera(frame, W * 2, self.layout.sceneH * 3)
    end

    function self:draw(s, cfg)
        local w, h = mon.getSize()
        if not frame or w ~= W or h ~= H then rebuild() end
        local L = self.layout
        -- slow side-to-side swing (about 18 seconds there and back)
        local angle = V3.SWAY * math.sin(os.clock() * 0.35)
        frame:setCamera(V3.cameraAt(self.cam.dist, self.cam.rz, angle))
        frame:drawObjects(V3.buildObjects(pine, frame, s))
        frame:drawBuffer()
        -- label band
        mon.setBackgroundColor(colors.black)
        for y = L.sceneH + 1, H do
            mon.setCursorPos(1, y)
            mon.write((" "):rep(W))
        end
        local labels = V3.labels(s, cfg)
        for i, lab in ipairs(labels) do
            local x0 = (i - 1) * L.colW + 1
            local cw = (i == 3) and (W - x0 + 1) or L.colW
            local lines = { { lab[1], colors.white }, { lab[2], lab[3] and colors.yellow or colors.white } }
            for li, line in ipairs(lines) do
                local text, fg = line[1], line[2]
                local y = L.labelY + (li - 1) * (V3.bigHeight(L.g) + L.g)
                local g = L.g
                while g > 1 and V3.bigWidth(text, g) > cw - 1 do g = g - 1 end
                if V3.bigWidth(text, g) <= cw - 1 then
                    V3.bigText(mon, x0 + math.floor((cw - V3.bigWidth(text, g)) / 2), y, text, fg, colors.black, g)
                else
                    mon.setCursorPos(x0 + 1, y + 2)
                    mon.setBackgroundColor(colors.black)
                    mon.setTextColor(fg)
                    mon.write(text:sub(1, cw - 2))
                end
            end
        end
        -- alert badge in the scene's top-left corner
        if #s.alerts > 0 then
            local text = "!" .. #s.alerts
            V3.bigText(mon, 2, 2, text, colors.black, colors.yellow, L.g)
        end
        return { tapAll = true, animate = true }
    end

    return self
end

return V3
