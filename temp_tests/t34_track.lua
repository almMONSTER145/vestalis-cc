-- t34_track.lua
-- Aim at the body, not at the feet.
--
-- RadarTrack builds its position straight from the entity:
--
--     public RadarTrack(Entity e)            { position = e.position(); }
--     public void updateRadarTrack(Entity e) { position = e.position(); }
--
-- Entity.position().y is the bottom of the hitbox, which for a standing player
-- is the top surface of the block under his feet. The t19 log shows exactly
-- that: every scored position has y = 173.00 while the mount is at y = 173,
-- so the track sits on the floor.
--
-- Aiming at the floor is why the shells went into the legs or into the ground
-- in front of them. The body of a player is 1.8 blocks tall, so its centre is
-- 0.9 above the reported point. Everything below - the lead, the ballistics,
-- the scan age, the measured speed - was already right; only the height of
-- the aim point was wrong.
--
-- The API does not report the hitbox height, so it is a table by entity type
-- with a sensible fallback. Heights are the vanilla hitbox heights, halved.
--
-- Two smaller fixes:
--   * The score is compared against the body centre as well, otherwise every
--     shot would report a constant 0.9 of error that is not an error.
--   * The first two scans after picking a target are needed to measure the
--     speed; until then the gun aims but holds fire.

local RESULTS = "test_results.txt"

-- calibration, all confirmed by bytecode or by a measured shot -------------
local V0         = 7.520
local DRAG       = 0.01
local GRAV       = 0.025
local MUZZLE_FWD = 1.5
local MUZZLE_UP  = 2.5
local PITCH_TRIM = 0.0
local LAG_INIT   = 1.0

-- how far above the reported position the middle of the target is -----------
-- the radar reports Entity.position(), which is the bottom of the hitbox
local AIM_UP_DEFAULT = 0.9
local AIM_UP = {
    ["entity.minecraft.player"] = 0.9,   -- hitbox 1.8
    ["minecraft:player"]        = 0.9,
    ["entity.minecraft.zombie"] = 0.95,
    ["entity.minecraft.skeleton"] = 0.99,
    ["entity.minecraft.creeper"] = 0.85,
    ["entity.minecraft.cow"]    = 0.7,
    ["entity.minecraft.pig"]    = 0.45,
    ["entity.minecraft.sheep"]  = 0.65,
    ["entity.minecraft.chicken"] = 0.35,
    ["entity.minecraft.iron_golem"] = 1.35,
    ["entity.minecraft.villager"] = 0.95,
    ["entity.minecraft.enderman"] = 1.45,
    ["entity.minecraft.spider"] = 0.45,
    ["entity.minecraft.witch"]  = 0.95,
    ["entity.minecraft.pillager"] = 0.95,
    ["entity.minecraft.vindicator"] = 0.95,
}

local function aimUp(etype)
    return AIM_UP[tostring(etype)] or AIM_UP_DEFAULT
end

-- behaviour ----------------------------------------------------------------
local RUN_SECONDS   = 90
local MIN_RANGE     = 3
-- Range is not the limit that matters; flight time is. A shell needs the whole
-- flight to be on target, and the target's heading is only known to the last
-- scan, so the miss grows with the flight and not with the distance. Cutting on
-- range would throw away near shots with a long lob and keep far flat ones.
--
-- Re-scoring the t33 log (268 scored shots, 14 inside 0.6) by flight time:
--
--     t<=13   259 shots   14 hits   5.4%
--     t<=12   235 shots   14 hits   6.0%   <- no hit lost, 12% less ammo
--     t<=11   200 shots   14 hits   7.0%
--     t<=10   155 shots   12 hits   7.7%   first hits lost
--
-- t33's target ran out to 80-100 blocks where the flight was 12-14 ticks; at
-- 0.3 blocks a tick that is four blocks of unknown movement against a 0.6
-- hitbox, which no aiming rule fixes. Holding fire there keeps every hit the
-- run made and spends a fifth less. 12 leaves a tick of headroom over the 11
-- that also scored 14, so a slower target is not cut off for being slow.
local MAX_FLIGHT    = 12
local MAX_RANGE     = 220
local STALE_AGE     = 6
local SWEEP_EVERY   = 40
local LOW_ARC_MAX   = 35.0
local MAX_LIST      = 8
local FALLBACK_LAG  = 3
local STILL         = 0.05
local RADAR_HIDE    = 3
local VMAX          = 3.0
local TURN_COS_MIN  = 0.80   -- cos of the angle between two velocity samples
local TURN_MIN      = 0.05

