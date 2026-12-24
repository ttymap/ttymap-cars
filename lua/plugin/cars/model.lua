-- plugin.cars.model — the cars' drawings, in metres: x right, y ahead, z up,
-- the origin on the ground under the middle of the car.
--
-- A body is lofted through cross-sections along its length; each section
-- is a ring from the right sill up over the roof to the left sill.

local M = {}

local function seg(out, a, b) out[#out + 1] = { a[1], a[2], a[3], b[1], b[2], b[3] } end

local function face(faces, colors, color, pts)
    local f = {}
    for _, p in ipairs(pts) do
        f[#f + 1] = p[1]
        f[#f + 1] = p[2]
        f[#f + 1] = p[3]
    end
    faces[#faces + 1] = f
    colors[#colors + 1] = color
end

-- A ring at `y` from a section { y, sill half-width, shoulder half-width,
-- shoulder z, roof half-width, roof z, bulge }: `round` adds a point
-- between shoulder and roof, pushed out by `bulge` metres.
local SILL = 0.16
local function ring(s, round)
    local y, sw, hw, zs, tw, zt, bulge = s[1], s[2], s[3], s[4], s[5], s[6], s[7] or 0
    local pts = { { sw, y, SILL }, { hw, y, zs } }
    if round then pts[#pts + 1] = { (hw + tw) / 2 + bulge, y, (zs + zt) / 2 + bulge } end
    pts[#pts + 1] = { tw, y, zt }
    pts[#pts + 1] = { -tw, y, zt }
    if round then pts[#pts + 1] = { -(hw + tw) / 2 - bulge, y, (zs + zt) / 2 + bulge } end
    pts[#pts + 1] = { -hw, y, zs }
    pts[#pts + 1] = { -sw, y, SILL }
    return pts
end

-- Faces between neighbouring rings; `paint(i, k)` colors the band between
-- ring points k and k+1 of the stretch after section i.
local function loft(sections, round, paint, faces, colors, segs)
    local rings = {}
    for i, s in ipairs(sections) do
        rings[i] = ring(s, round)
    end
    local n = #rings[1]
    for i = 1, #rings - 1 do
        local a, b = rings[i], rings[i + 1]
        for k = 1, n - 1 do
            face(faces, colors, paint(i, k, n), { a[k], b[k], b[k + 1], a[k + 1] })
        end
        -- The underside, so the body is closed seen from low down.
        face(faces, colors, "#101010", { a[n], b[n], b[1], a[1] })
        -- Outline along the shoulders and the roof's edges.
        for _, k in ipairs({ 2, round and 4 or 3, round and 5 or 4, n - 1 }) do
            seg(segs, a[k], b[k])
        end
    end
    -- The nose and the tail.
    local first, last = rings[1], rings[#rings]
    return first, last
end

-- An n-sided wheel on the side at `x`, centred at `y`, radius `r`.
local function wheel(faces, colors, segs, x, y, r)
    local pts = {}
    for i = 0, 9 do
        local t = i * math.pi / 5
        pts[#pts + 1] = { x, y + r * math.cos(t), r + r * math.sin(t) }
    end
    face(faces, colors, "#1a1a1a", pts)
    local hub = {}
    for i = 0, 5 do
        local t = i * math.pi / 3
        hub[#hub + 1] = { x + (x > 0 and 0.01 or -0.01), y + r * 0.5 * math.cos(t), r + r * 0.5 * math.sin(t) }
    end
    face(faces, colors, "#9aa0a6", hub)
    seg(segs, { x, y - r, 0.02 }, { x, y + r, 0.02 })
end

local GLASS = "#1d2733"

-- A low, rounded mid-engined coupe in red: a long low nose, the cabin
-- forward, a rounded tail with four round lights.
function M.coupe()
    local faces, colors, segs = {}, {}, {}
    local RED, DARK = "#c8161d", "#8e0f14"
    local S = {
        { 2.30, 0.80, 0.86, 0.40, 0.60, 0.52, 0.02 },
        { 1.90, 0.92, 0.98, 0.56, 0.78, 0.66, 0.03 },
        { 1.05, 0.96, 1.00, 0.66, 0.82, 0.78, 0.04 },
        { 0.45, 0.96, 1.00, 0.68, 0.58, 1.17, 0.07 },
        { -0.35, 0.96, 1.00, 0.70, 0.58, 1.15, 0.07 },
        { -1.20, 0.98, 1.00, 0.74, 0.74, 0.96, 0.05 },
        { -2.00, 0.96, 0.99, 0.74, 0.86, 0.90, 0.03 },
        { -2.30, 0.92, 0.95, 0.70, 0.80, 0.84, 0.02 },
    }
    loft(S, true, function(i, k)
        -- Windscreen, side windows and the rear screen.
        if i == 3 and k >= 2 and k <= 6 then return GLASS end
        if i == 4 and k >= 2 and k <= 6 and k ~= 4 then return GLASS end
        if i == 5 and k == 4 then return GLASS end
        if k == 1 or k == 7 then return DARK end
        return RED
    end, faces, colors, segs)
    -- The tail: a dark panel, four round lights and the exhausts.
    local y = -2.31
    face(faces, colors, "#141414", { { 0.95, y, 0.16 }, { 0.95, y, 0.42 }, { -0.95, y, 0.42 }, { -0.95, y, 0.16 } })
    face(faces, colors, RED, { { 0.95, y, 0.42 }, { 0.95, y, 0.70 }, { 0.80, y, 0.84 }, { -0.80, y, 0.84 }, { -0.95, y, 0.70 }, { -0.95, y, 0.42 } })
    for _, x in ipairs({ -0.72, -0.42, 0.42, 0.72 }) do
        local pts = {}
        for i = 0, 7 do
            local t = i * math.pi / 4
            pts[#pts + 1] = { x + 0.11 * math.cos(t), y - 0.01, 0.66 + 0.11 * math.sin(t) }
        end
        face(faces, colors, "#ff1a00", pts)
        -- Lines are not shaded: the lights' rings stay bright from behind.
        for i = 1, #pts do
            local a, b = pts[i], pts[i % #pts + 1]
            seg(segs, { a[1], y - 0.03, a[3] }, { b[1], y - 0.03, b[3] })
        end
    end
    for _, x in ipairs({ -0.42, -0.28, 0.28, 0.42 }) do
        face(faces, colors, "#8a8f94", { { x - 0.05, y - 0.02, 0.24 }, { x + 0.05, y - 0.02, 0.24 }, { x + 0.05, y - 0.02, 0.33 }, { x - 0.05, y - 0.02, 0.33 } })
    end
    -- The nose: a dark intake and two headlights.
    y = 2.31
    face(faces, colors, RED, { { -0.80, y, 0.30 }, { 0.80, y, 0.30 }, { 0.86, y, 0.40 }, { 0.60, y, 0.52 }, { -0.60, y, 0.52 }, { -0.86, y, 0.40 } })
    face(faces, colors, "#141414", { { -0.80, y, 0.16 }, { 0.80, y, 0.16 }, { 0.80, y, 0.30 }, { -0.80, y, 0.30 } })
    face(faces, colors, "#1a1a1a", { { -0.55, y + 0.01, 0.18 }, { 0.55, y + 0.01, 0.18 }, { 0.55, y + 0.01, 0.32 }, { -0.55, y + 0.01, 0.32 } })
    for _, sx in ipairs({ -1, 1 }) do
        face(faces, colors, "#fff3c4", { { sx * 0.55, 2.05, 0.60 }, { sx * 0.85, 1.95, 0.58 }, { sx * 0.86, 2.2, 0.44 }, { sx * 0.6, 2.28, 0.5 } })
    end
    for _, x in ipairs({ 1.0, -1.0 }) do
        for _, wy in ipairs({ 1.45, -1.40 }) do
            wheel(faces, colors, segs, x * 1.01, wy, 0.35)
        end
    end
    return segs, faces, colors
end

-- A sharp-edged wedge in yellow: a flat nose rising straight to the
-- windscreen, the cabin forward, a scissor door's line, side intakes, a
-- big wing and thin lights across the tail.
function M.wedge()
    local faces, colors, segs = {}, {}, {}
    local YEL, DARK = "#f2c200", "#a88600"
    local S = {
        { 2.30, 0.88, 0.92, 0.32, 0.86, 0.38 },
        { 1.10, 0.98, 1.00, 0.62, 0.86, 0.74 },
        { 0.05, 0.98, 1.00, 0.70, 0.52, 1.13 },
        { -0.75, 0.98, 1.00, 0.76, 0.52, 1.10 },
        { -1.95, 1.00, 1.00, 0.82, 0.86, 0.92 },
        { -2.30, 1.00, 1.00, 0.82, 0.90, 0.88 },
    }
    loft(S, false, function(i, k)
        if (i == 2 and k >= 2 and k <= 4) or (i == 3 and (k == 2 or k == 4)) then return GLASS end
        if i == 3 and k == 3 then return YEL end
        if k == 1 or k == 5 then return DARK end
        return YEL
    end, faces, colors, segs)
    -- Side intakes behind the doors.
    for _, sx in ipairs({ -1, 1 }) do
        local x = sx * 1.01
        face(faces, colors, "#141414", { { x, -0.55, 0.38 }, { x, -1.35, 0.30 }, { x, -1.35, 0.70 }, { x, -0.55, 0.68 } })
        -- The scissor door's cut, its hinge at the front.
        seg(segs, { x, 1.05, 0.62 }, { x, -0.55, 0.70 })
        seg(segs, { x, -0.55, 0.70 }, { x, -0.55, 0.20 })
        seg(segs, { x, -0.55, 0.20 }, { x, 0.95, 0.20 })
    end
    -- The tail: a dark panel, a thin light across it and the exhausts.
    local y = -2.31
    face(faces, colors, "#151515", { { 1.0, y, 0.16 }, { 1.0, y, 0.50 }, { -1.0, y, 0.50 }, { -1.0, y, 0.16 } })
    face(faces, colors, YEL, { { 1.0, y, 0.50 }, { 1.0, y, 0.82 }, { 0.9, y, 0.88 }, { -0.9, y, 0.88 }, { -1.0, y, 0.82 }, { -1.0, y, 0.50 } })
    for _, sx in ipairs({ -1, 1 }) do
        face(faces, colors, "#ff1a00", { { sx * 0.15, y - 0.01, 0.70 }, { sx * 0.95, y - 0.01, 0.70 }, { sx * 0.95, y - 0.01, 0.78 }, { sx * 0.15, y - 0.01, 0.78 } })
        face(faces, colors, "#ff1a00", { { sx * 0.95, y - 0.01, 0.78 }, { sx * 0.80, y - 0.01, 0.60 }, { sx * 0.86, y - 0.01, 0.60 }, { sx * 0.99, y - 0.01, 0.74 } })
    end
    face(faces, colors, "#8a8f94", { { -0.12, y - 0.02, 0.30 }, { 0.12, y - 0.02, 0.30 }, { 0.12, y - 0.02, 0.42 }, { -0.12, y - 0.02, 0.42 } })
    -- The wing on two struts.
    local wz, wy0, wy1 = 1.28, -1.92, -2.32
    face(faces, colors, "#151515", { { -0.98, wy0, wz }, { 0.98, wy0, wz }, { 0.98, wy1, wz + 0.06 }, { -0.98, wy1, wz + 0.06 } })
    face(faces, colors, "#151515", { { -0.98, wy1, wz + 0.06 }, { 0.98, wy1, wz + 0.06 }, { 0.98, wy1, wz - 0.06 }, { -0.98, wy1, wz - 0.06 } })
    for _, x in ipairs({ -0.55, 0.55 }) do
        face(faces, colors, "#151515", { { x, -2.0, 0.90 }, { x, -2.25, 0.88 }, { x, -2.25, wz }, { x, -2.0, wz } })
        seg(segs, { x, -2.1, 0.9 }, { x, -2.1, wz })
    end
    seg(segs, { -0.98, wy1, wz + 0.06 }, { 0.98, wy1, wz + 0.06 })
    -- The nose: a sharp dark lip and slit headlights.
    y = 2.31
    face(faces, colors, "#151515", { { -0.88, y, 0.16 }, { 0.88, y, 0.16 }, { 0.92, y, 0.32 }, { -0.92, y, 0.32 } })
    for _, sx in ipairs({ -1, 1 }) do
        face(faces, colors, "#fff8e0", { { sx * 0.45, 2.1, 0.44 }, { sx * 0.88, 1.85, 0.50 }, { sx * 0.9, 1.95, 0.46 }, { sx * 0.5, 2.2, 0.41 } })
    end
    for _, x in ipairs({ 1.0, -1.0 }) do
        for _, wy in ipairs({ 1.45, -1.45 }) do
            wheel(faces, colors, segs, x * 1.01, wy, 0.36)
        end
    end
    return segs, faces, colors
end

return M
