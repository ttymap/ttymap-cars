-- The white kei truck: small, narrow, slow and tight-turning, for lanes.
local model = require("plugin.cars.model")
local vehicle = require("plugin.cars.vehicle")

local segs, faces, colors = model.kei_truck()

return vehicle.car({
    name = "Kei truck",
    color = "#eceeea",
    shape = segs,
    faces = faces,
    face_colors = colors,
    chase = { 5, 8, 14, 28 },
    chase_start = 3,
    eye = { 1.15, 1.45 },
    handling = {
        accel = 2.6,
        top = 30.6,
        brake = 7.0,
        reverse_top = 6,
        grip = 7,
        max_steer = 38.3,
        wheelbase = 1.90,
        length = 3.395,
        width = 1.475,
        roll_per_g = 4,
    },
})