-- Firing rate by target speed, in ticks.
--
-- t27 tried to drive the rate from the expected miss (a "quality" score built
-- from v*TIME_SIGMA, the turn angle and vy*lead) and the log showed it does
-- not work: q=10.78 produced a 0.35 miss, q=0.90 produced 2.96 and 3.28. The
-- reason is that a turn is invisible until after it happens. The scan is five
-- ticks apart, so by the time the heading change shows up in the data the
-- shell is already in the air. Scoring the aim against the past cannot help.
--
-- So the rate follows the one thing that does predict the miss: how fast the
-- target moves. A standing target cannot be missed for a reason of its own,
-- and a fast one will sometimes turn. CD_FAST for a slow target, CD_SLOW for
-- a fast one, linear in between.
--
-- The numbers come from the t29 log. Over 106 scored shots only 5 landed
-- inside the 0.6 hitbox of a player, and the aim error had no systematic part
-- at all: along the target's heading the median was -0.13 blocks, across it
-- -0.13, while the spread ran from -3.5 to +2.9. With `age` 0-4, `lag` 2-3
-- and a flight of 3-5 ticks there are 8-12 ticks of unknown movement, and at
-- 0.3 blocks a tick that is a couple of blocks of scatter no aiming trick can
-- remove.
--
-- That decides the tactics: since no single shot is reliable, the only lever
-- left is how many shots go out. At 5% per shot, 7.6 shots a second give 0.36
-- hits a second against 0.11 at 2.3 shots a second. Slow fire for "accuracy"
-- buys nothing, because accuracy does not depend on the rate.
--
-- CD_FAST is the floor: two ticks apart, which is the fastest the peripheral
-- limiter allows without dropping calls (14 per 20 ticks). CD_SLOW is used
-- only for a running target, where the aim is worse and rounds are better
-- spent later.
local V_SLOW        = 0.05   -- slower than this is standing
local V_FAST        = 0.35   -- faster than this is a run
local CD_FAST       = 2
local CD_SLOW       = 6

-- How much of the lead to apply.
--
-- t32 moved this to 0.5 on a median of a re-scoring of the t31 log. The
-- median was the wrong measure: what pays is the share of shots inside the
-- 0.6 hitbox, not the middle of the distribution. Re-scoring both logs
-- horizontally (the reconstruction checks out against the logged horiz to
-- 0.012) gives, as median / share inside 0.6:
--
--            t31 (fired k=1.0)   t32 (fired k=0.5)
--   k=0.0    2.73 /  7%          2.98 /  7%
--   k=0.5    2.37 /  7%          1.71 / 10%
--   k=1.0    2.71 / 13%          0.73 / 38%
--
-- The two runs disagree about the median - t31 slightly prefers 0.5, t32
-- strongly prefers 1.0, which is what its target's straight walking gives a
-- full lead - but on the share that counts, k=1.0 wins in both. t32 spent its
-- run at 10% when the same shots at a full lead would have hit 38%.
--
-- The vertical term is not in the way: vert has a median of +0.00 in both
-- logs at their own scales, so whatever the -0.04 * lead^2 term does inside
-- the solve, it leaves no vertical bias at 0.5 or at 1.0.
--
-- t33 fires the full lead and keeps a half lead and no lead scored against
-- the same shots, so the next run shows the whole curve once more on one set
-- of weather.
local LEAD_SCALE    = 1.0

