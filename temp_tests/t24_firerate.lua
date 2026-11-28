-- t24_firerate.lua
-- Measure the real autocannon fire rate, 64 rounds.
--
-- Why this test exists
-- --------------------
-- The peripheral's fire() does not go through the contraption tick. The
-- bytecode shows it calling FireShot directly:
--
--     118: invokeinterface AbstractMountedCannonContraptionAccessor.FireShot
--
-- so whatever reload cycle CBC runs when the trigger is pulled by hand is
-- bypassed here. The only limiter we know of is neoperipheral's own:
--
--     [cbc.cheat_cannon]
--     max_fire_rate = 14
--     rate_window   = 20
--
-- 14 calls per 20 ticks. Firing every 2 ticks is 10 calls per 20 ticks, which
-- fits. This test says whether the shells actually come out at that rate.
--
-- How the shells are counted
-- --------------------------
-- Counting is done by one radar, in a corridor along the barrel. A shell
-- fired now is 7.52 blocks further every tick, so a shell that left the
-- muzzle 5 ticks ago sits about 37 blocks out. The radar rescans every 5
-- ticks, so one scan of the corridor shows every shell fired in the last
-- ~5 ticks. The spacing between neighbouring shells divided by 7.52 is the
-- interval between them, in ticks, directly.
--
-- The corridor is narrow, so nothing else lands in it.
--
-- Setup: cannon assembled, full container, clear sky ahead.

local RESULTS = "test_results.txt"

local SHOTS       = 64     -- the whole container
local INTERVAL    = 2      -- ticks between fire() calls, 10 per second
local PITCH       = 15     -- up and away, so the shells do not hit the ground
local CORRIDOR    = 250    -- how far downrange to count
local HALF_WIDTH  = 3      -- corridor half width, blocks
local NEAR        = 3      -- ignore anything this close, it is the mount
local V0          = 7.520

local function ts()
    local ok, s = pcall(os.date, "%Y-%m-%d %H:%M:%S")
    return ok and s or ("t=" .. tostring(math.floor(os.clock())))
end

local logf = fs.open(RESULTS, "a")
local function log(line)
    if logf then logf.writeLine(line) end
end

local function num(v, d)
    if type(v) == "number" then return ("%." .. (d or 1) .. "f"):format(v) end
    return tostring(v)
end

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

print("=== T24 fire rate ===")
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

local function readOne(r)
    local ok, tracks = pcall(r.dev.getTracks)
    if not ok or type(tracks) ~= "table" then return nil end
    return tracks
end

--------------------------------------------------------------------------
-- aim
--------------------------------------------------------------------------

local YAW = 0
pcall(mount.setYaw, YAW)
pcall(mount.setPitch, PITCH)

local _, gotYaw = pcall(mount.getYaw)
local _, gotPitch = pcall(mount.getPitch)

