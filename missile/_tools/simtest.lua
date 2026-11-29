-- Physical closed-loop simulation of the v2.0 autopilot.
--
-- Runs the SAME guidance math against a rigid body model so the trajectory
-- can be inspected before anything reaches the game.
--
-- Body model:
--   engines at body offsets front=+Z, back=-Z, left=+X, right=-X, all burning
--   along body +Y. Torque about the craft's X and Z axes from differential
--   thrust. Angular acceleration = K * delta_P / I; K is swept here to check
--   the loops survive different rotational responses.
--
-- IMPORTANT: the order of local function declarations here follows the same
-- scope rules as CraftOS Lua 5.1 — a function defined below is invisible
-- inside one defined above. physics() must be before flipNoseDown().

local g = 11.0
local MASS = 103.5
local THRUST_TOTAL = 4 * 459
local A_MAX = THRUST_TOTAL / MASS
local K = 0.5

-- ==== RIGID BODY MODEL ====
local st = {}
local function reset()
    st.x, st.y, st.z = 0, -44, 0
    st.vx, st.vy, st.vz = 0, 0, 0
    st.qx, st.qy, st.qz, st.qw = 0, 0, 0, 1
    st.wx, st.wy, st.wz = 0, 0, 0
    st.P = { front = 0, back = 0, left = 0, right = 0 }
    st.t = 0
end

local function setPower(side, p)
    p = math.max(0.0, math.min(1.0, p))
    st.P[side] = p
end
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
    if n == "Y" then return rotate(st.qx, st.qy, st.qz, st.qw, 0, 1, 0) end
    return rotate(st.qx, st.qy, st.qz, st.qw, 0, 0, 1)
end
local function subOrientation() return st.qx, st.qy, st.qz, st.qw end
local function subAngVel() return st.wx, st.wy, st.wz end
local function subVelY() return st.vy, st.vx, st.vz end
local function subSpin() return math.sqrt(st.wx ^ 2 + st.wy ^ 2 + st.wz ^ 2) end
local function subMass() return MASS end
local function gravity() return g end
local function currentPos() return st.x, st.y, st.z end
local engineList = { 1, 2, 3, 4 }
local config = { measuredThrustPerEngine = 459 }
local isFlightAborted = false
local LOG = { i = function() end, w = function() end, e = function() end }
local engines = { front = 1, back = 2, left = 3, right = 4 }
local applyPowerToEng = setPower
local function fuelNow() return 72000 end
local flightCalls = 0
local function flightSleep() flightCalls = flightCalls + 1 end

local function physics(dt)
    local tx = A_MAX * K * (st.P.back - st.P.front)
    local tz = A_MAX * K * (st.P.left - st.P.right)
    local axx, axy, axz = bodyAxis("X")
    local azx, azy, azz = bodyAxis("Z")
    st.wx = st.wx + (tx * axx + tz * azx) * dt
    st.wy = st.wy + (tx * axy + tz * azy) * dt
    st.wz = st.wz + (tx * axz + tz * azz) * dt
    -- quaternion derivative
    local dqx = 0.5 * (st.qw * st.wx + st.qy * st.wz - st.qz * st.wy)
    local dqy = 0.5 * (st.qw * st.wy + st.qz * st.wx - st.qx * st.wz)
    local dqz = 0.5 * (st.qw * st.wz + st.qx * st.wy - st.qy * st.wx)
    local dqw = -0.5 * (st.qx * st.wx + st.qy * st.wy + st.qz * st.wz)
    st.qx, st.qy, st.qz, st.qw = st.qx + dqx * dt, st.qy + dqy * dt, st.qz + dqz * dt, st.qw + dqw * dt
    local ql = math.sqrt(st.qx ^ 2 + st.qy ^ 2 + st.qz ^ 2 + st.qw ^ 2)
    if ql < 1e-9 then st.qx, st.qy, st.qz, st.qw = 0, 0, 0, 1 end
    st.qx, st.qy, st.qz, st.qw = st.qx / ql, st.qy / ql, st.qz / ql, st.qw / ql
    -- thrust + gravity
    local pmean = (st.P.front + st.P.back + st.P.left + st.P.right) * 0.25
    local a = A_MAX * pmean
    local ux, uy, uz = worldUp()
    st.vx = st.vx + a * ux * dt
    st.vy = st.vy + (a * uy - g) * dt
    st.vz = st.vz + a * uz * dt
    st.x = st.x + st.vx * dt
    st.y = st.y + st.vy * dt
    st.z = st.z + st.vz * dt
    st.t = st.t + dt
