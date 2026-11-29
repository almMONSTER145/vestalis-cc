-- v2.5 guidance: higher, faster boost + retro-flip + ZEM dive.
-- Evaluates both vacuum (DRAG = 0) and Minecraft-fitted quadratic air drag
-- (DRAG = 0.004 m^-1) across all gimbal gains K and target ranges.

local g = 11.0
local MASS = 103.5
local A_MAX = 4 * 459 / MASS
local K = 0.027
local DRAG = 0.0

-- ==== RIGID BODY ====
local st = {}
local function reset()
    st.x, st.y, st.z = 0, -44, 0
    st.vx, st.vy, st.vz = 0, 0, 0
    st.qx, st.qy, st.qz, st.qw = 0, 0, 0, 1
    st.wx, st.wy, st.wz = 0, 0, 0
    st.P = { front = 0, back = 0, left = 0, right = 0 }
    st.t = 0
    st.fuel = 72000
end

local function setPower(side, p) st.P[side] = math.max(0.0, math.min(1.0, p)) end
local function setAll(p)
    st.P.front, st.P.back, st.P.left, st.P.right = p, p, p, p
end

local function rotate(qx, qy, qz, qw, vx, vy, vz)
    local tx = 2 * (qy * vz - qz * vy)
    local ty = 2 * (qz * vx - qx * vz)
    local tz = 2 * (qx * vy - qy * vx)
    return vx + qw * tx + (qy * tz - qz * ty),
           vy + qw * ty + (qz * tx - qx * tz),
           vz + qw * tz + (qx * ty - qy * tx)
end

local function worldUp() return rotate(st.qx, st.qy, st.qz, st.qw, 0, 1, 0) end
local function bodyAxis(n)
    if n == "X" then return rotate(st.qx, st.qy, st.qz, st.qw, 1, 0, 0) end
    if n == "Z" then return rotate(st.qx, st.qy, st.qz, st.qw, 0, 0, 1) end
    return rotate(st.qx, st.qy, st.qz, st.qw, 0, 1, 0)
end

local function subAngVel() return st.wx, st.wy, st.wz end
local function subSpin() return math.sqrt(st.wx ^ 2 + st.wy ^ 2 + st.wz ^ 2) end

local function angVelWorld()
    local bx, by, bz = bodyAxis("X")
    local cx, cy, cz = bodyAxis("Y")
    local dx, dy, dz = bodyAxis("Z")
    return st.wx * bx + st.wy * cx + st.wz * dx,
           st.wx * by + st.wy * cy + st.wz * dy,
           st.wx * bz + st.wy * cz + st.wz * dz
end

local function physics(dt)
    local tx = A_MAX * K * (st.P.back - st.P.front)
    local tz = A_MAX * K * (st.P.left - st.P.right)
    st.wx = st.wx + tx * dt
    st.wz = st.wz + tz * dt
    local dqx = 0.5 * (st.qw * st.wx + st.qy * st.wz - st.qz * st.wy)
    local dqy = 0.5 * (st.qw * st.wy + st.qz * st.wx - st.qx * st.wz)
    local dqz = 0.5 * (st.qw * st.wz + st.qx * st.wy - st.qy * st.wx)
    local dqw = -0.5 * (st.qx * st.wx + st.qy * st.wy + st.qz * st.wz)
    st.qx, st.qy, st.qz, st.qw = st.qx + dqx * dt, st.qy + dqy * dt, st.qz + dqz * dt, st.qw + dqw * dt
    local ql = math.sqrt(st.qx ^ 2 + st.qy ^ 2 + st.qz ^ 2 + st.qw ^ 2)
    if ql < 1e-9 then st.qx, st.qy, st.qz, st.qw = 0, 0, 0, 1; ql = 1 end
    st.qx, st.qy, st.qz, st.qw = st.qx / ql, st.qy / ql, st.qz / ql, st.qw / ql
    local pmean = (st.P.front + st.P.back + st.P.left + st.P.right) * 0.25
    local a = A_MAX * pmean
    local ux, uy, uz = worldUp()
    local sp = math.sqrt(st.vx ^ 2 + st.vy ^ 2 + st.vz ^ 2)
    local dr = DRAG * sp
    st.vx = st.vx + (a * ux - dr * st.vx) * dt
    st.vy = st.vy + (a * uy - g - dr * st.vy) * dt
    st.vz = st.vz + (a * uz - dr * st.vz) * dt
    st.x = st.x + st.vx * dt
    st.y = st.y + st.vy * dt
    st.z = st.z + st.vz * dt
    st.fuel = math.max(0, st.fuel - 80 * pmean * dt)
    st.t = st.t + dt
