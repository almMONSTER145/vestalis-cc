-- Does the solver still hit at point blank? MUZZLE_FWD is 1.5 blocks out of a
-- 4 block range, which is a 37 percent correction, so this is where the muzzle
-- iteration earns its keep. Same code as t15_lead.lua.

local V0, DRAG, GRAV = 7.520, 0.01, 0.025
local MUZZLE_FWD, MUZZLE_UP = 1.5, 0.5
local SCAN_LAG = 3

local atan2 = math.atan2 or math.atan
local function norm180(a) a = a % 360; if a > 180 then a = a - 360 end; return a end

local function tickPlane(pitchDeg, R)
    local rp = math.rad(pitchDeg)
    local hPrev, yPrev = 0, 0
    local vh = V0 * math.cos(rp)
    local vy = V0 * math.sin(rp)
    for t = 1, 400 do
        local h = hPrev + vh * (1 - 0.5 * DRAG)
        local y = yPrev + vy - 0.5 * GRAV
        if h >= R and h > hPrev then
            local f = (R - hPrev) / (h - hPrev)
            return yPrev + (y - yPrev) * f, (t - 1) + f
        end
        hPrev, yPrev = h, y
        vh = vh * (1 - DRAG)
        vy = vy * (1 - DRAG) - GRAV
    end
    return nil
end

local function solvePitch(R, dy)
    local lo, hi = -60.0, 75.0
    local yLo = tickPlane(lo, R)
    while lo > -85 and yLo == nil do lo = lo + 5; yLo = tickPlane(lo, R) end
    if yLo == nil then return nil end
    local yHi = tickPlane(hi, R)
    while hi < 85 and yHi == nil do hi = hi - 5; yHi = tickPlane(hi, R) end
    if yHi == nil then return nil end
    if dy < yLo then lo, hi = lo, lo end
    if dy > yHi then lo, hi = hi, hi end
    for _ = 1, 40 do
        local mid = (lo + hi) / 2
        local y = tickPlane(mid, R)
        if y == nil then hi = mid elseif y < dy then lo = mid else hi = mid end
    end
    local p = (lo + hi) / 2
    local _, ticks = tickPlane(p, R)
    return p, ticks
end

