-- plugin.cars.drive — how a car moves over the 3D map: throttle, brake and
-- reverse, steering that tightens with speed, standing on the ground and
-- stopped by buildings, sliding along their walls.
--
-- `step` asks the world through `world.elevation(lon, lat)`,
-- `world.wall(lon, lat, alt, heading, distance, opts)` and, where there
-- are, `world.deck`, `world.tunnel`, `world.water` and `world.roof`, as
-- `ttymap.world` answers them, so a test can hand it a made-up world.

local held = require("ttymap.held")

local M = {}

local R = 6378137

local function clamp(x, lo, hi) return math.max(lo, math.min(hi, x)) end
local function ease(x, to, dt, tau) return x + (to - x) * (1 - math.exp(-dt / tau)) end
local function angle(a) return (a + 180) % 360 - 180 end

function M.move(lon, lat, bearing, m)
    local b = math.rad(bearing)
    return lon + math.deg(m * math.sin(b) / (R * math.cos(math.rad(lat)))), lat + math.deg(m * math.cos(b) / R)
end

-- Keys, as `ttymap.held` tells them. A tapped steer is short, so a tap
-- aims, and a steer is not carried on after another key's repeats.
local STEER_TAP = 0.15
-- A foot is on one pedal at a time.
local PEDAL = { throttle = "brake", brake = "throttle" }

function M.new_input() return held.new({ tap = { steer = STEER_TAP }, carry = { steer = 0 } }) end

-- A press of `axis` (`sign` +1, or -1 for steering left) at time `t`.
function M.press(input, axis, sign, t, releases)
    if releases then
        input:down(axis, sign)
        return
    end
    input:press(axis, sign, t)
    if PEDAL[axis] then input:forget(PEDAL[axis]) end
end

function M.release(input, axis, sign) input:up(axis, sign) end

-- -1, 0 or 1 for `axis` at time `t`.
function M.value(input, axis, t) return input:value(axis, t) end

-- Handling, overridden by each car: m/s², m/s, degrees, metres.
M.DEFAULTS = {
    accel = 10, -- at a standstill; falls off towards `top`
    top = 92,
    brake = 12,
    reverse_accel = 4,
    reverse_top = 8,
    grip = 11, -- the most sideways acceleration steering asks for
    max_steer = 32,
    wheelbase = 2.65,
    length = 4.6,
    width = 2.0,
    roll_per_g = 2.5, -- degrees the body leans per g of turning
}

function M.handling(h)
    local out = {}
    for k, v in pairs(M.DEFAULTS) do
        out[k] = v
    end
    for k, v in pairs(h or {}) do
        out[k] = v
    end
    return out
end

function M.new(at, handling)
    return {
        lon = at.lon,
        lat = at.lat,
        heading = at.heading or 0,
        alt = at.alt or at.ground or 0,
        speed = 0,
        steer = 0,
        pitch = 0,
        roll = 0,
        lean = 0,
        h = M.handling(handling),
        input = M.new_input(),
        trail = {},
    }
end

-- The steering angle `v` m/s allows: full lock slow, no more than the
-- tyres' grip asks for fast.
function M.max_steer(h, v)
    v = math.abs(v)
    if v < 1 then return h.max_steer end
    return math.min(h.max_steer, math.deg(math.atan(h.grip * h.wheelbase / (v * v))))
end

-- The share of the ground's slope across the car that it leans by:
-- the DEM knows the hillside, not the road cut flat across it.
local CROSS = 0.35

