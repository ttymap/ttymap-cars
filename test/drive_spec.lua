local drive = require("plugin.car.drive")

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

describe("car", function()
    it("speeds up to 100 km/h in about three seconds", function()
        local c, w = car(), world()
        run(c, w, 3.0, { throttle = 1 })
        assert(c.speed * 3.6 > 95 and c.speed * 3.6 < 115, "100 km/h at 3 s, got " .. c.speed * 3.6)
        assert(north_of(c) > 30, "moved north")
        run(c, w, 30, { throttle = 1 })
        assert(c.speed * 3.6 > 300 and c.speed * 3.6 <= 331, "top near 330 km/h, got " .. c.speed * 3.6)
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
end)
