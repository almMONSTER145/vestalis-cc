-- t17_track.lua
-- Live tracking with lead. FIRES REAL SHOTS, repeatedly.
--
-- Difference from t15: t15 fires one shot at a target that is expected to keep
-- a straight line. This keeps re-reading the target while it moves, re-aims,
-- and fires as fast as the gun allows. Pick yourself as the target, run around,
-- and the log tells you how far off each shot was.
--
-- HOW THE LEAD IS SCORED
--
-- Not by watching for a hit. The gun reports ok=true even with an empty breech,
-- and the radar loses the shell after a couple of scans, so "did it hit" cannot
-- be read from the API. Instead every shot schedules a check: at the moment the
-- shell should arrive, the target's actual position is read again and compared
-- with the aim point that was predicted. The difference, in blocks, is the lead
-- error. Small numbers mean the maths is right, and it is visible whether a
-- miss was a bad lead or just a bad line.
--
-- HOW THE TRACK AGE IS MEASURED
--
-- A radar rescans every 5 ticks, so a track is already some ticks old when it
-- comes back. Guessing that number was a source of error before. Here it is
-- measured:
--
--   os.clock() in CC advances one tick at a time (it is clock * 0.05), so it
--   is a monotonic game tick counter. scannedTime is the same game clock, read
--   when the radar scanned. So
--
--       offset = myTick - scannedTime       (constant, once measured)
--       age    = myTick - offset - scannedTime
--
--   offset is found by watching for scannedTime to change: a change means a
--   scan just finished, so myTick then is the scan moment plus at most one
--   poll interval. The smallest such difference is the best estimate.
--
-- Physics and the pitch solver are the same as t15, already confirmed against
-- the mod's own bytecode and against a measured shot.

local RESULTS = "test_results.txt"

-- calibration ---------------------------------------------------------------
local V0 = 7.520          -- muzzle speed, blocks per tick
local DRAG = 0.01         -- per tick multiplier is (1 - DRAG)
local GRAV = 0.025        -- shell gravity, blocks per tick^2
local PITCH_TRIM = 0.0    -- degrees, last resort
local MUZZLE_FWD = 1.5
local MUZZLE_UP = 2.5     -- the mod's solver starts at mount.getBlockPos().above(2)
local FALLBACK_LAG = 3    -- used only until the real age is measured

-- behaviour -----------------------------------------------------------------
local RUN_SECONDS = 40    -- how long to keep tracking and firing
local MIN_RANGE = 8       -- closer than this there is no lead to speak of
local MAX_RANGE = 200
local FIRE_COOLDOWN = 6   -- ticks between shots, the gun allows 14 per 20
local SWEEP_EVERY = 60    -- ticks between full radar sweeps when the target is lost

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

-- monotonic game tick counter
local function tick()
    return os.clock() * 20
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

print("=== T17 live tracking ===")
print("")

if #radars == 0 then print("No radar. Aborting.") return end
if not mount then print("No mount. Aborting.") return end

local _, mx = pcall(mount.getX)
local _, my = pcall(mount.getY)
local _, mz = pcall(mount.getZ)
if type(mx) ~= "number" then print("No mount position.") return end

local _, run = pcall(mount.isRunning)
if not run then
    print("The mount is not assembled. Assemble the cannon first.")
    return
end