-- Measured speed ceiling. A player tops out at 0.40 blocks/tick (sprint +
-- Speed II). Anything above that is a jump, a cart, or a turn that cancels
-- inside the scan interval; leading along such a vector throws the aim many
-- blocks away. Re-scoring the 19 bad shots from t31 shows that dropping the
-- lead entirely on them beats clamping (median 5.54 vs 5.79).
--
local VFAST         = 0.40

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

local function short(etype)
    local s = tostring(etype or "?")
    local tail = s:match("([%w_%-]+)$")
    return tail or s
end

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

print("=== T34 live tracking ===")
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

local t0 = tick()
readOne(radars[1])
local callCost = tick() - t0
if callCost <= 0 then callCost = 1 end
print(("one getTracks costs %s tick(s)"):format(num(callCost, 1)))
log(("[%s] T34 start mount=(%s,%s,%s) radars=%d callCost=%s")
    :format(ts(), num(mx, 1), num(my, 1), num(mz, 1), #radars, num(callCost, 2)))

--------------------------------------------------------------------------
-- list the tracks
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

local radarPos = {}
for _, r in ipairs(radars) do
    local ok, p = pcall(r.dev.getPosition)
    if ok and type(p) == "table" and type(p.x) == "number" then
        radarPos[#radarPos + 1] = p
    end
end

local function isRadar(t, speed, cat)
    if speed >= STILL then return false end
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
        list[#list + 1] = {
            entry = e, etype = tostring(t.entityType),
            category = tostring(t.category or "?"),
            speed = speed, range = range, also = 0,
        }
    end
end

table.sort(list, function(a, b)
    local ap = (a.category == "PLAYER" and a.speed >= STILL) and 2
        or (a.speed >= STILL and 1 or 0)
    local bp = (b.category == "PLAYER" and b.speed >= STILL) and 2
        or (b.speed >= STILL and 1 or 0)
    if ap ~= bp then return ap > bp end
    return a.range < b.range
end)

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
            kept[#kept + 1] = cand
        end
    end
    return kept
end

list = mergeDuplicates()

if #list == 0 then
    print(("No tracks (%d radar track(s) hidden)."):format(hidden))
    print("Check the radar bearing and that the target is in view.")
    log(("[%s] T34 no tracks hidden=%d"):format(ts(), hidden))
    return
end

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

for i = 1, shown do
    local e = list[i].entry
    local t = e.t
    log(("[%s] T34 track %d type=%s cat=%s radar=%s id=%s scanned=%s pos=(%s,%s,%s) vel=(%s,%s,%s)")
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
local up = aimUp(etype)

print(("following %s (%s) on %s"):format(short(etype), ecat, watch.name))
print(("aiming %s blocks above the reported point (body centre)"):format(num(up, 2)))
log(("[%s] T34 picked %d type=%s cat=%s radar=%s aimup=%s")
    :format(ts(), pick, etype, ecat, watch.name, num(up, 2)))

--------------------------------------------------------------------------
-- measure the scan age
--------------------------------------------------------------------------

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
    log(("[%s] T34 scan offset=%s spread=%s")
        :format(ts(), num(offset, 2), num(offMax - offMin, 2)))
else
    print("Offset not measured, guessing.")
    log(("[%s] T34 scan offset=guess"):format(ts()))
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

-- The lead needs a speed and a heading. The speed comes from the difference
-- of two scans, because getDeltaMovement() reads 0.08 for a player who walks
-- 0.21 and trusting it puts the lead a factor of 2.6 short (the t18 log).
--
-- That difference has one hole: a turn inside the five tick interval cancels
-- out. The target goes right, comes back, and the difference says it stood
-- still. The t30 log shows the cost - every shot whose measured speed fell to
-- 0.02-0.18 against a normal 0.28 missed by 1.2 to 3.2 blocks:
--
--   shot 15  v=0.18  lead_err 3.21     shot 63  v=0.06  lead_err 1.56
--   shot 25  v=0.14  lead_err 1.21     shot 76  v=0.10  lead_err 1.63
--   shot 28  v=0.13  lead_err 1.21     shot 136 v=0.10  lead_err 1.45
--
-- The API velocity cannot fill the hole. It is 3.5 times smaller than the
-- measured velocity, so its direction is dominated by the friction step and
-- not by the walk. Against shot 1 of the t30 log - vmeas=(-0.277,0,-0.026)
-- against vapi=(0.080,-0.078,0.080) - the cosine between the two is -0.71.
-- They disagree about which way the target is going.
--
-- So a collapsed difference is treated as an unknown, not as a slow target.
-- When the two scans cancel out the vector is noise, and leading along noise
-- is worse than not leading at all: on the reversal stub the applied lead
-- missed by 4.16 blocks at those moments while aiming straight at the target
-- missed by 2.74. The new rule is therefore to drop the lead on a collapse,
-- which needs no API velocity and no guess at the new heading.
--
-- Collapse is when the measured speed falls under COLLAPSE, well below the
-- 0.21 of a walk and above the 0.05 of a standing entity. A real stop cannot
-- get there in one scan: ground friction is 0.546 a tick, so 0.21 needs four
-- ticks to fall under 0.10 and the intermediate scan catches it on the way
-- down.
--
-- A second collapse at the top: v > VFAST is not a walk — it is a jump, a
-- cart, or a turn that cancels inside the interval. Leading along such a
-- vector throws the aim many blocks away. The t31 log has 19 such shots
-- (v=0.46…1.40); re-scoring shows that dropping the lead on them (median
-- miss 5.54) beats clamping the speed (median 5.79).
--
-- The two collapses are reported apart, because counting the t32 log by the
-- vmeas it recorded shows they are not the same event. Sorting its 39 collapsed
-- shots by the horizontal speed of vmeas:
--
--     vmeas < 0.10  (standing, or a turn that cancelled)  n=25  med 0.38
--     vmeas > 0.40  (jump, cart, turn)                    n=14  med 3.89
--
-- Dropping the lead is right for both, but only the fast ones are genuinely
-- unpredictable, so only they are worth a slower rate - see the notes at
-- V_SLOW. The label goes into the log so the split can be checked directly
-- instead of inferred from v, which t32 overwrote with V_FAST.
local COLLAPSE = 0.10

local function leadVel(measVel)
    local sp = math.sqrt((measVel.x or 0) ^ 2 + (measVel.z or 0) ^ 2)
    if sp < COLLAPSE then return { x = 0, y = 0, z = 0 }, "still" end
    if sp > VFAST then return { x = 0, y = 0, z = 0 }, "fast" end
    return { x = measVel.x, y = measVel.y, z = measVel.z }, nil
end

-- Scored only, never applied: the same shots against an API heading. The
-- real log says that heading is wrong, but no run has ever recorded the pair
-- side by side, so one 90 s pass settles it with data instead of argument.
-- Returns nil unless the difference has actually collapsed, so the comparison
-- is not diluted by shots where both rules agree.
local function apiHeadingVel(measVel, apiVel)
    local mvx, mvz = measVel.x or 0, measVel.z or 0
    local sp = math.sqrt(mvx * mvx + mvz * mvz)

    local avx = (apiVel and apiVel.x) or 0
    local avz = (apiVel and apiVel.z) or 0
    local am = math.sqrt(avx * avx + avz * avz)

    -- Only a difference that has actually collapsed is worth comparing, and
    -- only when the API value is far above what a standing player reports.
    -- 0.05 is above the horizontal noise of a still entity and below the
    -- 0.08 of a walking one.
    if sp > 0.10 or am < 0.05 then return nil end

    -- The target really moves about 2.6 times the reported delta (0.21 for
    -- 0.08), so the collapsed difference is replaced by the API heading at
    -- that scale rather than by the near zero the difference left behind.
    local sp2 = math.max(sp, am * 2.6)
    return { x = avx / am * sp2, y = 0, z = avz / am * sp2 }
end

-- pos is the reported point (feet); the aim is up above it
--
-- No vertical lead. The dead branch that used to sit here read `vel.vy`, but
-- the measured velocity carries `y`, so the condition was always false and the
-- term never ran - which turns out to be the right outcome, not a bug to fix.
-- Enabling it would have been expensive: scoring both logs against the term
-- they would have got puts mean |vert| at 0.43 -> 0.77 over the t32 run and
-- 0.58 -> 7.79 over the t33 run. The reason is that the measured vy is the
-- leftover of a five tick difference and reads up to -0.3 for a player on flat
-- ground, where the real vertical speed is zero; multiplying that by a 12 tick
-- flight throws the aim metres into the floor. The horizontal lead is measured
-- the same way but has something real to measure.
--
-- The branch is removed rather than left dead, because a dead condition reads
-- like working code and this one has already been mistaken for it once.
local function solveShot(pos, vel, extra, upAbove, scale)
    local k = scale or LEAD_SCALE
    local sx, sy, sz = mx, my + MUZZLE_UP, mz
    local yaw, pitch, t1
    local ax, ay, az
    for _ = 1, 3 do
        local lead = ((t1 or 0) + extra) * k
        ax = pos.x + (vel.x or 0) * lead
        az = pos.z + (vel.z or 0) * lead
        ay = pos.y + upAbove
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

-- speed from two consecutive scans, see the t19 notes
local meas = { pos = nil, scanned = nil, vel = nil, cosTurn = nil,
               turnCount = 0, leadScale = LEAD_SCALE }

local function feedScan(t)
    local sc = t.scannedTime
    local p = t.position
    if type(sc) ~= "number" then return end

    -- a radar that lost the target keeps repeating its last scan
    if offset and (tick() - offset - sc) > STALE_AGE then return end

    if meas.scanned and meas.pos and sc > meas.scanned then
        local dt = sc - meas.scanned
        if dt >= 1 and dt <= 8 then
            local vx = (p.x - meas.pos.x) / dt
            local vy = (p.y - meas.pos.y) / dt
            local vz = (p.z - meas.pos.z) / dt
            local sp = math.sqrt(vx * vx + vy * vy + vz * vz)
            if sp <= VMAX then
                -- how much the heading changed since the previous sample,
                -- horizontally only: a jump changes vy without changing where
                -- the target is going, and a turn changes where it is going
                if meas.vel then
                    local ax, az = meas.vel.x, meas.vel.z
                    local bx, bz = vx, vz
                    local la = math.sqrt(ax * ax + az * az)
                    local lb = math.sqrt(bx * bx + bz * bz)
                    local turned = false
                    if la > 0.05 and lb > 0.05 then
                        meas.cosTurn = (ax * bx + az * bz) / (la * lb)
                        turned = meas.cosTurn < TURN_COS_MIN
                    elseif la > 0.10 and lb < 0.05 then
                        -- A turn inside one scan interval cancels out: the
                        -- target went right, came back, and the difference of
                        -- the two positions says it stood still. Ground
                        -- friction is 0.546 a tick, so a real stop from 0.21
                        -- takes four ticks to fall under 0.05 and cannot look
                        -- like a cliff. A cliff is a turn, so treat it as one.
                        meas.cosTurn = -1
                        turned = true
                    else
                        meas.cosTurn = nil
                    end
                    if turned then
                        meas.lastTurn = tick()
                        meas.turnCount = meas.turnCount + 1
                    end
                end
                meas.vel = { x = vx, y = vy, z = vz }
            else
                meas.vel = nil
                meas.cosTurn = nil
            end
        elseif dt > 8 then
            meas.vel = nil
            meas.cosTurn = nil
        end
    end

    if not meas.scanned or sc > meas.scanned then
        meas.pos = { x = p.x, y = p.y, z = p.z }
        meas.scanned = sc
    end
end

local function resetMeas()
    meas.pos, meas.scanned, meas.vel, meas.cosTurn = nil, nil, nil, nil
end

--------------------------------------------------------------------------
-- loop
--------------------------------------------------------------------------

local state = {
    pos = { x = chosen.entry.t.position.x, y = chosen.entry.t.position.y,
            z = chosen.entry.t.position.z },
    apiVel = chosen.entry.t.velocity or { x = 0, y = 0, z = 0 },
    scanned = chosen.entry.t.scannedTime,
    missed = 0,
    speed = 0,
}

local shots = {}
local fired, lastFire = 0, -1000
local stopAt = tick() + RUN_SECONDS * 20
local lastReport = 0
local lastSweep = -1000
local passes, holdStale, holdLost, holdRange, holdNoVel = 0, 0, 0, 0, 0
local holdUncertain = 0
local holdFlight = 0
local lagFire = nil
local lastYaw, lastPitch = nil, nil

print("")
print(("Tracking for %d s."):format(RUN_SECONDS))
print("")

while tick() < stopAt do
    passes = passes + 1
    local now = tick()

    local tracks = readOne(watch)
    local t = tracks and findTarget(tracks, state.pos.x, state.pos.y, state.pos.z,
        state.speed, state.missed)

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
        feedScan(t)
        state.pos = { x = t.position.x, y = t.position.y, z = t.position.z }
        state.apiVel = t.velocity or { x = 0, y = 0, z = 0 }
        state.scanned = t.scannedTime
        state.missed = 0
    else
        state.missed = state.missed + 1
        resetMeas()
    end

    local age = t and trackAge(state.scanned) or nil
    local dx, dy, dz = state.pos.x - mx, state.pos.y - my, state.pos.z - mz
    local range = math.sqrt(dx * dx + dy * dy + dz * dz)

    local vel = meas.vel
    if vel then
        state.speed = math.sqrt(vel.x * vel.x + vel.y * vel.y + vel.z * vel.z)
    end

    if not t then
        holdLost = holdLost + 1
    elseif age > STALE_AGE then
        holdStale = holdStale + 1
    elseif range < MIN_RANGE or range > MAX_RANGE then
        holdRange = holdRange + 1
    else
        local extra = (age or 0) + (lagFire or LAG_INIT)

        -- What the gun is aimed at. A collapsed measurement is an unknown
        -- heading, so the lead is dropped for that shot rather than pointed
        -- along noise - see the notes at COLLAPSE.
        local useVel, collapseKind = leadVel(vel or { x = 0, y = 0, z = 0 })

        -- The lead must cover the whole gap between the scan and the shell
        -- leaving the barrel:
        --
        --     aim = pos + v * (age + lag + flight)
        --
        -- `age` is the age of the scan, `flight` comes from the ballistics,
        -- and `lag` is everything the program itself spends: the ballistic
        -- solve and the two peripheral calls that set the angles. t20
        -- measured only fire(), so every shot with age 0 fell exactly 1.00
        -- tick short (0.78 to 1.14 over nine shots). At 0.52 blocks a tick
        -- that is half a block, wider than the 0.6 hitbox of a player.
        --
        -- os.clock() counts whole ticks (OSAPI.clock is `clock * 0.05` and
        -- `clock` is bumped once per tick), so this catches the whole ticks
        -- only. That is still the bulk of it: fire() alone costs one.
        local now0 = tick()
        local yaw, pitch, t1, aim = solveShot(state.pos, useVel, extra, up, LEAD_SCALE)

        -- Hold fire when the shell would be in the air longer than the target's
        -- heading can be trusted. The solve has already produced the flight, so
        -- the test costs nothing. See the notes at MAX_FLIGHT for the numbers.
        if t1 and t1 > MAX_FLIGHT then
            yaw, pitch = nil, nil
            holdFlight = holdFlight + 1
        end

        -- The pause between rounds follows the speed of the target. See the
        -- notes at V_SLOW above for why the expected miss is not used here:
        -- a turn cannot be seen in the data before it has already happened.
        --
        -- The speed has to come from the raw measurement, not from useVel: a
        -- collapse zeroes useVel, and reading the pause off it would give the
        -- slowest rate to a target that is standing still.
        --
        -- t32 throttled every collapsed shot and the log shows that was
        -- backwards. Over the 23 shots where the target stood (02:57:49 to
        -- 02:57:57, vmeas all zeros) the aim error had a median of 0.33, five
        -- times better than the 1.83 of the rest of the run, and the rule
        -- still held them at cd=6.0 - 2.9 shots a second on the only part of
        -- the run where a hit was likely. Hits per second fell with it.
        --
        -- So the rate reads the measurement as it comes: a standing target is
        -- the slowest there is and gets CD_FAST. Only the fast collapse needs
        -- nothing extra, because its raw speed is already above V_FAST.
        local vh = math.sqrt((vel and vel.x or 0) ^ 2 + (vel and vel.z or 0) ^ 2)
        local lead = (t1 or 0) + (age or 0) + (lagFire or LAG_INIT)
        local quality = vh

        if yaw then
            if lastYaw == nil or math.abs(norm180(yaw - lastYaw)) > TURN_MIN then
                pcall(mount.setYaw, yaw)
                lastYaw = yaw
            end
            if lastPitch == nil or math.abs(pitch - lastPitch) > TURN_MIN then
                pcall(mount.setPitch, pitch + PITCH_TRIM)
                lastPitch = pitch
            end

            if not vel then
                holdNoVel = holdNoVel + 1
            else
                -- The pause follows the speed of the target, see the notes at
                -- V_SLOW above. A standing target gets the full rate, a running
                -- one waits between rounds.
                local q = math.min(math.max((vh - V_SLOW) / (V_FAST - V_SLOW), 0), 1)
                local cd = CD_FAST + (CD_SLOW - CD_FAST) * q
                if tick() - lastFire >= cd then
                    lastFire = tick()
                    fired = fired + 1
                    pcall(mount.fire)
                    local tAfter = tick()

                    -- from the scan being read to the shell leaving
                    local lag = tAfter - now0
                    if lag >= 0 and lag <= 8 then
                        lagFire = lagFire and (lagFire * 0.6 + lag * 0.4) or lag
                    end

                    -- Aim points for the same shot, so one run scores every
                    -- candidate against the same target and the same weather.
                    -- `aim` is the one the gun was actually pointed at.
                    --
                    -- `api` keeps the measured magnitude and takes the heading
                    -- from the API velocity, but only where the two scans have
                    -- collapsed - elsewhere it returns nil and is skipped, so
                    -- the comparison is not diluted by shots where the two
                    -- rules agree.
                    local apiV = vel and apiHeadingVel(vel, state.apiVel)
                    local _, _, tApi, aimApi
                    if apiV then
                        _, _, tApi, aimApi = solveShot(state.pos, apiV, extra, up, 1.0)
                    end
                    local _, _, tNone, aimNone = solveShot(state.pos, useVel, extra, up, 0.0)
                    -- The other point of the argument recorded in the notes at
                    -- LEAD_SCALE: the same solve at a half lead, scored against
                    -- the same arrival, so one run shows both ends of the curve.
                    local _, _, tHalf, aimHalf = solveShot(state.pos, useVel, extra, up, 0.5)

                    shots[#shots + 1] = {
                        n = fired, due = tAfter + (t1 or 0), aim = aim,
                        range = range, age = age, t1 = t1,
                        collapse = collapseKind,
                        -- the measured travel velocity, used to wind the scored
                        -- position back to the moment the shell arrives
                        p = { x = state.pos.x, y = state.pos.y, z = state.pos.z },
                        v = { x = vel.x, y = vel.y, z = vel.z },
                        alt = {
                            api = aimApi and { aim = aimApi, t = tApi },
                            none = aimNone and { aim = aimNone, t = tNone },
                            half = aimHalf and { aim = aimHalf, t = tHalf },
                        },
                    }

                    log(("[%s] T34 shot %d range=%s age=%s lag=%s "
                        .. "v=%s cd=%s yaw=%s pitch=%s t=%s collapse=%s "
                        .. "vmeas=(%s,%s,%s) vapi=(%s,%s,%s) aim=(%s,%s,%s)")
                        :format(ts(), fired, num(range, 1), num(age, 1),
                            num(lag, 2), num(vh, 2), num(cd, 1),
                            num(yaw, 2), num(pitch, 2), num(t1, 1),
                            collapseKind or "none",
                            num(vel.x, 3), num(vel.y, 3), num(vel.z, 3),
                            num(state.apiVel.x, 3), num(state.apiVel.y, 3),
                            num(state.apiVel.z, 3),
                            num(aim.x, 2), num(aim.y, 2), num(aim.z, 2)))
                end
            end
        end
    end

    local keep = {}
    for _, sh in ipairs(shots) do
        if tick() >= sh.due then
            local actual, late = nil, 0
            local tr = readOne(watch)
            if tr then
                -- Search around the predicted arrival point, not around the
                -- launch point: at 0.28 blocks a tick over a thirteen tick
                -- flight the target is 3.6 blocks away from where it was when
                -- the shot left, and a window drawn at the launch point loses
                -- most of the shots it should score.
                actual = findTarget(tr, sh.aim.x, sh.aim.y - up, sh.aim.z,
                    math.sqrt(sh.v.x ^ 2 + sh.v.y ^ 2 + sh.v.z ^ 2), 3)
            end
            if actual and offset and type(actual.scannedTime) == "number" then
                late = offset + actual.scannedTime - sh.due
                -- a radar that lost the target repeats its last scan, so a
                -- timestamp far from the arrival cannot be wound back
                if math.abs(late) > STALE_AGE then actual = nil end
            end

            if actual then
                -- the reported point is the feet, so the body centre is up
                -- above it; the score compares like with like
                local px = actual.position.x - sh.v.x * late
                local py = actual.position.y + up - sh.v.y * late
                local pz = actual.position.z - sh.v.z * late

                local function missAgainst(aimPoint)
                    local ex = px - aimPoint.x
                    local ey = py - aimPoint.y
                    local ez = pz - aimPoint.z
                    return math.sqrt(ex * ex + ey * ey + ez * ez),
                        math.sqrt(ex * ex + ez * ez), ey
                end

                local err, horiz, ey = missAgainst(sh.aim)
                local errApi, errNone, errHalf = -1, -1, -1
                if sh.alt and sh.alt.api then
                    errApi = missAgainst(sh.alt.api.aim)
                end
                if sh.alt and sh.alt.none then
                    errNone = missAgainst(sh.alt.none.aim)
                end
                if sh.alt and sh.alt.half then
                    errHalf = missAgainst(sh.alt.half.aim)
                end

                log(("[%s] T34 score %d lead_err=%s horiz=%s vert=%s range=%s age=%s "
                    .. "collapse=%s late=%s api=%s none=%s half=%s aim=(%s,%s,%s) actual=(%s,%s,%s)")
                    :format(ts(), sh.n, num(err, 2), num(horiz, 2), num(ey, 2),
                        num(sh.range, 1), num(sh.age, 1), sh.collapse or "none",
                        num(late, 1),
                        num(errApi, 2), num(errNone, 2), num(errHalf, 2),
                        num(sh.aim.x, 2), num(sh.aim.y, 2), num(sh.aim.z, 2),
                        num(px, 2), num(py, 2), num(pz, 2)))
                print(("shot %d: lead error %s (api %s, none %s, half %s)")
                    :format(sh.n, num(err, 2), num(errApi, 2), num(errNone, 2), num(errHalf, 2)))
            else
                local ex = (sh.p.x + sh.v.x * sh.t1) - sh.aim.x
                local ey = (sh.p.y + up) - sh.aim.y
                local ez = (sh.p.z + sh.v.z * sh.t1) - sh.aim.z
                local err = math.sqrt(ex * ex + ey * ey + ez * ez)
                log(("[%s] T34 score %d extrapolated_err=%s range=%s")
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
print(("Held fire: no speed yet %d, lost %d, stale %d, range %d, flight %d, uncertain %d")
    :format(holdNoVel, holdLost, holdStale, holdRange, holdFlight, holdUncertain))
log(("[%s] T34 done shots=%d passes=%d novel=%d lost=%d stale=%d range=%d flight=%d uncertain=%d aimup=%s")
    :format(ts(), fired, passes, holdNoVel, holdLost, holdStale, holdRange,
        holdFlight, holdUncertain, num(up, 2)))
if logf then logf.close() end