end

-- ==== ATTITUDE LOOP ====
local TILT_MAX = 0.58
local TILT_KP = 1.8
local TILT_KD = 3.6
local TILT_SCALE = 2.2
local TILT_AUTHORITY = 0.85
local SIN_MAX = math.sin(TILT_MAX)
local SPIN_LIMIT = 1.20
local MIN_THROTTLE = 0.30

local function tiltToPowers(tx, tz)
    local ux0, uy0, uz0 = worldUp()
    local wx, wy, wz = angVelWorld()
    local rx = wy * (uz0 or 0) - wz * (uy0 or 1)
    local rz = wx * (uy0 or 1) - wy * (ux0 or 0)
    local ex, ez = tx - (ux0 or 0), tz - (uz0 or 0)
    local elen = math.sqrt(ex * ex + ez * ez)
    if elen > SIN_MAX then ex, ez = ex / elen * SIN_MAX, ez / elen * SIN_MAX end
    local ux = (ex * TILT_KP - rx * TILT_KD) / TILT_SCALE
    local uz = (ez * TILT_KP - rz * TILT_KD) / TILT_SCALE
    ux = math.max(-1.0, math.min(1.0, ux))
    uz = math.max(-1.0, math.min(1.0, uz))
    local fx, fy, fz = bodyAxis("Z")
    local lx, ly, lz = bodyAxis("X")
    local function axisLean(dx, dy, dz)
        local dot = dx * (ux0 or 0) + dy * (uy0 or 1) + dz * (uz0 or 0)
        local px, pz = dx - (ux0 or 0) * dot, dz - (uz0 or 0) * dot
        local l = math.sqrt(px * px + pz * pz)
        if l < 1e-3 then return 0, 0 end
        return px / l, pz / l
    end
    local ax, az = axisLean(fx, fy, fz)
    local bx, bz = axisLean(lx, ly, lz)
    local wantFB = (ux * ax + uz * az) * TILT_AUTHORITY
    local wantLR = (ux * bx + uz * bz) * TILT_AUTHORITY
    local function clamp(v) return math.max(0.0, math.min(1.0, v)) end
    return {
        front = clamp(1.0 - math.max(0, wantFB)),
        back  = clamp(1.0 - math.max(0, -wantFB)),
        left  = clamp(1.0 - math.max(0, wantLR)),
        right = clamp(1.0 - math.max(0, -wantLR)),
    }
end

local function steerToTilt(tx, tz, basePower)
    if subSpin() > SPIN_LIMIT then tx, tz = 0, 0 end
    local powers = tiltToPowers(tx, tz)
    local base = basePower or 1.0
    local sum, n = 0, 0
    for _, p in pairs(powers) do sum, n = sum + p, n + 1 end
    local mean = sum / math.max(1, n)
    local maxOver = 0
    for _, p in pairs(powers) do
        if p - mean > maxOver then maxOver = p - mean end
    end
    if base + maxOver > 1.0 then
        base = math.max(MIN_THROTTLE, 1.0 - maxOver)
    end
    for side, p in pairs(powers) do
        setPower(side, math.max(0.0, math.min(1.0, base + (p - mean))))
    end
end

-- ==== GUIDANCE ====
local H_MIN = 3500
local H_MAX = 7200
local GLIDE_SLOPE = 0.20
local ALT_GAIN = 0.35
local VY_TARGET = 75
local VY_MIN = -55
local K_VY = 0.9
local K_VH = 0.25
local A_H_MAX = 8.5
local A_BRAKE = 1.55
local V_H_MAX = 85
local V_H_DIVE = 45
local COMMIT_DIST = 40
local COMMIT_VH = 14
local COMMIT_H = 250
local DIVE_THROTTLE = 0.55
local DIVE_VY = -150
local DAMP_THROTTLE = 0.18
local DIVE_ZEM_N = 3.0
local DIVE_TEFF_SCALE = 0.90
local COAST_MAX = 2.0

local guide = { dist = 0, vhCmd = 0, aH = 0, tx = 0, tz = 0, vyCmd = 0, th = 0,
                yCmd = 0, err = 0 }

local function diveThrottle(vy)
    if vy and vy < DIVE_VY then return 1.0 end
    return DIVE_THROTTLE
end

local function workAlt(dist)
    local h = H_MIN + GLIDE_SLOPE * dist
    if h > H_MAX then h = H_MAX end
    if h < H_MIN then h = H_MIN end
    return h
end

