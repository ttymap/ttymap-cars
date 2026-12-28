-- cars — drive a car over the 3D map. The cars are aircraft of the flight
-- plugin (`tps`), which carries them with its chase camera, dials and
-- keys; they stay out of its *Fly* list where it knows `flies`.
-- *Drive a car* in the palette lists them: Enter starts one where the map is
-- centred, facing as the map faces, switches to it from where the car or
-- aircraft flying is, or stops the one driven.

local vehicle = require("plugin.cars.vehicle")

local M = {}

local CARS = {
    { id = "coupe", name = "Red coupe" },
    { id = "wedge", name = "Wedge" },
    { id = "kei_truck", name = "Kei truck" },
    { id = "city_bus", name = "City bus" },
    { id = "formula", name = "Formula car" },
}

local function flight() return package.loaded["plugin.tps"] end

-- Is the flight on but not loaded yet? On a first start ttymap.pack
-- fetches it in the background, maybe after this plugin; off, it is not
-- among the plugins pack lists.
local function coming()
    for _, p in ipairs(require("ttymap.pack").list().packages) do
        for _, plugin in ipairs(p.plugins) do
            if plugin.name == "tps" and plugin.state == "waiting" and p.state ~= "failed" then return true end
        end
    end
    return false
end

-- As *Fly*'s Enter: stop the car if it is driven, switch to it if another
-- car or aircraft flies, or start it.
local function choose(tps, car)
    local now = tps.current()
    if now and now.id == car.id and vehicle.driven then
        vehicle.driven.ended = "off"
        return
    end
    local at
    if now then
        at = { lon = now.lon, lat = now.lat, alt = now.alt, heading = now.heading }
    else
        local cam = ttymap.map.camera()
        at = { lon = cam.lon, lat = cam.lat, heading = cam.heading }
    end
    local ok, err = pcall(tps.fly, car.id, at)
    if not ok then
        ttymap.notify(
            "Drive: the " .. car.name:lower() .. " is not in the flight (" .. tostring(err) .. ")",
            { level = "warn" }
        )
    end
end

local function open()
    local tps = flight()
    if not tps and coming() then
        return ttymap.notify("Drive: the flight plugin, tps, is still being fetched")
    elseif not tps then
        return ttymap.notify("Drive needs ttymap's flight plugin, tps, which is off", { level = "warn" })
    end
    local rows = CARS
    ttymap.palette.open({
        prompt = "drive> ",
        filter = function(query)
            query = query:lower()
            rows = {}
            for _, car in ipairs(CARS) do
                if car.name:lower():find(query, 1, true) then rows[#rows + 1] = car end
            end
        end,
        items = function()
            local now = tps.current()
            local out = {}
            for i, car in ipairs(rows) do
                out[i] = { label = car.name, hint = now and now.id == car.id and "driving" or "" }
            end
            return out
        end,
        execute = function(idx)
            if rows[idx] then choose(tps, rows[idx]) end
        end,
    })
end

function M.setup()
    local wait
    wait = ttymap.on_tick(function()
        local tps = flight()
        if not tps and coming() then return end
        wait:remove()
        if not tps then return end
        for _, car in ipairs(CARS) do
            tps.bring("plugin.cars.aircraft." .. car.id)
        end
    end)
    ttymap.register_palette_command({ id = "cars", label = "Drive a car", invoke = open })
end

return M
