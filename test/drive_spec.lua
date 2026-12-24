local drive = require("plugin.cars.drive")

local LON, LAT = 139.76, 35.67
local M_LAT = 111320

-- A made-up world: ground `slope` metres up per metre north, and a wall
-- facing south `wall_n` metres north of the start, if given.
local function world(opts)
    opts = opts or {}
    return {
        elevation = function(_, lat) return 10 + (lat - LAT) * M_LAT * (opts.slope or 0) end,
        wall = function(lon, lat, _, heading, distance, o)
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

local function north_of(c) return (c.lat - LAT) * M_LAT end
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


-- A bridge deck over flat ground at 10 m (sloping `cross` m a metre east,
-- if given) `wide` m wide (10 if not given), running north: a ramp from 20 m north rising
-- 6 m over `rise` m (40 if not given) to 16 m, level on to its end at 120 m.
local function bridge(cross, wide, rise)
    local w = world()
    w.elevation = function(lon) return 10 + (lon - LON) * M_LAT * math.cos(math.rad(LAT)) * (cross or 0) end
    w.deck = function(lon, lat, alt)
        local n, e = (lat - LAT) * M_LAT, (lon - LON) * M_LAT * math.cos(math.rad(LAT))
        if math.abs(e) > (wide or 10) / 2 or n < 20 or n > 120 then return false end
        local span = rise or 40
        local top = n < 20 + span and 10 + 6 * (n - 20) / span or 16
        if alt and top > alt then return false end
        return top
    end
    -- As ttymap's: the deck's slab, 2 m deep, is a wall where it reaches `alt`.
    w.wall = function(lon, lat, alt, heading, distance)
        local r = math.rad(heading)
        for k = 0, math.floor(distance * 10) do
            local m = k / 10
            local top = w.deck(lon + math.deg(m * math.sin(r) / (6378137 * math.cos(math.rad(lat)))),
                lat + math.deg(m * math.cos(r) / 6378137))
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
end)