local function guidanceStep(target, x, y, z, vx, vy, vz, phase)
    local yt = target.y or 70
    local dx, dz = target.x - x, target.z - z
    local dist = math.sqrt(dx * dx + dz * dz)

    if phase == "dive" then
        local hAbove = math.max(1, y - (yt + 12))
        local aDive = math.max(g, A_MAX * DIVE_THROTTLE)
        local aDown = g + A_MAX * DIVE_THROTTLE * 0.85
        local vd = -(vy or 0)
        local tRem = math.max(0.7, (-vd + math.sqrt(math.max(0, vd * vd + 2 * aDown * hAbove))) / aDown)
        local tEff = tRem * DIVE_TEFF_SCALE
        local zemX = dx - (vx or 0) * tEff
        local zemZ = dz - (vz or 0) * tEff
        local ax = DIVE_ZEM_N * zemX / (tRem * tRem)
        local az = DIVE_ZEM_N * zemZ / (tRem * tRem)
        local aH = math.sqrt(ax * ax + az * az)
        if aH > A_H_MAX then
            ax, az, aH = ax / aH * A_H_MAX, az / aH * A_H_MAX, A_H_MAX
        end
        local tx, tz = 0, 0
        if aH > 1e-3 then
            local s = math.min(SIN_MAX, aH / aDive)
            tx, tz = ax / aH * s, az / aH * s
        end
        local thDive = diveThrottle(vy)
        guide.dist = dist
        guide.vhCmd = math.min(V_H_DIVE, math.sqrt(2 * A_BRAKE * math.max(0, dist)))
        guide.aH, guide.tx, guide.tz, guide.th, guide.err = aH, tx, tz, thDive, dist
        return tx, tz, dist, thDive
    end

    local ux, uz = 0, 0
    if dist > 0.5 then ux, uz = dx / dist, dz / dist end

    -- Braking curve from the target itself.
    local cap = V_H_MAX
    local vhCmd = math.sqrt(2 * A_BRAKE * math.max(0, dist))
    if vhCmd > cap then vhCmd = cap end

    local wx, wz = ux * vhCmd, uz * vhCmd
    local dvx, dvz = wx - (vx or 0), wz - (vz or 0)
    local dlen = math.sqrt(dvx * dvx + dvz * dvz)
    local aH = K_VH * dlen
    if aH > A_H_MAX then aH = A_H_MAX end

    local tx, tz = 0, 0
    if dlen > 1e-3 and aH > 1e-3 then
        local s = aH / math.sqrt(aH * aH + g * g)
        tx, tz = dvx / dlen * s, dvz / dlen * s
    end

    local yCmd = yt + workAlt(dist)
    local vyCmd = ALT_GAIN * (yCmd - y)
    if vyCmd > VY_TARGET then vyCmd = VY_TARGET end
    if vyCmd < VY_MIN then vyCmd = VY_MIN end

    local cosT = math.sqrt(1 - math.min(0.99, tx * tx + tz * tz))
    local aWant = (g + K_VY * (vyCmd - (vy or 0))) / math.max(0.5, cosT)
    local th = aWant / A_MAX
    if th < MIN_THROTTLE then th = MIN_THROTTLE end
    if th > 1.0 then th = 1.0 end

    guide.dist, guide.vhCmd, guide.aH = dist, vhCmd, aH
    guide.tx, guide.tz, guide.vyCmd, guide.th, guide.yCmd = tx, tz, vyCmd, th, yCmd
    guide.err = dist
    return tx, tz, dist, th
end

local function noseDownAmount()
    local _, y, _ = worldUp()
    return (-(y or 1) + 1) * 0.5
end

-- ==== FLIP ====
local FLIP_RATE_MAX = 0.9
local FLIP_ALPHA = 0.5
local FLIP_BASE_POWER = 0.16
local FLIP_TIMEOUT = 8.0
local FLIP_KP_RATE = 4.0
local FLIP_DECEL_MARGIN = 0.3
local NOSE_DOWN_OK = 0.95
local NOSE_DOWN_MIN = 0.55