print(("mount (%s,%s,%s), radars %d"):format(num(mx, 0), num(my, 0), num(mz, 0), #radars))

--------------------------------------------------------------------------
-- read tracks from one radar, and time the read
--------------------------------------------------------------------------

local function readOne(r)
    local ok, tracks = pcall(r.dev.getTracks)
    if not ok or type(tracks) ~= "table" then return nil end
    return tracks
end

-- a full sweep over every radar is slow, roughly half a second for 8 of them,
-- which is longer than a short flight. One radar is enough once the target is
-- known, so the sweep is only used to find the target again after losing it.
--
-- Everything here returns tracks in the radar's own shape, so the rest of the
-- program does not care which radar a track came from:
--   { position, velocity, category, entityType, scannedTime, id }
local function sweep()
    local out = {}
    for _, r in ipairs(radars) do
        local tracks = readOne(r)
        if tracks then
            for _, t in ipairs(tracks) do
                if t.position then
                    t._radar = r
                    out[#out + 1] = t
                end
            end
        end
    end
    return out
end

--------------------------------------------------------------------------
-- pick the target
--------------------------------------------------------------------------

local before = sweep()

local list = {}
for _, t in ipairs(before) do
    local vx = (t.velocity and t.velocity.x) or 0
    local vy = (t.velocity and t.velocity.y) or 0
    local vz = (t.velocity and t.velocity.z) or 0
    local speed = math.sqrt(vx * vx + vy * vy + vz * vz)
    local dx = t.position.x - mx
    local dy = t.position.y - my
    local dz = t.position.z - mz
    local range = math.sqrt(dx * dx + dy * dy + dz * dz)
    -- drop the radar platforms: they sit at a radar's own position
    local keep = true
    if speed < 0.05 then
        for _, r in ipairs(radars) do
            local ok, p = pcall(r.dev.getPosition)
            if ok and type(p) == "table" then
                local ddx = t.position.x - p.x
                local ddy = t.position.y - p.y
                local ddz = t.position.z - p.z
                if ddx * ddx + ddy * ddy + ddz * ddz <= 25 then keep = false end
            end
        end
    end
    if keep and range >= MIN_RANGE and range <= MAX_RANGE then
        list[#list + 1] = {
            track = t, etype = tostring(t.entityType), speed = speed, range = range,
        }
    end
end

table.sort(list, function(a, b)
    local am, bm = a.speed >= 0.05, b.speed >= 0.05
    if am ~= bm then return am end
    return a.range < b.range
end)

if #list == 0 then
    print("No usable track. Put the target in view and try again.")
    return
end

print("--- targets ---")
for i = 1, math.min(#list, 9) do
    local t = list[i]
    print(("%2d. %-16s %-4s r=%-6s v=%s")
        :format(i, short(t.etype), tostring(t.track.category):sub(1, 4),
            num(t.range, 1), num(t.speed, 2)))
end

print("")
write("Pick a target (0 to cancel): ")
local pick = tonumber(read() or "")
if not pick or pick < 1 or pick > math.min(#list, 9) then
    print("Cancelled.")
    return
end

local chosen = list[pick]
local etype = chosen.etype
-- follow the radar that reported it, it is the one most likely to keep seeing
-- it as the target moves
local watch = chosen.track._radar or radars[1]

print(("following %s on %s"):format(short(etype), watch.name))
log(("[%s] T17 start mount=(%s,%s,%s) target=%s radar=%s")
    :format(ts(), num(mx, 1), num(my, 1), num(mz, 1), short(etype), watch.name))

--------------------------------------------------------------------------
-- measure the scan age
--------------------------------------------------------------------------
--
-- os.clock() counts ticks. scannedTime is the game tick of the scan. The offset
-- between the two is constant, and the smallest (myTick - scannedTime) seen
-- right after a fresh scan is the best estimate of it.

local lastScanned, offset = nil, nil
local calibUntil = tick() + 40

print("")
print("Measuring the radar scan age, hold still for 2 s...")

while tick() < calibUntil do
    local tracks = readOne(watch)
    if tracks then
        for _, t in ipairs(tracks) do
            local sc = t.scannedTime
            if type(sc) == "number" then
                if lastScanned == nil or sc > lastScanned then
                    lastScanned = sc
                    local d = tick() - sc
                    if offset == nil or d < offset then offset = d end
                end
            end
        end
    end
end

if offset then
    print(("scan age offset measured: %s ticks"):format(num(offset, 1)))
    log(("[%s] T17 scan offset=%s"):format(ts(), num(offset, 2)))
else
    print("Could not measure the offset, falling back to a guess.")
    offset = nil
end

local function trackAge(scanned)
    if type(scanned) ~= "number" then return FALLBACK_LAG end
    if offset then
        local age = tick() - offset - scanned
        if age < 0 then age = 0 end
        if age > 20 then age = 20 end
        return age
    end
    return FALLBACK_LAG
end

--------------------------------------------------------------------------
-- ballistics, the same solver as t15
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

-- Height rises with pitch only up to the angle of maximum range, then falls
-- again. At 183 blocks that peak is around 71 degrees, so a bisection over
-- [-60, 75] can straddle it and converge to the high lob instead of the flat
-- shot. That produced a shot aimed 120 blocks past the target.
--
-- So bisect only over the low arc, which was checked to be monotonic for every
-- range in use, and step upward explicitly when the target really is high.
local LOW_ARC_MAX = 35.0

local function solvePitch(R, dy)
    local lo, hi = -60.0, LOW_ARC_MAX
    local yLo = tickPlane(lo, R)
    while lo > -85 and yLo == nil do lo = lo + 5; yLo = tickPlane(lo, R) end
    if yLo == nil then return nil end
    local yHi = tickPlane(hi, R)
    while hi < 85 and yHi == nil do hi = hi - 5; yHi = tickPlane(hi, R) end
    if yHi == nil then return nil end

    -- target above the low arc can reach: walk up to the first pitch that
    -- clears it, and bisect there. Never past the peak, that is the lob.
    if dy > yHi then
        local prevP, prevY = hi, yHi
        local found = nil
        local p = hi
        while p < 80 do
            p = p + 1
            local y = tickPlane(p, R)
            if y and y >= dy then
                found = p
                break
            end
            if y then prevP, prevY = p, y end
        end
        if not found then return nil end
        lo, hi = prevP, found
    end

    for _ = 1, 40 do
        local mid = (lo + hi) / 2
        local y = tickPlane(mid, R)
        if y == nil then hi = mid elseif y < dy then lo = mid else hi = mid end
    end
    local p = (lo + hi) / 2
    local _, ticks = tickPlane(p, R)
    if not ticks or ticks > 120 then return nil end
    return p, ticks
end

-- returns yaw, pitch, flight ticks, aim point, and the muzzle it solved from
local function solveShot(t, age)
    local sx, sy, sz = mx, my + MUZZLE_UP, mz
    local yaw, pitch, t1
    local ax, ay, az
    for _ = 1, 3 do
        local lead = (t1 or 0) + age
        ax = t.pos.x + (t.vel.x or 0) * lead
        ay = t.pos.y + (t.vel.y or 0) * lead
        az = t.pos.z + (t.vel.z or 0) * lead
        local vx, vz = ax - sx, az - sz
        local R = math.sqrt(vx * vx + vz * vz)
        if R < 1 then return nil end
        yaw = norm180(math.deg(atan2(-vx, vz)))
        local solved, ticks = solvePitch(R, ay - sy)
        if not solved then return nil end
        pitch, t1 = solved, ticks
        local ry2, rp = math.rad(yaw), math.rad(pitch)
        local c = math.cos(rp)
        sx = mx + MUZZLE_FWD * (-math.sin(ry2)) * c
        sy = my + MUZZLE_UP + MUZZLE_FWD * math.sin(rp)
        sz = mz + MUZZLE_FWD * math.cos(ry2) * c
    end
    return yaw, pitch, t1, { x = ax, y = ay, z = az }, { x = sx, y = sy, z = sz }
end

--------------------------------------------------------------------------
-- follow the target
--------------------------------------------------------------------------

-- Re-identify the target after every rescan. The radar hands out a new id each
-- time, so identity has to come from the entity type plus being close to where
-- the target was last seen.
local function findTarget(tracks, etype, px, py, pz)
    local best, bestD = nil, 64      -- 8 blocks of slack per rescan
    for _, t in ipairs(tracks) do
        if t.position and tostring(t.entityType) == etype then
            local dx, dy, dz = t.position.x - px, t.position.y - py, t.position.z - pz
            local d = dx * dx + dy * dy + dz * dz
            if d < bestD then best, bestD = t, d end
        end
    end
    return best
end

local state = {
    pos = chosen.track.position,
    vel = chosen.track.velocity or { x = 0, y = 0, z = 0 },
    scanned = chosen.track.scannedTime,
}

local shots = {}      -- pending lead checks
local fired, lastFire = 0, -100
local stopAt = tick() + RUN_SECONDS * 20
local lastReport = 0
local lastSweep = -1000

print("")
print(("Tracking for %d s. Move around, the gun will follow."):format(RUN_SECONDS))
print("Each shot is scored by comparing the aim point with where you")
print("actually were when the shell arrived.")
print("")

while tick() < stopAt do
    local tracks = readOne(watch)
    local t = nil
    if tracks then
        t = findTarget(tracks, etype, state.pos.x, state.pos.y, state.pos.z)
    end

    -- Only sweep all radars occasionally. A full sweep costs about half a
    -- second, longer than a short flight, so doing it every pass would stall
    -- the tracking completely.
    local now0 = tick()
    if not t and now0 - lastSweep >= SWEEP_EVERY then
        lastSweep = now0
        local all = sweep()
        local best, bestD = nil, 400        -- 20 blocks of slack
        for _, v in ipairs(all) do
            if tostring(v.entityType) == etype then
                local dx = v.position.x - state.pos.x
                local dy = v.position.y - state.pos.y
                local dz = v.position.z - state.pos.z
                local d = dx * dx + dy * dy + dz * dz
                if d < bestD then best, bestD = v, d end
            end
        end
        if best then
            t = best
            watch = best._radar or watch
        end
    end

    if t then
        state.pos = t.position
        state.vel = t.velocity or { x = 0, y = 0, z = 0 }
        state.scanned = t.scannedTime
        state.fresh = true
    else
        -- The radar lost the target. Do not keep firing at the last known
        -- position: the target has moved and every shot would be wasted.
        state.fresh = false
    end

    if t and state.fresh then
        local age = trackAge(state.scanned)
        local dx = state.pos.x - mx
        local dy = state.pos.y - my
        local dz = state.pos.z - mz
        local range = math.sqrt(dx * dx + dy * dy + dz * dz)

        if range >= MIN_RANGE and range <= MAX_RANGE then
            local yaw, pitch, t1, aim, muzzle = solveShot(state, age)

            if yaw then
                local now = tick()
                if now - lastFire >= FIRE_COOLDOWN then
                    pcall(mount.setYaw, yaw)
                    pcall(mount.setPitch, pitch + PITCH_TRIM)
                    lastFire = now
                    fired = fired + 1

                    pcall(mount.fire)

                    -- schedule the lead check for the moment of arrival
                    shots[#shots + 1] = {
                        n = fired,
                        due = now + (t1 or 0),
                        aim = aim,
                        range = range,
                        age = age,
                        t1 = t1,
                        targetPos = { x = state.pos.x, y = state.pos.y, z = state.pos.z },
                        targetVel = { x = state.vel.x or 0, y = state.vel.y or 0, z = state.vel.z or 0 },
                    }

                    log(("[%s] T17 shot %d range=%s age=%s yaw=%s pitch=%s t=%s")
                        :format(ts(), fired, num(range, 1), num(age, 1),
                            num(yaw, 2), num(pitch, 2), num(t1, 1)))
                end
            end
        end
    end

    -- score the shots whose shell should have arrived by now
    local now = tick()
    local keep = {}
    for _, sh in ipairs(shots) do
        if now >= sh.due then
            local actual = nil
            local tr = readOne(watch)
            if tr then
                actual = findTarget(tr, etype, sh.aim.x, sh.aim.y, sh.aim.z)
            end
            if actual then
                local ex = actual.position.x - sh.aim.x
                local ey = actual.position.y - sh.aim.y
                local ez = actual.position.z - sh.aim.z
                local err = math.sqrt(ex * ex + ey * ey + ez * ez)
                print(("shot %d: lead error %s blocks (range %s)")
                    :format(sh.n, num(err, 2), num(sh.range, 0)))
                log(("[%s] T17 score %d lead_err=%s range=%s age=%s "
                    .. "aim=(%s,%s,%s) actual=(%s,%s,%s)")
                    :format(ts(), sh.n, num(err, 2), num(sh.range, 1), num(sh.age, 1),
                        num(sh.aim.x, 2), num(sh.aim.y, 2), num(sh.aim.z, 2),
                        num(actual.position.x, 2), num(actual.position.y, 2),
                        num(actual.position.z, 2)))
            else
                -- target out of view or gone, score it by extrapolation
                local ex = (sh.targetPos.x + sh.targetVel.x * sh.t1) - sh.aim.x
                local ey = (sh.targetPos.y + sh.targetVel.y * sh.t1) - sh.aim.y
                local ez = (sh.targetPos.z + sh.targetVel.z * sh.t1) - sh.aim.z
                local err = math.sqrt(ex * ex + ey * ey + ez * ez)
                print(("shot %d: target not visible, straight-line error %s")
                    :format(sh.n, num(err, 2)))
                log(("[%s] T17 score %d extrapolated_err=%s range=%s")
                    :format(ts(), sh.n, num(err, 2), num(sh.range, 1)))
            end
        else
            keep[#keep + 1] = sh
        end
    end
    shots = keep

    -- one short status line every couple of seconds
    if now - lastReport >= 40 then
        lastReport = now
        local d = 0
        if t then
            local ddx = state.pos.x - mx
            local ddz = state.pos.z - mz
            d = math.sqrt(ddx * ddx + ddz * ddz)
        end
        print(("  %2.0f s  range %s  shots %d")
            :format((stopAt - now) / 20, t and num(d, 0) or "--", fired))
    end
end

print("")
print(("Done. %d shots fired."):format(fired))
print("The lead error per shot is above and in " .. RESULTS)
print("Small errors mean the aim was right; a large consistent error in one")
print("direction points at the scan age or at V0.")
log(("[%s] T17 done shots=%d"):format(ts(), fired))
