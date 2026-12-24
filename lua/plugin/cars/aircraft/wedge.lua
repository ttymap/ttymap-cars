-- The yellow wedge: sharp-edged, with a big wing, for mountain roads.
local model = require("plugin.cars.model")
local vehicle = require("plugin.cars.vehicle")

local segs, faces, colors = model.wedge()

return vehicle.car({
    name = "Wedge",
    color = "#f2c200",
    shape = segs,
    faces = faces,
    face_colors = colors,
    chase = { 7, 11, 18, 35 },
    chase_start = 3,
    eye = { -0.3, 1.0 },
    handling = { accel = 10.5, top = 92, brake = 13, grip = 12, max_steer = 34 },
})
