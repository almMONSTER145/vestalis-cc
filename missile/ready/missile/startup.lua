-- ====================================================================
--   AUTONOMOUS BALLISTIC MISSILE AUTOPILOT (CC:TWEAKED) - v2.3
--
--   One job: fly to a coordinate, arrive nose-down, never above 8000 m.
--   Everything else has been removed - see "WHAT IS NOT HERE" below.
--
--   v2.3 changes (after the two 07.11 launches of v2.2 that dropped their
--   nose right after the climb and fell short by kilometres):
--
--     * THE AXIS SIGN IS MEASURED, NOT PROBED. Both flights skipped
--       calibration - `calib upright tilt=0.445` and `0.397` against a gate of
--       0.35 - so axisSignFB/LR stayed at the model default. With a mirrored
--       build that is positive feedback: the attitude loop pushes the thrust
--       axis away from what it asked for. Flight 1 is unambiguous:
--         t=42.35 vy=+58.2 vhz=38.3   t=44.65 vy=+37.2 vhz=43.9
--         t=46.95 vy=+ 7.8 vhz=48.3   t=49.25 vy=-44.9 vhz=70.2
--       vy falls 22.9 m/s^2 in 2.3 s - more than g - so the thrust already
--       points down, while horizontal speed GROWS against a braking curve that
--       asks for less. Phase 3 then reports noseDown=0.99 before the flip.
--       The pulses could never settle this: a pulse leaves angular velocity, so
--       three of them walk the axis 0.2-0.4 rad. Instead the sign is read off
--       the loop's own command: the projection of d(u_h) onto the body axis it
--       asked to move must have the same sign as the command. A leaning pad
--       adds a constant drift that does not correlate with the command, so it
--       averages out - which is why this works at 0.45 rad of tilt.
--     * THROTTLE FLOOR 0.05 -> 0.30. The attitude loop steers by CUTTING one
--       pair below the base, so its authority is the base itself. At 5% that is
--       0.02 rad/s^2 of torque. Both flights sat on that floor while climbing
--       at vy=58 against a 30 m/s target - exactly when the rudder was needed.
--     * DEAD CODE REMOVED, 3135 -> ~2150 lines: satellite trilateration and the
--       whole GPS fallback, the admin console (password, root shell, bench
--       tests, TWR/axes reports, log/telemetry viewers, tank dump), the status
--       panel, the accelRef reference and the pulse calibration. None of it
--       flew the craft. `gps ok=0` in every log says the constellation was dead
--       anyway, and the pose alone is exact.
--
--   WHAT IS NOT HERE, AND WHY
--     * No satellite mesh. Trilateration returned x=1434 when the craft was at
--       x=571 and dist swung 93 -> 842 -> 158, so the craft chased a ghost.
--       sublevel.getLogicalPose() is the craft's own state and cannot be
--       corrupted by a bad fix. There is no fallback: a wrong position is worse
--       than a missing one, and the flight refuses to start without altitude.
--     * No operator interface. The missile is armed and fired over the radio;
--       the screen shows a stealth dot and nothing else, by design. Do NOT
--       "fix" the empty screen - the emptiness is the feature.
--     * No ground tests. A bench burn on the pad teaches nothing that the flight
--       log does not, and the thrust per engine is already measured and stored
--       in missile_config.dat.
--
--   THE GUIDANCE, IN ONE PARAGRAPH
--     Phase 1 climbs to 270 m at full thrust while damping SIDE VELOCITY to
--     zero (the pad is never vertical; 0.11 rad is 0.77 m/s^2 of drift). Phase 2
--     follows a glide path clamp(H_MIN + 0.40*dist, 700, 7200) above the target
--     and a braking curve vh = min(V_H_MAX, sqrt(2*A_BRAKE*dist)) measured from
--     the target itself, so the craft cannot arrive fast - a nose-down craft
--     thrusts DOWNWARD and the last leg sheds no horizontal speed at all. Phase
--     3 cuts thrust, rolls over, damps the residual spin and steers the fall.
--
--   THE ATTITUDE LOOP, IN ONE PARAGRAPH
--     The attitude is the horizontal part u_h of the craft's own up vector: that
--     is where thrust pushes, and unlike "angle times direction" it stays defined
--     past 90 degrees, which is exactly where the dive lives. A PD loop on u_h
--     produces a power reduction per engine pair, bounded by TILT_AUTHORITY so
--     no engine drops to zero and the climb survives the steering. The engine
--     axes come from the quaternion every tick, so the same power difference
--     leans the craft the same way at any attitude. The D term uses a MEASURED
--     rate: (w x u) is only exact when w and u share a frame and Sable does not
--     document which frame getAngularVelocity() reports - against the model that
--     formula is off by 200% at yaw 180.
--
--   VERIFIED BY
--     _tools/runaway_test.lua  the two 07.11 flights, sign detection, throttle
--                              floor - 24 cases
--     _tools/simtest2.lua      rigid-body model, 3 inertias x 4 ranges
--                              (600 m .. 18 km), all inside 60 m, never above
--                              8000 m - 24 cases
--     _tools/parity_test.lua   project constants and formulas vs the model
--     _tools/tiltfix_test.lua  the guidance and attitude laws - 116 cases
--     _tools/startup_test.lua  the program actually runs under a CraftOS mock
-- ====================================================================

-- ==================================================================
--   EMBEDDED LOGGING MODULE v1 (self-contained, quota-aware)
-- ==================================================================
-- MONOTONIC CLOCK.
--
-- os.clock() is not usable as a time base here. CraftOS runs on ComputerCraft's
-- Lua machine, where os.clock() returns CPU time consumed by the program, not
-- wall time: a loop that spends its life inside os.pullEvent consumes almost
-- none, so consecutive calls can return the same value for tens of seconds.
-- The second 07.11 flight shows the damage: telem.csv holds 15 rows for a 118 s
-- flight and every one of them is in the first 12 s, because
-- `now - lastSample < TELEM_PERIOD` stayed true for the whole boost.
--
-- os.epoch("utc") is wall-clock milliseconds and does advance while the machine
-- waits on events. Everything that needs to measure elapsed flight time uses
-- nowMs()/nowSec() below.
--
-- Declared BEFORE LOG, because LOG's timestamps and every phase timeout use it.
-- A `local function` further down is invisible here: the name would compile to a
-- global read and fail at runtime, which is exactly the v1.7.1 crash.
local M = {}

local function nowMs()
    if os.epoch then
        local ms = os.epoch("utc")
        if type(ms) == "number" and ms > 0 then return ms end
        ms = os.epoch("ingame")
        if type(ms) == "number" and ms > 0 then return ms end
    end
    -- Last resort: os.clock() in seconds, at least the right units.
    return (os.clock and os.clock() or 0) * 1000
end

local function nowSec()
    return nowMs() / 1000
end

local DEFAULT_PASSWORD = "STRIKE"
M.DEFAULT_CHANNEL = 48821
M.DEFAULT_HOP_INTERVAL = 30
M.MISSILE_CONFIG_FILE = "missile_config.dat"

-- 1. HARDWARE KEYLOCK (PREVENTS TERMINATION)
local rawPull = os.pullEventRaw
os.pullEvent = rawPull

-- 2. PASSWORD HASH (FNV-1a 32-bit)
local function hashString(str)
    local hash = 2166136261
    for i = 1, #str do
        hash = bit.bxor(hash, string.byte(str, i))
        hash = bit.band(hash * 16777619, 0xFFFFFFFF)
    end
    return string.format("%08x", hash)
end

-- 3. SAFE PERIPHERAL CALLS
-- CC peripherals return bound functions, so never pass the object as self.
local function mcall(obj, name, ...)
    if not obj then return nil end
    local f = obj[name]
    if type(f) ~= "function" then return nil end
    local r = table.pack(pcall(f, ...))
    if not r[1] then return nil end
    return table.unpack(r, 2, r.n)
end

-- 4. HARDWARE DETECTION (MODEM, THRUSTERS, PHYSICS)
M.modemSide = "bottom"
local modem = peripheral.wrap(M.modemSide)
if not modem or peripheral.getType(M.modemSide) ~= "modem" then
    modem = peripheral.find("modem")
end

M.NAMED_SIDES = { "front", "back", "left", "right" }
M.engines = {}
M.engineList = {}

function M.isThrusterType(t)
    if t == "thruster" then return true end
    if type(t) == "table" then
        for _, v in ipairs(t) do if v == "thruster" then return true end end
    end
    return false
end

