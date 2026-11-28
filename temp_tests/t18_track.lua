-- t18_track.lua
-- Live tracking, second attempt. Every difference from t17 is traced to a line
-- in the t17 log, not to a guess.
--
-- 1. THE TARGET LIST WAS FILTERED SILENTLY.
--    t17 dropped any track closer than MIN_RANGE=8, and any track slower than
--    0.05 that sat within 5 blocks of a radar ("the radar platform"). A player
--    standing next to the gun matches both rules, so he never appeared in the
--    list. That is exactly what "I could not pick myself" looked like.
--    t18 lists every track the radars return, marks the ones t17 would have
--    dropped, and leaves the decision to the pick.
--
-- 2. IT FIRED AT TRACKS THE RADAR HAD STOPPED REFRESHING.
--    Shots 19-21 in the t17 log went out with age 10, 16 and 20 ticks, and the
--    clamp "if age > 20 then age = 20" hid how bad it was. A track whose
--    scannedTime did not advance is now treated as lost: the gun holds fire.
--
-- 3. THE BARREL JUMPED, THEN STOOD STILL.
--    t17 solved the aim once per rescan (every 5 ticks) and then reused it, so
--    the barrel moved in steps and did nothing in between. t18 re-solves on
--    every pass against the extrapolated position, so the barrel follows the
--    target continuously.
--
-- 4. A CONSTANT ONE-TICK LAG.
--    Shots 36-43 hit a target moving 2.2 blocks/tick and missed by a steady
--    2.2-2.5 blocks in one direction: exactly one tick of travel. Part of it
--    is the solver cost, part is setYaw/setPitch/fire going out over the modem.
--    LEAD_EXTRA compensates.
--
-- 5. THE SEARCH WINDOW WAS A FLAT 8 BLOCKS.
--    The radar rescans every 5 ticks, so 8 blocks of slack caps the trackable
--    speed at 1.6 blocks/tick. Anything faster was lost between scans and the
--    gun stopped - "the barrel freezes when the target flies". The window now
--    scales with the measured speed and with how long the target has been
--    missing.
--
-- Scoring is unchanged from t17: no shot is judged by watching for a hit, the
-- target's real position is read again at the moment the shell should arrive.

local RESULTS = "test_results.txt"

-- calibration, all confirmed by bytecode or by a measured shot -------------
local V0         = 7.520   -- muzzle speed, blocks per tick
local DRAG       = 0.01    -- velocity is multiplied by (1 - DRAG) each tick
local GRAV       = 0.025   -- shell gravity, blocks per tick^2
local MUZZLE_FWD = 1.5
local MUZZLE_UP  = 2.5     -- the mod's own solver starts at above(2)
local LEAD_EXTRA = 1.0     -- ticks of lag between reading a track and firing
local PITCH_TRIM = 0.0

-- behaviour ----------------------------------------------------------------
local RUN_SECONDS   = 60
local MIN_RANGE     = 2
local MAX_RANGE     = 220
local STALE_AGE     = 8     -- ticks; older than this the track is not trusted
local FIRE_COOLDOWN = 8
local SWEEP_EVERY   = 40
local LOW_ARC_MAX   = 35.0  -- beyond this the height is not monotonic
local MAX_LIST      = 8     -- rows that still leave the prompt on screen
local FALLBACK_LAG  = 3
local STILL         = 0.05  -- below this the track is not moving
local RADAR_HIDE    = 3     -- blocks; a still track this close to a radar is it

local logf = fs.open(RESULTS, "a")

local function ts()
    local ok, s = pcall(os.date, "%Y-%m-%d %H:%M:%S")
    return ok and s or ("t=" .. tostring(math.floor(os.clock())))
end

local function log(line)
    if logf then logf.writeLine(line) end
end

local function num(v, d)
    if type(v) == "number" then return ("%." .. (d or 2) .. "f"):format(v) end
    return tostring(v)
end

-- entity types come in two shapes, entity.create.stationary_contraction and
-- minecraft:player, so the tail after the last dot or colon is the readable part
local function short(etype)
    local s = tostring(etype or "?")
    local tail = s:match("([%w_%-]+)$")
    return tail or s
end

-- the CC screen is narrow, so a long mod name is cut in the middle of a word
local function label(etype)
    local s = short(etype)
    local names = {
        stationary_contraction = "contraption",
        player = "player",
        item = "item",
    }
    return names[s] or s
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

-- os.clock() in CC advances one tick at a time (it is clock * 0.05), so this
-- is a monotonic game tick counter and the same clock the radar reports.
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

print("=== T18 live tracking ===")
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

