-- The city bus: long, slow to gather speed and to stop, wide-turning, the
-- driver high over the front; the camera stands well back.
local model = require("plugin.cars.model")
local vehicle = require("plugin.cars.vehicle")

local segs, faces, colors = model.city_bus()

return vehicle.car({
    name = "City bus",
    color = "#efe8d6",
    shape = segs,
    faces = faces,
    face_colors = colors,
    chase = { 18, 25, 32, 50 },
    chase_start = 2,
    eye = { 4.6, 2.4 },
    handling = {
        accel = 1.8,
        top = 25.0,
        brake = 4.0,
        reverse_accel = 1.5,
        reverse_top = 4,
        grip = 3.5,
        max_steer = 42.2,
        wheelbase = 5.30,
        length = 10.5,
        width = 2.49,
        roll_per_g = 3.5,
    },
})
