-- The red coupe: low, rounded and mid-engined, for the city.
local model = require("plugin.cars.model")
local vehicle = require("plugin.cars.vehicle")

local segs, faces, colors = model.coupe()

return vehicle.car({
    name = "Red coupe",
    color = "#c8161d",
    shape = segs,
    faces = faces,
    face_colors = colors,
    chase = { 7, 11, 18, 35 },
    chase_start = 3,
    eye = { -0.3, 1.0 },
    handling = { accel = 10, top = 92, brake = 12, grip = 11, max_steer = 32 },
})