print(("mount (%s,%s,%s), radars %d"):format(num(mx, 0), num(my, 0), num(mz, 0), #radars))
print(("aimed yaw=%s pitch=%s"):format(num(gotYaw, 1), num(gotPitch, 1)))
print("")

-- the barrel points along +z when yaw is 0: forward = (-sin yaw, cos yaw)
local RY = math.rad(YAW)
local FX, FZ = -math.sin(RY), math.cos(RY)
local MUZZLE_Y = my + 2.5

-- how many tracks sit in the corridor along the barrel
-- Tracks in the corridor along the barrel.
--
-- The corridor is long on purpose. A shell moves 7.52 blocks a tick, so with
-- a scan every ~5 ticks and a burst of shots between scans, the shells are
-- already far downrange by the time the radar looks. A short corridor sees
-- nothing but the mount itself.
--
-- Only PROJECTILE tracks count. Anything else in the corridor is scenery,
-- and scenery has a small velocity, which is how the first run was fooled:
-- it reported a single "shell" at 3.9 blocks moving 0.08 blocks a tick.
local function corridor(tracks)
    local found = {}
    for _, t in ipairs(tracks) do
        if type(t) == "table" and type(t.position) == "table" then
            local cat = tostring(t.category or "?")
            if cat == "PROJECTILE" then
                local dx = t.position.x - mx
                local dz = t.position.z - mz
                local a = dx * FX + dz * FZ          -- distance along the barrel
                if a > NEAR and a < CORRIDOR then
                    local px = dx - a * FX
                    local pz = dz - a * FZ
                    local perp = math.sqrt(px * px + pz * pz)
                    if perp < HALF_WIDTH then
                        local v = t.velocity
                        local sp = 0
                        if type(v) == "table" then
                            sp = math.sqrt((v.x or 0) ^ 2 + (v.y or 0) ^ 2 + (v.z or 0) ^ 2)
                        end
                        found[#found + 1] = { a = a, v = sp, cat = cat }
                    end
                end
            end
        end
    end
    table.sort(found, function(p, q) return p.a < q.a end)
    return found
end

--------------------------------------------------------------------------
-- probe: which radar sees the shells
--------------------------------------------------------------------------

print("Probe shot, looking for the shells...")

pcall(mount.fire)
local probeTick = tick()

local watch, watchN = nil, 0
local gaveUp = tick() + 60

while tick() < gaveUp and not watch do
    for _, r in ipairs(radars) do
        local tracks = readOne(r)
        if tracks then
            local dists = corridor(tracks)
            if #dists > watchN then
                watch, watchN = r, #dists
            end
        end
        if watch then break end
    end
end

if not watch then
    print("No radar saw the probe shell.")
    print("Check the line of fire and that the container is loaded.")
    log(("[%s] T24 no radar saw a shell"):format(ts()))
    if logf then logf.close() end
    return
end

print(("radar %s sees the shells"):format(watch.name))
log(("[%s] T24 start mount=(%s,%s,%s) radar=%s yaw=%s pitch=%s interval=%d shots=%d")
    :format(ts(), num(mx, 1), num(my, 1), num(mz, 1), watch.name,
        num(gotYaw, 1), num(gotPitch, 1), INTERVAL, SHOTS))

--------------------------------------------------------------------------
-- the salvo
--------------------------------------------------------------------------

print("")
print(("Firing %d rounds, one every %d tick(s)."):format(SHOTS, INTERVAL))
print("")

local fired = 1                 -- the probe counts as one
local times = { probeTick }
local scans = {}
local stop = tick() + SHOTS * INTERVAL * 4 + 400

-- The firing loop stays as narrow as possible: only fire() and a clock read.
-- Reading the radar inside it costs more ticks than the shot itself, which
-- would make the test measure its own overhead instead of the cannon. So the
-- radar is read once between bursts, and that scan still sees the shells
-- fired in the last ~5 ticks sitting in the corridor.
--
-- The schedule is kept against absolute time: a pass costs a few ticks, so
-- "wait INTERVAL after the last shot" would silently stretch the interval to
-- the pass length. If the loop falls behind, the schedule is rebased instead
-- of firing a burst to catch up.
local BURST = 4

while fired < SHOTS and tick() < stop do
    local burstEnd = math.min(SHOTS, fired + BURST)
    local nextDue = tick() + INTERVAL

    while fired < burstEnd and tick() < stop do
        if tick() >= nextDue then
            pcall(mount.fire)
            local t2 = tick()
            fired = fired + 1
            times[#times + 1] = t2
            nextDue = nextDue + INTERVAL
            if nextDue < t2 then nextDue = t2 + INTERVAL end
        end
    end

    -- one scan between bursts, while the last shells are still downrange
    local at = tick()
    local tracks = readOne(watch)
    if tracks then
        local dists = corridor(tracks)
        scans[#scans + 1] = { at = at, dists = dists, fired = fired, burst = true }
    end
end

print(("fired %d rounds"):format(fired))

--------------------------------------------------------------------------
-- verdict
--------------------------------------------------------------------------

local sum, cnt = 0, 0
for i = 2, #times do
    sum = sum + (times[i] - times[i - 1])
    cnt = cnt + 1
end
local meanGap = cnt > 0 and (sum / cnt) or 0

print("")
print(("mean gap between fire() calls: %s ticks (%s per second)")
    :format(num(meanGap, 2), num(20 / math.max(meanGap, 0.01), 1)))

-- best scan: the most shells seen at once, with their spacing
local best = nil
for _, s in ipairs(scans) do
    if not best or #s.dists > #best.dists then best = s end
end

if best then
    print(("peak shells in the corridor: %d (at call %d)")
        :format(#best.dists, best.fired))
    local list = {}
    for _, sh in ipairs(best.dists) do
        list[#list + 1] = ("%s@%s"):format(num(sh.a, 1), num(sh.v, 2))
    end
    if #list > 0 then
        print(("  downrange@speed: %s"):format(table.concat(list, ", ")))
    end

    -- spacing over speed: each shell has travelled its own distance at its
    -- own speed, so dividing by the nominal v0 is wrong by the drag and by
    -- the pitch. The shells report their real speed, use it.
    local impliedSum, impliedN = 0, 0
    for i = 2, #best.dists do
        local near, far = best.dists[i - 1], best.dists[i]
        local sp = (near.v + far.v) / 2
        if sp > 1 then
            impliedSum = impliedSum + (far.a - near.a) / sp
            impliedN = impliedN + 1
        end
    end
    if impliedN > 0 then
        local implied = impliedSum / impliedN
        print(("mean interval between shells: %s ticks, %s per second")
            :format(num(implied, 2), num(20 / math.max(implied, 0.01), 1)))
        log(("[%s] T24 RESULT implied_interval=%s rate=%s peak=%d")
            :format(ts(), num(implied, 2), num(20 / math.max(implied, 0.01), 1),
                #best.dists))
    else
        print("shell speeds not reported, interval not measurable")
    end
end

log(("[%s] T24 RESULT fired=%d meanGap=%s rate=%s scans=%d")
    :format(ts(), fired, num(meanGap, 2),
        num(20 / math.max(meanGap, 0.01), 1), #scans))

-- log every scan, so the shape of the burst can be read afterwards
for _, s in ipairs(scans) do
    local list = {}
    for _, sh in ipairs(s.dists) do
        list[#list + 1] = num(sh.a, 1) .. "@" .. num(sh.v, 2)
    end
    log(("[%s] T24 scan fired=%d shells=%d at=%s")
        :format(ts(), s.fired, #s.dists, table.concat(list, " ")))
end

-- Did the container run dry before the last call?
-- The answer is in the in-burst scans only: each was taken right after a
-- burst, so the corridor must hold shells. One empty scan proves nothing -
-- the last shells of a burst are still at the muzzle, inside NEAR, and the
-- radar may hand back a scan taken before the burst. Two in a row do.
local lastFull, emptyRun = nil, 0
local dryAfter = nil
for _, s in ipairs(scans) do
    if s.burst then
        if #s.dists > 0 then
            lastFull = s
            emptyRun = 0
        else
            emptyRun = emptyRun + 1
            if emptyRun >= 2 and lastFull and not dryAfter then
                dryAfter = s
            end
        end
    end
end

if dryAfter then
    print("")
    print(("the barrel stopped producing shells after call %d (empty by call %d)")
        :format(lastFull.fired, dryAfter.fired))
    print("the container ran dry before the salvo ended")
    log(("[%s] T24 DRY last shells at call %d, empty by call %d")
        :format(ts(), lastFull.fired, dryAfter.fired))
elseif lastFull then
    print("")
    print("shells were coming out at the end: the container lasted the salvo")
    log(("[%s] T24 container lasted the whole salvo"):format(ts()))
else
    print("")
    print("no in-burst scan ever saw a shell, the count above is unreliable")
    log(("[%s] T24 no shells seen in bursts"):format(ts()))
end

print("")
print("Done. Results appended to " .. RESULTS)
if logf then logf.close() end
