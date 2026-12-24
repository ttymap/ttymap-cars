-- The formula car: open wheels and wings, very low; the most acceleration,
-- braking and grip, for fast bends.
local model = require("plugin.cars.model")
local vehicle = require("plugin.cars.vehicle")

local segs, faces, colors = model.formula()

return vehicle.car({
    name = "Formula car",
    color = "#6b2fb3",
    shape = segs,
    faces = faces,
    face_colors = colors,
    chase = { 6, 9, 15, 30 },
    chase_start = 3,
    eye = { -0.15, 0.78 },
    handling = {
        accel = 11,
        top = 97.2,
        brake = 24,
        reverse_top = 4,
        grip = 35,
        max_steer = 17,
        wheelbase = 3.60,
        length = 5.6,
        width = 2.0,
        roll_per_g = 0.6,
    },
})
