-- t16_trajectory.lua
-- Measure the shell instead of trusting the data files. FIRES ONE SHOT.
--
-- t15 aims with gravity -0.025 and drag 0.01, taken from the mod's own json,
-- and the shell still lands well low. Rather than tune a constant by feel,
-- this records what the shell actually does and solves for the real numbers.
--
-- The radar reports every track with a position and a velocity, and refreshes
-- every 5 ticks. The shell shows up as category PROJECTILE. So from two
-- samples of the same shell:
--
--   horizontal velocity decays as   vx' = vx * (1 - drag)^dt
--       -> drag = 1 - (vx2 / vx1)^(1/dt)
--
--   vertical velocity decays and is pulled down
--       vy' = vy*(1-drag)^dt - g * (1 - (1-drag)^dt) / drag
--       -> g = (vy1*(1-drag)^dt - vy2) * drag / (1 - (1-drag)^dt)
--
-- and the height the shell had when it crossed the target's horizontal
-- distance says, in blocks, exactly how low the aim was.
--
-- Everything is written to the results file. Read that, not the screen.

local RESULTS = "test_results.txt"

local V0 = 7.520          -- from the t14 calibration, used to aim this shot
local DRAG = 0.01         -- assumed for the aim, measured from the recording
local GRAV = 0.025        -- assumed for the aim, measured from the recording
local MUZZLE_FWD = 1.5
local MUZZLE_UP = 2.5     -- the mod's solver starts at mount.getBlockPos().above(2).getCenter()
local SCAN_LAG = 3
local PITCH_SIGN = 1      -- confirmed in game: a positive pitch raises the barrel

local function ts()
    local ok, s = pcall(os.date, "%Y-%m-%d %H:%M:%S")
    return ok and s or ("t=" .. tostring(math.floor(os.clock())))
end

local function log(line)
    local f = fs.open(RESULTS, "a")
    if f then f.writeLine(line) f.close() end
end

local function num(v, d)
    if type(v) == "number" then return ("%." .. (d or 2) .. "f"):format(v) end
    return tostring(v)
end

local function short(etype)
    return tostring(etype or "?"):match("([^%.]+)$") or "?"
end

local function norm180(a)
    a = a % 360
    if a > 180 then a = a - 360 end
    return a
end

local atan2 = math.atan2 or function(y, x)
    if x > 0 then return math.atan(y / x) end
    if x < 0 and y >= 0 then return math.atan(y / x) + math.pi end
    if x < 0 and y < 0 then return math.atan(y / x) - math.pi end
    if x == 0 and y > 0 then return math.pi / 2 end
    if x == 0 and y < 0 then return -math.pi / 2 end
    return 0
end

--------------------------------------------------------------------------
-- hardware
--------------------------------------------------------------------------

