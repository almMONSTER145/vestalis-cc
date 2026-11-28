-- Checks the t15 solver against two independent references:
--   1. a full 3D forward simulation using the Verlet step read out of the
--      AbstractCannonProjectile.tick() bytecode
--   2. the closed form the radar mod itself uses, CannonTargeting
--      .calculateProjectileYatX, transcribed from bytecode
-- If all three agree, the aiming math is settled without firing.

local V0, DRAG, GRAV = 7.520, 0.01, 0.025
local MUZZLE_FWD, MUZZLE_UP = 1.5, 0.5
local SCAN_LAG = 3

local atan2 = math.atan2 or math.atan
local function norm180(a) a = a % 360; if a > 180 then a = a - 360 end; return a end

-- === exactly what is in t15_lead.lua now ===
-- Height of the shell after crossing horizontal distance R at this pitch.
-- Returns the height relative to the muzzle and the flight time in ticks.
--
-- The shell covers 5 to 7 blocks in one tick, so the tick that crosses R
-- usually overshoots it by several blocks. Reading the height at the end of
-- that tick is systematically wrong, it reports where the shell was after
-- flying past the target. The crossing is interpolated inside the tick, which
-- also makes the flight time fractional.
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
    while lo > -85 and yLo == nil do
        lo = lo + 5
        yLo = tickPlane(lo, R)
    end
    if yLo == nil then return nil end
    local yHi = tickPlane(hi, R)
    while hi < 85 and yHi == nil do
        hi = hi - 5
        yHi = tickPlane(hi, R)
    end
    if yHi == nil then return nil end
    if dy < yLo then lo, hi = lo, lo end
    if dy > yHi then lo, hi = hi, hi end
    for _ = 1, 40 do
        local mid = (lo + hi) / 2
        local y = tickPlane(mid, R)
        if y == nil then hi = mid
        elseif y < dy then lo = mid
        else hi = mid end
    end
    local pitch = (lo + hi) / 2
    local _, ticks = tickPlane(pitch, R)
    return pitch, ticks
end

-- === reference 2: the radar mod's closed form, in radians
-- Transcribed from CannonTargeting.calculateProjectileYatX bytecode, and the
-- caller passes Math.abs(gravity), so g here is the positive magnitude:
--   y = R*tan(t) + g*R/(d*v0*cos(t)) + (g/d^2)*ln(1 - d*R/(v0*cos(t)))
local function modFormulaY(R, tRad)
    local g = GRAV
    local c = math.cos(tRad)
    local arg = 1 - DRAG * R / (V0 * c)
    if arg <= 0 then return nil end
    return R * math.tan(tRad) + g * R / (DRAG * V0 * c) + (g / DRAG ^ 2) * math.log(arg)
end

-- === full 3D Verlet simulation, the ground truth
local function sim3(sx, sy, sz, yaw, pitch, ticks)
    local rp, ry2 = math.rad(pitch), math.rad(yaw)
    local vx = V0 * (-math.sin(ry2)) * math.cos(rp)
    local vy = V0 * math.sin(rp)
    local vz = V0 * math.cos(ry2) * math.cos(rp)
    local x, y, z = sx, sy, sz
    for _ = 1, ticks do
        x = x + vx * (1 - 0.5 * DRAG)
        y = y + vy - 0.5 * GRAV
        z = z + vz * (1 - 0.5 * DRAG)
        vx = vx * (1 - DRAG)
        vy = vy * (1 - DRAG) - GRAV
        vz = vz * (1 - DRAG)
    end
    return x, y, z
end

print("")
print("=== 1. drop of a flat shot, integrator vs the mod's own formula ===")
print(("%-6s %14s %14s %10s"):format("R", "tickPlane(0)", "modFormula", "diff"))
for _, R in ipairs({ 30, 60, 100, 150, 200, 260 }) do
    local y = tickPlane(0, R)
    local m = modFormulaY(R, 0)
    print(("%-6s %14.2f %14.2f %10.3f"):format(R, y, m, y - m))
end

print("")
print("=== 2. does the solved pitch actually land the shell? ===")
print("static target straight north of the muzzle, dy = the real height delta")
print(("%-6s %9s %9s %12s %12s"):format("R", "pitch", "ticks", "plane err", "3D err"))
for _, R in ipairs({ 25, 40, 60, 100, 150, 200, 260 }) do
    local sx, sy, sz = 0, 71.5, 38
    local ty = 71.5                      -- same height as the muzzle
    local p, t = solvePitch(R, ty - sy)
    if not p then
        print(("%-6s  unreachable"):format(R))
    else
        -- what tickPlane thinks the height is at R
        local yPlane = tickPlane(p, R)
        -- and what the full 3D integrator gives after t ticks
        local _, y3 = sim3(sx, sy, sz, 180, p, t)
        print(("%-6s %9.3f %9.1f %12.4f %12.4f")
            :format(R, p, t, yPlane - (ty - sy), y3 - sy - (ty - sy)))
    end