end

-- ==== GUIDANCE CODE (from ready/missile/startup.lua) ====
local TILT_KP = 2.5
local TILT_KD = 3.5
local TILT_MAX = 0.45
local TILT_SCALE = 1.1
local TILT_AUTHORITY = 0.55
local SPIN_LIMIT = 1.20
local STALL_GRACE = 20
local GAIN_XZ = 0.14
local GAIN_XZ_DIVE = 0.08
local V_XZ_MAX = 45
local V_XZ_MAX_DIVE = 25
local V_XZ_CRUISE = 38
local DECEL_A = 5.0
local COMMIT_R = 80
local LEAD = 2.5
local VY_TARGET = 30
local VY_GAIN = 0.9
local VY_DIVE_MAX = 220
local DIVE_THROTTLE = 0.75
local SIN_MAX = math.sin(TILT_MAX)
local FLIP_KP = 2.5
local FLIP_RATE_MAX = 0.9
local FLIP_RATE_MIN = 0.25
local FLIP_ALPHA = 0.5
local FLIP_BASE_POWER = 0.35
local FLIP_TIMEOUT = 8.0
local FLIP_AUTHORITY = 0.7
local NOSE_DOWN_OK = 0.90
local NOSE_DOWN_MIN = 0.55
local CLIMB_CAP = 8000
local axisSignFB, axisSignLR = 1, 1

local function accelMax()
    local m = subMass() or 103.5
    local n = #engineList
    if n < 1 then n = 1 end
    local a = ((config.measuredThrustPerEngine or 459) * n) / m
    if not (a > 1.0) then a = 11.0 end
    return a
end
local function accelRef()
    local a = accelMax() - (gravity() or 11.0)
    if not (a > 1.0) then a = 1.0 end
    return a
end
local function bodyAxisWorld(name) return bodyAxis(name) end
local function currentTiltVec()
    local ux, uy, uz = worldUp()
    return ux or 0, uz or 0
end
local function tiltRate()
    local wx, wy, wz = subAngVel()
    if not wx then return 0, 0 end
    local ux, uy, uz = worldUp()
    wx, wy, wz = wx or 0, wy or 0, wz or 0
    ux, uy, uz = ux or 0, uy or 1, uz or 0
    return wy * uz - wz * uy, wx * uy - wy * ux
end
local function engineAxis(sideName)
    local dx, dy, dz
    if sideName == "front" or sideName == "back" then
        local x, y, z = bodyAxisWorld("Z")
        if not (x and y and z) then return nil end
        if sideName == "back" then x, y, z = -x, -y, -z end
        dx, dy, dz = x, y, z
    else
        local x, y, z = bodyAxisWorld("X")
        if not (x and y and z) then return nil end
        if sideName == "right" then x, y, z = -x, -y, -z end
        dx, dy, dz = x, y, z
    end
    local ux, uy, uz = worldUp()
    ux, uy, uz = ux or 0, uy or 1, uz or 0
    local dot = dx * ux + dy * uy + dz * uz
    local lx, lz = dx - ux * dot, dz - uz * dot
    local len = math.sqrt(lx * lx + lz * lz)
    if not (len > 1e-3) then return nil end
    return lx / len, lz / len
