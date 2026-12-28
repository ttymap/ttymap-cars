-- plugin.cars.vehicle — makes an aircraft for the flight plugin (`tps`)
-- that is a car: it drives on the ground as plugin.cars.drive moves it, and
-- the flight's chase camera and dials follow it.

local drive = require("plugin.cars.drive")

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
    key("cars_throttle", "Cars: throttle", { "pan_up" }, "throttle", 1),
    key("cars_brake", "Cars: brake, reverse", { "pan_down" }, "brake", 1),
    key("cars_left", "Cars: steer left", { "pan_left" }, "steer", -1),
    key("cars_right", "Cars: steer right", { "pan_right" }, "steer", 1),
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
--- eye and `handling` as plugin.cars.drive takes it.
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
        -- Where tps knows them: "Drive: hit a wall", no height dial, a
        -- driver's seat that looks along the road, and out of *Fly*.
        title = "Drive",
        height = false,
        level = true,
        flies = false,
        -- Only its top speed: the flight's speed dial ends there.
        handling = { max_speed = h.top },
        keys = M.KEYS,
        start = function(at)
            M.driven = drive.new(at, h)
            return M.driven
        end,
        step = function(c, dt, ground_at)
            local world = {
                elevation = ground_at,
                wall = ttymap.world.wall,
                deck = ttymap.world.deck,
                water = ttymap.world.water,
                roof = ttymap.world.roof,
            }
            -- nil before ttymap has tunnels.
            ---@diagnostic disable-next-line: undefined-field
            world.tunnel = ttymap.world.tunnel
            return drive.step(c, dt, world, ttymap.now())
        end,
        pose = drive.pose,
        hud = hud,
        note = note,
        hint = "↑ throttle, ↓ brake and reverse, ← → steer, + - camera, f stop",
    }
end

return M