function M.scanEngines()
    M.engines, M.engineList = {}, {}
    local seen = {}
    for _, side in ipairs(M.NAMED_SIDES) do
        if peripheral.isPresent(side) and M.isThrusterType(peripheral.getType(side)) then
            local p = peripheral.wrap(side)
            M.engines[side] = p
            M.engineList[#M.engineList + 1] = p
            seen[side] = true
        end
    end
    for _, name in ipairs(peripheral.getNames()) do
        if not seen[name] and M.isThrusterType(peripheral.getType(name)) then
            local p = peripheral.wrap(name)
            M.engineList[#M.engineList + 1] = p
            if not M.engines[name] then M.engines[name] = p end
        end
    end
    return #M.engineList
end

M.engineCount = M.scanEngines()

-- cc_sable installs physics as GLOBAL Lua APIs, not as peripherals.
-- peripheral.find("sublevel") therefore always returned nil and every
-- physics column in telem.csv came out empty. Read the globals instead.
local SUB = (type(sublevel) == "table") and sublevel or nil
local AERO = (type(aero) == "table") and aero or nil
local function refreshPhysicsGlobals()
    if type(sublevel) == "table" then SUB = sublevel end
    if type(aero) == "table" then AERO = aero end
end

-- 5. STATE & CONFIG
local config = {
    passwordHash = hashString(DEFAULT_PASSWORD),
    useFHSS = true,
    channel = M.DEFAULT_CHANNEL,
    hopInterval = M.DEFAULT_HOP_INTERVAL,
    target = nil
}

local isFlightAborted = false

function M.saveConfig()
    local f = fs.open(M.MISSILE_CONFIG_FILE, "w")
    if f then
        f.write(textutils.serialize(config))
        f.close()
    end
end

function M.loadConfig()
    if fs.exists(M.MISSILE_CONFIG_FILE) then
        local f = fs.open(M.MISSILE_CONFIG_FILE, "r")
        if f then
            local d = textutils.unserialize(f.readAll())
            f.close()
            if type(d) == "table" then
                for k, v in pairs(d) do config[k] = v end
            end
        end
    end
end
M.loadConfig()

-- 6. TIME-SYNCHRONIZED FHSS
M.openChannels = {}

function M.getEpochSeconds()
    local ms = nil
    if os.epoch then
        ms = os.epoch("utc")
        if not ms or ms == 0 then ms = os.epoch("ingame") end
    end
    if not ms or ms == 0 then
        local day = (os.day and os.day()) or 1
        local hour = os.time() or 0
        ms = (day * 24000 + hour * 1000) * 50
    end
    return math.floor(ms / 1000)
end

function M.getCurrentWindow(interval)
    interval = interval or 30
    return math.floor(M.getEpochSeconds() / interval)
end

function M.getHopChannel(hash, windowIndex)
    local h = (tonumber(string.sub(hash, 1, 6), 16) or 123456) % 65536
    local w = windowIndex % 1000000
    local val = (w * 1337 + h * 31 + 17) % 55000
    val = (val * 179 + (w % 97) * 313) % 55000
    return 10000 + val
end

local function updateHoppingChannels()
    if not modem then return config.channel, 0 end
    if not M.openChannels[M.DEFAULT_CHANNEL] then
        modem.open(M.DEFAULT_CHANNEL)
        M.openChannels[M.DEFAULT_CHANNEL] = true
    end
    if not config.useFHSS then
        if not M.openChannels[config.channel] then
            modem.open(config.channel)
            M.openChannels[config.channel] = true
        end
        return config.channel, 0
    end

    local interval = config.hopInterval or 30
    local currentWin = M.getCurrentWindow(interval)
    local currCh = M.getHopChannel(config.passwordHash, currentWin)
    local prevCh = M.getHopChannel(config.passwordHash, currentWin - 1)
    local nextCh = M.getHopChannel(config.passwordHash, currentWin + 1)

    local activeMap = { [currCh] = true, [prevCh] = true, [nextCh] = true, [M.DEFAULT_CHANNEL] = true }

    for ch in pairs(activeMap) do
        if not M.openChannels[ch] then
            modem.open(ch)
            M.openChannels[ch] = true
        end
    end

    for ch in pairs(M.openChannels) do
        if not activeMap[ch] and ch ~= config.channel and ch ~= M.DEFAULT_CHANNEL then
            modem.close(ch)
            M.openChannels[ch] = nil
        end
    end

    local secLeft = interval - (M.getEpochSeconds() % interval)
    return currCh, secLeft
end

-- 7. PHYSICS READOUT (cc_sable)
M.unpackFn = table.unpack or unpack
M.atan2Fn = math.atan2 or math.atan

function M.runParallel(fns)
    local n = #fns
    if n == 0 then return end
    if n == 1 then fns[1](); return end
    -- Only use parallel.waitForAll during active flight ticks; on standby it
    -- consumes queued timer events (freezing the stealth beacon) and modem packets.
    if M.tickCache and M.tickCache.active and type(parallel) == "table" and type(parallel.waitForAll) == "function" then
        parallel.waitForAll(M.unpackFn(fns))
    else
        for i = 1, n do fns[i]() end
    end
end

M.tickCache = {
    active = false,
    pose = nil,
    vel = nil,
    angVel = nil,
    mass = nil,
    massT = -100,
    grav = nil,
    gravT = -100,
    fuel = nil,
    fuelSrc = nil,
    fuelN = nil,
    fuelCap = nil,
    fuelT = -100,
    obs = nil,
    obsT = -100,
    tanks = nil,
    prevQ = nil,
    prevQT = -100,
    worldW = nil,
}

function M.resetTickCache()
    local tc = M.tickCache
    tc.active = false
    tc.pose = nil
    tc.vel = nil
    tc.angVel = nil
    tc.mass = nil
    tc.massT = -100
    tc.grav = nil
    tc.gravT = -100
    tc.fuel = nil
    tc.fuelSrc = nil
    tc.fuelN = nil
    tc.fuelCap = nil
    tc.fuelT = -100
    tc.obs = nil
    tc.obsT = -100
    tc.tanks = nil
    tc.prevQ = nil
    tc.prevQT = -100
    tc.worldW = nil
end

local function num(v)
    if type(v) == "number" then return v end
    return nil
end

function M.extractQuat(pose)
    if type(pose) ~= "table" then return nil end
    local q = pose.orientation
    if type(q) ~= "table" then return nil end
    -- cc_sable wraps the quaternion as {v = vector, a = number} (imaginary
    -- part in v, real part in a), NOT as {x,y,z,w}.
    local x, y, z, w
    if type(q.v) == "table" then
        x = num(q.v.x) or num(q.v[1])
        y = num(q.v.y) or num(q.v[2])
        z = num(q.v.z) or num(q.v[3])
        w = num(q.a)
    else
        x = num(q.x) or num(q[1])
        y = num(q.y) or num(q[2])
        z = num(q.z) or num(q[3])
        w = num(q.w) or num(q[4])
    end
    if not (x and y and z and w) then return nil end
    local len = math.sqrt(x * x + y * y + z * z + w * w)
    if len < 1e-6 then return 0, 0, 0, 1 end
    return x / len, y / len, z / len, w / len
end

-- Batches pose, linear velocity, angular velocity (and periodic mass/gravity)
-- into one parallel server-tick yield instead of 10+ sequential yields.
local function refreshTickPhysics(includeAngVel)
    local now = nowSec()
    local tc = M.tickCache
    tc.active = true
    local fns = {
        function()
            tc.pose = mcall(SUB, "getLogicalPose")
        end,
        function()
            local a, b, c = mcall(SUB, "getLinearVelocity")
            tc.vel = { a, b, c }
        end,
    }
    if includeAngVel ~= false then
        fns[#fns + 1] = function()
            local a, b, c = mcall(SUB, "getAngularVelocity")
            tc.angVel = { a, b, c }
        end
    else
        tc.angVel = nil
    end
    if not tc.mass or (now - tc.massT) >= 2.0 then
        fns[#fns + 1] = function()
            local m = num(mcall(SUB, "getMass"))
            if m then tc.mass = m; tc.massT = now end
        end
    end
    if not tc.grav or (now - tc.gravT) >= 30.0 then
        fns[#fns + 1] = function()
            local g = mcall(AERO, "getGravity")
            if type(g) == "table" then
                local x = num(g.x) or num(g[1]) or 0
                local y = num(g.y) or num(g[2]) or 0
                local z = num(g.z) or num(g[3]) or 0
                local mag = math.sqrt(x * x + y * y + z * z)
                if mag > 0 then tc.grav = mag; tc.gravT = now end
            elseif type(g) == "number" and g > 0 then
                tc.grav = g; tc.gravT = now
            end
        end
    end
    M.runParallel(fns)

    -- Derive frame-free WORLD angular velocity from q(t) * conj(q(t_prev)).
    local qx, qy, qz, qw = M.extractQuat(tc.pose)
    if qx then
        local tSample = nowSec()
        if tc.prevQ and (tSample - tc.prevQT) > 0.02 then
            local dt = tSample - tc.prevQT
            local p = tc.prevQ
            local px, py, pz, pw = p[1], p[2], p[3], p[4]
            local rx = -qw * px + qx * pw - qy * pz + qz * py
            local ry = -qw * py + qx * pz + qy * pw - qz * px
            local rz = -qw * pz - qx * py + qy * px + qz * pw
            local rw =  qw * pw + qx * px + qy * py + qz * pz
            if rw < 0 then rx, ry, rz, rw = -rx, -ry, -rz, -rw end
            local vlen = math.sqrt(rx * rx + ry * ry + rz * rz)
            if vlen > 1e-8 then
                local s = (2 * M.atan2Fn(vlen, rw)) / (vlen * dt)
                tc.worldW = { rx * s, ry * s, rz * s }
            else
                tc.worldW = { 0, 0, 0 }
            end
        end
        tc.prevQ = { qx, qy, qz, qw }
        tc.prevQT = tSample
    end
end

local function subMass()
    if M.tickCache.active and M.tickCache.mass then return M.tickCache.mass end
    return num(mcall(SUB, "getMass"))
end

-- aero.getGravity() returns a VECTOR (it is the dimension's gravity vector),
-- so the scalar we want is its magnitude. Passing the table straight into
-- string.format used to blow up the whole preflight log line.
function M.gravity()
    if M.tickCache.active and M.tickCache.grav then return M.tickCache.grav end
    local g = mcall(AERO, "getGravity")
    if type(g) == "table" then
        local x = num(g.x) or num(g[1]) or 0
        local y = num(g.y) or num(g[2]) or 0
        local z = num(g.z) or num(g[3]) or 0
        local mag = math.sqrt(x * x + y * y + z * z)
        if mag > 0 then return mag end
        return nil
    end
    if type(g) == "number" and g > 0 then return g end
    return nil
end

-- Vertical speed. sublevel returns a velocity vector; the Y component is the
-- vertical one. Sign is whatever Sable uses, so we log it raw and also derive
-- a GPS-based vertical speed that is guaranteed to be positive upwards.
local function subVelY()
    if not SUB then return nil end
    local a, b, c
    if M.tickCache.active and M.tickCache.vel then
        a, b, c = M.tickCache.vel[1], M.tickCache.vel[2], M.tickCache.vel[3]
    else
        a, b, c = mcall(SUB, "getLinearVelocity")
    end
    if type(a) == "table" then
        return num(a.y) or num(a[2]), num(a.x) or num(a[1]), num(a.z) or num(a[3])
    end
    if type(a) == "number" then return num(b), num(a), num(c) end
    return nil
end

-- Angular velocity as a vector. The scalar magnitude is not enough to damp a
-- tumble: yaw, pitch and roll need opposite corrections.
local function subAngVel()
    local a, b, c
    if M.tickCache.active and M.tickCache.angVel then
        a, b, c = M.tickCache.angVel[1], M.tickCache.angVel[2], M.tickCache.angVel[3]
    else
        a, b, c = mcall(SUB, "getAngularVelocity")
    end
    if type(a) == "table" then
        return num(a.x) or num(a[1]) or 0, num(a.y) or num(a[2]) or 0, num(a.z) or num(a[3]) or 0
    end
    if type(a) == "number" then return num(a) or 0, num(b) or 0, num(c) or 0 end
    return nil
end

local function subSpin()
    local x, y, z = subAngVel()
    if not (x or y or z) then return nil end
    return math.sqrt((x or 0) ^ 2 + (y or 0) ^ 2 + (z or 0) ^ 2)
end

-- World-frame angular velocity derived from quaternion history when
-- available, avoiding Sable's undocumented getAngularVelocity() frame.
function M.worldAngVel()
    if M.tickCache.active and M.tickCache.worldW then
        return M.tickCache.worldW[1], M.tickCache.worldW[2], M.tickCache.worldW[3]
    end
    return subAngVel()
end

-- The sub-level orientation quaternion tells us exactly how the craft sits in
-- the world, so the thrust axes can be derived instead of guessed from noisy
-- GPS drift. Returned as (x,y,z,w).
local function subOrientation()
    local pose = (M.tickCache.active and M.tickCache.pose) or mcall(SUB, "getLogicalPose")
    if type(pose) ~= "table" then return nil end
    local q = pose.orientation
    if type(q) ~= "table" then return nil end
    -- cc_sable wraps the quaternion as {v = vector, a = number} (imaginary
    -- part in v, real part in a), NOT as {x,y,z,w}. Reading q.x on that shape
    -- gives nil, and the first multiplication blew up mid-calibration with
    -- "attempt to perform arithmetic on local 'qy' (a nil value)".
    -- Accept both shapes: flat {x,y,z,w} and split {v={...}, a=...}.
    return M.extractQuat(pose)
end

-- Rotate a vector by a unit quaternion: v' = q * v * q^-1, expanded so we do
-- not depend on the global `quaternion` API being loaded.
local function rotateByQuat(qx, qy, qz, qw, vx, vy, vz)
    -- t = 2 * cross(q.xyz, v)
    local tx = 2 * (qy * vz - qz * vy)
    local ty = 2 * (qz * vx - qx * vz)
    local tz = 2 * (qx * vy - qy * vx)
    -- v' = v + qw * t + cross(q.xyz, t)
    return vx + qw * tx + (qy * tz - qz * ty),
           vy + qw * ty + (qz * tx - qx * tz),
           vz + qw * tz + (qx * ty - qy * tx)
end

-- Which world direction the craft's own "up" (local +Y) points at. This is the
-- single most useful number for steering: it says where the thrust actually
-- pushes, regardless of how the craft is rotated.
-- Falls back to straight up when orientation is unavailable, so a missing pose
-- degrades steering instead of crashing the flight.
local function worldUp()
    local qx, qy, qz, qw = subOrientation()
    if not qx then return 0, 1, 0 end
    local x, y, z = rotateByQuat(qx, qy, qz, qw, 0, 1, 0)
    if not (x and y and z) then return 0, 1, 0 end
    return x, y, z
end

-- Tilt of the thrust axis away from vertical, and the horizontal direction it
-- leans towards. Returns (tiltRad, dirX, dirZ); dir is nil when upright.
local function thrustTilt()
    local x, y, z = worldUp()
    local horiz = math.sqrt(x * x + z * z)
    -- CraftOS ships Lua 5.1-style math: math.atan takes ONE argument there,
    -- so atan2 (available in both 5.1 and 5.4) is the portable choice.
    local tilt = math.atan2(horiz, math.max(1e-6, math.abs(y)))
    if horiz < 1e-4 then return tilt, nil, nil end
    return tilt, x / horiz, z / horiz
end

-- Thruster telemetry. getObstruction() returns the number of FREE blocks in
-- front of the nozzle: 10 is clear, 0 means the nozzle is blocked.
--
-- Altitude WITHOUT the satellite mesh. The first two launches both stalled at
-- "phase1 start y=70 gps=none": with fewer than 4 satellites visible the mesh
-- returns nil, curY kept its default 70, and `while curY < 160` could never
-- end - the craft climbed (or sat) until the operator hit abort. Sable knows
-- where the sub-level is at all times, so read it directly.
local function subPosition()
    local pose = (M.tickCache.active and M.tickCache.pose) or mcall(SUB, "getLogicalPose")
    if type(pose) ~= "table" then return nil end
    local p = pose.position
    if type(p) ~= "table" then return nil end
    local x = num(p.x) or num(p[1])
    local y = num(p.y) or num(p[2])
    local z = num(p.z) or num(p[3])
    if not y then return nil end
    return x, y, z
end

function M.fuelTotals()
    local amount, cap = 0, 0
    local any = false
    for _, e in ipairs(M.engineList) do
        local a = num(mcall(e, "getFuelAmountMb"))
        local c = num(mcall(e, "getFuelCapacityMb"))
        if a then amount = amount + a; any = true end
        if c then cap = cap + c end
    end
    if not any then return nil, nil end
    return amount, cap
end

function M.minObstruction()
    local now = nowSec()
    local tc = M.tickCache
    if tc.active and tc.obs ~= nil and (now - tc.obsT) < 2.0 then
        return tc.obs
    end
    local m
    local fns = {}
    for _, e in ipairs(M.engineList) do
        fns[#fns + 1] = function()
            local o = num(mcall(e, "getObstruction"))
            if o then m = (m and math.min(m, o)) or o end
        end
    end
    M.runParallel(fns)
    if tc.active and m ~= nil then
        tc.obs = m
        tc.obsT = now
    end
    return m
end

-- Forward declarations.
-- A `local function foo` declared further down the file is NOT visible inside
-- a function defined above it: the name compiles to a GLOBAL read, which is
-- nil, and the call fails only at runtime. That is exactly how v1.7.1 died in
-- flight ("attempt to call global 'fuelNow' (a nil value)" at altitude 70):
-- TELEM.sample() calls fuelNow(), whose body sits 200 lines below.
-- Declaring the names here and dropping `local` at the definitions fixes the
-- scope without moving a single line of logic.
local fuelNow, findFuelSide

-- 8. LOGGING / TELEMETRY REMOVED (archived to backups/missile_logging/)

-- 9. ENGINE CONTROL
-- Only setPowerNormalized exists on 'thruster'. Everything else used to be
-- dead code wrapped in pcall and silently did nothing.
function M.applyPowerToEng(eng, pwr)
    if not eng then return end
    pwr = math.max(0.0, math.min(1.0, pwr))
    mcall(eng, "setPowerNormalized", pwr)
end

local function applyPowerMap(pwrMap)
    local fns = {}
    for side, pwr in pairs(pwrMap) do
        local eng = M.engines[side]
        if eng then
            local p = math.max(0.0, math.min(1.0, pwr))
            local f = eng.setPowerNormalized
            if type(f) == "function" then
                fns[#fns + 1] = function() pcall(f, p) end
            end
        end
    end
    M.runParallel(fns)
end

local function setAllPower(pwr)
    local p = math.max(0.0, math.min(1.0, pwr))
    local fns = {}
    for _, eng in ipairs(M.engineList) do
        local f = eng and eng.setPowerNormalized
        if type(f) == "function" then
            fns[#fns + 1] = function() pcall(f, p) end
        end
    end
    M.runParallel(fns)
end

-- Engines pull fuel from an adjacent tank by themselves; no pump required.
-- The side is probed once and cached, because the 3x3 fuel body sits above
-- the engines and 'top' is correct for that layout but not guaranteed forever.
local fuelSideCache = {}

local function refuelEngines(amountMb)
    amountMb = amountMb or 250
    local moved = 0
    for side, eng in pairs(M.engines) do
        if fuelSideCache[side] == nil then
            fuelSideCache[side] = findFuelSide(eng) or "top"
        end
    end
    local fns = {}
    for side, eng in pairs(M.engines) do
        local probe = fuelSideCache[side]
        fns[#fns + 1] = function()
            local got = num(mcall(eng, "pullFluid", probe, amountMb))
            if (not got or got == 0) and probe ~= "top" then
                -- layout changed or pipe broken: re-probe next time
                fuelSideCache[side] = nil
            end
            if got and got > 0 then moved = moved + got end
        end
    end
    M.runParallel(fns)
    return moved
end

-- Fuel kept in the engine's OWN buffer, which is all the thruster burns.
-- v1.7.3: the flight never called refuelEngines(), only the bench did, so the
-- engines launched with empty buffers. setPowerNormalized(1.0) on an empty
-- thruster is a no-op: the tank stayed at 72000 mB for the whole 45 s launch
-- and the craft never moved. This is what "engines are empty" looked like.
function M.engineFuel()
    local amount, cap = 0, 0
    local any = false
    for _, e in ipairs(M.engineList) do
        local a = num(mcall(e, "getFuelAmountMb"))
        local c = num(mcall(e, "getFuelCapacityMb"))
        if a then amount = amount + a; any = true end
        if c then cap = cap + c end
    end
    if not any then return nil, nil end
    return amount, cap
end

-- Keep the engine buffers topped up for the whole flight. Thrusters hold
-- 1000 mB each (4000 mB total) and burn ~80 mB/s at full power (~50 s buffer),
-- so topping up every 5.0 s keeps them >90% full without stalling control ticks.
local lastRefuel = 0
local function topUpEngines(force)
    local now = nowSec()
    if not force and now - lastRefuel < 5.0 then return 0 end
    lastRefuel = now
    return refuelEngines(1000)
end

-- REAL tank contents.
-- getFuelAmountMb() reports the thruster's own 1000 mB buffer, which is kept
-- topped up from the main tank and therefore barely moves. Measuring burn from
-- it gives nonsense: the first bench logged "used=4 rate=1.333", the second
-- "used=0". Both are buffer noise, not consumption.
--
-- v1.5.3: the fuel body is a 3x3x1 block of create:fluid_tank (9 blocks,
-- 8000 mB each = 72000 mB). Only the block directly above the computer is an
-- adjacent peripheral, so the old code saw 8000 and thought that was the whole
-- load. Now EVERY visible fluid_tank is summed, and the count is reported.
-- Thrusters also expose tanks() (their own buffer), hence the type filter.
local function isTankType(typ)
    if type(typ) ~= "string" then return false end
    if typ:find("thruster") then return false end
    return typ:find("fluid_tank") ~= nil or typ:find("tank") ~= nil or typ:find("fluid_storage") ~= nil
end

local function allTanks()
    local list = {}
    for _, name in ipairs(peripheral.getNames()) do
        local types = { peripheral.getType(name) }
        local isThruster, matched = false, false
        for _, typ in ipairs(types) do
            if type(typ) == "string" and typ:find("thruster") then
                isThruster = true
                break
            end
            if isTankType(typ) then matched = true end
        end
        if matched and not isThruster then
            local p = peripheral.wrap(name)
            if p and type(p.tanks) == "function" then
                list[#list + 1] = { name = name, p = p }
            end
        end
    end
    return list
end

-- Tank field names differ between Create versions and between block types:
-- a fluid tank may report {name=,amount=,capacity=}, a basin {fluid=,amount=},
-- a thruster {fluid=,amount=,capacity=}. Reading only amount/capacity left
-- "Fuel: 0/0" on a tank that was actually there, so probe every known alias.
local function tankNum(tank, keys)
    for _, k in ipairs(keys) do
        local v = tank[k]
        if type(v) == "number" then return v end
    end
    return nil
end

local AMOUNT_KEYS = { "amount", "Amount", "quantity", "stored" }
local CAPACITY_KEYS = { "capacity", "Capacity", "max", "limit", "total" }

function M.tankAmount(p)
    if not p or type(p.tanks) ~= "function" then return nil end
    local ok, t = pcall(p.tanks)
    if not ok or type(t) ~= "table" then return nil end
    local sum, any = 0, false
    for _, tank in ipairs(t) do
        if type(tank) == "table" then
            local v = tankNum(tank, AMOUNT_KEYS)
            if v then sum = sum + v; any = true end
        end
    end
    if any then return sum end
    return nil
end

local function tankCapacity(p)
    if not p or type(p.tanks) ~= "function" then return nil end
    local ok, t = pcall(p.tanks)
    if not ok or type(t) ~= "table" then return nil end
    local sum, any = 0, false
    for _, tank in ipairs(t) do
        if type(tank) == "table" then
            local v = tankNum(tank, CAPACITY_KEYS)
            if v then sum = sum + v; any = true end
        end
    end
    if any then return sum end
    return nil
end
-- Total fuel across every visible tank, plus how many were found.
-- v1.7.1: capacity often is NOT in the tanks() table (Create reports
-- amount=72000 but capacity=nil), so fall back to a direct peripheral method
-- before giving up. Showing "72000/0" made a working tank look broken.
local function tankCapacityFromMethod(p)
    for _, m in ipairs({ "getCapacity", "getFluidCapacity", "getMaxAmount", "getTankCapacity" }) do
        local fn = p[m]
        if type(fn) == "function" then
            local ok, v = pcall(fn)
            if ok and type(v) == "number" and v > 0 then return v end
        end
    end
    return nil
end

-- Assigned, not re-declared: the names are forward-declared above TELEM.
function fuelNow()
    local now = nowSec()
    local tc = M.tickCache
    if tc.active and tc.fuel ~= nil and (now - tc.fuelT) < 2.0 then
        return tc.fuel, tc.fuelSrc, tc.fuelN, tc.fuelCap
    end
    local list = allTanks()
    if #list == 0 then
        local amount = M.fuelTotals()
        if tc.active then
            tc.fuel, tc.fuelSrc, tc.fuelN, tc.fuelCap = amount, "buffers", 0, nil
            tc.fuelT = now
        end
        return amount, "buffers", 0, nil
    end
    local amount, cap = 0, 0
    local capKnown = false
    local fns = {}
    for _, t in ipairs(list) do
        fns[#fns + 1] = function()
            amount = amount + (M.tankAmount(t.p) or 0)
            local c = tankCapacity(t.p)
            if not c or c == 0 then c = tankCapacityFromMethod(t.p) end
            if c and c > 0 then cap = cap + c; capKnown = true end
        end
    end
    M.runParallel(fns)
    if not capKnown then cap = nil end
    if tc.active then
        tc.fuel, tc.fuelSrc, tc.fuelN, tc.fuelCap = amount, "tanks", #list, cap
        tc.fuelT = now
    end
    return amount, "tanks", #list, cap
end

-- Which side of a thruster actually touches a tank or pipe.
-- 'top' is correct for the 3x3 fuel body (engines sit under its corners),
-- but a rebuild could move it, so probe instead of assuming.
-- Assigned, not re-declared: the name is forward-declared above TELEM.
function findFuelSide(eng)
    if not eng then return nil end
    local order = { "top", "back", "front", "left", "right", "bottom" }
    for _, side in ipairs(order) do
        local got = num(mcall(eng, "pullFluid", side, 1))
        if got and got > 0 then return side end
    end
    return nil
end

M.lastStatusTx = 0
M.currentFlightPhase = "IDLE"
M.currentFlightTarget = nil

function M.sendStatus(phase, extra)
    if not modem then return end
    local activeCh = updateHoppingChannels()
    local myId = os.getComputerID and os.getComputerID() or 0
    local _, py, _ = subPosition()
    local vy = subVelY()
    local dist = nil
    if M.currentFlightTarget then
        local px, _, pz = subPosition()
        if px and pz then
            local dx = (M.currentFlightTarget.x or 0) - px
            local dz = (M.currentFlightTarget.z or 0) - pz
            dist = math.floor(math.sqrt(dx * dx + dz * dz) + 0.5)
        end
    end
    local fuel = fuelNow()
    local pkt = {
        protocol = "MESH_GPS_SECURE",
        cmd = "MISSILE_STATUS",
        auth = config.passwordHash,
        id = myId,
        name = config.callsign or ("MSL-" .. tostring(myId)),
        phase = phase or M.currentFlightPhase,
        alt = py and math.floor(py + 0.5) or nil,
        dist = dist,
        vy = vy and tonumber(string.format("%.1f", vy)) or nil,
        fuel = fuel and math.floor(fuel) or nil,
        detail = extra,
    }
    pcall(modem.transmit, activeCh, activeCh, pkt)
    M.lastStatusTx = nowSec()
end

-- Non-blocking sleep with FHSS sync, abort listener and telemetry sampling.
-- gpsX/gpsZ are optional but matter: they are the only record of horizontal
-- motion, which is exactly what the guidance is supposed to produce.
local function flightSleep(seconds, throttle, gpsAlt, gpsX, gpsZ)
    if throttle and throttle > 0 then topUpEngines() end
    updateHoppingChannels()
    if nowSec() - M.lastStatusTx >= 2.5 then
        M.sendStatus(M.currentFlightPhase)
    end
    local tEnd = nowSec() + seconds
    local timer = nil
    while nowSec() < tEnd do
        local rem = math.max(0.05, tEnd - nowSec())
        if not timer then timer = os.startTimer(rem) end
        local ev, p1, p2, p3, p4 = rawPull()
        if ev == "timer" and p1 == timer then
            timer = nil
        elseif ev == "modem_message" then
            local _, ch, _, msg = p1, p2, p3, p4
            if type(msg) == "table" and msg.protocol == "MESH_GPS_SECURE" and msg.auth == config.passwordHash then
                if msg.cmd == "MISSILE_ABORT" then
                    local myId = os.getComputerID and os.getComputerID() or 0
                    local addressedToMe = (msg.targetId == nil) or (msg.targetId == 0) or (msg.targetId == myId)
                    if addressedToMe then
                        isFlightAborted = true
                        setAllPower(0.0)
                        M.sendStatus("ABORT", "radio")
                        return
                    end
                end
            end
        elseif ev == "key" and (p1 == keys.x or p1 == keys.q) then
            isFlightAborted = true
            setAllPower(0.0)
            M.sendStatus("ABORT", "local_key")
            return
        end
        if isFlightAborted then return end
    end
end

-- 10. TWO-LOOP GUIDANCE (v2.1)
--
-- SIX flights, six failure modes, and the sixth one (07.11, the zigzag trace)
-- names the real problem: the autopilot had an inner loop and no outer one.
--
-- v1.9 asked "how far must the thrust axis lean to point at the target", turned
-- the horizontal SPEED into a tilt demand and closed the loop on the tilt. Two
-- consequences, both visible in the flight log:
--
--   1. NOTHING EVER BRAKED. tiltTowards() demanded lean while v was below the
--      wanted speed and asked for nothing once v was above it. Horizontal speed
--      reached 25 m/s, the craft sailed through the target (z: 594 -> 1037 for a
--      target of 800) and then had to turn around. Turning at 25 m/s with 0.4 rad
--      of gimbal is a ~1500 m arc, so the turn became the next overshoot. That is
--      the zigzag.
--   2. THE STEERING AXES WERE STALE WORLD VECTORS. calibAxisFB/LR were measured
--      once, upright at y=424, and stored as WORLD XZ directions. After the
--      nose-down flip the same power difference leaned the craft the OTHER way in
--      world coordinates, while the controller kept pushing along axes that no
--      longer described the engines.
--
-- v2.0 split the two jobs and fixed the axes at the root:
--
--   OUTER LOOP (guidanceStep) position + velocity -> wanted horizontal demand,
--       with the engine axes recomputed from the quaternion EVERY tick, so the
--       same power difference leans the craft the same way at any attitude.
--   INNER LOOP (tiltToPowers) wanted demand -> engine power difference.
--
-- v2.1 corrects what the outer loop actually asks for. v2.0 turned a lead-
-- corrected position error into an ACCELERATION, which has no ceiling: with
-- 1749 m of miss it demanded 200 m/s^2, the limiter held 5, and the craft
-- accelerated for twenty seconds. It arrived at the release doing 65 m/s needing
-- 420 m of braking with 158 m of error left, and the LEAD term had already
-- started reversing the demand near the target - the oscillation the user saw as
-- a zigzag. The command is now a SPEED along the line of sight, taken straight
-- off a braking curve anchored at the target, so the demand falls as the craft
-- closes and can never ask for more than can be shed.
--
-- The attitude is described by the horizontal part of the craft's own up vector
-- u. Thrust acts along +u, so u_h is (to within a few percent) the direction the
-- craft accelerates. Unlike v1.9's "tilt angle times direction", u_h stays
-- defined once the craft passes 90 degrees - exactly where the dive is steered.
local TILT_KP = 1.8         -- how hard to chase the wanted tilt
local TILT_KD = 3.6         -- how hard to fight the measured rotation
local TILT_MAX = 0.58       -- rad of engine gimbal; bounds the usable u_h
local TILT_SCALE = 2.2      -- rad/s of PD output that means full authority
local TILT_AUTHORITY = 0.85 -- max power reduction on one engine
local SPIN_LIMIT = 1.20     -- rad/s; above this only the D term acts
M.STALL_GRACE = 20          -- s without closing the gap before giving up

-- Outer loop.
--
-- A_BRAKE is NOT the acceleration the gimbal could theoretically produce. The
-- attitude loop is slow: taking the axis to tilt costs ~1.4 s, so the
-- horizontal acceleration arrives late and the braking curve has to be built
-- from a number the craft can actually hold.
local A_BRAKE = 1.55        -- m/s^2 the loop can actually brake with
local V_H_MAX = 85          -- m/s cruise; higher speed against quadratic air drag
local V_H_DIVE = 45         -- m/s ceiling during ZEM dive
local K_VH = 0.25           -- 1/s: how hard to chase the wanted horizontal speed
local A_H_MAX = 8.5         -- m/s^2 cap on the horizontal demand
local VY_TARGET = 75        -- m/s climb ceiling
local VY_GAIN = 0.9         -- (m/s^2) of thrust request per m/s of vertical error
local VY_MIN = -55          -- m/s: how fast the boost may descend on the glide path
local ALT_GAIN = 0.35       -- 1/s: vertical closure onto the glide path
local GLIDE_SLOPE = 0.20    -- m of altitude per m of remaining ground track
local H_MIN = 3500          -- m above the target: lowest the boost may fly
local H_MAX = 7200          -- m above the target: hard ceiling, cap is 8000
local MIN_THROTTLE = 0.30   -- throttle floor preserving differential steering authority
local COMMIT_DIST = 40      -- m: close enough to drop straight down
local COMMIT_VH = 14        -- m/s: slow enough that the drop is near-vertical
local COMMIT_H = 250        -- m: and high enough for the roll-over
local DIVE_THROTTLE = 0.55  -- thrust in the fall: steering authority + ZEM control
local DIVE_VY = -150        -- m/s descent ceiling before the engines brake it
M.DAMP_THROTTLE = 0.18      -- low throttle during spin damp to avoid lateral drift
M.DIVE_ZEM_N = 3.0          -- proportional navigation / ZEM gain during dive
M.DIVE_TEFF_SCALE = 0.90    -- fraction of tRem used in ZEM drift prediction
M.COAST_MAX = 2.0           -- max s coasting at commit before starting flip
M.SIN_MAX = math.sin(TILT_MAX)

-- Flip controller.
local FLIP_RATE_MAX = 0.9   -- rad/s of flip rotation, above this we cannot steer
local FLIP_ALPHA = 0.5      -- rad/s^2 assumed authority, for the rate profile
local FLIP_BASE_POWER = 0.16
local FLIP_TIMEOUT = 8.0
local FLIP_KP_RATE = 4.0    -- angular-acceleration command per rad/s of rate error
local FLIP_DECEL_MARGIN = 0.3 -- fraction of FLIP_ALPHA the rate profile may use
local NOSE_DOWN_OK = 0.95
local NOSE_DOWN_MIN = 0.55

-- Residual-rotation damper. The flip stops commanding rate as soon as the
-- attitude is caught, but the hull keeps turning: the 07.11 log ends the flip at
-- 0.22 rad/s and the dive loop then fed that rotation instead of killing it
-- (noseDown 0.97 -> 0.01 in six seconds).
local SPIN_DAMP_K = 1.6     -- power difference per rad/s of body-frame rotation
local SPIN_ACCEPT = 0.18    -- rad/s left after damping counts as stopped

-- engineAxis() models the geometry from the quaternion, which is exact at any
-- attitude. The one thing it cannot derive is which way THIS build's geometry
-- points: which body axis is "front" and which is "left". axisSignFB/LR are
-- that single bit, and they are MEASURED in flight - see ADAPTIVE AXIS SIGN.
local axisSignFB, axisSignLR = 1, 1
local fbBodyAxis = "Z"
M.lrBodyAxis = "X"

-- Total thrust available, as an acceleration: T/m. Weight is subtracted by the
-- callers that need the net value.
function M.accelMax()
    local m = subMass() or 103.5
    local n = #M.engineList
    if n < 1 then n = 1 end
    local a = ((config.measuredThrustPerEngine or 459) * n) / m
    if not (a > 1.0) then a = 11.0 end
    return a
end
-- World direction of a body axis, so rotations can be discussed in world
-- coordinates exactly like the tilt is.
local function bodyAxisWorld(name)
    local qx, qy, qz, qw = subOrientation()
    if not qx then
        if name == "X" then return 1, 0, 0 end
        if name == "Y" then return 0, 1, 0 end
        return 0, 0, 1
    end
    if name == "X" then return rotateByQuat(qx, qy, qz, qw, 1, 0, 0) end
    if name == "Y" then return rotateByQuat(qx, qy, qz, qw, 0, 1, 0) end
    return rotateByQuat(qx, qy, qz, qw, 0, 0, 1)
end

-- Current tilt of the thrust axis in world XZ: the horizontal part of the
-- craft's own up vector. NOT angle times direction - that product is undefined
-- once the craft passes 90 deg, which is precisely where the dive works.
local function currentTiltVec()
    local ux, uy, uz = worldUp()
    return ux or 0, uz or 0
end

-- Rate of change of the horizontal part of the thrust axis.
local prevUx, prevUz, prevT = nil, nil, nil
M.rateFx, M.rateFz = 0, 0
M.TILT_RATE_LP = 0.35   -- low-pass weight per tick for the measured rate

-- Called whenever the attitude loop is (re)entered, so a stale sample from a
-- previous phase cannot produce a huge one-tick spike.
local function resetTiltRate()
    prevUx, prevUz, prevT = nil, nil, nil
    M.rateFx, M.rateFz = 0, 0
end

local function tiltRate()
    local ux, _, uz = worldUp()
    local t = nowSec()
    if prevUx and prevT then
        local dt = t - prevT
        if dt > 1e-4 then
            local rx, rz = (ux - prevUx) / dt, (uz - prevUz) / dt
            M.rateFx = M.rateFx + (rx - M.rateFx) * M.TILT_RATE_LP
            M.rateFz = M.rateFz + (rz - M.rateFz) * M.TILT_RATE_LP
        end
    end
    prevUx, prevUz, prevT = ux, uz, t
    return M.rateFx, M.rateFz
end

-- Which way the thrust axis starts to LEAN when one engine pair gets LESS power.
--
-- Derived, not measured. An engine at body offset d burning along the craft's up
-- axis u gives a torque d x u; removing it leaves the opposite, and since
-- u accelerates as w x u, the net is u accelerating along
-- -(d x u) x u = d - u(d.u): the part of the engine's own direction that is
-- perpendicular to the thrust axis. For an upright craft that is simply the
-- lateral offset - "cut the front pair, the axis leans towards the front".
--
-- Recomputed from the quaternion every call. That is the point: rotated 180 deg
-- the formula still returns the true world direction, while v1.9's cached answer
-- ("measured upright, used forever") pointed the dive 5000 m downwind.
--
-- Body convention assumed: front = +Z, left = +X. If the build is mirrored the
-- calibration flips axisSignFB / axisSignLR and nothing else changes.
local function engineAxis(sideName)
    local dx, dy, dz
    if sideName == "front" or sideName == "back" then
        local x, y, z = bodyAxisWorld(fbBodyAxis)
        if not (x and y and z) then return nil end
        if sideName == "back" then x, y, z = -x, -y, -z end
        dx, dy, dz = x, y, z
    else
        local x, y, z = bodyAxisWorld(M.lrBodyAxis)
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

-- ADAPTIVE AXIS SIGN.
local SIGN_EVIDENCE = 0.004   -- accumulated |cmd*dU| per channel before deciding
M.signAccFB, M.signAccLR = 0, 0
local signMagFB = 0
M.signMagLR = 0
local signDoneFB = false
M.signDoneLR = false
M.prevSignUx, M.prevSignUz = nil, nil

local function resetAxisSignSearch()
    M.signAccFB, M.signAccLR = 0, 0
    signMagFB, M.signMagLR = 0, 0
    signDoneFB, M.signDoneLR = false, false
    M.prevSignUx, M.prevSignUz = nil, nil
    axisSignFB, axisSignLR = 1, 1
    fbBodyAxis, M.lrBodyAxis = "Z", "X"
end

-- Called once per attitude step with the command the PD just issued.
local function axisSignFeed(cmdFB, cmdLR, fx, fz, lx, lz)
    local ux, uz = currentTiltVec()
    if M.prevSignUx and (signDoneFB and M.signDoneLR) == false then
        local dux, duz = ux - M.prevSignUx, uz - M.prevSignUz
        if not signDoneFB then
            local p = cmdFB * (dux * fx + duz * fz)
            M.signAccFB = M.signAccFB + p
            signMagFB = signMagFB + math.abs(p)
            if signMagFB > SIGN_EVIDENCE then
                axisSignFB = (M.signAccFB > 0) and 1 or -1
                signDoneFB = true
            end
        end
        if not M.signDoneLR then
            local p = cmdLR * (dux * lx + duz * lz)
            M.signAccLR = M.signAccLR + p
            M.signMagLR = M.signMagLR + math.abs(p)
            if M.signMagLR > SIGN_EVIDENCE then
                axisSignLR = (M.signAccLR > 0) and 1 or -1
                M.signDoneLR = true
            end
        end
    end
    M.prevSignUx, M.prevSignUz = ux, uz
end

-- Converts a wanted world tilt u_h = (tx, tz) into four engine powers.
function M.tiltToPowers(tx, tz)
    local cx, cz = currentTiltVec()
    local rx, rz = tiltRate()

    local ex, ez = tx - cx, tz - cz
    local elen = math.sqrt(ex * ex + ez * ez)
    if elen > M.SIN_MAX then
        ex, ez = ex / elen * M.SIN_MAX, ez / elen * M.SIN_MAX
    end

    local ux = (ex * TILT_KP - rx * TILT_KD) / TILT_SCALE
    local uz = (ez * TILT_KP - rz * TILT_KD) / TILT_SCALE
    ux = math.max(-1.0, math.min(1.0, ux))
    uz = math.max(-1.0, math.min(1.0, uz))

    local fx, fz = engineAxis("front")
    local lx, lz = engineAxis("left")
    if not fx then fx, fz = 0.0, 1.0 end
    if not lx then lx, lz = -1.0, 0.0 end

    -- The two axes are perpendicular by construction, so a projection recovers
    -- how much each pair has to give up.
    local cmdFB = (ux * fx + uz * fz) * TILT_AUTHORITY
    local cmdLR = (ux * lx + uz * lz) * TILT_AUTHORITY
    local wantFB = cmdFB * axisSignFB
    local wantLR = cmdLR * axisSignLR

    -- The axis is "the direction produced by cutting this pair", so a positive
    -- demand cuts it and a negative one cuts its partner instead.
    local function clamp(v) return math.max(0.0, math.min(1.0, v)) end
    return {
        front = clamp(1.0 - math.max(0, wantFB)),
        back  = clamp(1.0 - math.max(0, -wantFB)),
        left  = clamp(1.0 - math.max(0, wantLR)),
        right = clamp(1.0 - math.max(0, -wantLR)),
    }, cmdFB, cmdLR, fx, fz, lx, lz
end

function M.steerToTilt(tx, tz, throttleScale)
    if isFlightAborted then setAllPower(0.0); return end
    local spin = subSpin()
    if spin and spin > SPIN_LIMIT then
        tx, tz = 0, 0
    end
    local powers, cmdFB, cmdLR, fx, fz, lx, lz = M.tiltToPowers(tx, tz)
    local base = throttleScale or 1.0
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
    local pMap = {}
    for side, p in pairs(powers) do
        if M.engines[side] then
            pMap[side] = math.max(0.0, math.min(1.0, base + (p - mean)))
        end
    end
    applyPowerMap(pMap)
    axisSignFeed(cmdFB, cmdLR, fx, fz, lx, lz)
end

function M.spinDampStep(basePower, sign)
    local wx, wy, wz = M.worldAngVel()
    local bx, by, bz = bodyAxisWorld("X")
    local gx, gy, gz = bodyAxisWorld("Z")
    wx, wy, wz = wx or 0, wy or 0, wz or 0
    local wX = wx * (bx or 1) + wy * (by or 0) + wz * (bz or 0)
    local wZ = wx * (gx or 0) + wy * (gy or 0) + wz * (gz or 1)
    local fbX = (fbBodyAxis == "X") and 1 or 0
    local fbZ = (fbBodyAxis == "Z") and 1 or 0
    local lrX = (M.lrBodyAxis == "X") and 1 or 0
    local lrZ = (M.lrBodyAxis == "Z") and 1 or 0
    local dFB = math.max(-0.9, math.min(0.9, SPIN_DAMP_K * (wX * fbZ - wZ * fbX))) * sign * axisSignFB
    local dLR = math.max(-0.9, math.min(0.9, SPIN_DAMP_K * (-wZ * lrX + wX * lrZ))) * sign * axisSignLR
    local base = basePower or DIVE_THROTTLE
    local function clamp(v) return math.max(0.0, math.min(1.0, v)) end
    applyPowerMap({
        front = clamp(base + dFB * 0.5),
        back  = clamp(base - dFB * 0.5),
        left  = clamp(base + dLR * 0.5),
        right = clamp(base - dLR * 0.5),
    })
end

local function dampSpin(maxSeconds, basePower, curY, curX, curZ)
    local t0 = nowSec()
    refreshTickPhysics(true)
    local spin0 = subSpin() or 0
    local sign, probed = 1, false
    while nowSec() - t0 < maxSeconds do
        if isFlightAborted then setAllPower(0.0); return false end
        refreshTickPhysics(true)
        local gx, gy, gz = subPosition()
        if gx and gy and gz then curX, curY, curZ = gx, gy, gz end
        local spin = subSpin() or 0
        if spin < SPIN_ACCEPT then
            return true
        end
        if not probed and nowSec() - t0 > 0.6 then
            probed = true
            if spin > spin0 * 1.05 then
                sign = -sign
            end
        end
        M.spinDampStep(basePower, sign)
        flightSleep(0.1, basePower, curY, curX, curZ)
    end
    return false
end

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

local guide = { dist = 0, vhCmd = 0, aH = 0, tx = 0, tz = 0, vyCmd = 0, th = 0, yCmd = 0 }

function M.accelToTilt(ax, az)
    local a = math.sqrt(ax * ax + az * az)
    if a < 1e-4 then return 0, 0 end
    local s = a / math.sqrt(a * a + (M.gravity() or 11.0) ^ 2)
    return ax / a * s, az / a * s
end

M.HOLD_VEL_GAIN = 0.20
M.HOLD_VEL_MAX = 4.5    -- m/s^2 cap, same order as the boost channel

function M.holdVelocity(vx, vz)
    local ax = -M.HOLD_VEL_GAIN * (vx or 0)
    local az = -M.HOLD_VEL_GAIN * (vz or 0)
    local a = math.sqrt(ax * ax + az * az)
    if a > M.HOLD_VEL_MAX then
        ax, az = ax / a * M.HOLD_VEL_MAX, az / a * M.HOLD_VEL_MAX
    end
    return M.accelToTilt(ax, az)
end

local function guidanceStep(target, curX, curY, curZ, vx, vz, phase, vy)
    local dx, dz = target.x - curX, target.z - curZ
    local dist = math.sqrt(dx * dx + dz * dz)

    if phase == "dive" then
        local vyNow = vy or subVelY() or 0
        local hAbove = math.max(1, (curY or 0) - ((target.y or 70) + 12))
        local gNow = M.gravity() or 11.0
        local aDive = math.max(gNow, M.accelMax() * DIVE_THROTTLE)
        local aDown = gNow + M.accelMax() * DIVE_THROTTLE * 0.85
        local vd = -vyNow
        local tRem = math.max(0.7, (-vd + math.sqrt(math.max(0, vd * vd + 2 * aDown * hAbove))) / aDown)
        local tEff = tRem * M.DIVE_TEFF_SCALE
        local zemX = dx - (vx or 0) * tEff
        local zemZ = dz - (vz or 0) * tEff
        local ax = M.DIVE_ZEM_N * zemX / (tRem * tRem)
        local az = M.DIVE_ZEM_N * zemZ / (tRem * tRem)
        local aH = math.sqrt(ax * ax + az * az)
        if aH > A_H_MAX then
            ax, az, aH = ax / aH * A_H_MAX, az / aH * A_H_MAX, A_H_MAX
        end
        local tx, tz = 0, 0
        if aH > 1e-3 then
            local s = math.min(M.SIN_MAX, aH / aDive)
            tx, tz = ax / aH * s, az / aH * s
        end
        local vhCmd = math.min(V_H_DIVE, math.sqrt(2 * A_BRAKE * math.max(0, dist)))
        guide.dist, guide.vhCmd, guide.aH = dist, vhCmd, aH
        guide.tx, guide.tz = tx, tz
        return tx, tz, dist
    end

    local ux, uz = 0, 0
    if dist > 0.5 then ux, uz = dx / dist, dz / dist end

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
        local s = aH / math.sqrt(aH * aH + (M.gravity() or 11.0) ^ 2)
        tx, tz = dvx / dlen * s, dvz / dlen * s
    end

    guide.dist, guide.vhCmd, guide.aH = dist, vhCmd, aH
    guide.tx, guide.tz = tx, tz
    return tx, tz, dist
end

-- boostVertical uses MIN_THROTTLE declared in outer-loop constants above.

local function boostVertical(target, curY, vy, tx, tz, dist)
    local yCmd = (target.y or 70) + workAlt(dist)
    local vyCmd = ALT_GAIN * (yCmd - (curY or 0))
    if vyCmd > VY_TARGET then vyCmd = VY_TARGET end
    if vyCmd < VY_MIN then vyCmd = VY_MIN end

    local cosT = math.sqrt(1 - math.min(0.99, tx * tx + tz * tz))
    local aMax = M.accelMax()
    local aWant = ((M.gravity() or 11.0) + VY_GAIN * (vyCmd - (vy or 0))) / math.max(0.5, cosT)
    local th = aWant / aMax
    guide.vyCmd, guide.yCmd, guide.th = vyCmd, yCmd, th
    return math.max(MIN_THROTTLE, math.min(1.0, th)), yCmd, vyCmd
end

-- 10b. NOSE-DOWN ATTITUDE
local CLIMB_CAP = 8000      -- blocks; above this the dive is forced

local function noseDownAmount()
    local _, y, _ = worldUp()
    return (-(y or 1) + 1) * 0.5
end

local function flipNoseDown(curY, curX, curZ)
    local t0 = nowSec()
    refreshTickPhysics(true)
    local ux, uy, uz = worldUp()
    ux, uy, uz = ux or 0, uy or 1, uz or 0
    local _, vx, vz = subVelY()
    vx, vz = vx or 0, vz or 0
    local vh = math.sqrt(vx * vx + vz * vz)
    local sx, sy, sz
    if vh > 1.5 then
        local dirX, dirZ = -vx / vh, -vz / vh
        -- Retro-flip: pitch thrust AGAINST horizontal velocity while inverting.
        sx, sy, sz = uy * dirZ, uz * dirX - ux * dirZ, -uy * dirX
    else
        -- axis = u x (0,-1,0) = (uz, 0, -ux), normalised.
        sx, sy, sz = uz, 0, -ux
    end
    local slen = math.sqrt(sx * sx + sy * sy + sz * sz)
    if slen < 1e-3 then
        sx, sy, sz = uz, 0, -ux
        slen = math.sqrt(sx * sx + sy * sy + sz * sz)
    end
    if slen < 1e-3 then
        -- Upright: any horizontal axis works. bodyX keeps the choice stable.
        local bx, by, bz = bodyAxisWorld("X")
        sx, sy, sz = bx or 1, by or 0, bz or 0
        slen = math.sqrt(sx * sx + sy * sy + sz * sz)
        if slen < 1e-6 then sx, sy, sz, slen = 1, 0, 0, 1 end
    end
    sx, sy, sz = sx / slen, sy / slen, sz / slen

    while nowSec() - t0 < FLIP_TIMEOUT do
        if isFlightAborted then setAllPower(0.0); return false end
        refreshTickPhysics(true)
        local gx, gy, gz = subPosition()
        if gx and gy and gz then curX, curY, curZ = gx, gy, gz end
        local nd = noseDownAmount()
        if nd > NOSE_DOWN_OK then
            return true
        end

        local _, uyNow, _ = bodyAxisWorld("Y")
        local remaining = math.acos(math.max(-1, math.min(1, -(uyNow or 1))))
        local rateWant = math.min(FLIP_RATE_MAX,
            math.sqrt(FLIP_DECEL_MARGIN * FLIP_ALPHA * remaining))

        local wx, wy, wz = M.worldAngVel()
        local ex = rateWant * sx - (wx or 0)
        local ey = rateWant * sy - (wy or 0)
        local ez = rateWant * sz - (wz or 0)

        local bx, by, bz = bodyAxisWorld("X")
        local zx, zy, zz = bodyAxisWorld("Z")
        local aX = FLIP_KP_RATE * (ex * (bx or 1) + ey * (by or 0) + ez * (bz or 0))
        local aZ = FLIP_KP_RATE * (ex * (zx or 0) + ey * (zy or 0) + ez * (zz or 1))

        local amag = math.sqrt(aX * aX + aZ * aZ)
        local dFB, dLR = 0, 0
        if amag > 1e-6 then
            local scale = math.min(1.0, amag / FLIP_ALPHA) / amag
            local fbX = (fbBodyAxis == "X") and 1 or 0
            local fbZ = (fbBodyAxis == "Z") and 1 or 0
            local lrX = (M.lrBodyAxis == "X") and 1 or 0
            local lrZ = (M.lrBodyAxis == "Z") and 1 or 0
            local fbRaw = aX * fbZ - aZ * fbX
            local lrRaw = aZ * lrX - aX * lrZ
            dFB, dLR = fbRaw * scale * axisSignFB, lrRaw * scale * axisSignLR
        end
        local function clamp(v) return math.max(0.0, math.min(1.0, v)) end
        applyPowerMap({
            back  = clamp(FLIP_BASE_POWER + dFB * 0.5),
            front = clamp(FLIP_BASE_POWER - dFB * 0.5),
            left  = clamp(FLIP_BASE_POWER + dLR * 0.5),
            right = clamp(FLIP_BASE_POWER - dLR * 0.5),
        })
        flightSleep(0.1, FLIP_BASE_POWER, curY, curX, curZ)
    end
    local nd = noseDownAmount()
    return nd > NOSE_DOWN_MIN
end

function M.steerDive(target, curX, curY, curZ, vx, vz, vy)
    local vyNow = vy or subVelY()
    local tx, tz, distXZ = guidanceStep(target, curX, curY, curZ, vx, vz, "dive", vyNow)
    local th = diveThrottle(vyNow)
    M.steerToTilt(tx, tz, th)
    return distXZ, th
end

local function currentPos()
    local px, py, pz = subPosition()
    if py then return px, py, pz, "pose" end
    return nil, nil, nil, "none"
end
-- 13. FLIGHT PROGRAM
function M.computeTWR()
    local m = subMass()
    local g = M.gravity()
    local nEng = #M.engineList
    local perEngineN = config.measuredThrustPerEngine or 459
    if m and g and m > 0 and nEng > 0 then
        return (perEngineN * nEng) / (m * g), m, g, nEng, perEngineN
    end
    return nil, m, g, nEng, perEngineN
end

local function computeReadiness()
    refreshPhysicsGlobals()
    local nEng = M.scanEngines()
    if nEng < 4 then return false, "low_engines", nil end
    if not SUB or not AERO then return false, "no_physics", nil end
    local twr = M.computeTWR()
    if twr and twr < 1.1 then return false, string.format("low_twr:%.2f", twr), twr end
    local fuel = fuelNow()
    if fuel and fuel < 1000 then return false, "low_fuel", twr end
    local obs = M.minObstruction()
    if obs and obs <= 0 then return false, "blocked_nozzle", twr end
    return true, "ok", twr
end

-- Preflight logging helper archived in backups/missile_logging/

function M.setProbePowers(lowSide, lowPwr)
    applyPowerMap({
        front = (lowSide == "front") and lowPwr or 1.0,
        back  = (lowSide == "back")  and lowPwr or 1.0,
        left  = (lowSide == "left")  and lowPwr or 1.0,
        right = (lowSide == "right") and lowPwr or 1.0,
    })
end

function M.syncPose(st)
    refreshTickPhysics(true)
    local gx, gy, gz = currentPos()
    if gy then st.x, st.y, st.z = gx, gy, gz end
end

local function probeDoublet(posSide, negSide, st)
    M.syncPose(st)
    local t0 = nowSec()
    local u0x, u0y, u0z = worldUp()

    M.setProbePowers(posSide, 0.30)
    flightSleep(0.25, 0.825, st.y, st.x, st.z)
    if isFlightAborted then return nil end

    M.setProbePowers(negSide, 0.30)
    flightSleep(0.25, 0.825, st.y, st.x, st.z)
    if isFlightAborted then return nil end

    M.syncPose(st)
    local tMid = nowSec()
    local u1x, u1y, u1z = worldUp()
    local bx, by, bz = bodyAxisWorld("X")
    local gx, gy, gz = bodyAxisWorld("Z")

    M.setProbePowers(negSide, 0.30)
    flightSleep(0.25, 0.825, st.y, st.x, st.z)
    if isFlightAborted then return nil end

    M.setProbePowers(posSide, 0.30)
    flightSleep(0.25, 0.825, st.y, st.x, st.z)
    if isFlightAborted then return nil end

    M.syncPose(st)
    local tEnd = nowSec()
    local u2x, u2y, u2z = worldUp()
    setAllPower(1.0)

    local frac = (tMid - t0) / math.max(1e-6, tEnd - t0)
    local dx = (u1x or 0) - ((u0x or 0) + ((u2x or 0) - (u0x or 0)) * frac)
    local dy = (u1y or 1) - ((u0y or 1) + ((u2y or 1) - (u0y or 1)) * frac)
    local dz = (u1z or 0) - ((u0z or 0) + ((u2z or 0) - (u0z or 0)) * frac)
    return dx * (bx or 1) + dy * (by or 0) + dz * (bz or 0),
           dx * (gx or 0) + dy * (gy or 0) + dz * (gz or 1)
end

function M.runAxisProbe(st)
    local fbX, fbZ = probeDoublet("front", "back", st)
    if isFlightAborted then return false end
    local lrX, lrZ = probeDoublet("left", "right", st)
    if isFlightAborted then return false end
    if fbX and lrX then
        local fbMag = math.max(math.abs(fbX), math.abs(fbZ))
        local lrMag = math.max(math.abs(lrX), math.abs(lrZ))
        if math.max(fbMag, lrMag) > 0.002 then
            if fbMag >= lrMag then
                fbBodyAxis = (math.abs(fbX) >= math.abs(fbZ)) and "X" or "Z"
                M.lrBodyAxis = (fbBodyAxis == "X") and "Z" or "X"
            else
                M.lrBodyAxis = (math.abs(lrX) >= math.abs(lrZ)) and "X" or "Z"
                fbBodyAxis = (M.lrBodyAxis == "X") and "Z" or "X"
            end
            local fbVal = (fbBodyAxis == "X") and fbX or fbZ
            local lrVal = (M.lrBodyAxis == "X") and lrX or lrZ
            if math.abs(fbVal) > 0.002 then
                axisSignFB = (fbVal >= 0) and 1 or -1
                signDoneFB = true
            end
            if math.abs(lrVal) > 0.002 then
                axisSignLR = (lrVal >= 0) and 1 or -1
                M.signDoneLR = true
            end
        end
    end
    return true
end

function M.climbTo(targetY, timeoutSec, failTag, termRow, st)
    local curX, curY, curZ = st.x, st.y, st.z
    local tStart = nowSec()
    resetTiltRate()
    while (curY or 0) < targetY do
        if isFlightAborted then return false end
        refreshTickPhysics(true)
        local gx, gy, gz = currentPos()
        if gy then curX, curY, curZ = gx, gy, gz; st.x, st.y, st.z = curX, curY, curZ end
        local _, vx0, vz0 = subVelY()
        local tx, tz = M.holdVelocity(vx0, vz0)
        M.steerToTilt(tx, tz, 1.0)
        term.setCursorPos(1, termRow)
        term.setTextColor(colors.white)
        print(string.format("Altitude: Y=%d / %d (Climb) ", math.floor(curY or 0), targetY))
        if nowSec() - tStart > timeoutSec then
            term.setTextColor(colors.red)
            print("CLIMB TIMEOUT")
            M.sendStatus("TIMEOUT", failTag)
            return false
        end
        flightSleep(0.15, 1.0, curY, curX, curZ)
    end
    st.x, st.y, st.z = curX, curY, curZ
    return true
end

function M.runPhase1(target, st)
    term.setTextColor(colors.cyan)
    print("\n[PHASE 1] VERTICAL ASCENT (100%)...")

    local primed = topUpEngines(true)
    local ef, ecap = M.engineFuel()
    if ef and ef <= 0 then
        term.setTextColor(colors.red)
        print("!! ENGINES HAVE NO FUEL !!")
        print("pullFluid moved nothing.")
        print("Check that a tank touches each thruster.")
        M.sendStatus("ABORT", "no_fuel")
        return false
    end

    setAllPower(1.0)

    local startX, startY, startZ = currentPos()
    st.x, st.y, st.z = startX, startY, startZ

    if not st.y then
        term.setTextColor(colors.red)
        print("!! NO ALTITUDE SOURCE !!")
        print("mesh=no pose=no")
        -- phase1 abort: neither mesh nor sublevel pose gave an altitude
        M.sendStatus("ABORT", "no_altitude")
        return false
    end

    local liftWaitStart = nowSec()
    while (st.y or 0) < (startY or 0) + 2.0 and nowSec() - liftWaitStart < 3.5 do
        if isFlightAborted then return false end
        M.syncPose(st)
        flightSleep(0.15, 1.0, st.y, st.x, st.z)
    end

    if not M.runAxisProbe(st) then return false end
    if not M.climbTo(160, 60, "phase1", 6, st) then
        -- phase1 timeout
        return false
    end

    local phase1TargetY = math.max(900, math.floor((startY or 0) + 900))
    if not M.climbTo(phase1TargetY, 120, "phase1b", 10, st) then
        return false
    end
    return true
end

function M.runPhase2(target, st)
    M.currentFlightPhase = "PHASE2"
    M.sendStatus("PHASE2", "boost")
    term.setTextColor(colors.yellow)
    print("\n[PHASE 2] POWERED BOOST...")

    local curX, curY, curZ = st.x, st.y, st.z
    local rangeToTarget = math.sqrt((target.x - (curX or 0)) ^ 2 + (target.z - (curZ or 0)) ^ 2)

    local phase2Start = nowSec()
    local bestDist = rangeToTarget
    local lastProgress = phase2Start
    local fellAt = nil

    while true do
        if isFlightAborted then return false end
        refreshTickPhysics(true)
        local gx, gy, gz = currentPos()
        if gx and gz then
            curX, curY, curZ = gx, gy, gz
        elseif gy then
            curY = gy
        end
        st.x, st.y, st.z = curX, curY, curZ

        local toX, toZ = target.x - (curX or 0), target.z - (curZ or 0)
        local distXZ = math.sqrt(toX * toX + toZ * toZ)
        local vy, vx, vz = subVelY()

        term.setCursorPos(1, 14)
        term.setTextColor(colors.white)
        print(string.format("Dist: %dm | Alt: Y=%d | Vy: %d ",
            math.floor(distXZ), math.floor(curY or 270), math.floor(vy or 0)))

        local fuelNowMb = fuelNow()
        local hAbove = (curY or 0) - (target.y or 70)
        local vhNow = math.sqrt((vx or 0) ^ 2 + (vz or 0) ^ 2)
        if distXZ <= COMMIT_DIST and vhNow <= COMMIT_VH and hAbove >= COMMIT_H then
            break
        end

        local _, uyCur, _ = worldUp()
        if (vy and vy < (VY_MIN - 15)) or (uyCur and uyCur < 0.15) then
            fellAt = fellAt or nowSec()
            if nowSec() - fellAt > 1.5 then
                break
            end
        else
            fellAt = nil
        end

        if hAbove <= 12 then
            break
        end
        if fuelNowMb and fuelNowMb < 500 then
            break
        end
        if nowSec() - phase2Start > 600 then
            break
        end
        if (curY or 0) >= CLIMB_CAP then
            break
        end

        if distXZ < bestDist - 1 then
            bestDist = distXZ
            lastProgress = nowSec()
        end
        if nowSec() - lastProgress > M.STALL_GRACE then
            break
        end

        local tx, tz = guidanceStep(target, curX or 0, curY or 0, curZ or 0, vx, vz, "boost")
        local throttle = boostVertical(target, curY or 0, vy, tx, tz, distXZ)
        M.steerToTilt(tx, tz, throttle)

        flightSleep(0.10, throttle, curY, curX, curZ)
    end
    return true
end

function M.runPhase3(target, st)
    M.currentFlightPhase = "PHASE3"
    M.sendStatus("PHASE3", "dive")
    term.setTextColor(colors.red)
    print("\n[PHASE 3] NOSE-DOWN FALL!")

    refreshTickPhysics(true)
    local curX, curY, curZ = st.x, st.y, st.z

    if (curY or 0) <= (target.y or 70) + 12 then
        return
    end

    setAllPower(0.0)
    local coastStart = nowSec()
    while (subVelY() or 0) > 0.5 do
        if isFlightAborted then return end
        if nowSec() - coastStart > M.COAST_MAX then
            break
        end
        refreshTickPhysics(true)
        local gx, gy, gz = currentPos()
        if gx and gy and gz then curX, curY, curZ = gx, gy, gz end
        flightSleep(0.1, 0.0, curY, curX, curZ)
    end

    flipNoseDown(curY, curX, curZ)
    dampSpin(2.5, M.DAMP_THROTTLE, curY, curX, curZ)

    local plungeStart = nowSec()
    local lastRefix = nowSec()
    while true do
        if isFlightAborted then return end
        refreshTickPhysics(true)
        local gx, gy, gz = currentPos()
        local diveTh = DIVE_THROTTLE
        if gx and gy and gz then
            curX, curY, curZ = gx, gy, gz
            local dx, dz = target.x - curX, target.z - curZ
            local d = math.sqrt(dx * dx + dz * dz)
            local vy, vx, vz = subVelY()
            local nd = noseDownAmount()
            if nd < NOSE_DOWN_MIN and nowSec() - lastRefix > 6 then
                lastRefix = nowSec()
                flipNoseDown(curY, curX, curZ)
                diveTh = diveThrottle(vy)
            else
                local _, thUsed = M.steerDive(target, curX, curY, curZ, vx, vz, vy)
                diveTh = thUsed or diveThrottle(vy)
            end

            if curY <= (target.y or 70) + 12 then
                term.setTextColor(colors.red)
                print("\n>>> IMPACT IMMINENT <<<")
                M.sendStatus("IMPACT", string.format("dist=%dm nd=%.2f", math.floor(d), noseDownAmount()))
                break
            end
        end
        if nowSec() - plungeStart > 180 then
            M.sendStatus("TIMEOUT", "phase3")
            break
        end
        flightSleep(0.1, diveTh, curY, curX, curZ)
    end
end

local function executeFlight(target)
    refreshPhysicsGlobals()
    isFlightAborted = false
    M.currentFlightTarget = target
    M.currentFlightPhase = "PHASE1"
    M.resetTickCache()
    resetAxisSignSearch()

    term.clear()
    term.setCursorPos(1, 1)
    term.setTextColor(colors.red)
    print("=== LAUNCH SEQUENCE INITIATED ===")
    term.setTextColor(colors.yellow)
    print(string.format("Target: X:%d Y:%d Z:%d", target.x, target.y or 70, target.z))
    print("Guidance: EMPIRICAL DUAL-AXIS AUTO")

    M.sendStatus("PHASE1", "ignition")

    local st = { x = 0, y = 0, z = 0 }
    if M.runPhase1(target, st) and M.runPhase2(target, st) then
        M.runPhase3(target, st)
    end

    setAllPower(0.0)
    M.resetTickCache()
    M.currentFlightPhase = "IDLE"
    M.currentFlightTarget = nil
end

-- 14. STEALTH ANIMATION TICK
M.stealthPos = 1
M.stealthDir = 1
M.trackWidth = 12

function M.renderBeacon()
    local w, h = term.getSize()
    local cy = math.floor(h / 2)
    local cx = math.max(1, math.floor((w - (M.trackWidth + 4)) / 2))

    term.setCursorBlink(false)
    term.setCursorPos(cx, cy)
    term.setTextColor(colors.gray)
    term.write("[ ")

    for i = 1, M.trackWidth do
        if i == M.stealthPos then
            term.setTextColor(colors.white)
            term.write("*")
        else
            term.setTextColor(colors.black)
            term.write(".")
        end
    end

    term.setTextColor(colors.gray)
    term.write(" ]")

    M.stealthPos = M.stealthPos + M.stealthDir
    if M.stealthPos > M.trackWidth then
        M.stealthPos = M.trackWidth - 1
        M.stealthDir = -1
    elseif M.stealthPos < 1 then
        M.stealthPos = 2
        M.stealthDir = 1
    end
end
-- 14c. STEALTH MODE
-- The running dot is the whole point: anyone looking at the craft sees only a
-- blinking cursor and learns nothing about mass, fuel or targets. Every real
-- reading is behind the password on the ENTER screen. Do NOT add text here —
-- the emptiness is the feature.
local function drawStealth()
    term.clear()
    term.setTextColor(colors.black)
    term.setBackgroundColor(colors.black)
end
-- ====================================================================
--   MAIN AUTOPILOT DAEMON LOOP
-- ====================================================================
setAllPower(0.0)
drawStealth()
local beaconTimer = os.startTimer(0.2)
local lastBeaconTick = nowSec()
local lastAbortHandled = 0

local function rearmBeaconTimer()
    local now = nowSec()
    if now - lastBeaconTick >= 0.2 then
        M.renderBeacon()
        lastBeaconTick = now
    end
    if os.cancelTimer and beaconTimer ~= nil then
        pcall(os.cancelTimer, beaconTimer)
    end
    beaconTimer = os.startTimer(0.2)
end

while true do
    local activeCh, secLeft = updateHoppingChannels()
    local event, p1, p2, p3, p4, p5 = rawPull()

    if event == "timer" and p1 == beaconTimer then
        M.renderBeacon()
        lastBeaconTick = nowSec()
        beaconTimer = os.startTimer(0.2)

    elseif event == "modem_message" then
        local side, channel, replyPort, msg = p1, p2, p3, p4
        if (channel == activeCh or M.openChannels[channel]) and type(msg) == "table" and msg.protocol == "MESH_GPS_SECURE" then
            if msg.auth == config.passwordHash then
                local MY_ID = os.getComputerID and os.getComputerID() or 0
                local addressedToMe = (msg.targetId == nil) or (msg.targetId == 0)
                    or (msg.targetId == MY_ID)

                if msg.cmd == "MISSILE_PING" and replyPort then
                    local okR, isReady, readyReason, twr = pcall(computeReadiness)
                    if not okR then
                        isReady, readyReason, twr = false, "probe_err", nil
                    end
                    local reply = {
                        protocol = "MESH_GPS_SECURE",
                        cmd = "MISSILE_PONG",
                        auth = config.passwordHash,
                        id = MY_ID,
                        name = config.callsign or ("MSL-" .. tostring(MY_ID)),
                        status = isReady and "ARMED" or "NOT_READY",
                        engines = M.scanEngines(),
                        ready = isReady,
                        readyReason = readyReason,
                        twr = twr and tonumber(string.format("%.2f", twr)) or nil,
                        mass = subMass(),
                        fuel = fuelNow(),
                        armed = config.target ~= nil,
                    }
                    pcall(modem.transmit, replyPort, activeCh, reply)
                    rearmBeaconTimer()

                elseif msg.cmd == "MISSILE_ARM" and msg.target then
                    if addressedToMe then
                        config.target = msg.target
                        M.saveConfig()
                    end
                    rearmBeaconTimer()

                elseif msg.cmd == "MISSILE_ABORT" then
                    if not addressedToMe then
                        -- ABORT for another missile ignored
                    else
                        -- MISSILE_ABORT on ground - engines idle, ignored
                        setAllPower(0.0)
                        isFlightAborted = true
                        local now = nowSec()
                        if now - lastAbortHandled > 5 then
                            lastAbortHandled = now
                        end
                    end
                    rearmBeaconTimer()

                elseif msg.cmd == "MISSILE_LAUNCH" and msg.target then
                    if not addressedToMe then
                        -- LAUNCH for id=%s ignored
                    else
                        config.target = msg.target
                        M.saveConfig()
                        if replyPort then
                            local ack = {
                                protocol = "MESH_GPS_SECURE",
                                cmd = "MISSILE_LAUNCH_ACK",
                                auth = config.passwordHash,
                                id = MY_ID,
                                status = "AIRBORNE",
                                target = msg.target
                            }
                            pcall(modem.transmit, replyPort, activeCh, ack)
                        end
                        local okRun, runErr = xpcall(function()
                            executeFlight(msg.target)
                        end, function(err)
                            return debug and debug.traceback and debug.traceback(err, 2) or tostring(err)
                        end)
                        if not okRun then
                            setAllPower(0.0)
                            M.resetTickCache()
                            M.currentFlightPhase = "IDLE"
                            M.currentFlightTarget = nil
                            M.sendStatus("CRASH", tostring(runErr))
                        end
                        -- v1.5.1: do NOT break out of the main loop here.
                        setAllPower(0.0)
                        M.resetTickCache()
                        isFlightAborted = false
                        drawStealth()
                        beaconTimer = os.startTimer(0.2)
                        lastBeaconTick = nowSec()
                        -- flight program finished - standby, modem listening
                    end
                end
            end
        end
        if nowSec() - lastBeaconTick >= 0.35 then
            rearmBeaconTimer()
        end

    elseif event == "terminate" then
        if nowSec() - lastBeaconTick >= 0.35 then
            rearmBeaconTimer()
        end
    else
        if nowSec() - lastBeaconTick >= 0.35 then
            rearmBeaconTimer()
        end
    end
end
