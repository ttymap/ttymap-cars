local drive = require("plugin.cars.drive")

local LON, LAT = 139.76, 35.67
local M_LAT = 111320

-- A made-up world: ground `slope` metres up per metre north, and a wall
-- facing south `wall_n` metres north of the start, if given.
local function world(opts)
    opts = opts or {}
    return {
        elevation = function(_, lat) return 10 + (lat - LAT) * M_LAT * (opts.slope or 0) end,
        wall = function(_, lat, _, heading, distance, o)
            if not opts.wall_n then return false end
            local n = (lat - LAT) * M_LAT
            local north = math.cos(math.rad(heading))
            local r = (o and o.width or 0) / 2
            local gap = opts.wall_n - n - r * math.abs(math.sin(math.rad(heading)))
            if north <= 1e-6 then return gap <= 0 and 0, 30, 180 or false end
            local d = math.max(0, gap / north)
            if d > distance then return false end
            return d, 30, 180
        end,
    }
end

local function near(a, b, eps) assert(math.abs(a - b) < eps, a .. " ~= " .. b) end
local function north_of(c) return (c.lat - LAT) * M_LAT end
local function angle_off(a, b) return (a - b + 180) % 360 - 180 end
local function east_of(c) return (c.lon - LON) * M_LAT * math.cos(math.rad(LAT)) end

-- Runs `seconds` of 60 Hz steps, holding `keys` ({ axis = sign }) where
-- the terminal sends releases.
local function run(c, w, seconds, keys)
    local input = drive.new_input()
    for axis, sign in pairs(keys or {}) do
        drive.press(input, axis, sign, 0, true)
    end
    c.input = input
    for i = 1, math.floor(seconds * 60 + 0.5) do
        drive.step(c, 1 / 60, w, i / 60)
    end
end

local function car(heading) return drive.new({ lon = LON, lat = LAT, heading = heading or 0, ground = 10 }, {}) end

