-- cars — drive a car over the 3D map. The cars are aircraft of the flight
-- plugin (`tps`), so its chase camera, dials and keys carry them: add
-- "plugin.cars.aircraft.<id>" for each of coupe, wedge, kei_truck,
-- city_bus and formula to its `aircraft` option. *Drive* in the palette
-- starts one where the map is centred, facing as the map faces.

local M = {}

local CARS = {
    { id = "coupe", label = "Drive: red coupe" },
    { id = "wedge", label = "Drive: wedge" },
    { id = "kei_truck", label = "Drive: kei truck" },
    { id = "city_bus", label = "Drive: city bus" },
    { id = "formula", label = "Drive: formula car" },
}

function M.setup()
    for _, car in ipairs(CARS) do
        ttymap.register_palette_command({
            label = car.label,
            invoke = function()
                local cam = ttymap.map.camera()
                local ok, err = pcall(require("plugin.tps").fly, car.id, { lon = cam.lon, lat = cam.lat, heading = cam.heading })
                if not ok then
                    ttymap.notify(
                        "Cars: add plugin.cars.aircraft." .. car.id .. " to the flight's aircraft (" .. tostring(err) .. ")",
                        { level = "warn" }
                    )
                end
            end,
        })
    end
end

return M