end
local function tiltToPowers(tx, tz)
    local cx, cz = currentTiltVec()
    local rx, rz = tiltRate()
    local ex, ez = tx - cx, tz - cz
    local elen = math.sqrt(ex * ex + ez * ez)
    if elen > SIN_MAX then ex, ez = ex / elen * SIN_MAX, ez / elen * SIN_MAX end
    local ux = (ex * TILT_KP - rx * TILT_KD) / TILT_SCALE
    local uz = (ez * TILT_KP - rz * TILT_KD) / TILT_SCALE
    ux = math.max(-1.0, math.min(1.0, ux))
    uz = math.max(-1.0, math.min(1.0, uz))
    local fx, fz = engineAxis("front")
    local lx, lz = engineAxis("left")
    if not fx then fx, fz = 0, 1 end
    if not lx then lx, lz = 1, 0 end
    local wantFB = (ux * fx + uz * fz) * TILT_AUTHORITY * axisSignFB
    local wantLR = (ux * lx + uz * lz) * TILT_AUTHORITY * axisSignLR
    local pFront = 1.0 - math.max(0, wantFB)
    local pBack  = 1.0 - math.max(0, -wantFB)
    local pLeft  = 1.0 - math.max(0, wantLR)
    local pRight = 1.0 - math.max(0, -wantLR)
    local function clamp(v) return math.max(0.0, math.min(1.0, v)) end
    return { front = clamp(pFront), back = clamp(pBack),
             left = clamp(pLeft), right = clamp(pRight) }
end
-- Base power and steering deflection are SEPARATE. tiltToPowers returns powers
-- around 1.0, so (p - 1) is the deflection the attitude loop wants; adding it to
-- an independent base level means cutting the throttle for the fall no longer
-- cuts the authority with it. v2.0 multiplied instead: at diveThrottle 0.75 the
-- differential lost a quarter of its moment exactly when the craft was falling
-- at 200 m/s and needed every bit, nd slid 0.91 -> 0.34 and the sideways thrust
-- then built vhz up from 7 to 40 m/s.
local function steerToTilt(tx, tz, basePower)
    local spin = subSpin()
    if spin and spin > SPIN_LIMIT then tx, tz = 0, 0 end
    local powers = tiltToPowers(tx, tz)
    local base = basePower or 1.0
    for side, p in pairs(powers) do setPower(side, base + (p - 1.0)) end
end
local function climbThrottle(vy, vyTarget)
    local gg = gravity() or 11.0
    local aM = accelMax()
    if not (aM > gg) then return 1.0 end
    local aWant = gg + VY_GAIN * ((vyTarget or VY_TARGET) - (vy or 0))
    local th = aWant / aM
    return math.max(0.05, math.min(1.0, th))
end
local function diveThrottle(vy)
    if vy and -vy > VY_DIVE_MAX then return 1.0 end
    return DIVE_THROTTLE
end
local guide = { wx = 0, wz = 0, tx = 0, tz = 0, spd = 0, dist = 0 }
local function desiredSpeed(distXZ, phase)
    local gain, vmax = GAIN_XZ, V_XZ_MAX
    if phase == "dive" then gain, vmax = GAIN_XZ_DIVE, V_XZ_MAX_DIVE end
    local v = distXZ * gain
    if phase ~= "dive" and v > V_XZ_CRUISE then v = V_XZ_CRUISE end
    if v > vmax then v = vmax end
    local brake = math.sqrt(2 * DECEL_A * math.max(0, distXZ))
    if v > brake then v = brake end
    if v < 0 then v = 0 end
    return v
end
local function guidanceStep(target, curX, curY, curZ, vx, vz, phase)
    local toX = target.x - curX
    local toZ = target.z - curZ
    local distXZ = math.sqrt(toX * toX + toZ * toZ)
    vx, vz = vx or 0, vz or 0
    local spd = desiredSpeed(distXZ, phase)
    local aimX, aimZ = toX - vx * LEAD, toZ - vz * LEAD
    local aimLen = math.sqrt(aimX * aimX + aimZ * aimZ)
    local wx, wz = 0, 0
    if aimLen > 1 then wx, wz = aimX / aimLen * spd, aimZ / aimLen * spd end
    local dvx, dvz = wx - vx, wz - vz
    local dlen = math.sqrt(dvx * dvx + dvz * dvz)
    local mag = dlen / accelRef()
    if mag > SIN_MAX then mag = SIN_MAX end
    local tx, tz = 0, 0
    if dlen > 0.05 and mag > 0 then tx, tz = dvx / dlen * mag, dvz / dlen * mag end
    guide.wx, guide.wz, guide.tx, guide.tz = wx, wz, tx, tz
    guide.spd, guide.dist = spd, distXZ
    return tx, tz, distXZ