-- Ground under the car: the mean of five points round it, so a whole-metre
-- step in the DEM moves it a fifth of a metre at a time. A long car reaches
-- to its ends and a narrow one keeps to its own lane. Where a bridge
-- deck is under it, the deck is the ground: asked from a little above the
-- car, so it climbs a ramp but not a deck overhead, and with no lean across.
-- In a tunnel, so too its floor, under the hill.
local SPREAD = 4
-- Metres over the car's wheels a deck it may drive onto can stand.
local REACH = 1.2
-- Points this far off the centre's surface are past a deck's end or edge.
local OFF = 1.5
local function ground(world, c)
    local function at(b, m)
        local lon, lat = M.move(c.lon, c.lat, b, m)
        local floor = world.tunnel and world.tunnel(lon, lat, c.alt + REACH)
        if floor then return floor, true end
        local e = world.elevation(lon, lat)
        local d = world.deck and world.deck(lon, lat, c.alt + REACH)
        if d and (not e or d > e) then return d, true end
        return e, false
    end
    local long, across = math.max(SPREAD, c.h.length / 2), math.min(SPREAD, 2 * c.h.width)
    local mid, on = at(0, 0)
    -- On a deck, only points on it too count: a narrow ramp's ground beside it does not.
    local function near(e, d) return e and (not on or d and math.abs(e - mid) < OFF) and e or nil end
    local front = near(at(c.heading, long))
    local back = near(at(c.heading + 180, long))
    local right = near(at(c.heading + 90, across))
    local left = near(at(c.heading - 90, across))
    if not mid then
        local sum, n = 0, 0
        for _, e in ipairs({ front, back, right, left }) do
            if e then
                sum, n = sum + e, n + 1
            end
        end
        if n == 0 then return nil end
        return sum / n
    end
    local sum, n = mid, 1
    for _, e in ipairs({ front, back, right, left }) do
        if e then
            sum, n = sum + e, n + 1
        end
    end
    local pitch
    if front and back then
        pitch = math.deg(math.atan(front - back, 2 * long))
    elseif front or back then
        pitch = math.deg(math.atan(front and front - mid or mid - back, long))
    end
    local roll = on and 0 or (left and right and math.deg(math.atan(left - right, 2 * across)) * CROSS)
    return sum / n, pitch, roll, on
end

-- Metres over its wheels below which a thing is driven up, not hit: a
-- ramp's rise ahead of a car still easing onto it.
local CLIMB = 0.8

-- `world.wall` without its trees, or as it is where it knows none.
local function wall(world, c, lon, lat, alt, bearing, m, width)
    if c.trees ~= false then
        local ok, d, top, facing = pcall(world.wall, lon, lat, alt, bearing, m, { width = width, trees = false })
        c.trees = ok
        if ok then return d, top, facing end
    end
    return world.wall(lon, lat, alt, bearing, m, { width = width })
end

-- The first tree within `m` metres along `bearing` from `lon, lat`, its
-- end that goes first: metres and the bearing it faces, or false. Only
-- that end meets trees: one that a turn brings in beside or behind it
-- would else hold it both ways.
local function tree(world, c, lon, lat, alt, bearing, m, width)
    if not c.trees then return false end
    local d, _, facing = world.wall(lon, lat, alt, bearing, m, { width = width })
    if not d then return false end
    local solid = wall(world, c, lon, lat, alt, bearing, m, width)
    if solid and solid <= d then return false end
    return d, facing
end

-- Moves `c` `m` metres along `bearing`, sliding along walls. Returns the
-- metres it went and the bearing it slid along, or nil, nil where the
-- buildings at its start are not loaded.
local function slide(world, c, bearing, m)
    local width = c.h.width + 0.4
    -- From the deck its nose goes onto, if higher: a steep ramp's rise is driven up, not hit.
    -- Walls are met by a disc as wide as the car, half that ahead of its nose.
    local nose = c.alt
    for _, past in ipairs({ 0, width / 2 + 0.5 }) do
        local lon, lat = M.move(c.lon, c.lat, bearing, m + c.h.length / 2 + past)
        nose = math.max(nose, world.deck and world.deck(lon, lat, c.alt + REACH) or nose)
    end
    local alt = nose + CLIMB
    local gone, along, turns = 0, nil, 0
    local first = bearing
    while m >= 1e-3 and turns < 4 do
        turns = turns + 1
        local d, _, facing = wall(world, c, c.lon, c.lat, alt, bearing, m + c.h.length / 2, width)
        if d == nil then
            if turns == 1 then return nil, nil end
            return gone, along
        end
        d = d and math.max(0, d - c.h.length / 2) or false
        local lon, lat = M.move(c.lon, c.lat, first, c.h.length / 2)
        local td, tfacing = tree(world, c, lon, lat, alt, bearing, m, width)
        if td and (not d or td < d) then
            d, facing = td, tfacing
        end
        if not d or d >= m then
            c.lon, c.lat = M.move(c.lon, c.lat, bearing, m)
            return gone + m, along
        end
        local off = math.rad(bearing - facing)
        if d < 0.01 and math.cos(off) >= 0 then
            -- Touching a wall it leaves: step off and go.
            c.lon, c.lat = M.move(c.lon, c.lat, bearing, m)
            return gone + m, along
        end
        local run = math.max(0, d - 0.01)
        c.lon, c.lat = M.move(c.lon, c.lat, bearing, run)
        gone = gone + run
        m = (m - run) * math.abs(math.sin(off))
        bearing = facing + (math.sin(off) >= 0 and 90 or -90)
        along = bearing
    end
    return gone, along
