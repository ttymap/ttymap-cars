-- cars — drive a car over the 3D map. The cars are aircraft of the flight
-- plugin (`tps`), which carries them with its chase camera, dials and
-- keys; they join its *Fly* list on the first tick, once the flight is
-- loaded. *Drive* in the palette starts one where the map is centred,
-- facing as the map faces.

local M = {}

local CARS = {
    { id = "coupe", label = "Drive: red coupe" },
    { id = "wedge", label = "Drive: wedge" },
    { id = "kei_truck", label = "Drive: kei truck" },
    { id = "city_bus", label = "Drive: city bus" },
    { id = "formula", label = "Drive: formula car" },
}

-- The flight, if it is on: ttymap loads its own plugins after the
-- user's, so it is there by the first tick or not at all.
local function flight() return package.loaded["plugin.tps"] end

local function drive(car)
    local tps = flight()
    if not tps then
        return ttymap.notify("Drive needs ttymap's flight plugin, tps, which is off", { level = "warn" })
    end
    local cam = ttymap.map.camera()
    local ok, err = pcall(tps.fly, car.id, { lon = cam.lon, lat = cam.lat, heading = cam.heading })
    if not ok then
        ttymap.notify(
            "Drive: the " .. car.label:sub(8) .. " is not in the flight (" .. tostring(err) .. ")",
            { level = "warn" }
        )
    end
end

function M.setup()
    local wait
    wait = ttymap.on_tick(function()
        wait:remove()
        local tps = flight()
        if not tps then return end
        for _, car in ipairs(CARS) do
            tps.bring("plugin.cars.aircraft." .. car.id)
        end
    end)
    for _, car in ipairs(CARS) do
        ttymap.register_palette_command({ label = car.label, invoke = function() drive(car) end })
    end
end

return M