end
local function noseDownAmount()
    local _, y, _ = worldUp()
    return (-(y or 1) + 1) * 0.5
end
local function flipAxis()
    local ux, uy, uz = worldUp()
    ux, uz = ux or 0, uz or 0
    local len = math.sqrt(ux * ux + uz * uz)
    if len > 0.02 then
        local sx, sz = uz / len, -ux / len
        return sx, 0, sz
    end
    local wx, wy, wz = subAngVel()
    wx, wz = wx or 0, wz or 0
    local wl = math.sqrt(wx * wx + wz * wz)
    if wl > 0.02 then return wx / wl, 0, wz / wl end
    return 1, 0, 0
end

-- flipNoseDown must be AFTER physics() due to Lua scope rules.
local function flipNoseDown()
    local t0 = st.t
    while st.t - t0 < FLIP_TIMEOUT do
        local nd = noseDownAmount()
        if nd > NOSE_DOWN_OK then return true end
        local sx, sy, sz = flipAxis()
        local _, uy, _ = bodyAxisWorld("Y")
        local travelled = math.acos(math.max(-1, math.min(1, uy or 1)))
        local left = math.pi - travelled
        local rateWant = math.min(FLIP_RATE_MAX,
            math.max(FLIP_RATE_MIN, math.sqrt(2 * FLIP_ALPHA * math.max(0.05, left))))
        local wx, wy, wz = subAngVel()
        local rate = (wx or 0) * sx + (wy or 0) * sy + (wz or 0) * sz
        local bx, by, bz = bodyAxisWorld("X")
        local gx, gy, gz = bodyAxisWorld("Z")
        local compX = sx * (bx or 1) + sy * (by or 0) + sz * (bz or 0)
        local compZ = sx * (gx or 0) + sy * (gy or 0) + sz * (gz or 1)
        local pairA, pairB, otherA, otherB
        if math.abs(compZ) >= math.abs(compX) then
            if compZ >= 0 then pairA, pairB = "left", "right" else pairA, pairB = "right", "left" end
            otherA, otherB = "front", "back"
        else
            if compX <= 0 then pairA, pairB = "front", "back" else pairA, pairB = "back", "front" end
            otherA, otherB = "left", "right"
        end
        local cmd = math.max(-1.0, math.min(1.0, (rateWant - rate) * FLIP_KP))
        cmd = cmd * FLIP_AUTHORITY
        setPower(pairA, FLIP_BASE_POWER + cmd * 0.5)
        setPower(pairB, FLIP_BASE_POWER - cmd * 0.5)
        setPower(otherA, FLIP_BASE_POWER)
        setPower(otherB, FLIP_BASE_POWER)
        physics(0.1)
    end
    return noseDownAmount() > NOSE_DOWN_MIN
end
local function steerDive(target, curX, curY, curZ, vx, vz)
    local tx, tz, distXZ = guidanceStep(target, curX, curY, curZ, vx, vz, "dive")
    steerToTilt(tx, tz, diveThrottle((subVelY())))
    return distXZ
end

