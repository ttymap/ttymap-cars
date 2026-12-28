---@diagnostic disable: duplicate-set-field
-- The plugin's setup with ttymap's hooks and ttymap.pack stood in for.
-- `tps` is what ttymap.pack says of the flight: "waiting" while it is
-- fetched, "loaded", or nil when it is off.
local function with(tps, fn)
    local saved = {
        on_tick = ttymap.on_tick,
        register_palette_command = ttymap.register_palette_command,
        notify = ttymap.notify,
        palette = ttymap.palette,
        camera = ttymap.map.camera,
        tps = package.loaded["plugin.tps"],
        pack = package.loaded["ttymap.pack"],
    }
    local ticks, commands, said, ids = {}, {}, {}, {}
    ttymap.on_tick = function(f)
        ticks[f] = true
        return { remove = function() ticks[f] = nil end }
    end
    ttymap.register_palette_command = function(spec)
        commands[spec.label] = spec.invoke
        ids[spec.label] = spec.id
    end
    local list = {}
    ttymap.palette = { open = function(spec) list.open = spec end }
    ttymap.map.camera = function() return { lon = 139.76, lat = 35.68, heading = 90 } end
    ttymap.notify = function(msg) said[#said + 1] = msg end
    package.loaded["plugin.tps"] = nil
    local state = { tps = tps }
    package.loaded["ttymap.pack"] = {
        list = function()
            local plugins = { { name = "aircraft", state = "loaded" } }
            if state.tps then plugins[2] = { name = "tps", state = state.tps } end
            return { packages = { { id = "github.com/Kohei-Wada/ttymap", state = "ok", plugins = plugins } } }
        end,
    }
    local function tick()
        local now = {}
        for f in pairs(ticks) do
            now[#now + 1] = f
        end
        for _, f in ipairs(now) do
            f()
        end
        return #now
    end
    -- The flight arrives as ttymap.pack loads it.
    local function arrive(flight)
        package.loaded["plugin.tps"] = flight
        state.tps = "loaded"
    end
    local ok, err = pcall(function()
        require("plugin.cars").setup()
        fn({ commands = commands, ids = ids, said = said, tick = tick, arrive = arrive, list = list })
    end)
    ttymap.on_tick = saved.on_tick
    ttymap.register_palette_command = saved.register_palette_command
    ttymap.notify = saved.notify
    ttymap.palette = saved.palette
    ttymap.map.camera = saved.camera
    package.loaded["plugin.tps"] = saved.tps
    package.loaded["ttymap.pack"] = saved.pack
    assert(ok, err)
end

local function recorder()
    local brought = {}
    return brought, { bring = function(m) brought[#brought + 1] = m end }
end

-- A loaded flight that records what it is asked to fly; `now` is what
-- flies, as `current` gives it. A car left out raises, as `fly` does.
local function flying(now, left_out)
    local flown = {}
    return flown,
        {
            bring = function() end,
            current = function() return now end,
            fly = function(id, at)
                if id == left_out then error("no aircraft " .. id, 2) end
                flown[#flown + 1] = { id = id, at = at }
            end,
        }
end

-- Opens Drive, filters it by `query` and gives its rows' labels and hints.
local function rows(t, query)
    t.commands["Drive a car"]()
    t.list.open.filter(query or "")
    local labels, hints = {}, {}
    for i, row in ipairs(t.list.open.items()) do
        labels[i], hints[i] = row.label, row.hint
    end
    return table.concat(labels, ","), table.concat(hints, ",")
end

local function choose(t, name)
    t.commands["Drive a car"]()
    t.list.open.filter("")
    for i, row in ipairs(t.list.open.items()) do
        if row.label == name then return t.list.open.execute(i) end
    end
    error("no row " .. name)
end

describe("cars", function()
    it("bring the five cars to the flight loaded after them, by module only", function()
        local brought, flight = recorder()
        with("waiting", function(t)
            t.arrive(flight)
            t.tick()
            assert(
                #brought == 5
                    and brought[1] == "plugin.cars.aircraft.coupe"
                    and brought[5] == "plugin.cars.aircraft.formula",
                table.concat(brought, ",")
            )
            assert(t.commands["Drive a car"] and t.ids["Drive a car"] == "cars", "one Drive command, with the id cars")
            local n = 0
            for _ in pairs(t.commands) do
                n = n + 1
            end
            assert(n == 1, n .. " commands")
            assert(t.tick() == 0, "no tick once brought")
        end)
    end)

    it("bring them to a flight that arrives ticks after them, as on a first start", function()
        local brought, flight = recorder()
        with("waiting", function(t)
            t.tick()
            t.tick()
            assert(#brought == 0)
            t.arrive(flight)
            t.tick()
            assert(#brought == 5, table.concat(brought, ","))
            assert(t.tick() == 0, "no tick once brought")
        end)
    end)

    it("while the flight is fetched, Drive says so, not that it is off", function()
        with("waiting", function(t)
            t.tick()
            t.commands["Drive a car"]()
            assert(#t.said == 1 and t.said[1]:find("fetched") and not t.said[1]:find("off"), t.said[1])
        end)
    end)

    it("without the flight stop looking at once, start quietly, and Drive says in one line what is missing", function()
        with(nil, function(t)
            assert(t.tick() == 1)
            assert(t.tick() == 0, "still looking for a flight that is off")
            assert(#t.said == 0, t.said[1])
            t.commands["Drive a car"]()
            assert(
                #t.said == 1 and t.said[1]:find("tps") and t.said[1]:find("off") and not t.said[1]:find("\n"),
                t.said[1]
            )
        end)
    end)

    it("Drive lists the five cars and starts one where the map is centred, facing as it faces", function()
        local flown, tps = flying(nil)
        with("loaded", function(t)
            t.arrive(tps)
            assert(rows(t) == "Red coupe,Wedge,Kei truck,City bus,Formula car", rows(t))
            assert(rows(t, "BUS") == "City bus", rows(t, "BUS"))
            choose(t, "Kei truck")
            local f = flown[1]
            assert(#flown == 1 and f.id == "kei_truck", f and f.id)
            assert(f.at.lon == 139.76 and f.at.lat == 35.68 and f.at.heading == 90 and not f.at.alt)
        end)
    end)

    it("Drive switches to a car from where the car or aircraft flying is", function()
        local flown, tps = flying({ id = "fighter", lon = 139.7, lat = 35.6, alt = 800, heading = 30, speed = 200 })
        with("loaded", function(t)
            t.arrive(tps)
            choose(t, "Wedge")
            local at = flown[1].at
            assert(flown[1].id == "wedge" and at.lon == 139.7 and at.lat == 35.6 and at.alt == 800 and at.heading == 30)
        end)
    end)

    it("Drive stops the car driven, and marks it driving", function()
        local vehicle = require("plugin.cars.vehicle")
        local saved = vehicle.driven
        vehicle.driven = require("plugin.cars.aircraft.coupe").start({ lon = 139.7, lat = 35.6, ground = 10 })
        local flown, tps = flying({ id = "coupe", lon = 139.7, lat = 35.6, alt = 10, heading = 0 })
        local ok, err = pcall(with, "loaded", function(t)
            t.arrive(tps)
            local _, hints = rows(t)
            assert(hints == "driving,,,,", hints)
            choose(t, "Red coupe")
            assert(#flown == 0 and vehicle.driven.ended == "off", tostring(vehicle.driven.ended))
        end)
        vehicle.driven = saved
        assert(ok, err)
    end)

    it("Drive says a car left out of the flight is not in it", function()
        local _, tps = flying(nil, "city_bus")
        with("loaded", function(t)
            t.arrive(tps)
            choose(t, "City bus")
            assert(#t.said == 1 and t.said[1]:find("^Drive: the city bus is not in the flight"), t.said[1])
        end)
    end)
end)