local function readOne(r)
    local ok, tracks = pcall(r.dev.getTracks)
    if not ok or type(tracks) ~= "table" then return nil end
    return tracks
end

--------------------------------------------------------------------------
-- what one peripheral call costs
--------------------------------------------------------------------------
--
-- The pass rate is the real limit on how smoothly the barrel can follow, so it
-- is measured instead of assumed.

local function timedCall(fn)
    local a = tick()
    fn()
    local d = tick() - a
    if d <= 0 then d = 1 end
    return d
end

local callCost = timedCall(function() readOne(radars[1]) end)
print(("one getTracks costs %s tick(s)"):format(num(callCost, 1)))
log(("[%s] T18 start mount=(%s,%s,%s) radars=%d callCost=%s")
    :format(ts(), num(mx, 1), num(my, 1), num(mz, 1), #radars, num(callCost, 2)))

--------------------------------------------------------------------------
-- list every track, no filtering
--------------------------------------------------------------------------

local function collectAll()
    local out = {}
    for _, r in ipairs(radars) do
        local tracks = readOne(r)
        if tracks then
            for _, t in ipairs(tracks) do
                if type(t) == "table" and type(t.position) == "table" then
                    out[#out + 1] = { t = t, radar = r }
                end
            end
        end
    end
    return out
end

local all = collectAll()

-- An activated radar is an entity with a hitbox, so every radar reports itself
-- and every other radar as a stationary CONTRAPTION track. With eight of them
-- that is 8 x 8 entries of scenery, which fills the screen and buries the one
-- track that matters. They are found by position - never by entity type, since
-- a target built from Create blocks has the same name - and dropped.
local radarPos = {}
for _, r in ipairs(radars) do
    local ok, p = pcall(r.dev.getPosition)
    if ok and type(p) == "table" and type(p.x) == "number" then
        radarPos[#radarPos + 1] = p
    end
end

if #radarPos == 0 then
    print("Radars report no position, cannot hide them from the list.")
    log(("[%s] T18 no radar positions"):format(ts()))
end

local function isRadar(t, speed, cat)
    if speed >= STILL then return false end
    -- only scenery: a player or a mob standing next to a radar is still a
    -- target, and hiding it is how the list became useless before
    if cat ~= "CONTRAPTION" and cat ~= "MISC" then return false end
    for _, p in ipairs(radarPos) do
        local dx, dy, dz = t.position.x - p.x, t.position.y - p.y, t.position.z - p.z
        if dx * dx + dy * dy + dz * dz <= RADAR_HIDE * RADAR_HIDE then return true end
    end
    return false
end

local list = {}
local hidden = 0
for _, e in ipairs(all) do
    local t = e.t
    local vx = (t.velocity and t.velocity.x) or 0
    local vy = (t.velocity and t.velocity.y) or 0
    local vz = (t.velocity and t.velocity.z) or 0
    local speed = math.sqrt(vx * vx + vy * vy + vz * vz)
    local dx, dy, dz = t.position.x - mx, t.position.y - my, t.position.z - mz
    local range = math.sqrt(dx * dx + dy * dy + dz * dz)

    if isRadar(t, speed, tostring(t.category or "?")) then
        hidden = hidden + 1
    else
        local flags = {}
        if range < MIN_RANGE then flags[#flags + 1] = "close" end
        if range > MAX_RANGE then flags[#flags + 1] = "far" end

        list[#list + 1] = {
            entry = e, etype = tostring(t.entityType),
            category = tostring(t.category or "?"),
            speed = speed, range = range,
            flags = table.concat(flags, ","),
        }
    end
end

-- a live player first, then anything moving, then the scenery
table.sort(list, function(a, b)
    local ap = (a.category == "PLAYER" and a.speed >= STILL) and 2
        or (a.speed >= STILL and 1 or 0)
    local bp = (b.category == "PLAYER" and b.speed >= STILL) and 2
        or (b.speed >= STILL and 1 or 0)
    if ap ~= bp then return ap > bp end
    return a.range < b.range
end)

-- The same target is reported by every radar that sees it, so a plain list
-- repeats it once per radar. Merge tracks of the same type that sit within a
-- couple of blocks of each other; the first radar stays as the one to watch.
-- The tolerance grows with speed, because two radars sample a fast target at
-- slightly different moments and so report slightly different positions.
local function mergeDuplicates()
    local kept = {}
    for _, cand in ipairs(list) do
        local dup = nil
        for _, k in ipairs(kept) do
            if k.etype == cand.etype and k.category == cand.category then
                local p, q = k.entry.t.position, cand.entry.t.position
                local dx, dy, dz = p.x - q.x, p.y - q.y, p.z - q.z
                local slack = 2 + math.max(k.speed, cand.speed) * 2
                if dx * dx + dy * dy + dz * dz <= slack * slack then dup = k break end
            end
        end
        if dup then
            dup.also = dup.also + 1
        else
            cand.also = 0
            kept[#kept + 1] = cand
        end
    end
    return kept
end

list = mergeDuplicates()

if #list == 0 then
    print(("No tracks (%d radar track(s) hidden)."):format(hidden))
    print("Check the radar bearing and that the target is in view.")
    log(("[%s] T18 no tracks hidden=%d"):format(ts(), hidden))
    return
end

-- the screen is small, so one line per track and only as many as fit
local shown = math.min(#list, MAX_LIST)
print("")
print(("--- %d track(s), %d radar(s) hidden ---"):format(#list, hidden))
for i = 1, shown do
    local t = list[i]
    print(("%2d %-12s %-4s r=%-5s v=%-5s%s")
        :format(i, label(t.etype):sub(1, 12), t.category:sub(1, 4), num(t.range, 1),
            num(t.speed, 2), t.also > 0 and (" +" .. t.also) or ""))
end
if #list > shown then
    print(("   ... %d more not shown"):format(#list - shown))
end

-- the full shape goes to the log, so the field names can be checked against
-- what the API really returns instead of what the notes say
for i = 1, shown do
    local e = list[i].entry
    local t = e.t
    log(("[%s] T18 track %d type=%s cat=%s radar=%s id=%s scanned=%s pos=(%s,%s,%s) vel=(%s,%s,%s)")
        :format(ts(), i, tostring(t.entityType), tostring(t.category), e.radar.name,
            tostring(t.id), tostring(t.scannedTime),
            num(t.position.x, 2), num(t.position.y, 2), num(t.position.z, 2),
            num(t.velocity and t.velocity.x, 2), num(t.velocity and t.velocity.y, 2),
            num(t.velocity and t.velocity.z, 2)))
end

print("")
write(("Pick 1-%d (0 cancel): "):format(shown))
local pick = tonumber(read() or "")
if not pick or pick < 1 or pick > shown then
    print("Cancelled.")
    return
end

local chosen = list[pick]
local etype, ecat = chosen.etype, chosen.category
local watch = chosen.entry.radar

print(("following %s (%s) on %s"):format(short(etype), ecat, watch.name))
log(("[%s] T18 picked %d type=%s cat=%s radar=%s")
    :format(ts(), pick, etype, ecat, watch.name))

--------------------------------------------------------------------------
-- measure the scan age
--------------------------------------------------------------------------
--
-- os.clock() counts ticks, scannedTime is the game tick of the scan, so the
-- difference between them is constant. The smallest difference seen right
-- after a rescan is that constant plus the smallest read delay, which is the
-- best available estimate.

local offset, offMin, offMax = nil, nil, nil
local lastScanned = nil
local calibUntil = tick() + 60

print("")
print("Measuring the radar scan age, 3 s...")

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
                    if offMin == nil or d < offMin then offMin = d end
                    if offMax == nil or d > offMax then offMax = d end
                end
            end
        end
    end
end

if offset then
    print(("scan offset %s ticks (spread %s)"):format(num(offset, 1), num(offMax - offMin, 1)))
    log(("[%s] T18 scan offset=%s spread=%s")
        :format(ts(), num(offset, 2), num(offMax - offMin, 2)))
else
    print("Offset not measured, guessing.")
    log(("[%s] T18 scan offset=guess"):format(ts()))
end

local function trackAge(scanned)
    if type(scanned) ~= "number" or not offset then return FALLBACK_LAG end
    local age = tick() - offset - scanned
    if age < 0 then age = 0 end
    return age
end

--------------------------------------------------------------------------
-- ballistics
--------------------------------------------------------------------------

local function tickPlane(pitchDeg, R)
    local rp = math.rad(pitchDeg)
    local hPrev, yPrev = 0, 0
    local vh = V0 * math.cos(rp)
    local vy = V0 * math.sin(rp)
    for t = 1, 260 do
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

-- Height rises with pitch only up to the angle of maximum range, then falls.
-- Bisecting over [-60, 75] can straddle that peak and converge to the high lob
-- instead of the flat shot, so only the low arc is bisected; a genuinely high
-- target walks upward explicitly.
local function solvePitch(R, dy)
    local lo, hi = -60.0, LOW_ARC_MAX
    local yLo = tickPlane(lo, R)
    while lo > -85 and yLo == nil do lo = lo + 5; yLo = tickPlane(lo, R) end
    if yLo == nil then return nil end
    local yHi = tickPlane(hi, R)
    while hi < 85 and yHi == nil do hi = hi - 5; yHi = tickPlane(hi, R) end
    if yHi == nil then return nil end

    if dy > yHi then
        local prevP = hi
        local found = nil
        local p = hi
        while p < 80 do
            p = p + 1
            local y = tickPlane(p, R)
            if y and y >= dy then found = p break end
            if y then prevP = p end
        end
        if not found then return nil end
        lo, hi = prevP, found
    end

    for _ = 1, 24 do
        local mid = (lo + hi) / 2
        local y = tickPlane(mid, R)
        if y == nil then hi = mid elseif y < dy then lo = mid else hi = mid end
    end
    local p = (lo + hi) / 2
    local _, ticks = tickPlane(p, R)
    if not ticks or ticks > 160 then return nil end
    return p, ticks
end

-- aim at where the target will be when the shell gets there
local function solveShot(pos, vel, age)
    local sx, sy, sz = mx, my + MUZZLE_UP, mz
    local yaw, pitch, t1
    local ax, ay, az
    for _ = 1, 3 do
        local lead = (t1 or 0) + age + LEAD_EXTRA
        ax = pos.x + (vel.x or 0) * lead
        ay = pos.y + (vel.y or 0) * lead
        az = pos.z + (vel.z or 0) * lead
        local vx, vz = ax - sx, az - sz
        local R = math.sqrt(vx * vx + vz * vz)
        if R < 1 then return nil end
        yaw = norm180(math.deg(atan2(-vx, vz)))
        local solved, ticks = solvePitch(R, ay - sy)
        if not solved then return nil end
        pitch, t1 = solved, ticks
        local ry, rp = math.rad(yaw), math.rad(pitch)
        local c = math.cos(rp)
        sx = mx + MUZZLE_FWD * (-math.sin(ry)) * c
        sy = my + MUZZLE_UP + MUZZLE_FWD * math.sin(rp)
        sz = mz + MUZZLE_FWD * math.cos(ry) * c
    end
    return yaw, pitch, t1, { x = ax, y = ay, z = az }
end

--------------------------------------------------------------------------
-- follow
--------------------------------------------------------------------------

-- The radar hands out a new id on every scan, so identity is the entity type
-- plus being near where the target was last seen. The window has to cover the
-- distance the target can travel in one scan interval, otherwise a fast target
-- is lost between scans and the gun freezes.
local function findTarget(tracks, px, py, pz, speed, missed)
    local slack = 6 + (speed or 0) * 12 + (missed or 0) * 3
    local best, bestD = nil, slack * slack
    for _, t in ipairs(tracks) do
        if type(t) == "table" and type(t.position) == "table"
            and tostring(t.entityType) == etype
            and tostring(t.category or "?") == ecat then
            local dx = t.position.x - px
            local dy = t.position.y - py
            local dz = t.position.z - pz
            local d = dx * dx + dy * dy + dz * dz
            if d < bestD then best, bestD = t, d end
        end
    end
    return best
end

local state = {
    pos = { x = chosen.entry.t.position.x, y = chosen.entry.t.position.y,
            z = chosen.entry.t.position.z },
    vel = chosen.entry.t.velocity or { x = 0, y = 0, z = 0 },
    scanned = chosen.entry.t.scannedTime,
    speed = chosen.speed,
    missed = 0,
}

local shots = {}
local fired, lastFire = 0, -1000
local stopAt = tick() + RUN_SECONDS * 20
local lastReport = 0
local lastSweep = -1000
local passes, holdStale, holdLost, holdRange = 0, 0, 0, 0

print("")
print(("Tracking for %d s."):format(RUN_SECONDS))
print("Shots are scored against where the target really was on arrival.")
print("")

while tick() < stopAt do
    passes = passes + 1
    local now = tick()

    local tracks = readOne(watch)
    local t = tracks and findTarget(tracks, state.pos.x, state.pos.y, state.pos.z,
        state.speed, state.missed)

    -- A full sweep costs about half a second, longer than a short flight, so
    -- it is only used to reacquire a target that has gone missing.
    if not t and now - lastSweep >= SWEEP_EVERY then
        lastSweep = now
        local best, bestD = nil, nil
        for _, e in ipairs(collectAll()) do
            local v = e.t
            if tostring(v.entityType) == etype and tostring(v.category or "?") == ecat then
                local dx, dy, dz = v.position.x - state.pos.x, v.position.y - state.pos.y,
                    v.position.z - state.pos.z
                local d = dx * dx + dy * dy + dz * dz
                local lim = 25 + (state.speed or 0) * 20
                if d <= lim * lim and (bestD == nil or d < bestD) then
                    best, bestD = v, d
                    watch = e.radar
                end
            end
        end
        if best then t = best end
    end

    if t then
        state.pos = { x = t.position.x, y = t.position.y, z = t.position.z }
        state.vel = t.velocity or { x = 0, y = 0, z = 0 }
        state.speed = math.sqrt((state.vel.x or 0) ^ 2 + (state.vel.y or 0) ^ 2
            + (state.vel.z or 0) ^ 2)
        state.scanned = t.scannedTime
        state.missed = 0
    else
        state.missed = state.missed + 1
    end

    local age = t and trackAge(state.scanned) or nil
    local dx, dy, dz = state.pos.x - mx, state.pos.y - my, state.pos.z - mz
    local range = math.sqrt(dx * dx + dy * dy + dz * dz)

    if not t then
        holdLost = holdLost + 1
    elseif age > STALE_AGE then
        -- the radar is repeating an old scan: the target is gone from its view
        holdStale = holdStale + 1
    elseif range < MIN_RANGE or range > MAX_RANGE then
        holdRange = holdRange + 1
    else
        local yaw, pitch, t1, aim = solveShot(state.pos, state.vel, age)
        if yaw then
            pcall(mount.setYaw, yaw)
            pcall(mount.setPitch, pitch + PITCH_TRIM)

            local now2 = tick()
            if now2 - lastFire >= FIRE_COOLDOWN then
                lastFire = now2
                fired = fired + 1
                pcall(mount.fire)

                shots[#shots + 1] = {
                    n = fired, due = now2 + (t1 or 0), aim = aim,
                    range = range, age = age, t1 = t1,
                    p = { x = state.pos.x, y = state.pos.y, z = state.pos.z },
                    v = { x = state.vel.x or 0, y = state.vel.y or 0, z = state.vel.z or 0 },
                }

                log(("[%s] T18 shot %d range=%s age=%s yaw=%s pitch=%s t=%s v=%s")
                    :format(ts(), fired, num(range, 1), num(age, 1), num(yaw, 2),
                        num(pitch, 2), num(t1, 1), num(state.speed, 2)))
            end
        end
    end

    -- score the shots whose shell should have landed
    local keep = {}
    for _, sh in ipairs(shots) do
        if tick() >= sh.due then
            local actual = nil
            local tr = readOne(watch)
            if tr then
                actual = findTarget(tr, sh.aim.x, sh.aim.y, sh.aim.z, 0, 2)
            end
            if actual then
                local ex, ey, ez = actual.position.x - sh.aim.x,
                    actual.position.y - sh.aim.y, actual.position.z - sh.aim.z
                local err = math.sqrt(ex * ex + ey * ey + ez * ez)
                log(("[%s] T18 score %d lead_err=%s range=%s age=%s "
                    .. "aim=(%s,%s,%s) actual=(%s,%s,%s)")
                    :format(ts(), sh.n, num(err, 2), num(sh.range, 1), num(sh.age, 1),
                        num(sh.aim.x, 2), num(sh.aim.y, 2), num(sh.aim.z, 2),
                        num(actual.position.x, 2), num(actual.position.y, 2),
                        num(actual.position.z, 2)))
                print(("shot %d: lead error %s blocks"):format(sh.n, num(err, 2)))
            else
                local ex = (sh.p.x + sh.v.x * sh.t1) - sh.aim.x
                local ey = (sh.p.y + sh.v.y * sh.t1) - sh.aim.y
                local ez = (sh.p.z + sh.v.z * sh.t1) - sh.aim.z
                local err = math.sqrt(ex * ex + ey * ey + ez * ez)
                log(("[%s] T18 score %d extrapolated_err=%s range=%s")
                    :format(ts(), sh.n, num(err, 2), num(sh.range, 1)))
            end
        else
            keep[#keep + 1] = sh
        end
    end
    shots = keep

    if tick() - lastReport >= 100 then
        lastReport = tick()
        print(("  %2.0f s  range %s  v %s  age %s  shots %d")
            :format((stopAt - tick()) / 20, num(range, 0), num(state.speed, 2),
                age and num(age, 0) or "--", fired))
    end
end

print("")
print(("Done. %d shots in %d passes."):format(fired, passes))
print(("Held fire: target lost %d, stale track %d, out of range %d")
    :format(holdLost, holdStale, holdRange))
log(("[%s] T18 done shots=%d passes=%d lost=%d stale=%d range=%d")
    :format(ts(), fired, passes, holdLost, holdStale, holdRange))
if logf then logf.close() end
