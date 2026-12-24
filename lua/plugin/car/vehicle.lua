-- plugin.car.vehicle — makes an aircraft for the flight plugin (`tps`)
-- that is a car: it drives on the ground as plugin.car.drive moves it, and
-- the flight's chase camera and dials follow it.

local drive = require("plugin.car.drive")

local M = {}

local function key(id, label, map, axis, sign)
    return {
        id = id,
        label = label,
        map = map,
        press = function(c) drive.press(c.input, axis, sign, ttymap.now(), ttymap.keymap.releases()) end,
        release = function(c) drive.release(c.input, axis, sign) end,
    }
end

-- The map's pan keys drive it: up the throttle, down the brake and, from
-- a standstill, reverse; left and right steer.
M.KEYS = {
    key("car_throttle", "Car: throttle", { "pan_up" }, "throttle", 1),
    key("car_brake", "Car: brake, reverse", { "pan_down" }, "brake", 1),
    key("car_left", "Car: steer left", { "pan_left" }, "steer", -1),
    key("car_right", "Car: steer right", { "pan_right" }, "steer", 1),
}

local function hud(c)
    local gear = c.speed < -0.1 and "R" or c.speed > 0.1 and "D" or "N"
    local s = string.format("%s %3.0f km/h", gear, math.abs(c.speed) * 3.6)
    if c.blind then s = s .. "  buildings not loaded" end
    return s
end

local function note(c)
    if c.blind then return "buildings not loaded: waiting", nil end
    return nil, c.speed < -0.1 and "R" or c.speed > 0.1 and "D" or "N"
end

--- `spec`: name, color, shape, faces, face_colors, chase, chase_start,
--- eye and `handling` as plugin.car.drive takes it.
function M.car(spec)
    local h = drive.handling(spec.handling)
    return {
        name = spec.name,
        color = spec.color,
        shape = spec.shape,
        faces = spec.faces,
        face_colors = spec.face_colors,
        chase = spec.chase,
        chase_start = spec.chase_start,
        eye = spec.eye,
        eye_name = "driver",
        -- Only its top speed: the flight's speed dial ends there.
        handling = { max_speed = h.top },
        keys = M.KEYS,
        start = function(at, old)
            local c = drive.new(at, h)
            c.alt = at.ground or 0
            return c
        end,
        step = function(c, dt, ground_at)
            return drive.step(c, dt, { elevation = ground_at, wall = ttymap.world.wall, deck = ttymap.world.deck }, ttymap.now())
        end,
        pose = drive.pose,
        hud = hud,
        note = note,
        hint = "↑ throttle, ↓ brake and reverse, ← → steer, + - camera, f stop",
    }
end

return M