-- The presses of a terminal that sends no releases, for keys held
-- `{ axis, sign, from, to }`: each key's press, then its repeats after
-- 0.5 s every 33 ms while it is held and is the last key pressed.
local function terminal(holds)
    local presses = {}
    for _, h in ipairs(holds) do
        local stop = h[4]
        for _, o in ipairs(holds) do
            if o[3] > h[3] and o[3] < stop then stop = o[3] end
        end
        presses[#presses + 1] = { h[1], h[2], h[3] }
        local t = h[3] + 0.5
        while t < stop do
            presses[#presses + 1] = { h[1], h[2], t }
            t = t + 0.033
        end
    end
    table.sort(presses, function(a, b) return a[3] < b[3] end)
    return presses
end

-- Drives a car at 60 Hz to `seconds` on the presses of `terminal(holds)`;
-- `each(t, value)` is called every frame, `value(axis)` the axis's value then.
local function replay(holds, seconds, each)
    local c, w = car(), world()
    c.input = drive.new_input()
    local presses, i, t = terminal(holds), 1, 0
    while t < seconds do
        t = t + 1 / 60
        while presses[i] and presses[i][3] <= t do
            drive.press(c.input, presses[i][1], presses[i][2], presses[i][3], false)
            i = i + 1
        end
        drive.step(c, 1 / 60, w, t)
        each(t, function(axis) return drive.value(c.input, axis, t) end)
    end
end

-- Asserts that `axis` is `want` from `from` to `to` seconds.
local function holds_at(value, t, axis, want, from, to)
    if t >= from and t <= to then
        assert(value(axis) == want, axis .. " " .. tostring(value(axis)) .. ", not " .. want .. ", at " .. t)
    end
end

-- A bridge deck over flat ground at 10 m (sloping `cross` m a metre east,
-- if given) `wide` m wide (10 if not given), running north: a ramp from 20 m north rising
-- 6 m over `rise` m (40 if not given) to 16 m, level on to its end at 120 m; its end
-- `lip` m over the ground (none if not given).
local function bridge(cross, wide, rise, lip)
    local w = world()
    w.elevation = function(lon) return 10 + (lon - LON) * M_LAT * math.cos(math.rad(LAT)) * (cross or 0) end
    w.deck = function(lon, lat, alt)
        local n, e = (lat - LAT) * M_LAT, (lon - LON) * M_LAT * math.cos(math.rad(LAT))
        if math.abs(e) > (wide or 10) / 2 or n < 20 or n > 120 then return false end
        local span = rise or 40
        local top = n < 20 + span and 10 + (lip or 0) + (6 - (lip or 0)) * (n - 20) / span or 16
        if alt and top > alt then return false end
        return top
    end
    -- As ttymap's: the deck's slab, 2 m deep, is a wall where it reaches `alt`,
    -- met by a disc as wide as the car, at the distance of its centre.
    w.wall = function(lon, lat, alt, heading, distance, o)
        local r, ahead = math.rad(heading), (o and o.width or 0) / 2
        for k = 0, math.floor(distance * 10) do
            local m = k / 10
            local top = w.deck(
                lon + math.deg((m + ahead) * math.sin(r) / (6378137 * math.cos(math.rad(lat)))),
                lat + math.deg((m + ahead) * math.cos(r) / 6378137)
            )
            if top and top >= alt and top - 2 <= alt then return m, top, heading + 180 end
        end
        return false
    end
    return w
end

-- Steps with nothing held until `c` is `n` m north; the largest fall in a step.
local function coast_to(c, w, n)
    c.input = drive.new_input()
    local t, drop = 0, 0
    while north_of(c) < n and t < 30 do
        t = t + 1 / 60
        local a = c.alt
        drive.step(c, 1 / 60, w, t)
        drop = math.max(drop, a - c.alt)
    end
    return drop
end

-- A hill 60 m high from `HILL[1]` to `HILL[2]` m north over ground rising
-- 2 cm a metre, and with `tunnel` a road tunnel 10 m wide through it from
-- foot to foot, its floor straight between the ground at its mouths.
local HILL = { 40, 240 }
local function base(n) return 10 + 0.02 * n end
local function hill(tunnel)
    local w = world()
    w.elevation = function(_, lat)
        local n = (lat - LAT) * M_LAT
        local bump = (n > HILL[1] and n < HILL[2]) and 60 * math.sin(math.pi * (n - HILL[1]) / (HILL[2] - HILL[1])) or 0
        return base(n) + bump
    end
    if tunnel then
        w.tunnel = function(lon, lat, alt)
            local n, e = (lat - LAT) * M_LAT, (lon - LON) * M_LAT * math.cos(math.rad(LAT))
            if math.abs(e) > 5 or n < HILL[1] or n > HILL[2] then return false end
            local floor = base(n)
            return alt >= floor and alt <= floor + 5 and floor or false
        end
    end
    return w
end

-- Drives `seconds` on full throttle; the highest it went over the
-- ground under the hill.
local function highest(c, w, seconds)
    c.input = drive.new_input()
    drive.press(c.input, "throttle", 1, 0, true)
    local top = 0
    for i = 1, math.floor(seconds * 60 + 0.5) do
        drive.step(c, 1 / 60, w, i / 60)
        top = math.max(top, c.alt - base(north_of(c)))
    end
    return top
end

describe("car", function()
    it("speeds up to 100 km/h in about three seconds", function()
        local c, w = car(), world()
        run(c, w, 3.0, { throttle = 1 })
        assert(c.speed * 3.6 > 95 and c.speed * 3.6 < 115, "100 km/h at 3 s, got " .. c.speed * 3.6)
        assert(north_of(c) > 30, "moved north")
        run(c, w, 30, { throttle = 1 })
        assert(c.speed * 3.6 > 328 and c.speed * 3.6 <= 331.5, "top 330 km/h, got " .. c.speed * 3.6)
    end)

    it("brakes to a stop, then reverses", function()
        local c, w = car(), world()
        run(c, w, 3.0, { throttle = 1 })
        run(c, w, 3.0, { brake = 1 })
        assert(c.speed == 0 or c.speed < 0, "stopped or backing, got " .. c.speed)
        local n = north_of(c)
        run(c, w, 2.0, { brake = 1 })
        assert(c.speed < -1, "reversing, got " .. c.speed)
        assert(north_of(c) < n, "went back")
    end)

    it("turns, tighter slow than fast", function()
        local slow, fast, w = car(), car(), world()
        run(slow, w, 1.2, { throttle = 1 })
        run(fast, w, 3.0, { throttle = 1 })
        local h0s, h0f = slow.heading, fast.heading
        run(slow, w, 0.5, { steer = 1 })
        run(fast, w, 0.5, { steer = 1 })
        local ds, df = (slow.heading - h0s) % 360, (fast.heading - h0f) % 360
        assert(ds > 5 and ds < 90, "slow car turned right, got " .. ds)
        assert(df > 0.5 and df < ds, "fast car turned right less, got " .. df .. " vs " .. ds)
        assert(east_of(fast) > 0, "went right")
        local h = slow.heading
        run(slow, w, 0.5, { steer = -1 })
        assert((h - slow.heading) % 360 > 5 and (h - slow.heading) % 360 < 90, "left turns left")
    end)

    it("stops at a wall and slides along it", function()
        local c, w = car(), world({ wall_n = 40 })
        run(c, w, 6, { throttle = 1 })
        local nose = north_of(c) + 2.3
        assert(nose <= 40.05 and nose > 38, "stopped with its nose at the wall, nose at " .. nose)
        assert(math.abs(c.speed) < 0.5, "stopped, got " .. c.speed)

        local s, ws = car(30), world({ wall_n = 40 })
        run(s, ws, 6, { throttle = 1 })
        assert(north_of(s) + 1.0 <= 40.05, "not through the wall, centre at " .. north_of(s))
        assert(east_of(s) > 60, "slid east along it, got " .. east_of(s))
        assert(s.speed > 5, "kept going, got " .. s.speed)
    end)

    -- Trunks `{ n, e }` metres north and east of the start, 0.3 m round, as
    -- ttymap's `wall` answers for them: one it starts in counts only on the
    -- way further in, none with `trees = false`.
    local function wood(trunks)
        local w = world()
        w.wall = function(lon, lat, _, heading, distance, o)
            if o.trees == false then return false end
            local n0, e0 = (lat - LAT) * M_LAT, (lon - LON) * M_LAT * math.cos(math.rad(LAT))
            local un, ue = math.cos(math.rad(heading)), math.sin(math.rad(heading))
            local r, best, facing = o.width / 2 + 0.3, nil, nil
            for _, p in ipairs(trunks) do
                local n, e = n0 - p[1], e0 - p[2]
                local b, k = n * un + e * ue, n * n + e * e - r * r
                local d = k <= 0 and 0 or b * b >= k and -b - math.sqrt(b * b - k) or nil
                if b < -1e-3 and d and d >= 0 and d < (best or distance) then
                    best, facing = d, math.deg(math.atan(e + ue * d, n + un * d)) % 360
                end
            end
            if best then return best, 30, facing end
            return false
        end
        return w
    end

    it("goes round a trunk it meets, its nose never in it", function()
        local c, w, closest = car(), wood({ { 30, 0 } }), math.huge
        c.input = drive.new_input()
        drive.press(c.input, "throttle", 1, 0, true)
        for i = 1, 480 do
            drive.step(c, 1 / 60, w, i / 60)
            local h = math.rad(c.heading)
            local n, e = north_of(c) + 2.3 * math.cos(h), east_of(c) + 2.3 * math.sin(h)
            closest = math.min(closest, math.sqrt((n - 30) ^ 2 + e ^ 2))
        end
        near(closest, 1.2 + 0.3, 0.1)
        assert(c.hits > 0 and north_of(c) > 60, north_of(c))
    end)

    it("backs away and drives on with trunks inside both its ends", function()
        local trunks = { { 1.8, 0.2 }, { -1.8, -0.2 } }
        local c, back = car(), car()
        run(c, wood(trunks), 3, { throttle = 1 })
        assert(north_of(c) > 5, "ahead: " .. north_of(c))
        run(back, wood(trunks), 3, { brake = 1 })
        assert(north_of(back) < -5, "back: " .. north_of(back))
    end)

    it("the bus gets away from a trunk down a steep slope, and from one behind it up one", function()
        for _, way in ipairs({ { "brake", 1 }, { "throttle", -1 } }) do
            local key, to = way[1], way[2]
            local w = wood({ { to * 7, 0 } })
            w.elevation = function(_, lat) return 10 - to * (lat - LAT) * M_LAT * 0.3 end
            local handling = require("plugin.cars.aircraft.city_bus").start({ lon = LON, lat = LAT, ground = 10 }).h
            local c = drive.new({ lon = LON, lat = LAT, heading = 0, ground = 10 }, handling)
            run(c, w, 6, { [key] = 1 })
            assert(-to * north_of(c) > 5, key .. ": " .. north_of(c))
        end
    end)

    it("asks no more of a ttymap whose wall knows no trees", function()
        local c, w = car(), world({ wall_n = 40 })
        local wall, asked = w.wall, 0
        w.wall = function(lon, lat, alt, heading, distance, o)
            if o.trees ~= nil then
                asked = asked + 1
                error('wall: unknown field "trees" (width)')
            end
            return wall(lon, lat, alt, heading, distance, o)
        end
        run(c, w, 8, { throttle = 1 })
        near(north_of(c) + 2.3, 40, 0.1)
        assert(asked == 1, asked)
    end)

    it("waits where buildings are not loaded", function()
        local c = car()
        local w = world()
        w.wall = function() return nil end
        run(c, w, 2, { throttle = 1 })
        assert(north_of(c) == 0 and c.blind, "did not move")
    end)

    it("follows a slope", function()
        local c, w = car(), world({ slope = 0.1 })
        run(c, w, 2.5, { throttle = 1 })
        local ground = 10 + north_of(c) * 0.1
        assert(math.abs(c.alt - ground) < 0.5, "on the ground: " .. c.alt .. " vs " .. ground)
        local want = math.deg(math.atan(0.1))
        assert(math.abs(c.pitch - want) < 0.5, "nose up the slope: " .. c.pitch .. " vs " .. want)
        assert(math.abs(c.roll) < 0.1, "level across")
        local up = car()
        run(up, world(), 2.5, { throttle = 1 })
        assert(c.speed < up.speed, "slower uphill")
    end)

    it("acts on a key at once without releases, and stops when the repeats stop", function()
        local c, w = car(), world()
        c.input = drive.new_input()
        drive.press(c.input, "throttle", 1, 0, false)
        drive.step(c, 1 / 60, w, 1 / 60)
        assert(c.speed > 0, "moving on the first frame")
        -- The terminal's repeats: 0.5 s delay, then every 33 ms for a second.
        local t = 1 / 60
        local presses = { 0.5 }
        for k = 1, 30 do
            presses[#presses + 1] = 0.5 + k * 0.033
        end
        local i = 1
        while t < 2.5 do
            t = t + 1 / 60
            while presses[i] and presses[i] <= t do
                drive.press(c.input, "throttle", 1, presses[i], false)
                i = i + 1
            end
            drive.step(c, 1 / 60, w, t)
            if t > 0.3 and t < 1.4 then assert(drive.value(c.input, "throttle", t) == 1, "held at " .. t) end
        end
        assert(drive.value(c.input, "throttle", t) == 0, "let go after the repeats")
    end)

    describe("without releases, the throttle held and the car steered", function()
        it("goes on while the steer is held, and a second after its repeats stop", function()
            replay({ { "throttle", 1, 0, 6 }, { "steer", 1, 2, 3 } }, 6, function(t, value)
                holds_at(value, t, "throttle", 1, 0.3, 3.9)
                holds_at(value, t, "throttle", 0, 4.4, 6)
                holds_at(value, t, "steer", 1, 2, 2.14)
                holds_at(value, t, "steer", 1, 2.55, 3)
                holds_at(value, t, "steer", 0, 3.3, 6)
            end)
        end)

        it("goes on through the wait after a tapped steer, and a second more", function()
            replay({ { "throttle", 1, 0, 6 }, { "steer", 1, 2, 2.05 } }, 6, function(t, value)
                holds_at(value, t, "throttle", 1, 0.3, 3.5)
                holds_at(value, t, "throttle", 0, 3.9, 6)
                holds_at(value, t, "steer", 1, 2, 2.14)
                holds_at(value, t, "steer", 0, 2.2, 6)
            end)
        end)

        it("goes on from steering left to steering right", function()
            replay({ { "throttle", 1, 0, 6 }, { "steer", -1, 2, 3.1 }, { "steer", 1, 3, 4 } }, 6, function(t, value)
                holds_at(value, t, "throttle", 1, 0.3, 4.9)
                holds_at(value, t, "throttle", 0, 5.4, 6)
                holds_at(value, t, "steer", -1, 2.55, 2.99)
                holds_at(value, t, "steer", 1, 3.02, 3.14)
                holds_at(value, t, "steer", 1, 3.55, 4)
            end)
        end)

        it("stops at once for the brake pressed while it goes on", function()
            replay({ { "throttle", 1, 0, 6 }, { "steer", 1, 2, 3.5 }, { "brake", 1, 2.8, 2.85 } }, 6, function(t, value)
                holds_at(value, t, "throttle", 1, 0.3, 2.79)
                holds_at(value, t, "throttle", 0, 2.81, 6)
                holds_at(value, t, "brake", 1, 2.81, 3.3)
            end)
        end)

        it("stops a second after both keys are let go", function()
            replay({ { "throttle", 1, 0, 3 }, { "steer", 1, 2, 3 } }, 6, function(t, value)
                holds_at(value, t, "throttle", 1, 0.3, 3.9)
                holds_at(value, t, "throttle", 0, 4.4, 6)
                holds_at(value, t, "steer", 0, 3.3, 6)
            end)
        end)

        it("goes on when the throttle is pressed again, then stops as soon as without a steer", function()
            local holds = { { "throttle", 1, 0, 6 }, { "steer", 1, 2, 3 }, { "throttle", 1, 3.3, 5 } }
            replay(holds, 6, function(t, value)
                holds_at(value, t, "throttle", 1, 0.3, 5)
                holds_at(value, t, "throttle", 0, 5.35, 6)
                holds_at(value, t, "steer", 0, 3.3, 6)
            end)
        end)

        it("a steer held before stops as its own repeats would, with no second more", function()
            replay({ { "steer", 1, 0, 3 }, { "throttle", 1, 2, 3 } }, 6, function(t, value)
                holds_at(value, t, "steer", 1, 0.55, 3)
                holds_at(value, t, "steer", 0, 3.4, 6)
                holds_at(value, t, "throttle", 1, 2, 3)
            end)
        end)
    end)
    it("climbs a ramp onto a deck and stays on it", function()
        local c, w = car(), bridge(0.05)
        run(c, w, 2.0, { throttle = 1 })
        local climbing = false
        c.input = drive.new_input()
        local t = 0
        while north_of(c) < 50 do
            t = t + 1 / 60
            drive.step(c, 1 / 60, w, t)
            if c.pitch > 3 then climbing = true end
        end
        assert(climbing, "nose up on the ramp")
        coast_to(c, w, 100)
        assert(c.deck, "on the deck")
        assert(math.abs(c.alt - 16) < 0.1, "on the deck top, got " .. c.alt)
        assert(math.abs(c.roll) < 0.5, "no lean across the deck, got " .. c.roll)
    end)

    it("drives up a ramp's steep rise at speed without catching on it", function()
        local c = drive.new({ lon = LON, lat = LAT - 30 / M_LAT, heading = 0, ground = 10 }, {})
        -- A fifth up, as Shiba-koen's ramp is where it banks onto the Inner Circular Route.
        local w = bridge(nil, nil, 30)
        run(c, w, 3.0, { throttle = 1 })
        assert(north_of(c) < 20 and c.speed > 25, "at speed short of the ramp, " .. north_of(c) .. " m")
        local slowest = c.speed
        local input = drive.new_input()
        drive.press(input, "throttle", 1, 0, true)
        c.input = input
        local t = 0
        while north_of(c) < 70 and t < 5 do
            t = t + 1 / 60
            drive.step(c, 1 / 60, w, t)
            slowest = math.min(slowest, c.speed)
        end
        assert(slowest > 25, "not caught on the rise, down to " .. slowest)
        assert(c.deck and math.abs(c.alt - 16) < 0.3, "on the deck, got " .. c.alt)
    end)

    it("drives onto a deck whose end stands most of a metre over the ground", function()
        local c = drive.new({ lon = LON, lat = LAT - 30 / M_LAT, heading = 0, ground = 10 }, {})
        local w = bridge(nil, nil, 40, 0.9)
        local input = drive.new_input()
        drive.press(input, "throttle", 1, 0, true)
        c.input = input
        local t = 0
        while north_of(c) < 60 and t < 8 do
            t = t + 1 / 60
            drive.step(c, 1 / 60, w, t)
        end
        assert(north_of(c) >= 60, "past the deck's end, at " .. north_of(c) .. " m")
        assert(c.deck and c.alt > 12, "on the deck, at " .. c.alt)
    end)

    it("climbs a ramp narrower than it looks round", function()
        local c, w = car(), bridge(nil, 4)
        run(c, w, 1.5, { throttle = 1 })
        coast_to(c, w, 29)
        -- The ground beside it, a metre down here, must not pull it under the deck.
        local top = 10 + 6 * (north_of(c) - 20) / 40
        assert(math.abs(c.alt - top) < 0.3, "on the ramp at " .. top .. ", got " .. c.alt)
        coast_to(c, w, 100)
        assert(c.deck and math.abs(c.alt - 16) < 0.1, "on the narrow deck top, got " .. c.alt)
    end)

    it("stays on the ground under a deck", function()
        local c = drive.new({ lon = LON, lat = LAT + 70 / M_LAT, heading = 0, ground = 10 }, {})
        local w = bridge()
        run(c, w, 1.5, { throttle = 1 })
        assert(north_of(c) > 80 and north_of(c) < 120, "under the deck, at " .. north_of(c))
        assert(math.abs(c.alt - 10) < 0.1, "on the ground, got " .. c.alt)
        assert(not c.deck, "not on the deck")
    end)

    it("drops off a deck's end instead of jumping down", function()
        local c = drive.new({ lon = LON, lat = LAT + 100 / M_LAT, heading = 0, ground = 16 }, {})
        local w = bridge()
        c.alt = 16
        run(c, w, 1.0, { throttle = 1 })
        coast_to(c, w, 120)
        local t, falling = 0, 0
        while c.alt > 10.05 and t < 5 do
            t = t + 1 / 60
            drive.step(c, 1 / 60, w, t)
            falling = t
        end
        assert(math.abs(c.alt - 10) < 0.05, "down on the ground, got " .. c.alt)
        -- Six metres down takes 1.1 s at 1 g.
        assert(falling > 0.8 and falling < 1.5, "falls like a car, took " .. falling .. " s")
    end)

    it("drives through a tunnel under a hill, not over it", function()
        local c = car()
        local top = highest(c, hill(true), 12)
        assert(north_of(c) > HILL[2], "through, at " .. north_of(c))
        assert(top < 0.5, "never up the hill, rose " .. top .. " m")
    end)

    it("drives over the hill where ttymap has no tunnels, as on 0.17.0", function()
        local c = car()
        local top = highest(c, hill(false), 12)
        assert(top > 50, "over the hill, rose " .. top .. " m")
    end)

    it("stays on the hill over a tunnel", function()
        local w = hill(true)
        local mid = (HILL[1] + HILL[2]) / 2
        local c = drive.new(
            { lon = LON, lat = LAT + mid / M_LAT, heading = 90, ground = w.elevation(LON, LAT + mid / M_LAT) },
            {}
        )
        run(c, w, 2, { throttle = 1 })
        assert(math.abs(c.alt - w.elevation(c.lon, c.lat)) < 0.5, "on the hilltop, got " .. c.alt)
    end)
end)

-- A bay: dry ground at 10 m up to a quay `SHORE` m north, water past it
-- at 0 m; `wet(n, e)`, if given, says where the water is instead, nil
-- where it is not known.
local SHORE = 60
local function bay(wet)
    local w = world()
    local function at(lon, lat) return (lat - LAT) * M_LAT, (lon - LON) * M_LAT * math.cos(math.rad(LAT)) end
    local function water(lon, lat)
        local n, e = at(lon, lat)
        if wet then return wet(n, e) end
        return n > SHORE
    end
    w.water = water
    w.elevation = function(lon, lat) return water(lon, lat) and 0 or 10 end
    return w
end

-- Drives `seconds` at 60 Hz holding `keys` ({ axis = sign }) with
-- releases, from time `t0`; `each(t)` is called every step. The time it ends at.
local function hold(c, w, seconds, keys, t0, each)
    for axis, sign in pairs(keys or {}) do
        drive.press(c.input, axis, sign, t0 or 0, true)
    end
    local t = t0 or 0
    for _ = 1, math.floor(seconds * 60 + 0.5) do
        t = t + 1 / 60
        local notice = drive.step(c, 1 / 60, w, t)
        if each then each(t, notice) end
    end
    return t
end

describe("in water", function()
    it("sinks out in the bay in a second or two, then stands on the dry ground it came from, facing as then", function()
        local c, w = car(), bay()
        local deep, sunk, back, said
        hold(c, w, 12, { throttle = 1 }, 0, function(t, notice)
            if not deep and north_of(c) > SHORE + 40 then deep = t end
            if not sunk and c.alt < -1 then sunk = t end
            if not back and sunk and north_of(c) < SHORE then
                back = t
                said = notice
            end
        end)
        assert(deep and sunk and back, "sank and came back")
        assert(back - deep >= 1 and back - deep <= 2.5, "back " .. (back - deep) .. " s after it was deep in")
        assert(north_of(c) < SHORE - 15 and north_of(c) > 0, "back on the ground it drove, at " .. north_of(c))
        assert(math.abs(east_of(c)) < 0.5 and math.abs(angle_off(c.heading, 0)) < 1, "where and as it drove")
        assert(math.abs(c.alt - 10) < 0.5, "on the ground, at " .. c.alt)
        assert(said and said:find("sank"), "says so")
    end)

    it("stands still with the throttle still held, and goes when it is let go and pressed again", function()
        local c, w = car(), bay()
        local back
        local t = hold(c, w, 12, { throttle = 1 }, 0, function(_, notice) back = back or notice end)
        assert(back, "came back")
        local n = north_of(c)
        t = hold(c, w, 2, nil, t)
        assert(c.speed == 0 and math.abs(north_of(c) - n) < 0.01, "stands, throttle held")
        drive.release(c.input, "throttle", 1)
        t = hold(c, w, 0.5, nil, t)
        hold(c, w, 1, { throttle = 1 }, t)
        assert(c.speed > 5, "goes again, at " .. c.speed)
    end)

    it("stands still without releases while the throttle's repeats come, then goes", function()
        local c, w = car(), bay()
        c.input = drive.new_input()
        local t, back = 0, nil
        while t < 14 and not back do
            t = t + 1 / 60
            drive.press(c.input, "throttle", 1, t, false)
            back = drive.step(c, 1 / 60, w, t)
        end
        assert(back, "came back")
        local n = north_of(c)
        for _ = 1, 120 do
            t = t + 1 / 60
            drive.press(c.input, "throttle", 1, t, false)
            drive.step(c, 1 / 60, w, t)
        end
        assert(math.abs(north_of(c) - n) < 0.01, "stands while the repeats come")
        t = hold(c, w, 1.5, nil, t)
        for _ = 1, 60 do
            t = t + 1 / 60
            drive.press(c.input, "throttle", 1, t, false)
            drive.step(c, 1 / 60, w, t)
        end
        assert(c.speed > 2, "goes on a new press, at " .. c.speed)
    end)

    it("does not sink on a road along the quay, where the water's cells reach over it", function()
        local w = bay(function(n) return n > 45 end)
        local c = drive.new({ lon = LON, lat = LAT + 50 / M_LAT, heading = 90, ground = 0 }, {})
        hold(c, w, 20, { throttle = 1 })
        assert(east_of(c) > 300 and math.abs(c.alt) < 0.5 and c.speed > 10, "drove on along the quay")
    end)

    it("does not sink crossing a canal 60 m wide slowly, on a bridge the map does not know", function()
        local w = bay(function(n) return n > 100 and n < 160 end)
        local c = car()
        c.h.top = 4
        hold(c, w, 70, { throttle = 1 })
        assert(north_of(c) > 200, "crossed, at " .. north_of(c))
    end)

    it("does not sink where the water is not known", function()
        local c, w = car(), bay(function(n) return n <= SHORE and false or nil end)
        hold(c, w, 12, { throttle = 1 })
        assert(north_of(c) > 200, "drove on, at " .. north_of(c))
    end)

    it("does not sink in a world without water, as before", function()
        local c, w = car(), bay()
        w.water = nil
        hold(c, w, 12, { throttle = 1 })
        assert(north_of(c) > 200, "drove on, at " .. north_of(c))
    end)

    it("never sinks on a bridge over the bay", function()
        local w = bay()
        w.deck = function(_, lat, alt)
            local top = 10
            if (lat - LAT) * M_LAT < SHORE - 5 or (alt and top > alt) then return false end
            return top
        end
        local c = car()
        hold(c, w, 15, { throttle = 1 })
        assert(north_of(c) > 700 and math.abs(c.alt - 10) < 0.5, "drove over, at " .. north_of(c))
    end)

    it("never sinks in a tunnel under the bay", function()
        local w = bay()
        w.tunnel = function(_, lat, alt)
            local floor = -20
            if (lat - LAT) * M_LAT < SHORE + 10 or alt > floor + 5 then return false end
            return floor
        end
        local c = car()
        hold(c, w, 4, { throttle = 1 })
        c.alt = -20
        hold(c, w, 15, { throttle = 1 })
        assert(north_of(c) > 700 and math.abs(c.alt + 20) < 0.5, "drove through, at " .. north_of(c))
    end)

    it("does not sink where it started on the water, with no dry ground to come back to", function()
        local w = bay()
        local c = drive.new({ lon = LON, lat = LAT + 500 / M_LAT, heading = 0, ground = 0 }, {})
        hold(c, w, 10, { throttle = 1 })
        assert(north_of(c) > 700 and not c.ended, "drove on, at " .. north_of(c))
    end)

    it("comes back to ground that is still dry and not inside a building", function()
        local dry_to = SHORE
        local w = bay(function(n) return n > dry_to end)
        w.roof = function(_, lat)
            local n = (lat - LAT) * M_LAT
            return n > 20 and n < 35 and 40 or false
        end
        local c = car()
        local back
        hold(c, w, 12, { throttle = 1 }, 0, function(_, notice)
            if c.alt < -1 then dry_to = 40 end
            back = back or notice
        end)
        assert(back, "came back")
        local n = north_of(c)
        assert(n < 20, "short of the water and the building, at " .. n)
    end)

    it("ends the drive where no ground it drove is dry any more", function()
        local flooded = false
        local w = bay(function(n) return flooded or n > SHORE end)
        local c = car()
        hold(c, w, 12, { throttle = 1 }, 0, function()
            if c.alt < -1 then flooded = true end
        end)
        assert(c.ended == "sank", "ended: " .. tostring(c.ended))
    end)
end)

-- Each new car as its aircraft starts it: { id, track (m) for the turning
-- circle, and the numbers it must keep }.
local CARS = {
    kei_truck = { track = 1.30, top = 110, t50 = { 5.5, 7.0 }, stop_from = 100, stop = { 45, 60 }, turn = 3.6 },
    city_bus = { track = 2.07, top = 90, t50 = { 8, 11 }, stop_from = 50, stop = { 18, 27 }, turn = 8.7 },
    formula = { track = 1.60, top = 350, t100 = { 2.4, 2.8 }, stop_from = 200, stop = { 55, 70 }, turn = 13.1 },
}

local function start(id, heading)
    return require("plugin.cars.aircraft." .. id).start({ lon = LON, lat = LAT, heading = heading or 0, ground = 10 })
end

-- Seconds of throttle from a standstill to `kmh`.
local function time_to(c, w, kmh)
    c.input = drive.new_input()
    drive.press(c.input, "throttle", 1, 0, true)
    local t = 0
    while c.speed * 3.6 < kmh and t < 120 do
        t = t + 1 / 60
        drive.step(c, 1 / 60, w, t)
    end
    return t
end

-- Metres from `kmh` to a stop on the brake.
local function stopping(c, w, kmh)
    time_to(c, w, kmh)
    local n = north_of(c)
    c.input = drive.new_input()
    drive.press(c.input, "brake", 1, 0, true)
    local t = 0
    while c.speed > 0 and t < 30 do
        t = t + 1 / 60
        drive.step(c, 1 / 60, w, t)
    end
    return north_of(c) - n
end

-- The outer front wheel's turning radius at full lock, from the circle the
-- car's middle drives slowly.
local function turning_radius(c, w, track)
    run(c, w, 1.0, { throttle = 1 })
    c.input = drive.new_input()
    drive.press(c.input, "steer", 1, 0, true)
    local t = 0
    while t < 1 do
        t = t + 1 / 60
        drive.step(c, 1 / 60, w, t)
    end
    local h0, gone, lon, lat = c.heading, 0, c.lon, c.lat
    for _ = 1, 60 do
        t = t + 1 / 60
        drive.step(c, 1 / 60, w, t)
        gone = gone + math.sqrt(((c.lon - lon) * M_LAT * math.cos(math.rad(LAT))) ^ 2 + ((c.lat - lat) * M_LAT) ^ 2)
        lon, lat = c.lon, c.lat
    end
    local r = gone / math.rad((c.heading - h0) % 360)
    return math.sqrt((r + track / 2) ^ 2 + c.h.wheelbase ^ 2)
end

describe("cars", function()
    for id, want in pairs(CARS) do
        it(id .. " reaches its top speed, as quickly as its kind", function()
            local c, w = start(id), world()
            if want.t50 then
                local t = time_to(c, w, 50)
                assert(t >= want.t50[1] and t <= want.t50[2], "0-50 km/h in " .. t .. " s")
            end
            if want.t100 then
                local t = time_to(c, w, 100)
                assert(t >= want.t100[1] and t <= want.t100[2], "0-100 km/h in " .. t .. " s")
            end
            run(c, w, 90, { throttle = 1 })
            assert(math.abs(c.speed * 3.6 - want.top) < 1.5, "top " .. want.top .. " km/h, got " .. c.speed * 3.6)
        end)

        it(id .. " stops within its kind's distance", function()
            local d = stopping(start(id), world(), want.stop_from)
            assert(d >= want.stop[1] and d <= want.stop[2], want.stop_from .. " km/h to a stop in " .. d .. " m")
        end)

        it(id .. " turns in its kind's circle", function()
            local r = turning_radius(start(id), world(), want.track)
            assert(math.abs(r - want.turn) / want.turn < 0.1, "turning radius " .. want.turn .. " m, got " .. r)
        end)
    end

    it("feel apart: the formula car pulls, stops and grips hardest, the bus least", function()
        local h = {}
        for _, id in ipairs({ "coupe", "wedge", "kei_truck", "city_bus", "formula" }) do
            h[id] = start(id).h
        end
        for _, id in ipairs({ "coupe", "wedge", "kei_truck", "city_bus" }) do
            assert(
                h.formula.accel > h[id].accel and h.formula.brake > h[id].brake and h.formula.grip > h[id].grip,
                "formula over " .. id
            )
        end
        for _, id in ipairs({ "coupe", "wedge", "kei_truck" }) do
            assert(h.city_bus.accel < h[id].accel and h.city_bus.brake < h[id].brake, "bus under " .. id)
        end
        assert(h.kei_truck.width < 1.5 and h.city_bus.length > 10, "sizes")
    end)

    it("the bus meets a wall head on with its nose, and backing with its tail, not through it", function()
        local w = world({ wall_n = 40 })
        local c = start("city_bus")
        run(c, w, 12, { throttle = 1 })
        assert(c.speed == 0 or c.speed < 0.5, "stopped, got " .. c.speed)
        local nose = north_of(c) + 10.5 / 2
        assert(nose <= 40.05 and nose > 39, "nose at the wall, got " .. nose)
        local b = start("city_bus", 180)
        run(b, w, 30, { brake = 1 })
        local tail = north_of(b) + 10.5 / 2
        assert(tail <= 40.05 and tail > 39, "tail at the wall, got " .. tail)
    end)
end)

describe("a car to tps", function()
    it("says Drive, has no height dial and a level seat", function()
        for _, id in ipairs({ "coupe", "wedge", "kei_truck", "city_bus", "formula" }) do
            local a = require("plugin.cars.aircraft." .. id)
            assert(a.title == "Drive" and a.height == false and a.level == true, id)
        end
    end)
end)