local function flipNoseDown()
    local t0 = st.t
    local ux, uy, uz = worldUp()
    ux, uy, uz = ux or 0, uy or 1, uz or 0
    local vh = math.sqrt(st.vx * st.vx + st.vz * st.vz)
    local sx, sy, sz
    if vh > 1.5 then
        local dirX, dirZ = -st.vx / vh, -st.vz / vh
        sx, sy, sz = uy * dirZ, uz * dirX - ux * dirZ, -uy * dirX
    else
        local sx0, sy0, sz0 = uz, 0, -ux
        sx, sy, sz = sx0, sy0, sz0
    end
    local alen = math.sqrt(sx * sx + sy * sy + sz * sz)
    if alen < 1e-3 then
        local sx2, sy2, sz2 = uz, 0, -ux
        sx, sy, sz = sx2, sy2, sz2
        alen = math.sqrt(sx * sx + sy * sy + sz * sz)
    end
    if alen < 1e-3 then
        local bx, by, bz = bodyAxis("X")
        sx, sy, sz = bx or 1, by or 0, bz or 0
        alen = math.sqrt(sx * sx + sy * sy + sz * sz)
        if alen < 1e-6 then sx, sy, sz, alen = 1, 0, 0, 1 end
    end
    sx, sy, sz = sx / alen, sy / alen, sz / alen

    while st.t - t0 < FLIP_TIMEOUT do
        if noseDownAmount() > NOSE_DOWN_OK then return true end
        local _, uyNow, _ = bodyAxis("Y")
        local remaining = math.acos(math.max(-1, math.min(1, -(uyNow or 1))))
        local rateWant = math.min(FLIP_RATE_MAX,
            math.sqrt(FLIP_DECEL_MARGIN * FLIP_ALPHA * remaining))

        local wx, wy, wz = angVelWorld()
        local ex = rateWant * sx - (wx or 0)
        local ey = rateWant * sy - (wy or 0)
        local ez = rateWant * sz - (wz or 0)

        local bx, by, bz = bodyAxis("X")
        local gx, gy, gz = bodyAxis("Z")
        local aX = FLIP_KP_RATE * (ex * (bx or 1) + ey * (by or 0) + ez * (bz or 0))
        local aZ = FLIP_KP_RATE * (ex * (gx or 0) + ey * (gy or 0) + ez * (gz or 1))

        local amag = math.sqrt(aX * aX + aZ * aZ)
        local dFB, dLR = 0, 0
        if amag > 1e-6 then
            local scale = math.min(1.0, amag / FLIP_ALPHA) / amag
            dFB = aX * scale
            dLR = aZ * scale
        end
        local function cl(v) return math.max(0.0, math.min(1.0, v)) end
        setPower("back", cl(FLIP_BASE_POWER + dFB * 0.5))
        setPower("front", cl(FLIP_BASE_POWER - dFB * 0.5))
        setPower("left", cl(FLIP_BASE_POWER + dLR * 0.5))
        setPower("right", cl(FLIP_BASE_POWER - dLR * 0.5))
        physics(0.1)
    end
    return noseDownAmount() > NOSE_DOWN_MIN
end

local SPIN_DAMP_K = 1.6
local SPIN_ACCEPT = 0.18
local function spinDampStep(base)
    local wx, wy, wz = subAngVel()
    local bx, by, bz = bodyAxis("X")
    local gx, gy, gz = bodyAxis("Z")
    local wX = wx * (bx or 1) + wy * (by or 0) + wz * (bz or 0)
    local wZ = wx * (gx or 0) + wy * (gy or 0) + wz * (gz or 1)
    local dFB = math.max(-0.9, math.min(0.9, SPIN_DAMP_K * wX))
    local dLR = math.max(-0.9, math.min(0.9, -SPIN_DAMP_K * wZ))
    local function cl(v) return math.max(0.0, math.min(1.0, v)) end
    setPower("front", cl(base + dFB * 0.5))
    setPower("back", cl(base - dFB * 0.5))
    setPower("left", cl(base + dLR * 0.5))
    setPower("right", cl(base - dLR * 0.5))
end
local function dampSpin(maxSeconds, base)
    local t0 = st.t
    while st.t - t0 < maxSeconds do
        if subSpin() < SPIN_ACCEPT then return true end
        spinDampStep(base)
        physics(0.1)
    end
    return subSpin() < SPIN_ACCEPT
end