local function segSeg(p1, p2, q1, q2)
    local d1 = { p2[1] - p1[1], p2[2] - p1[2], p2[3] - p1[3] }
    local d2 = { q2[1] - q1[1], q2[2] - q1[2], q2[3] - q1[3] }
    local w = { p1[1] - q1[1], p1[2] - q1[2], p1[3] - q1[3] }
    local dot = function(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
    local a, e = dot(d1, d1), dot(d2, d2)
    local f, c = dot(d2, w), dot(d1, w)
    local s, t
    if a <= 1e-12 and e <= 1e-12 then s, t = 0, 0
    elseif a <= 1e-12 then s, t = 0, f / e
    else
        local b = dot(d1, d2)
        if e <= 1e-12 then s, t = -c / a, 0
        else
            local D = a * e - b * b
            s = D ~= 0 and math.max(0, math.min(1, (b * f - c * e) / D)) or 0
            t = (b * s + f) / e
            if t < 0 then t, s = 0, math.max(0, math.min(1, -c / a))
            elseif t > 1 then t, s = 1, math.max(0, math.min(1, (b - c) / a)) end
        end
    end
    return math.sqrt((w[1] + s * d1[1] - t * d2[1]) ^ 2
        + (w[2] + s * d1[2] - t * d2[2]) ^ 2
        + (w[3] + s * d1[3] - t * d2[3]) ^ 2)
end

local function sweptMiss(sx, sy, sz, yaw, pitch, tvx, tvy, tvz, tx, ty, tz, lag, ticks)
    local rp, ry2 = math.rad(pitch), math.rad(yaw)
    local vx = V0 * (-math.sin(ry2)) * math.cos(rp)
    local vy = V0 * math.sin(rp)
    local vz = V0 * math.cos(ry2) * math.cos(rp)
    local x, y, z = sx, sy, sz
    local best = 1e9
    for i = 1, ticks do
        local nx = x + vx * (1 - 0.5 * DRAG)
        local ny = y + vy - 0.5 * GRAV
        local nz = z + vz * (1 - 0.5 * DRAG)
        local nvx, nvy, nvz = vx * (1 - DRAG), vy * (1 - DRAG) - GRAV, vz * (1 - DRAG)
        local d = segSeg({ x, y, z }, { nx, ny, nz },
            { tx + tvx * (i - 1 + lag), ty + tvy * (i - 1 + lag), tz + tvz * (i - 1 + lag) },
            { tx + tvx * (i + lag), ty + tvy * (i + lag), tz + tvz * (i + lag) })
        if d < best then best = d end
        x, y, z, vx, vy, vz = nx, ny, nz, nvx, nvy, nvz
    end
    return best
end

local function solve(mx, my, mz, tx, ty, tz, tvx, tvy, tvz)
    local sx, sy, sz = mx, my, mz
    local yaw, pitch, t1
    for _ = 1, 3 do
        local lead = (t1 or 0) + SCAN_LAG
        local ax, ay, az = tx + tvx * lead, ty + tvy * lead, tz + tvz * lead
        local vx, vz = ax - sx, az - sz
        local R = math.sqrt(vx * vx + vz * vz)
        yaw = norm180(math.deg(atan2(-vx, vz)))
        local solved, t = solvePitch(R, ay - sy)
        if not solved then return nil end
        pitch, t1 = solved, t
        local ry2, rp = math.rad(yaw), math.rad(pitch)
        local c = math.cos(rp)
        sx = mx + MUZZLE_FWD * (-math.sin(ry2)) * c
        sy = my + MUZZLE_FWD * math.sin(rp) + MUZZLE_UP
        sz = mz + MUZZLE_FWD * math.cos(ry2) * c
    end
    return yaw, pitch, t1, sx, sy, sz
end

print("=== point blank, static target, straight north ===")
print(("%-8s %9s %9s %9s %10s"):format("R", "yaw", "pitch", "ticks", "miss b"))
for _, R in ipairs({ 3, 4, 5, 6, 8, 10, 15, 25, 50, 150 }) do
    local mx, my, mz = 33, 173, 41
    local tx, ty, tz = mx, 173, mz - R
    local yaw, pitch, t1, sx, sy, sz = solve(mx, my, mz, tx, ty, tz, 0, 0, 0)
    if not yaw then
        print(("%-8s  no solution"):format(R))
    else
        local m = sweptMiss(sx, sy, sz, yaw, pitch, 0, 0, 0, tx, ty, tz, SCAN_LAG, math.ceil(t1) + 8)
        print(("%-8s %9.2f %9.3f %9.2f %10.4f"):format(R, yaw, pitch, t1, m))
    end
end

print("")
print("=== the case from the log: player at (33.7,173.0,41.2), mount nearby ===")
print("target vel (0.00,-0.08,0.00), the exact track from the screenshot")
for _, R in ipairs({ 4, 5.8 }) do
    local mx, my, mz = 33.7, 173.1, 37.2
    local tx, ty, tz = 33.7, 173.0, 41.2
    local yaw, pitch, t1, sx, sy, sz = solve(mx, my, mz, tx, ty, tz, 0, -0.08, 0)
    if not yaw then
        print(("R=%s  no solution"):format(R))
    else
        local m = sweptMiss(sx, sy, sz, yaw, pitch, 0, -0.08, 0, tx, ty, tz, SCAN_LAG, 12)
        print(("R~%s  yaw=%s pitch=%s t=%s  miss=%s b"):format(
            R, ("%7.2f"):format(yaw), ("%6.3f"):format(pitch),
            ("%5.2f"):format(t1), ("%7.4f"):format(m)))
    end
end

print("")
print("=== what MUZZLE_FWD costs if it is wrong, by range ===")
print("solver assumes 1.5, the real muzzle sits elsewhere")
print(("%-8s %12s %12s %12s"):format("R", "real 1.0", "real 2.0", "real 3.0"))
for _, R in ipairs({ 5, 10, 25, 60, 150 }) do
    local row = {}
    for _, real in ipairs({ 1.0, 2.0, 3.0 }) do
        local mx, my, mz = 0, 70, 38
        local tx, ty, tz = 0, 70, 38 - R
        -- solve with the assumed 1.5
        local yaw, pitch, t1 = solve(mx, my, mz, tx, ty, tz, 0, 0, 0)
        -- but the shell actually starts from the real muzzle distance
        local ry2, rp = math.rad(yaw), math.rad(pitch)
        local c = math.cos(rp)
        local sx = mx + real * (-math.sin(ry2)) * c
        local sy = my + real * math.sin(rp) + 0.5
        local sz = mz + real * math.cos(ry2) * c
        row[#row + 1] = sweptMiss(sx, sy, sz, yaw, pitch, 0, 0, 0, tx, ty, tz, SCAN_LAG, math.ceil(t1) + 8)
    end
    print(("%-8s %12.3f %12.3f %12.3f"):format(R, row[1], row[2], row[3]))
end

print("")
print("=== same, but the target is a 0.6 block hitbox wide player ===")
print("how wrong can MUZZLE_FWD be before a 150 block shot stops connecting")
local mx, my, mz = 0, 70, 38
local tx, ty, tz = 0, 70, 38 - 150
local yaw, pitch, t1 = solve(mx, my, mz, tx, ty, tz, 0, 0, 0)
for _, real in ipairs({ 0.0, 0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 4.0 }) do
    local ry2, rp = math.rad(yaw), math.rad(pitch)
    local c = math.cos(rp)
    local sx = mx + real * (-math.sin(ry2)) * c
    local sy = my + real * math.sin(rp) + 0.5
    local sz = mz + real * math.cos(ry2) * c
    local m = sweptMiss(sx, sy, sz, yaw, pitch, 0, 0, 0, tx, ty, tz, SCAN_LAG, math.ceil(t1) + 8)
    print(("  MUZZLE_FWD real=%.1f  miss=%6.3f b  %s")
        :format(real, m, m < 0.6 and "hit" or "miss"))
end
