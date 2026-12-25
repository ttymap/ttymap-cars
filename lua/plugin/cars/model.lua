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
    face(faces, colors, RED, {
        { 0.95, y, 0.42 },
        { 0.95, y, 0.70 },
        { 0.80, y, 0.84 },
        { -0.80, y, 0.84 },
        { -0.95, y, 0.70 },
        { -0.95, y, 0.42 },
    })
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
        face(faces, colors, "#8a8f94", {
            { x - 0.05, y - 0.02, 0.24 },
            { x + 0.05, y - 0.02, 0.24 },
            { x + 0.05, y - 0.02, 0.33 },
            { x - 0.05, y - 0.02, 0.33 },
        })
    end
    -- The nose: a dark intake and two headlights.
    y = 2.31
    face(faces, colors, RED, {
        { -0.80, y, 0.30 },
        { 0.80, y, 0.30 },
        { 0.86, y, 0.40 },
        { 0.60, y, 0.52 },
        { -0.60, y, 0.52 },
        { -0.86, y, 0.40 },
    })
    face(faces, colors, "#141414", { { -0.80, y, 0.16 }, { 0.80, y, 0.16 }, { 0.80, y, 0.30 }, { -0.80, y, 0.30 } })
    face(
        faces,
        colors,
        "#1a1a1a",
        { { -0.55, y + 0.01, 0.18 }, { 0.55, y + 0.01, 0.18 }, { 0.55, y + 0.01, 0.32 }, { -0.55, y + 0.01, 0.32 } }
    )
    for _, sx in ipairs({ -1, 1 }) do
        face(
            faces,
            colors,
            "#fff3c4",
            { { sx * 0.55, 2.05, 0.60 }, { sx * 0.85, 1.95, 0.58 }, { sx * 0.86, 2.2, 0.44 }, { sx * 0.6, 2.28, 0.5 } }
        )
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
        face(
            faces,
            colors,
            "#141414",
            { { x, -0.55, 0.38 }, { x, -1.35, 0.30 }, { x, -1.35, 0.70 }, { x, -0.55, 0.68 } }
        )
        -- The scissor door's cut, its hinge at the front.
        seg(segs, { x, 1.05, 0.62 }, { x, -0.55, 0.70 })
        seg(segs, { x, -0.55, 0.70 }, { x, -0.55, 0.20 })
        seg(segs, { x, -0.55, 0.20 }, { x, 0.95, 0.20 })
    end
    -- The tail: a dark panel, a thin light across it and the exhausts.
    local y = -2.31
    face(faces, colors, "#151515", { { 1.0, y, 0.16 }, { 1.0, y, 0.50 }, { -1.0, y, 0.50 }, { -1.0, y, 0.16 } })
    face(faces, colors, YEL, {
        { 1.0, y, 0.50 },
        { 1.0, y, 0.82 },
        { 0.9, y, 0.88 },
        { -0.9, y, 0.88 },
        { -1.0, y, 0.82 },
        { -1.0, y, 0.50 },
    })
    for _, sx in ipairs({ -1, 1 }) do
        face(faces, colors, "#ff1a00", {
            { sx * 0.15, y - 0.01, 0.70 },
            { sx * 0.95, y - 0.01, 0.70 },
            { sx * 0.95, y - 0.01, 0.78 },
            { sx * 0.15, y - 0.01, 0.78 },
        })
        face(faces, colors, "#ff1a00", {
            { sx * 0.95, y - 0.01, 0.78 },
            { sx * 0.80, y - 0.01, 0.60 },
            { sx * 0.86, y - 0.01, 0.60 },
            { sx * 0.99, y - 0.01, 0.74 },
        })
    end
    face(
        faces,
        colors,
        "#8a8f94",
        { { -0.12, y - 0.02, 0.30 }, { 0.12, y - 0.02, 0.30 }, { 0.12, y - 0.02, 0.42 }, { -0.12, y - 0.02, 0.42 } }
    )
    -- The wing on two struts.
    local wz, wy0, wy1 = 1.28, -1.92, -2.32
    face(
        faces,
        colors,
        "#151515",
        { { -0.98, wy0, wz }, { 0.98, wy0, wz }, { 0.98, wy1, wz + 0.06 }, { -0.98, wy1, wz + 0.06 } }
    )
    face(
        faces,
        colors,
        "#151515",
        { { -0.98, wy1, wz + 0.06 }, { 0.98, wy1, wz + 0.06 }, { 0.98, wy1, wz - 0.06 }, { -0.98, wy1, wz - 0.06 } }
    )
    for _, x in ipairs({ -0.55, 0.55 }) do
        face(faces, colors, "#151515", { { x, -2.0, 0.90 }, { x, -2.25, 0.88 }, { x, -2.25, wz }, { x, -2.0, wz } })
        seg(segs, { x, -2.1, 0.9 }, { x, -2.1, wz })
    end
    seg(segs, { -0.98, wy1, wz + 0.06 }, { 0.98, wy1, wz + 0.06 })
    -- The nose: a sharp dark lip and slit headlights.
    y = 2.31
    face(faces, colors, "#151515", { { -0.88, y, 0.16 }, { 0.88, y, 0.16 }, { 0.92, y, 0.32 }, { -0.92, y, 0.32 } })
    for _, sx in ipairs({ -1, 1 }) do
        face(
            faces,
            colors,
            "#fff8e0",
            { { sx * 0.45, 2.1, 0.44 }, { sx * 0.88, 1.85, 0.50 }, { sx * 0.9, 1.95, 0.46 }, { sx * 0.5, 2.2, 0.41 } }
        )
    end
    for _, x in ipairs({ 1.0, -1.0 }) do
        for _, wy in ipairs({ 1.45, -1.45 }) do
            wheel(faces, colors, segs, x * 1.01, wy, 0.36)
        end
    end
    return segs, faces, colors