-- ==== FLIGHT ====
local function runFlight(target, Kv, verbose, dragCoef)
    reset(); K = Kv; DRAG = dragCoef or 0.0
    local climbTarget = math.max(900, math.floor(st.y + 900))
    local log, peak, maxVh = {}, st.y, 0
    local phase = "boost"
    local commitT
    local dt = 0.02
    local lastLog = -10

    while st.t < 900 do
        local vx, vy, vz = st.vx, st.vy, st.vz
        local yt = target.y or 70
        local dx, dz = target.x - st.x, target.z - st.z
        local dist = math.sqrt(dx * dx + dz * dz)
        local vh = math.sqrt(vx * vx + vz * vz)
        if vh > maxVh then maxVh = vh end
        local h = st.y - yt

        if phase == "boost" then
            if st.y < climbTarget then
                setAll(1.0)
            else
                local tx, tz, _, th = guidanceStep(target, st.x, st.y, st.z, vx, vy, vz, "boost")
                steerToTilt(tx, tz, th)
                if dist <= COMMIT_DIST and vh <= COMMIT_VH and h > COMMIT_H then
                    phase = "coast"; commitT = st.t
                end
            end
        elseif phase == "coast" then
            setAll(0.0)
            if vy < 0.5 or st.t - commitT > COAST_MAX then phase = "flip" end
        elseif phase == "flip" then
            flipNoseDown()
            phase = "damp"
        elseif phase == "damp" then
            dampSpin(2.5, DAMP_THROTTLE)
            phase = "dive"
        elseif phase == "dive" then
            local tx, tz, d, thDive = guidanceStep(target, st.x, st.y, st.z, vx, vy, vz, "dive")
            steerToTilt(tx, tz, thDive)
            if st.y <= yt + 12 then
                table.insert(log, string.format(
                    "IMPACT t=%.1f x=%.0f z=%.0f dist=%.1f nd=%.2f spin=%.2f vy=%.0f maxVh=%.1f fuel=%.0f",
                    st.t, st.x, st.z, d, noseDownAmount(), subSpin(), vy, maxVh, st.fuel))
                return true, log, peak, d, st.t, maxVh
            end
            if st.y < yt - 40 then break end
        end

        physics(dt)
        if st.y > peak then peak = st.y end
        if verbose and st.t - lastLog > 10 then
            lastLog = st.t
            table.insert(log, string.format(
                "t=%5.1f y=%5.0f dist=%5.0f vy=%6.1f vh=%5.1f nd=%.2f spin=%.2f fuel=%5.0f ph=%s",
                st.t, st.y, dist, vy, vh, noseDownAmount(), subSpin(), st.fuel, phase))
        end
        if st.fuel <= 0 then
            table.insert(log, "FUEL OUT t=" .. string.format("%.1f", st.t))
            break
        end
    end
    local rem = math.sqrt((target.x - st.x) ^ 2 + (target.z - st.z) ^ 2)
    table.insert(log, string.format("TIMEOUT t=%.1f y=%.0f dist=%.0f fuel=%.0f", st.t, st.y, rem, st.fuel))
    return false, log, peak, rem, st.t, maxVh
end

-- ==== TEST ====
local PASS, FAIL = 0, 0
local function ok(name, cond, extra)
    if cond then PASS = PASS + 1; print("PASS  " .. name)
    else FAIL = FAIL + 1; print("FAIL  " .. name .. (extra and ("  [" .. tostring(extra) .. "]") or "")) end
end

print(string.format("A_MAX=%.2f g=%.0f brake=%.2f slope=%.2f hmin=%.0f hmax=%.0f",
    A_MAX, g, A_BRAKE, GLIDE_SLOPE, H_MIN, H_MAX))

local verbose = arg and arg[1] == "-v"
local cases = {
    { n = "K=0.015", K = 0.015 }, { n = "K=0.027", K = 0.027 }, { n = "K=0.06", K = 0.06 },
}
local ranges = { 600, 1500, 3000, 18000 }

for _, drag in ipairs({ 0.0, 0.004 }) do
    for _, c in ipairs(cases) do
        for _, r in ipairs(ranges) do
            local target = { x = r, y = -50, z = math.floor(r * 0.6) }
            local _, log, peak, dist, tf, mvh = runFlight(target, c.K, verbose and c.K == 0.027, drag)
            if verbose and c.K == 0.027 then
                print(string.format("--- D=%.3f %s @%d ---", drag, c.n, r))
                for _, l in ipairs(log) do print("    " .. l) end
            end
            ok(string.format("D=%.3f %s @%-5d hit <40 m", drag, c.n, r), dist < 40,
                string.format("dist=%.1f peak=%.0f t=%.1f vh=%.1f", dist, peak, tf, mvh))
            ok(string.format("D=%.3f %s @%-5d under 8000", drag, c.n, r), peak < 8000,
                string.format("peak=%.0f", peak))
        end
    end
end

local _, mcLog, mcPeak, mcDist, mcT, mcVh = runFlight({ x = 1500, y = -50, z = 2000 }, 0.027, verbose, 0.004)
ok("MC2500 (1500,-50,2000) hit <20 m & vh>35", mcDist < 20 and mcVh > 35 and mcPeak < 8000,
    string.format("dist=%.1f t=%.1f maxVh=%.1f peak=%.0f", mcDist, mcT, mcVh, mcPeak))

print("")
if FAIL == 0 then print(string.format("ALL %d PASSED", PASS))
else print(string.format("%d passed, %d FAILED", PASS, FAIL)) end
