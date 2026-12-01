local input = require("lib.input")
local k = keys
assert(input.action({"key", k.space, false}, {}) == "swing")
assert(input.action({"key", k.space, true}, {}) == nil, "repeat never re-swings")
assert(input.action({"key", k.left, false}, {}) == "hold_left" and input.action({"key_up", k.left}, {}) == "release_left")
assert(input.action({"key", k.up, true}, {}) == "hold_up", "held arrows keep aiming")
assert(input.action({"key", k.three, false}, {}) == "pitch_3" and input.action({"key", k.e, false}, {}) == "throw")
local buttons = {{id = "swing", x = 1, y = 10, w = 10, h = 2}}
assert(input.action({"monitor_touch", "m", 2, 11}, buttons, "m") == "swing")
assert(input.action({"monitor_touch", "other", 2, 11}, buttons, "m") == nil)
assert(input.action({"mouse_click", 1, 2, 11}, buttons, nil) == "swing" and input.action({"mouse_click", 1, 2, 11}, buttons, "m") == nil)
-- The field is a zone: the tap reports where in it it landed.
local field = {{id = "swing", x = 1, y = 18, w = 40, h = 2}, {id = "tapswing", zone = true, x = 1, y = 5, w = 40, h = 10}}
assert(input.action({"monitor_touch", "m", 2, 18}, field, "m") == "swing", "buttons win over the field")
local id, fx, fy = input.action({"monitor_touch", "m", 40, 5}, field, "m"):match("^(%a+)@([%d%.]+),([%d%.]+)$")
assert(id == "tapswing" and tonumber(fx) > .9 and tonumber(fy) < .1, "top right of the field")
local ui = require("lib.ui")
local a = ui.tapAim(.9, .05); assert(a.x == 1 and a.y == 1, "right and high: pull right, lift")
a = ui.tapAim(.5, .5); assert(a.x == 0 and a.y == 0, "middle: level, centre")
local x, y = ui.tapSpot(.5, .5); assert(x == 0 and y == 0, "middle of the field is the middle of the zone")
x, y = ui.tapSpot(0, 1); assert(x == -1.5 and y == -1.5, "corners clamp to the pitch limit")
return true