end

-- A flat rectangle at side x from (y0, z0) to (y1, z1), a hair outside the body.
local function side(faces, colors, color, x, y0, z0, y1, z1)
    face(faces, colors, color, { { x, y0, z0 }, { x, y1, z0 }, { x, y1, z1 }, { x, y0, z1 } })
end

-- A flat rectangle across the car at y from (x0, z0) to (x1, z1).
local function across(faces, colors, color, y, x0, z0, x1, z1)
    face(faces, colors, color, { { x0, y, z0 }, { x1, y, z0 }, { x1, y, z1 }, { x0, y, z1 } })
end

-- A box from (x0, y0, z0) to (x1, y1, z1), its top and four sides.
local function box(faces, colors, color, x0, y0, z0, x1, y1, z1)
    face(faces, colors, color, { { x0, y0, z1 }, { x1, y0, z1 }, { x1, y1, z1 }, { x0, y1, z1 } })
    side(faces, colors, color, x0, y0, z0, y1, z1)
    side(faces, colors, color, x1, y0, z0, y1, z1)
    across(faces, colors, color, y0, x0, z0, x1, z1)
    across(faces, colors, color, y1, x0, z0, x1, z1)
end

-- An open wheel: a tyre `w` metres wide between x and x + w (w < 0 inward),
-- its tread and both faces.
local function tyre(faces, colors, segs, x, w, y, r)
    local function rim(px)
        local pts = {}
        for i = 0, 9 do
            local t = i * math.pi / 5
            pts[#pts + 1] = { px, y + r * math.cos(t), r + r * math.sin(t) }
        end
        return pts
    end
    local a, b = rim(x), rim(x + w)
    face(faces, colors, "#1a1a1a", a)
    face(faces, colors, "#1a1a1a", b)
    for i = 1, #a do
        local j = i % #a + 1
        face(faces, colors, "#222222", { a[i], a[j], b[j], b[i] })
    end
    local hub = {}
    for i = 0, 5 do
        local t = i * math.pi / 3
        hub[#hub + 1] = { x - (w > 0 and 0.01 or -0.01), y + r * 0.45 * math.cos(t), r + r * 0.45 * math.sin(t) }
    end
    face(faces, colors, "#c9ccd1", hub)
    seg(segs, { x, y - r, r }, { x, y + r, r })
    seg(segs, { x, y, 0 }, { x, y, 2 * r })
end

-- A white kei truck: a boxy cab over the front wheels, a flat bed with low
-- drop sides and a guard frame behind the cab.
function M.kei_truck()
    local faces, colors, segs = {}, {}, {}
    local WHITE, GREY = "#eceeea", "#b8bcb8"
    local S = {
        { 1.70, 0.70, 0.72, 0.92, 0.66, 1.62 },
        { 1.52, 0.73, 0.74, 0.95, 0.70, 1.78 },
        { 0.45, 0.73, 0.74, 0.95, 0.70, 1.78 },
        { 0.36, 0.73, 0.74, 0.95, 0.70, 1.76 },
    }
    loft(S, false, function(i, k)
        if i == 2 and (k == 2 or k == 4) then return GLASS end
        if k == 1 or k == 5 then return WHITE end
        return WHITE
    end, faces, colors, segs)
    -- The flat front: a tall windscreen, a dark grille and round lamps.
    local y = 1.71
    across(faces, colors, WHITE, y, -0.70, 0.16, 0.70, 0.92)
    face(
        faces,
        colors,
        GLASS,
        { { -0.64, y + 0.01, 1.00 }, { 0.64, y + 0.01, 1.00 }, { 0.60, y - 0.05, 1.55 }, { -0.60, y - 0.05, 1.55 } }
    )
    across(faces, colors, "#2b2f33", y + 0.01, -0.40, 0.60, 0.40, 0.78)
    across(faces, colors, "#3a3d40", y + 0.01, -0.72, 0.16, 0.72, 0.34)
    for _, sx in ipairs({ -1, 1 }) do
        local pts = {}
        for i = 0, 7 do
            local t = i * math.pi / 4
            pts[#pts + 1] = { sx * 0.56 + 0.08 * math.cos(t), y + 0.02, 0.69 + 0.08 * math.sin(t) }
        end
        face(faces, colors, "#fff3c4", pts)
        across(faces, colors, "#f59a00", y + 0.02, sx * 0.62, 0.44, sx * 0.48, 0.52)
    end
    -- The cab's back and a small rear window.
    y = 0.35
    across(faces, colors, WHITE, y, -0.73, 0.95, 0.73, 1.76)
    across(faces, colors, GLASS, y - 0.01, -0.45, 1.30, 0.45, 1.62)
    -- The bed: floor, drop sides, tail gate, a dark frame under it.
    local y0, y1, zf, zt = 0.30, -1.70, 0.68, 0.98
    face(faces, colors, GREY, { { -0.70, y0, zf }, { 0.70, y0, zf }, { 0.70, y1, zf }, { -0.70, y1, zf } })
    for _, sx in ipairs({ -1, 1 }) do
        side(faces, colors, WHITE, sx * 0.737, y0, 0.55, y1, zt)
        side(faces, colors, "#1c1e20", sx * 0.62, y0, 0.20, y1, 0.55)
        seg(segs, { sx * 0.737, y0, zt }, { sx * 0.737, y1, zt })
        -- The gate's hinges as two lines.
        seg(segs, { sx * 0.738, -0.35, 0.58 }, { sx * 0.738, -0.35, zt })
    end
    across(faces, colors, WHITE, y1, -0.737, 0.55, 0.737, zt)
    seg(segs, { -0.737, y1, zt }, { 0.737, y1, zt })
    across(faces, colors, "#1c1e20", y1 + 0.05, -0.70, 0.22, 0.70, 0.55)
    for _, sx in ipairs({ -1, 1 }) do
        across(faces, colors, "#ff1a00", y1 - 0.01, sx * 0.70, 0.40, sx * 0.50, 0.53)
        across(faces, colors, "#f59a00", y1 - 0.01, sx * 0.50, 0.40, sx * 0.42, 0.53)
    end
    across(faces, colors, "#f4f1d0", y1 - 0.01, -0.22, 0.30, 0.22, 0.40)
    -- The guard frame behind the cab: a top rail and bars.
    local gy = 0.30
    across(faces, colors, "#2b2f33", gy, -0.72, 1.72, 0.72, 1.82)
    for _, x in ipairs({ -0.72, -0.36, 0, 0.36, 0.72 }) do
        seg(segs, { x, gy, zt }, { x, gy, 1.80 })
        across(faces, colors, "#2b2f33", gy, x - 0.025, zt, x + 0.025, 1.76)
    end
    for _, x in ipairs({ 0.74, -0.74 }) do
        for _, wy in ipairs({ 1.05, -0.85 }) do
            wheel(faces, colors, segs, x, wy, 0.28)
        end
    end
    return segs, faces, colors
end

-- A low-floor city bus, cream with a blue band: a long row of windows, two
-- doors on the kerb (left) side, a big windscreen under the destination
-- sign and tall lights at the back.
function M.city_bus()
    local faces, colors, segs = {}, {}, {}
    local BODY, BAND, ROOF = "#efe8d6", "#1f5fae", "#d9d3c2"
    local L, W = 5.25, 1.245
    local S = {
        { L, 1.18, 1.22, 1.0, 1.12, 3.02 },
        { L - 0.20, W, W, 1.0, 1.20, 3.10 },
        { -L + 0.20, W, W, 1.0, 1.20, 3.10 },
        { -L, 1.18, 1.22, 1.0, 1.12, 3.02 },
    }
    loft(S, false, function(_, k)
        if k == 3 then return ROOF end
        return BODY
    end, faces, colors, segs)
    -- Windows down both sides, the blue band under them.
    for _, sx in ipairs({ -1, 1 }) do
        local x = sx * (W + 0.01)
        side(faces, colors, BAND, x, L - 0.3, 1.02, -L + 0.3, 1.22)
        local panes = {
            { 4.35, 3.55 },
            { 3.45, 2.25 },
            { 2.15, 0.95 },
            { 0.85, -0.35 },
            { -0.45, -1.65 },
            { -1.75, -2.95 },
            { -3.05, -4.25 },
            { -4.35, -4.90 },
        }
        for _, p in ipairs(panes) do
            side(faces, colors, GLASS, x, p[1], 1.40, p[2], 2.70)
        end
        seg(segs, { x, L - 0.3, 2.72 }, { x, -L + 0.3, 2.72 })
        seg(segs, { x, L - 0.3, 1.38 }, { x, -L + 0.3, 1.38 })
    end
    -- Two doors on the left: glass panels down to the low floor.
    local xl = -(W + 0.02)
    for _, d in ipairs({ { 4.95, 3.95 }, { 1.40, 0.20 } }) do
        side(faces, colors, "#2a3440", xl, d[1], 0.30, d[2], 2.75)
        seg(segs, { xl, (d[1] + d[2]) / 2, 0.30 }, { xl, (d[1] + d[2]) / 2, 2.75 })
    end
    -- The front: a big windscreen under the sign, lamps low on the corners.
    across(faces, colors, BODY, L, -1.18, 0.16, 1.18, 1.0)
    local y = L + 0.02
    across(faces, colors, GLASS, y, -1.12, 1.05, 1.12, 2.62)
    across(faces, colors, "#141414", y, -0.95, 2.68, 0.95, 2.96)
    across(faces, colors, "#ffb000", y + 0.01, -0.70, 2.74, 0.70, 2.90)
    across(faces, colors, BAND, y, -1.18, 0.80, 1.18, 0.95)
    across(faces, colors, "#3a3d40", y + 0.01, -1.20, 0.16, 1.20, 0.38)
    for _, sx in ipairs({ -1, 1 }) do
        across(faces, colors, "#fff3c4", y + 0.02, sx * 1.05, 0.48, sx * 0.72, 0.70)
    end
    -- The back: a rear window and sign high, the engine's grille, tall tail lights.
    across(faces, colors, BODY, -L, -1.18, 0.16, 1.18, 3.0)
    y = -L - 0.02
    across(faces, colors, GLASS, y, -1.00, 2.00, 1.00, 2.70)
    across(faces, colors, "#141414", y, -0.60, 2.74, 0.60, 2.94)
    across(faces, colors, "#ffb000", y - 0.01, -0.45, 2.78, 0.45, 2.90)
    across(faces, colors, BAND, y, -1.18, 1.02, 1.18, 1.22)
    across(faces, colors, "#55595d", y - 0.01, -0.70, 0.45, 0.70, 0.95)
    for k = 1, 4 do
        seg(segs, { -0.70, y - 0.02, 0.45 + k * 0.1 }, { 0.70, y - 0.02, 0.45 + k * 0.1 })
    end
    across(faces, colors, "#3a3d40", y - 0.01, -1.20, 0.16, 1.20, 0.38)
    for _, sx in ipairs({ -1, 1 }) do
        across(faces, colors, "#ff1a00", y - 0.02, sx * 1.15, 0.45, sx * 0.92, 1.70)
        across(faces, colors, "#f59a00", y - 0.02, sx * 1.15, 1.72, sx * 0.92, 1.92)
        seg(segs, { sx * 1.15, y - 0.03, 0.45 }, { sx * 1.15, y - 0.03, 1.70 })
    end
    for _, x in ipairs({ 1.25, -1.25 }) do
        for _, wy in ipairs({ 2.80, -2.50 }) do
            wheel(faces, colors, segs, x, wy, 0.48)
        end
    end
    return segs, faces, colors
end

-- A purple formula car: a needle nose over a wide front wing, open wheels,
-- a cockpit with the driver's helmet, sidepods, a tall engine cover and a
-- rear wing high over the diffuser.
function M.formula()
    local faces, colors, segs = {}, {}, {}
    local PUR, DARK, WHITE = "#6b2fb3", "#151515", "#f2f2f2"
    local S = {
        { 2.62, 0.10, 0.12, 0.26, 0.08, 0.34 },
        { 1.50, 0.20, 0.24, 0.34, 0.16, 0.52 },
        { 0.55, 0.38, 0.42, 0.36, 0.30, 0.66 },
        { -0.05, 0.42, 0.45, 0.36, 0.30, 0.64 },
        { -0.45, 0.72, 0.74, 0.36, 0.44, 0.62 },
        { -1.55, 0.56, 0.56, 0.34, 0.22, 0.80 },
        { -2.30, 0.26, 0.28, 0.30, 0.14, 0.52 },
    }
    loft(S, false, function(i, k)
        if i == 3 and k == 3 then return DARK end
        if i == 4 and k == 3 then return PUR end
        if k == 1 or k == 5 then return DARK end
        if (i == 2 or i == 5) and k == 3 then return WHITE end
        return PUR
    end, faces, colors, segs)
    -- The driver's helmet in the cockpit.
    local hy, hz, hr = 0.22, 0.74, 0.14
    for _, plane in ipairs({ "x", "y" }) do
        local pts = {}
        for i = 0, 7 do
            local t = i * math.pi / 4
            if plane == "x" then
                pts[#pts + 1] = { 0, hy + hr * math.cos(t), hz + hr * math.sin(t) }
            else
                pts[#pts + 1] = { hr * math.cos(t), hy, hz + hr * math.sin(t) }
            end
        end
        face(faces, colors, "#f2c200", pts)
    end
    across(faces, colors, DARK, hy + 0.13, -0.09, hz - 0.02, 0.09, hz + 0.06)
    -- The intake over the driver's head, the airbox behind it.
    face(faces, colors, PUR, { { 0, -0.15, 0.66 }, { 0, -0.55, 0.96 }, { 0, -1.50, 0.82 }, { 0, -1.20, 0.64 } })
    across(faces, colors, DARK, -0.47, -0.10, 0.80, 0.10, 0.93)
    seg(segs, { 0, -0.55, 0.96 }, { 0, -1.50, 0.82 })
    -- The front wing on the nose, with endplates.
    local fy0, fy1 = 2.85, 2.40
    face(faces, colors, DARK, { { -1.0, fy0, 0.10 }, { 1.0, fy0, 0.10 }, { 1.0, fy1, 0.16 }, { -1.0, fy1, 0.16 } })
    face(
        faces,
        colors,
        WHITE,
        { { -1.0, fy1 + 0.05, 0.20 }, { 1.0, fy1 + 0.05, 0.20 }, { 1.0, fy1 - 0.10, 0.26 }, { -1.0, fy1 - 0.10, 0.26 } }
    )
    for _, sx in ipairs({ -1, 1 }) do
        side(faces, colors, PUR, sx * 1.0, fy0, 0.06, fy1 - 0.12, 0.30)
    end
    seg(segs, { -1.0, fy0, 0.10 }, { 1.0, fy0, 0.10 })
    -- The rear wing: two elements between tall endplates, on a pylon.
    local ry0, ry1 = -2.45, -2.82
    face(faces, colors, DARK, { { -0.52, ry0, 0.86 }, { 0.52, ry0, 0.86 }, { 0.52, ry1, 0.90 }, { -0.52, ry1, 0.90 } })
    face(
        faces,
        colors,
        WHITE,
        { { -0.52, ry1, 0.92 }, { 0.52, ry1, 0.92 }, { 0.52, ry1 + 0.05, 1.00 }, { -0.52, ry1 + 0.05, 1.00 } }
    )
    across(faces, colors, DARK, ry1, -0.52, 0.86, 0.52, 0.92)
    for _, sx in ipairs({ -1, 1 }) do
        side(faces, colors, PUR, sx * 0.53, ry0 + 0.05, 0.30, ry1 - 0.03, 1.02)
        seg(segs, { sx * 0.53, ry0 + 0.05, 1.02 }, { sx * 0.53, ry1 - 0.03, 1.02 })
    end
    face(faces, colors, DARK, { { 0, -2.25, 0.50 }, { 0, -2.70, 0.50 }, { 0, -2.70, 0.86 }, { 0, -2.45, 0.86 } })
    -- The diffuser under the tail and the rain light.
    across(faces, colors, DARK, -2.80, -0.52, 0.05, 0.52, 0.28)
    across(faces, colors, "#ff1a00", -2.82, -0.06, 0.34, 0.06, 0.44)
    -- Open wheels, the rears wider.
    for _, sx in ipairs({ -1, 1 }) do
        tyre(faces, colors, segs, sx * 1.0, -sx * 0.31, 1.75, 0.36)
        tyre(faces, colors, segs, sx * 1.0, -sx * 0.40, -1.85, 0.36)
        -- The suspension's arms from the body to the hubs.
        seg(segs, { sx * 0.22, 1.60, 0.40 }, { sx * 0.70, 1.75, 0.36 })
        seg(segs, { sx * 0.22, 1.90, 0.28 }, { sx * 0.70, 1.75, 0.36 })
        seg(segs, { sx * 0.40, -1.70, 0.40 }, { sx * 0.60, -1.85, 0.36 })
    end
    return segs, faces, colors
end

return M
