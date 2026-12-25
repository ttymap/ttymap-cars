---@diagnostic disable: duplicate-set-field
-- The plugin's setup with ttymap's hooks and ttymap.pack stood in for.
-- `tps` is what ttymap.pack says of the flight: "waiting" while it is
-- fetched, "loaded", or nil when it is off.
local function with(tps, fn)
    local saved = {
        on_tick = ttymap.on_tick,
        register_palette_command = ttymap.register_palette_command,
        notify = ttymap.notify,
        tps = package.loaded["plugin.tps"],
        pack = package.loaded["ttymap.pack"],
    }
    local ticks, commands, said = {}, {}, {}
    ttymap.on_tick = function(f)
        ticks[f] = true
        return { remove = function() ticks[f] = nil end }
    end
    ttymap.register_palette_command = function(spec) commands[spec.label] = spec.invoke end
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
        fn({ commands = commands, said = said, tick = tick, arrive = arrive })
    end)
    ttymap.on_tick = saved.on_tick
    ttymap.register_palette_command = saved.register_palette_command
    ttymap.notify = saved.notify
    package.loaded["plugin.tps"] = saved.tps
    package.loaded["ttymap.pack"] = saved.pack
    assert(ok, err)
end

local function recorder()
    local brought = {}
    return brought, { bring = function(m) brought[#brought + 1] = m end }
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
            assert(t.commands["Drive: city bus"], "a Drive command each")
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
            t.commands["Drive: wedge"]()
            assert(#t.said == 1 and t.said[1]:find("fetched") and not t.said[1]:find("off"), t.said[1])
        end)
    end)

    it("without the flight stop looking at once, start quietly, and Drive says in one line what is missing", function()
        with(nil, function(t)
            assert(t.tick() == 1)
            assert(t.tick() == 0, "still looking for a flight that is off")
            assert(#t.said == 0, t.said[1])
            t.commands["Drive: kei truck"]()
            assert(
                #t.said == 1 and t.said[1]:find("tps") and t.said[1]:find("off") and not t.said[1]:find("\n"),
                t.said[1]
            )
        end)
    end)
end)