-- ==== FLIGHT SIMULATION ====
local function runFlight(target, Kvalue, verbose)
    reset()
    K = Kvalue
    local log = {}
    local peak = st.y
    local phase = "boost"
    local spinDamped = false
    local spinDampT0 = 0

    local function stepControl()
        local curX, curY, curZ = st.x, st.y, st.z
        local vy, vx, vz = st.vy, st.vx, st.vz
        local dx = target.x - curX
        local dz = target.z - curZ
        local dist = math.sqrt(dx * dx + dz * dz)
        if phase == "fall" and curY <= target.y + 12 then return "impact", dist end
        if phase == "boost" then
            if curY < 190 then
                setAll(1.0)
            else
                local tx, tz = guidanceStep(target, curX, curY, curZ, vx, vz, "boost")
                steerToTilt(tx, tz, climbThrottle(vy, VY_TARGET))
                if curY >= CLIMB_CAP or dist <= COMMIT_R then phase = "coast" end
            end
        elseif phase == "coast" then
            setAll(0.0)
            if vy < 0.5 then phase = "flip" end
        elseif phase == "flip" then
            flipNoseDown()
            phase = "spinDamp"
            spinDampT0 = st.t
        elseif phase == "spinDamp" then
            -- The flip leaves the rate it was commanded to, and the attitude loop
            -- needs a moment of no steering demand to absorb it. Without this the
            -- 07.11 dive started at spin 1.63 rad/s and lost the nose in 6 s.
            local tx, tz = guidanceStep(target, curX, curY, curZ, vx, vz, "dive")
            steerToTilt(tx, tz, 0.0)
            local spin = subSpin()
            if spin < 0.20 or st.t - spinDampT0 > 8 then phase = "fall" end
        elseif phase == "fall" then
            steerDive(target, curX, curY, curZ, vx, vz)
        end
        return phase, dist
    end

    local dt = 0.02
    local lastLog = 0
    while st.t < 400 do
        local ph, dist = stepControl()
        if ph == "impact" then
            table.insert(log, string.format("IMPACT t=%.1f x=%.0f z=%.0f dist=%.0f noseDown=%.2f spin=%.2f vy=%.0f",
                st.t, st.x, st.z, dist, noseDownAmount(), subSpin(), st.vy))
            return true, log, peak, dist
        end
        physics(dt)
        if st.t - lastLog > 5 then
            lastLog = st.t
            local dx, dz = target.x - st.x, target.z - st.z
            table.insert(log, string.format("t=%5.1f y=%6.0f x=%6.0f z=%6.0f dist=%5.0f vy=%6.1f vhz=%5.1f nd=%.2f spin=%.2f ph=%s",
                st.t, st.y, st.x, st.z, math.sqrt(dx * dx + dz * dz), st.vy,
                math.sqrt(st.vx ^ 2 + st.vz ^ 2), noseDownAmount(), subSpin(), ph))
        end
        peak = math.max(peak, st.y)
    end
    local dx, dz = target.x - st.x, target.z - st.z
    table.insert(log, string.format("TIMEOUT t=%.1f y=%.0f dist=%.0f", st.t, st.y, math.sqrt(dx * dx + dz * dz)))
    return false, log, peak, math.sqrt(dx * dx + dz * dz)
end

-- ==== TEST ====
local PASS, FAIL = 0, 0
local function ok(name, cond, extra)
    if cond then PASS = PASS + 1; print("PASS  " .. name)
    else FAIL = FAIL + 1; print("FAIL  " .. name .. (extra and ("  [" .. extra .. "]") or "")) end
end

print(string.format("sim: A_MAX=%.2f m/s2, net=%.2f, K sweep", A_MAX, accelRef()))
print("")

local cases = {
    -- K comes from the 07.11 log, not guessed: the v1.9 flip covered a half turn
    -- in 3.7 s at ~0.95 differential -> alpha ~ 0.46 rad/s^2 -> K = 0.46/17.7.
    -- The earlier sweep at 0.3..0.8 was 10-30x stiffer than the real hull and
    -- made the attitude loop look unstable when the hull was simply spinning
    -- far faster than the craft in game ever does.
    { name = "K=0.015 (heavy hull)",  K = 0.015 },
    { name = "K=0.027 (from 07.11 flip)", K = 0.027 },
    { name = "K=0.06 (light hull)",  K = 0.06 },
}
local ranges = { 600, 1500, 3000 }

for _, c in ipairs(cases) do
    for _, r in ipairs(ranges) do
        local target = { x = r, y = -50, z = math.floor(r * 0.6) }
        local hit, log, peak, dist = runFlight(target, c.K, false)
        print(string.format("--- %s, range %d m ---", c.name, r))
        for _, l in ipairs(log) do print("    " .. l) end
        ok(string.format("%s @%d: hits within 120 m", c.name, r), dist < 120,
            string.format("peak=%.0f finalDist=%.0f", peak, dist))
        ok(string.format("%s @%d: stays under the 8000 cap", c.name, r), peak < 8000,
            string.format("peak=%.0f", peak))
        print("")
    end
end

print("")
if FAIL == 0 then
    print(string.format("ALL %d SIMULATION CASES PASSED", PASS))
else
    print(string.format("%d passed, %d FAILED", PASS, FAIL))
end
