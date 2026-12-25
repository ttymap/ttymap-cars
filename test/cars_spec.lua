---@diagnostic disable: duplicate-set-field
-- The plugin's setup with ttymap's hooks stood in for, and a stand-in flight.
local function with(flight, fn)
    local saved = {
        on_tick = ttymap.on_tick,
        register_palette_command = ttymap.register_palette_command,
        notify = ttymap.notify,
        tps = package.loaded["plugin.tps"],
    }
    local ticks, commands, said = {}, {}, {}
    ttymap.on_tick = function(f)
        ticks[#ticks + 1] = f
        return { remove = function() ticks[#ticks] = nil end }
    end
    ttymap.register_palette_command = function(spec) commands[spec.label] = spec.invoke end
    ttymap.notify = function(msg) said[#said + 1] = msg end
    package.loaded["plugin.tps"] = nil
    local ok, err = pcall(function()
        require("plugin.cars").setup()
        package.loaded["plugin.tps"] = flight
        for _, f in ipairs(ticks) do
            f()
        end
        fn(commands, said)
    end)
    ttymap.on_tick = saved.on_tick
    ttymap.register_palette_command = saved.register_palette_command
    ttymap.notify = saved.notify
    package.loaded["plugin.tps"] = saved.tps
    assert(ok, err)
end

describe("cars", function()
    it("bring the five cars to the flight loaded after them, by module only", function()
        local brought = {}
        with({ bring = function(m) brought[#brought + 1] = m end }, function(commands)
            assert(
                #brought == 5
                    and brought[1] == "plugin.cars.aircraft.coupe"
                    and brought[5] == "plugin.cars.aircraft.formula",
                table.concat(brought, ",")
            )
            assert(commands["Drive: city bus"], "a Drive command each")
        end)
    end)

    it("without the flight start quietly, and Drive says in one line what is missing", function()
        with(nil, function(commands, said)
            assert(#said == 0, said[1])
            commands["Drive: kei truck"]()
            assert(#said == 1 and said[1]:find("tps") and not said[1]:find("\n"), said[1])
        end)
    end)
end)