end

-- Water comes in ~40 m cells that cover quays and canals under unknown bridges: sink only DEEP m out.
local DEEP, HOLD, SINK, SINK_TIME, BACK = 40, 0.5, 3, 1.2, 20
local TRAIL_GAP, TRAIL = 5, 80

function M.distance(a, b)
    local dx = (b.lon - a.lon) * math.cos(math.rad(a.lat)) * math.rad(R)
    return math.sqrt(dx * dx + ((b.lat - a.lat) * math.rad(R)) ^ 2)
end

local function wet(world, lon, lat) return world.water and world.water(lon, lat) end

local function deep(world, c)
    if c.deck or (c.fall or 0) > 0 or not wet(world, c.lon, c.lat) then return false end
    for b = 0, 315, 45 do
        if wet(world, M.move(c.lon, c.lat, b, DEEP)) ~= true then return false end
    end
    return true
end

local function keep(world, c)
    if c.blind or (c.fall or 0) > 0 or not (c.deck or wet(world, c.lon, c.lat) == false) then return end
    local trail = c.trail
    local last = trail[#trail]
    if last and M.distance(last, c) < TRAIL_GAP then return end
    trail[#trail + 1] = { lon = c.lon, lat = c.lat, alt = c.alt, heading = c.heading, deck = c.deck }
    if #trail > TRAIL then table.remove(trail, 1) end
end

local function fit(world, c, p)
    local roof = world.roof and world.roof(p.lon, p.lat)
    if roof and roof > p.alt + 1 then return false end
    if p.deck then return true end
    if wet(world, p.lon, p.lat) ~= false then return false end
    for _, b in ipairs({ 0, 90, 180, 270 }) do
        local d = (b % 180 == 0) and c.h.length / 2 or c.h.width / 2
        if wet(world, M.move(p.lon, p.lat, p.heading + b, d)) ~= false then return false end
    end
    return true
end

local function landing(world, c)
    local trail, edge = c.trail, c.trail[#c.trail]
    for i = #trail, 1, -1 do
        local p = trail[i]
        if M.distance(p, edge) >= BACK and fit(world, c, p) then return i end
    end
    for i = #trail, 1, -1 do
        if fit(world, c, trail[i]) then return i end
    end
end

local function sink(c, dt, world)
    c.sinking = c.sinking + dt
    c.speed = ease(c.speed, 0, dt, 0.3)
    c.lon, c.lat = M.move(c.lon, c.lat, c.heading, c.speed * dt)
    c.alt = c.alt - SINK / SINK_TIME * dt
    if c.sinking < SINK_TIME then return end
    local i = landing(world, c)
    if not i then
        c.ended = "sank"
        return
    end
    local p = c.trail[i]
    for k = #c.trail, i + 1, -1 do
        c.trail[k] = nil
    end
    c.lon, c.lat, c.alt, c.heading, c.deck = p.lon, p.lat, p.alt, p.heading, p.deck
    c.speed, c.steer, c.lean, c.fall, c.sinking, c.wet, c.deep = 0, 0, 0, 0, nil, 0, false
    c.held = { throttle = true, brake = true, steer = true }
    return "sank; back on dry ground"
end

local MAX_DT = 0.1
-- Metres the ground may fall away under it before it drops.
local DROP = 0.6

-- The m/s up to which a car's engine is stronger than any slope: a weak one
-- would else not get away from what stopped it.
local CRAWL = 2

-- Moves car `c` `dt` seconds on. Returns a notice or nil.
function M.step(c, dt, world, t)
    dt = math.min(dt, MAX_DT)
    if dt <= 0 then return end
    if c.sinking then return sink(c, dt, world) end
    local h = c.h
    -- A key held since before it sank waits to be let go.
    local function value(axis)
        local v = M.value(c.input, axis, t)
        if c.held and c.held[axis] then
            if v ~= 0 then return 0 end
            c.held[axis] = nil
        end
        return v
    end
    local throttle, brake, steer = value("throttle"), value("brake"), value("steer")
    local v = c.speed

    local a = 0
    if throttle ~= 0 then
        if v < -0.3 then
            a = h.brake
        else
            a = h.accel * math.max(0, 1 - (math.max(0, v) / (h.top * 1.09)) ^ 3)
        end
    end
    if brake ~= 0 then
        if v > 0.3 then
            a = a - h.brake
        elseif throttle == 0 then
            a = -h.reverse_accel * math.max(0, 1 - (math.max(0, -v) / h.reverse_top) ^ 2)
        end
    end
    local engine = a
    -- Rolling and air.
    local drag = 0.25 + 0.00025 * v * v
    a = a - (v > 0 and drag or v < 0 and -drag or 0)
    -- Down a slope; a car let be stands, and in its lowest gear it beats any slope.
    local pull = 9.81 * math.sin(math.rad(c.pitch))
    if math.abs(v) < CRAWL and engine * pull > 0 then
        pull = clamp(pull, -math.abs(engine) / 2, math.abs(engine) / 2)
    end
    a = a - pull * ((throttle ~= 0 or brake ~= 0 or math.abs(v) > 0.5) and 1 or 0)
    local nv = v + a * dt
    -- Braking stops it; it does not reverse by braking alone at speed.
    if v > 0 and nv < 0 and throttle == 0 and (brake ~= 0 or a < 0) and v > 0.3 then nv = 0 end
    if v < 0 and nv > 0 and brake == 0 then nv = 0 end
    if throttle == 0 and brake == 0 and math.abs(nv) < 0.3 then nv = 0 end
    c.speed = clamp(nv, -h.reverse_top, h.top)

    local want = steer * M.max_steer(h, c.speed)
    c.steer = ease(c.steer, want, dt, steer ~= 0 and 0.06 or 0.1)
    local yaw = c.speed / h.wheelbase * math.tan(math.rad(c.steer))
    c.heading = (c.heading + math.deg(yaw) * dt) % 360
    c.lean = ease(c.lean, clamp(c.speed * yaw / 9.81, -1.2, 1.2) * h.roll_per_g, dt, 0.2)

    local m = c.speed * dt
    local notice
    if m ~= 0 then
        local bearing = m > 0 and c.heading or (c.heading + 180) % 360
        local gone, along = slide(world, c, bearing, math.abs(m))
        if gone == nil then
            c.speed, c.blind = 0, true
        else
            c.blind = false
            if along then
                local kept = gone / math.abs(m)
                if kept < 0.5 and math.abs(c.speed) > 8 then notice = "hit a wall" end
                c.speed = c.speed * clamp(kept, 0, 1)
                local face = m > 0 and along or along + 180
                -- A glancing hit turns it along the wall; a head-on one just stops it.
                if kept > 0.3 then
                    c.heading = (c.heading + angle(face - c.heading) * (1 - math.exp(-dt / 0.15))) % 360
                end
                c.hits = (c.hits or 0) + 1
            end
        end
    end

    local g, pitch, roll, on = ground(world, c)
    if g then
        c.deck = on
        if g < c.alt - DROP or (c.fall or 0) > 0 and g < c.alt then
            -- Off a deck's end or edge: it falls, not eases down.
            c.fall = (c.fall or 0) + 9.81 * dt
            c.alt = math.max(g, c.alt - c.fall * dt)
            if c.alt <= g then c.fall = 0 end
        else
            c.fall = 0
            c.alt = ease(c.alt, g, dt, 0.08)
        end
        c.pitch = ease(c.pitch, pitch or c.pitch, dt, 0.25)
        c.roll = ease(c.roll, roll or c.roll, dt, 0.25)
    end
    c.deep = deep(world, c)
    c.wet = c.deep and (c.wet or 0) + dt or 0
    if c.wet >= HOLD and c.trail[1] then
        c.sinking = 0
    elseif not c.deep then
        keep(world, c)
    end
    return notice
end

function M.pose(c)
    return { lon = c.lon, lat = c.lat, alt = c.alt, heading = c.heading, pitch = c.pitch, roll = c.roll + c.lean }
end

return M