end

print("")
print("=== 2b. same, target 30 blocks above the muzzle ===")
print(("%-6s %9s %9s %12s"):format("R", "pitch", "ticks", "plane err"))
for _, R in ipairs({ 40, 100, 200 }) do
    local sy, ty = 71.5, 101.5
    local p, t = solvePitch(R, ty - sy)
    if not p then
        print(("%-6s  unreachable"):format(R))
    else
        print(("%-6s %9.3f %9.1f %12.4f"):format(R, p, t, tickPlane(p, R) - (ty - sy)))
    end
end

-- Closest approach between two points moving along straight segments. The
-- game does the same thing: the collision loop in AbstractCannonProjectile
-- subdivides the tick, so a shell moving 7 blocks per tick still sweeps a
-- continuous line. Sampling only at whole ticks would report phantom misses.
--
-- w = p1 - q1, then dist = |w + s*d1 - t*d2|. Getting the sign of w wrong
-- flips s and silently inflates every measured miss by a couple of blocks.
local function segSeg(p1, p2, q1, q2)
    local d1 = { p2[1] - p1[1], p2[2] - p1[2], p2[3] - p1[3] }
    local d2 = { q2[1] - q1[1], q2[2] - q1[2], q2[3] - q1[3] }
    local w = { p1[1] - q1[1], p1[2] - q1[2], p1[3] - q1[3] }
    local dot = function(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
    local a, e = dot(d1, d1), dot(d2, d2)
    local f, c = dot(d2, w), dot(d1, w)
    local s, t
    if a <= 1e-12 and e <= 1e-12 then
        s, t = 0, 0
    elseif a <= 1e-12 then
        s, t = 0, f / e
    else
        local b = dot(d1, d2)
        if e <= 1e-12 then
            s, t = -c / a, 0
        else
            local D = a * e - b * b
            s = D ~= 0 and math.max(0, math.min(1, (b * f - c * e) / D)) or 0
            t = (b * s + f) / e
            if t < 0 then t, s = 0, math.max(0, math.min(1, -c / a))
            elseif t > 1 then t, s = 1, math.max(0, math.min(1, (b - c) / a)) end
        end
    end
    local dx = w[1] + s * d1[1] - t * d2[1]
    local dy = w[2] + s * d1[2] - t * d2[2]
    local dz = w[3] + s * d1[3] - t * d2[3]
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- one tick of the shell, from the state at the start of the tick
local function stepShell(x, y, z, vx, vy, vz)
    local nx = x + vx * (1 - 0.5 * DRAG)
    local ny = y + vy - 0.5 * GRAV
    local nz = z + vz * (1 - 0.5 * DRAG)
    return nx, ny, nz, vx * (1 - DRAG), vy * (1 - DRAG) - GRAV, vz * (1 - DRAG)
end

-- swept closest approach of the shell to a target moving at constant velocity
-- the whole time. The target's position at shell time tt is pos + vel*(tt+lag).
local function sweptMiss(sx, sy, sz, yaw, pitch, tvx, tvy, tvz, tx, ty, tz, lag, ticks)
    local rp, ry2 = math.rad(pitch), math.rad(yaw)
    local vx = V0 * (-math.sin(ry2)) * math.cos(rp)
    local vy = V0 * math.sin(rp)
    local vz = V0 * math.cos(ry2) * math.cos(rp)
    local x, y, z = sx, sy, sz
    local best, bestT = 1e9, 0
    for i = 1, ticks do
        local nx, ny, nz, nvx, nvy, nvz = stepShell(x, y, z, vx, vy, vz)
        local t0x, t0y, t0z = tx + tvx * (i - 1 + lag), ty + tvy * (i - 1 + lag), tz + tvz * (i - 1 + lag)
        local t1x, t1y, t1z = tx + tvx * (i + lag), ty + tvy * (i + lag), tz + tvz * (i + lag)
        local d = segSeg({ x, y, z }, { nx, ny, nz }, { t0x, t0y, t0z }, { t1x, t1y, t1z })
        if d < best then best, bestT = d, i end
        x, y, z, vx, vy, vz = nx, ny, nz, nvx, nvy, nvz
    end
    return best, bestT
end

print("")
print("=== 2c. is the measuring instrument itself sane? ===")
-- A static target placed exactly where tickPlane says the shell passes.
-- sweptMiss must report essentially zero here. If it does not, the misses in
-- section 3 are measurement artifacts, not aiming errors.
do
    local sx, sy, sz = 0, 71.5, 38
    local p, R = 5.23, 118.5
    local tx, ty, tz = sx, sy + tickPlane(p, R), sz - R
    local miss, at = sweptMiss(sx, sy, sz, 180, p, 0, 0, 0, tx, ty, tz, 0, 40)
    print(("static target on the solved trajectory: miss = %.4f b at tick %d")
        :format(miss, at))
    print(miss > 0.05 and "  INSTRUMENT BROKEN, section 3 is not trustworthy"
        or "  instrument OK")
    local miss2 = sweptMiss(sx, sy, sz, 180, p, 0, 0, 0, tx, ty, tz, 3, 40)
    print(("same with lag=3: miss = %.4f b (lag must not move a still target)")
        :format(miss2))
end

print("")
print("=== 3. lead solver end to end, swept closest approach ===")
local function solve(mx, my, mz, tx, ty, tz, tvx, tvy, tvz)
    local sx, sy, sz = mx, my, mz
    local yaw, pitch, t1
    for _ = 1, 3 do
        local lead = (t1 or 0) + SCAN_LAG
        local ax = tx + tvx * lead
        local ay = ty + tvy * lead
        local az = tz + tvz * lead
        local vx, vz = ax - sx, az - sz
        local R = math.sqrt(vx * vx + vz * vz)
        yaw = norm180(math.deg(atan2(-vx, vz)))
        local solved, t = solvePitch(R, ay - sy)
        if not solved then return nil end
        pitch = solved
        t1 = t
        local ry2, rp = math.rad(yaw), math.rad(pitch)
        local c = math.cos(rp)
        sx = mx + MUZZLE_FWD * (-math.sin(ry2)) * c
        sy = my + MUZZLE_FWD * math.sin(rp) + MUZZLE_UP
        sz = mz + MUZZLE_FWD * math.cos(ry2) * c
    end
    return yaw, pitch, t1, sx, sy, sz
end

local cases = {
    { "flying away 60 b",  { 0, 70, 38 }, { 0, 72, -22 },    { 0.3, 0.05, 0.2 } },
    { "crossing 100 b",    { 0, 70, 38 }, { 100, 74, -60 },  { -0.4, 0, 0.1 } },
    { "lateral 40 b",      { 0, 70, 38 }, { 40, 71, 38 },    { 0, 0, -0.5 } },
    { "head-on 200 b",     { 0, 70, 38 }, { 0, 70, -162 },   { 0, 0, 0.4 } },
    { "climbing +25, 90 b",{ 0, 70, 38 }, { 0, 95, -52 },    { 0.2, 0.1, 0 } },
    { "fast cross 150 b",  { 0, 70, 38 }, { -150, 80, -40 }, { 0.9, -0.1, 0.3 } },
    { "hover 120 b",       { 0, 70, 38 }, { 0, 78, -82 },    { 0, 0, 0 } },
}

print(("%-20s %8s %8s %6s %9s %8s"):format("case", "yaw", "pitch", "t", "miss b", "verdict"))
for _, c in ipairs(cases) do
    local m, t, v = c[2], c[3], c[4]
    local yaw, pitch, t1, sx, sy, sz = solve(m[1], m[2], m[3], t[1], t[2], t[3], v[1], v[2], v[3])
    if not yaw then
        print(("%-20s  unreachable"):format(c[1]))
    else
        local best, bt = sweptMiss(sx, sy, sz, yaw, pitch,
            v[1], v[2], v[3], t[1], t[2], t[3], SCAN_LAG, math.ceil(t1) + 6)
        print(("%-20s %8.2f %8.2f %6.1f %9.3f %8s")
            :format(c[1], yaw, pitch, t1, best, best < 0.6 and "HIT" or "MISS"))
    end
end

print("")
print("--- sensitivity: solver assumes lag 3, the real scan age is 5 ---")
for _, c in ipairs(cases) do
    local m, t, v = c[2], c[3], c[4]
    local yaw, pitch, t1, sx, sy, sz = solve(m[1], m[2], m[3], t[1], t[2], t[3], v[1], v[2], v[3])
    if yaw then
        local best = sweptMiss(sx, sy, sz, yaw, pitch,
            v[1], v[2], v[3], t[1], t[2], t[3], 5, math.ceil(t1) + 6)
        print(("%-20s miss %6.3f b  (%s)")
            :format(c[1], best, best < 0.6 and "hit" or "miss"))
    end
end

print("")
print("--- sensitivity: V0 off by 1 percent ---")
local savedV = V0
V0 = savedV * 0.99
for _, c in ipairs({ cases[2], cases[4], cases[6] }) do
    local m, t, v = c[2], c[3], c[4]
    local yaw, pitch, t1, sx, sy, sz = solve(m[1], m[2], m[3], t[1], t[2], t[3], v[1], v[2], v[3])
    if yaw then
        V0 = savedV
        local best = sweptMiss(sx, sy, sz, yaw, pitch,
            v[1], v[2], v[3], t[1], t[2], t[3], SCAN_LAG, math.ceil(t1) + 6)
        V0 = savedV
        print(("%-20s miss %6.3f b"):format(c[1], best))
    end
    V0 = savedV
end

print("")
print("=== 4. what a flat shot does, for comparison with the t15 log ===")
for _, R in ipairs({ 5, 60, 120 }) do
    print(("R=%-4s  flat shot height at target: %6.2f blocks")
        :format(R, tickPlane(0, R)))
end