local radars = {}
for _, n in ipairs(peripheral.getNames()) do
    local methods = peripheral.getMethods(n) or {}
    for _, m in ipairs(methods) do
        if m == "getTracks" then
            radars[#radars + 1] = { name = n, dev = peripheral.wrap(n) }
            break
        end
    end
end

local mount = peripheral.find("cannon_mount")
    or peripheral.find("fixed_mount")
    or peripheral.find("compact_mount")

print("=== T16 trajectory measurement ===")
print("")

if #radars == 0 then print("No radar. Aborting.") return end
if not mount then print("No mount. Aborting.") return end

local _, mx = pcall(mount.getX)
local _, my = pcall(mount.getY)
local _, mz = pcall(mount.getZ)
local _, mdir = pcall(mount.getDirection)
if type(mx) ~= "number" then print("No mount position.") return end

print(("mount (%s,%s,%s) facing %s, radars %d")
    :format(num(mx, 0), num(my, 0), num(mz, 0), tostring(mdir), #radars))
log(("[%s] T16 start mount=(%s,%s,%s) facing=%s radars=%d")
    :format(ts(), num(mx, 1), num(my, 1), num(mz, 1), tostring(mdir), #radars))

--------------------------------------------------------------------------
-- tracks
--------------------------------------------------------------------------

local function allTracks()
    local map = {}
    for _, r in ipairs(radars) do
        local ok, tracks = pcall(r.dev.getTracks)
        if ok and type(tracks) == "table" then
            for _, t in ipairs(tracks) do
                local id = tostring(t.id)
                if not map[id] and t.position then
                    map[id] = {
                        id = id, etype = t.entityType, category = t.category,
                        pos = t.position,
                        vel = t.velocity or { x = 0, y = 0, z = 0 },
                        scanned = t.scannedTime,
                    }
                end
            end
        end
    end
    return map
end

local before = allTracks()

local list = {}
for id, t in pairs(before) do
    local vx, vy, vz = t.vel.x or 0, t.vel.y or 0, t.vel.z or 0
    local speed = math.sqrt(vx * vx + vy * vy + vz * vz)
    local dx, dy, dz = t.pos.x - mx, t.pos.y - my, t.pos.z - mz
    -- skip the radar platforms themselves, they sit right next to a radar
    local keep = true
    if speed < 0.05 then
        for _, r in ipairs(radars) do
            local ok, p = pcall(r.dev.getPosition)
            if ok and type(p) == "table" then
                local ddx, ddy, ddz = t.pos.x - p.x, t.pos.y - p.y, t.pos.z - p.z
                if ddx * ddx + ddy * ddy + ddz * ddz <= 25 then keep = false end
            end
        end
    end
    if keep then
        list[#list + 1] = {
            id = id, etype = t.etype, category = t.category,
            pos = t.pos, vel = t.vel, scanned = t.scanned, speed = speed,
            range = math.sqrt(dx * dx + dy * dy + dz * dz),
        }
    end
end

table.sort(list, function(a, b)
    local am, bm = a.speed >= 0.05, b.speed >= 0.05
    if am ~= bm then return am end
    return a.range < b.range
end)

if #list == 0 then print("No track to shoot at.") return end

print("--- targets ---")
for i = 1, math.min(#list, 9) do
    local t = list[i]
    print(("%2d. %-16s %-4s r=%-6s v=%s")
        :format(i, short(t.etype), tostring(t.category):sub(1, 4),
            num(t.range, 1), num(t.speed, 2)))
end

print("")
write("Pick a target (0 to cancel): ")
local pick = tonumber(read() or "")
if not pick or pick < 1 or pick > math.min(#list, 9) then
    print("Cancelled.")
    return
end
local target = list[pick]

log(("[%s] T16 target=%s cat=%s pos=(%s,%s,%s) vel=(%s,%s,%s) scan=%s")
    :format(ts(), short(target.etype), tostring(target.category),
        num(target.pos.x, 2), num(target.pos.y, 2), num(target.pos.z, 2),
        num(target.vel.x or 0, 3), num(target.vel.y or 0, 3), num(target.vel.z or 0, 3),
        tostring(target.scanned)))

--------------------------------------------------------------------------
-- aim, same solver as t15
--------------------------------------------------------------------------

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

local sx, sy, sz = mx, my, mz
local yaw, pitch, t1
for _ = 1, 3 do
    local lead = (t1 or 0) + SCAN_LAG
    local ax = target.pos.x + (target.vel.x or 0) * lead
    local ay = target.pos.y + (target.vel.y or 0) * lead
    local az = target.pos.z + (target.vel.z or 0) * lead
    local vx, vz = ax - sx, az - sz
    local R = math.sqrt(vx * vx + vz * vz)
    yaw = norm180(math.deg(atan2(-vx, vz)))
    local solved, t = solvePitch(R, ay - sy)
    if not solved then print("Out of range.") return end
    pitch, t1 = solved, t
    local ry2, rp = math.rad(yaw), math.rad(pitch)
    local c = math.cos(rp)
    sx = mx + MUZZLE_FWD * (-math.sin(ry2)) * c
    sy = my + MUZZLE_FWD * math.sin(rp) + MUZZLE_UP
    sz = mz + MUZZLE_FWD * math.cos(ry2) * c
end

local mountPitch = pitch * PITCH_SIGN

print("")
print(("range %s, flight %s ticks"):format(num(t1, 1), num(t1, 1)))
print(("aim yaw=%s pitch=%s"):format(num(yaw, 2), num(mountPitch, 2)))

log(("[%s] T16 aim yaw=%s pitch=%s pitch_above_horizontal=%s t=%s")
    :format(ts(), num(yaw, 3), num(mountPitch, 3), num(pitch, 3), num(t1, 2)))

--------------------------------------------------------------------------
-- fire
--------------------------------------------------------------------------

local _, run = pcall(mount.isRunning)
if not run then
    print("Mount is not assembled. Aborting.")
    return
end

pcall(mount.setYaw, yaw)
pcall(mount.setPitch, mountPitch)
sleep(0.4)

local _, ry = pcall(mount.getYaw)
local _, rp = pcall(mount.getPitch)
print(("readback yaw=%s pitch=%s"):format(num(ry, 2), num(rp, 2)))
log(("[%s] T16 readback yaw=%s pitch=%s"):format(ts(), num(ry, 3), num(rp, 3)))

print("")
print("FIRES 1 SHOT.")
write("Fire? (y/n) ")
if (read() or ""):lower():sub(1, 1) ~= "y" then
    print("Cancelled.")
    return
end

local okFire = pcall(mount.fire)
log(("[%s] T16 fire ok=%s"):format(ts(), tostring(okFire)))

--------------------------------------------------------------------------
-- record the shell
--------------------------------------------------------------------------
--
-- Two hard facts decide how this loop has to be written.
--
-- 1. One getTracks() costs roughly a tick, so all 8 radars in one pass take
--    about 0.45 s of wall clock. The shell only lives 14 ticks, which is
--    0.7 s. Polling every radar on every pass leaves 1 or 2 samples of the
--    flight, which is not enough to fit anything.
--    So poll ONE radar per pass, round robin. A pass costs about 0.06 s and
--    every radar still gets scanned many times over the window.
--
-- 2. os.clock() is not reliable as a wall clock here. os.epoch("utc") is
--    milliseconds since the epoch and always works.
--
-- Do NOT key the samples by track id. The radar hands out a fresh id on every
-- rescan, so one shell comes back as a string of ids with a single sample
-- each. Collect every PROJECTILE sample and sort by scan time instead.

local function nowMs()
    local ok, v = pcall(os.epoch, "utc")
    if ok and type(v) == "number" then return v end
    return math.floor(os.clock() * 1000)
end

local samples = {}
local t0 = nowMs()
local WINDOW = 20000       -- milliseconds to watch for the shell

print("")
print(("Recording for %d s, one radar per pass, %d radars in rotation.")
    :format(WINDOW / 1000, #radars))
print("Progress prints every 2 s. It has not frozen.")

local pass, lastPrint, rr = 0, 0, 0
while nowMs() - t0 < WINDOW do
    pass = pass + 1
    rr = rr % #radars + 1
    local r = radars[rr]

    local ok, tracks = pcall(r.dev.getTracks)
    local found = 0
    if ok and type(tracks) == "table" then
        for _, t in ipairs(tracks) do
            if tostring(t.category) == "PROJECTILE" and t.position then
                found = found + 1
                local sc = t.scannedTime
                local px, py, pz = t.position.x, t.position.y, t.position.z
                local dup = false
                for _, s in ipairs(samples) do
                    if s.scanned == sc and s.x == px and s.z == pz then
                        dup = true
                        break
                    end
                end
                if not dup then
                    samples[#samples + 1] = {
                        radar = r.name,
                        scanned = sc,
                        clock = (nowMs() - t0) / 1000,
                        x = px, y = py, z = pz,
                        vx = (t.velocity and t.velocity.x) or 0,
                        vy = (t.velocity and t.velocity.y) or 0,
                        vz = (t.velocity and t.velocity.z) or 0,
                    }
                end
            end
        end
    end

    local el = nowMs() - t0
    if el - lastPrint >= 2000 then
        lastPrint = el
        print(("  %2.0f s, pass %d, %d samples, %d shells visible")
            :format(el / 1000, pass, #samples, found))
    end
end

print(("done, %d passes, %d shell samples"):format(pass, #samples))

if #samples == 0 then
    print("")
    print("No PROJECTILE track appeared. The radar never saw the shell.")
    print("Move the target so the flight passes inside the radar view.")
    log(("[%s] T16 no shell track, passes=%d"):format(ts(), pass))
    return
end

-- Sort by scan time, then keep the chain that actually belongs to one shell.
-- Consecutive samples must be close together in space; anything that jumps is
-- a different projectile (shrapnel from a previous shot, or a stray).
table.sort(samples, function(a, b)
    if type(a.scanned) == "number" and type(b.scanned) == "number"
        and a.scanned ~= b.scanned then
        return a.scanned < b.scanned
    end
    return a.clock < b.clock
end)

local chain = {}
for _, v in ipairs(samples) do
    local last = chain[#chain]
    if not last then
        chain[1] = v
    else
        local dt = (type(v.scanned) == "number" and type(last.scanned) == "number")
            and (v.scanned - last.scanned) or (v.clock - last.clock) * 20
        local gap = math.sqrt((v.x - last.x) ^ 2 + (v.y - last.y) ^ 2 + (v.z - last.z) ^ 2)
        -- a shell does at most ~8 blocks per tick, allow generous slack
        if dt > 0 and dt < 40 and gap < 8 * dt + 4 then
            chain[#chain + 1] = v
        end
    end
end

local s = chain
print(("%d shell samples collected, %d form one flight"):format(#samples, #s))

if #s < 2 then
    print("")
    print("Not enough samples to measure the flight. The radar only caught")
    print("the shell once, or it never left the scan volume.")
    for i, v in ipairs(samples) do
        log(("[%s] T16 only sample %d scan=%s pos=(%s,%s,%s) vel=(%s,%s,%s)")
            :format(ts(), i, tostring(v.scanned), num(v.x, 3), num(v.y, 3),
                num(v.z, 3), num(v.vx, 4), num(v.vy, 4), num(v.vz, 4)))
    end
    return
end

-- dump every sample, this is the raw evidence
for i, v in ipairs(s) do
    log(("[%s] T16 s%d scan=%s t=%s pos=(%s,%s,%s) vel=(%s,%s,%s)")
        :format(ts(), i, tostring(v.scanned), num(v.clock, 3),
            num(v.x, 3), num(v.y, 3), num(v.z, 3),
            num(v.vx, 4), num(v.vy, 4), num(v.vz, 4)))
end

--------------------------------------------------------------------------
-- solve for the real drag and gravity
--------------------------------------------------------------------------

local bestD, bestG, bestN = nil, nil, 0

-- average the per-tick decay over every pair of consecutive samples
local dSum, dN = 0, 0
local gSum, gN = 0, 0

for i = 2, #s do
    local a, b = s[i - 1], s[i]
    local dt = nil
    if type(a.scanned) == "number" and type(b.scanned) == "number"
        and b.scanned > a.scanned then
        dt = b.scanned - a.scanned
    else
        dt = (b.clock - a.clock) * 20
    end
    if dt and dt >= 1 and dt <= 40 then
        -- horizontal speed, the direction never bends so use the magnitude
        local ha = math.sqrt(a.vx * a.vx + a.vz * a.vz)
        local hb = math.sqrt(b.vx * b.vx + b.vz * b.vz)
        if ha > 0.5 and hb > 0.5 then
            local d = 1 - (hb / ha) ^ (1 / dt)
            if d > 0 and d < 0.5 then
                dSum = dSum + d
                dN = dN + 1
            end
        end
        -- vertical: solve g from vy2 = vy1*k - g*(1-k)/drag, k = (1-drag)^dt
        if dN > 0 then
            local drag = dSum / dN
            if drag > 1e-6 then
                local k = (1 - drag) ^ dt
                local g = (a.vy * k - b.vy) * drag / (1 - k)
                if g > -1 and g < 1 then
                    gSum = gSum + g
                    gN = gN + 1
                end
            end
        end
    end
end

if dN > 0 then bestD = dSum / dN end
if gN > 0 then bestG = gSum / gN end
bestN = dN

print("")
if bestD then
    print(("measured drag = %s per tick (%d pairs)"):format(num(bestD, 5), bestN))
    log(("[%s] T16 measured drag=%s pairs=%d"):format(ts(), num(bestD, 5), bestN))
else
    print("drag: not enough samples")
end
if bestG then
    print(("measured gravity = %s b/tick^2"):format(num(bestG, 5)))
    log(("[%s] T16 measured gravity=%s pairs=%d"):format(ts(), num(bestG, 5), gN))
else
    print("gravity: not enough samples")
end

--------------------------------------------------------------------------
-- how low did it cross the target's distance
--------------------------------------------------------------------------

-- horizontal distance of the target from the muzzle, the same line the shot
-- was aimed along
local tvx = target.pos.x - mx
local tvz = target.pos.z - mz
local trange = math.sqrt(tvx * tvx + tvz * tvz)
local ux, uz = tvx / trange, tvz / trange

local bestSample, bestErr = nil, 1e9
for _, v in ipairs(s) do
    local px, pz = v.x - mx, v.z - mz
    local along = px * ux + pz * uz
    local err = math.abs(along - trange)
    if err < bestErr then bestSample, bestErr = v, err end
end

if bestSample then
    local targetY = target.pos.y + (target.vel.y or 0) * t1
    local dy = bestSample.y - targetY
    print("")
    print(("at the target's distance the shell was %s blocks %s")
        :format(num(math.abs(dy), 2), dy < 0 and "LOW" or "HIGH"))
    log(("[%s] T16 crossing shell_y=%s target_y=%s delta=%s along_err=%s")
        :format(ts(), num(bestSample.y, 3), num(targetY, 3),
            num(dy, 3), num(bestErr, 3)))
end

-- first sample: is the muzzle where the solver thinks it is
local first = s[1]
if first then
    local dy0 = first.y - (my + MUZZLE_UP)
    print(("first sample is %s blocks %s the assumed muzzle height")
        :format(num(math.abs(dy0), 2), dy0 < 0 and "below" or "above"))
    log(("[%s] T16 muzzle_check assumed_y=%s first_y=%s delta=%s")
        :format(ts(), num(my + MUZZLE_UP, 3), num(first.y, 3), num(dy0, 3)))
end

--------------------------------------------------------------------------
-- where the barrel really pointed
--------------------------------------------------------------------------
--
-- The velocity of the shell on its first sample is the barrel direction. The
-- azimuth of that vector against the commanded yaw is the answer to "the
-- barrel points off the target", in degrees, measured rather than guessed.
--
--   heading = atan2(-vx, vz)      MC convention, 0 = +z, 90 = -x
--   yaw_error = heading - commanded_yaw
--
-- A constant yaw_error that does not change with the target is an offset in
-- how the mount reads cannonYaw. Put it in YAW_OFFSET in t15.

if first then
    local h = math.sqrt(first.vx * first.vx + first.vz * first.vz)
    if h > 0.2 then
        local heading = norm180(math.deg(atan2(-first.vx, first.vz)))
        local yawErr = norm180(heading - yaw)
        local pitchActual = math.deg(atan2(first.vy, h))

        print("")
        print(("commanded yaw %s, barrel actually %s")
            :format(num(yaw, 2), num(heading, 2)))
        print(("YAW ERROR %s degrees"):format(num(yawErr, 2)))
        print(("commanded pitch %s, barrel actually %s, PITCH ERROR %s")
            :format(num(mountPitch, 2), num(pitchActual, 2),
                num(pitchActual - mountPitch, 2)))

        log(("[%s] T16 heading commanded_yaw=%s actual_yaw=%s yaw_error=%s "
            .. "commanded_pitch=%s actual_pitch=%s pitch_error=%s")
            :format(ts(), num(yaw, 3), num(heading, 3), num(yawErr, 3),
                num(mountPitch, 3), num(pitchActual, 3),
                num(pitchActual - mountPitch, 3)))

        -- straight line distance the yaw error puts the shell off at range
        local off = trange * math.tan(math.rad(yawErr))
        print(("at %s blocks that is %s blocks to the side")
            :format(num(trange, 0), num(math.abs(off), 2)))
    else
        print("")
        print("First sample has no usable horizontal speed, cannot read heading.")
    end
end

print("")
print("Raw samples written to " .. RESULTS)
