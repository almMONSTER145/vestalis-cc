-- t15_lead.lua
-- Aim with lead and fire. THE REAL THING.
--
-- Shell numbers, read from the mod's own data files, not fitted:
--
--   gravity  -0.025 blocks/tick^2   drag 0.01 linear   quadratic_drag false
--   (data/createbigcannons/munition_properties/projectiles/flak_autocannon.json)
--
--   muzzle speed v0 = 7.520 blocks/tick, back-solved from three t14 shots:
--     sample 6.9926 at 52.7 blocks -> 7.520
--     sample 6.8548 at 66.5 blocks -> 7.520
--     sample 7.0626 at 45.7 blocks -> 7.519
--
-- The shell does NOT fly flat. Firing level, it drops about 22 blocks over
-- 260, which is why the first lead shots missed so badly. The pitch is solved
-- by stepping the real integrator, see tickPlane() below.
--
-- How the lead works:
--   one drag coefficient hits all three components, so the horizontal heading
--   never bends and the shot splits into a yaw (bearing) and a vertical plane
--   along that bearing. Solve the plane for the pitch, iterate because flight
--   time depends on pitch and the lead depends on flight time.
--
-- Usage:
--   run it, pick a track from the list, it aims and fires one shot.

local RESULTS = "test_results.txt"

-- calibration ---------------------------------------------------------------
local V0 = 7.520          -- muzzle speed, blocks per tick
local DRAG = 0.01         -- per tick multiplier is (1 - DRAG)
local GRAV = 0.025        -- shell gravity, blocks per tick^2 (magnitude)
local PITCH_TRIM = 0.0    -- degrees added to the solved pitch, last resort

-- cannonPitch is an angle above horizontal, and a positive value raises the
-- barrel whichever way the mount faces. From the bytecode:
--
--   CannonMountBlockEntity.updateContraptionAngles():
--     contraption.pitch = cannonPitch * sign     (sign from the orientation)
--   PitchOrientedContraptionEntity:
--     setXRot(-pitch)
--
-- The two signs cancel, and the in-game check agrees: setPitch(+10) on a mount
-- facing south sent the barrel up.
--
-- PITCH_SIGN exists only as a safety valve, leave it at 1.
local PITCH_SIGN = 1      -- a positive pitch raises the barrel, see below
local MUZZLE_FWD = 1.5    -- blocks from the mount block to the muzzle
-- The mod's own targeting solver starts the trajectory at
--   mount.getBlockPos().above(2).getCenter()   ->  y + 2.5
-- so the shell leaves two blocks above the mount block, not half a block.
local MUZZLE_UP = 2.5     -- blocks up from the mount block
local SCAN_LAG = 3        -- ticks the track is already stale (scan runs every 5)
local MIN_RANGE = 3       -- below this the shell spawns almost on the target

-- projectile_lifetime is a real field in the autocannon material data, and it
-- does cap how far a shell can travel. It is NOT what was wrong before: a shot
-- that hit at 162 blocks proves this barrel's shells outlive 11 ticks. The
-- earlier "out of reach" reading came from a broken measurement in t16, which
-- kept only one sample per track id and concluded the shell had vanished.
--
-- Leave this at 0 unless you actually see shells stopping short. Then look up
-- your barrel material and set the real number:
--   cast_iron 11 -> 78 blocks    bronze 25 -> 166 blocks
--   example   30 -> 195 blocks   steel  60 -> 339 blocks
local SHELL_LIFETIME = 0  -- ticks, 0 = do not check

-- target list filters. An activated radar (antenna rotator running) turns
-- into a hitboxed entity, so the radar reports itself as a track and floods
-- the 51x19 screen. Those are dropped by position, against the radar's own
-- coordinates, which is what EXCLUDE_RADAR does.
--
-- Do not filter on speed to hide the radars. A standing target has speed 0
-- and would be filtered out too. HIDE_STATIONARY exists only if the list is
-- still too long to read on one screen.
local EXCLUDE_RADAR = true      -- drop tracks at a radar position
local RADAR_RADIUS = 5          -- blocks: how close to a radar counts as the radar
local RADAR_TYPES = "stationary_contraction contraction radar"
local HIDE_STATIONARY = false   -- drop anything slower than 0.05 b/tick
local MAX_LIST = 9              -- rows to print, keep it inside one screen

local function ts()
    local ok, s = pcall(os.date, "%Y-%m-%d %H:%M:%S")
    return ok and s or ("t=" .. tostring(math.floor(os.clock())))
end

local function log(line)
    local f = fs.open(RESULTS, "a")
    if f then
        f.writeLine(line)
        f.close()
    end
end

local function ask(prompt)
    write(prompt .. " ")
    return (read() or ""):lower():sub(1, 1)
end

local function num(v, d)
    if type(v) == "number" then return ("%." .. (d or 2) .. "f"):format(v) end
    return tostring(v)
end

-- "entity.createbigcannons.flak_autocannon" -> "flak_autocannon"
local function short(etype)
    return tostring(etype or "?"):match("([^%.]+)$") or "?"
end

local SHORT_CAT = {
    PLAYER = "PLR", MOB = "MOB", HOSTILE = "HOS", ANIMAL = "ANI",
    SABLE = "SAB", PROJECTILE = "PRJ", CONTRAPTION = "CTR",
    ITEM = "ITM", MISC = "MSC",
}

local function cat(t)
    local c = tostring(t or "?")
    return SHORT_CAT[c] or c:sub(1, 3)
end

local function norm180(a)
    a = a % 360
    if a > 180 then a = a - 360 end
    return a
end

-- math.atan2 exists in the Lua build CC ships, but fall back just in case
local atan2 = math.atan2 or function(y, x)
    if x > 0 then return math.atan(y / x) end
    if x < 0 and y >= 0 then return math.atan(y / x) + math.pi end
    if x < 0 and y < 0 then return math.atan(y / x) - math.pi end
    if x == 0 and y > 0 then return math.pi / 2 end
    if x == 0 and y < 0 then return -math.pi / 2 end
    return 0
end

--------------------------------------------------------------------------
-- find the hardware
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

print("=== T15 lead shot ===")
print("")

if #radars == 0 then print("No radar. Aborting.") return end
if not mount then print("No mount. Aborting.") return end

local _, mx = pcall(mount.getX)
local _, my = pcall(mount.getY)
local _, mz = pcall(mount.getZ)
local _, mdir = pcall(mount.getDirection)

if type(mx) ~= "number" then
    print("Cannot read the mount position. Aborting.")
    return
end

print(("mount at (%s,%s,%s) facing %s")
    :format(num(mx, 0), num(my, 0), num(mz, 0), tostring(mdir)))
print(("calibration: v0=%.3f b/tick, drag=%.3f"):format(V0, DRAG))

-- which way does the barrel point right now, that is our base yaw
local _, curYaw = pcall(mount.getYaw)
print("current yaw: " .. num(curYaw))

-- positions of every radar, used to drop the radar's own antenna platform
-- from the target list
local radarAt = {}
for _, r in ipairs(radars) do
    local ok, p = pcall(r.dev.getPosition)
    if ok and type(p) == "table" and type(p.x) == "number" then
        radarAt[#radarAt + 1] = p
    end
end
print(("radar positions known: %d"):format(#radarAt))

local function nearRadar(t)
    for _, p in ipairs(radarAt) do
        local dx = (t.pos.x or 0) - p.x
        local dy = (t.pos.y or 0) - p.y
        local dz = (t.pos.z or 0) - p.z
        if dx * dx + dy * dy + dz * dz <= RADAR_RADIUS * RADAR_RADIUS then
            return true
        end
    end
    return false
end

local function isRadarTrack(t, speed)
    if not EXCLUDE_RADAR then return false end
    -- Only something standing still can be the radar's own platform. Without
    -- the speed check a target that happens to fly past a radar disappears.
    if speed >= 0.05 then return false end
    -- Position is the trustworthy test. Do NOT drop a track on its type name
    -- alone: a target built out of Create blocks is reported as
    -- entity.create.stationary_contraction, which is the same name the radar
    -- platform carries, and it would silently vanish from the list. Match on
    -- the name only when the radar positions are unavailable to check against.
    if #radarAt > 0 then return nearRadar(t) end
    local et = tostring(t.etype)
    for w in RADAR_TYPES:gmatch("%S+") do
        if et:find(w, 1, true) then return true end
    end
    return false
end

--------------------------------------------------------------------------
-- gather tracks from every radar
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
                        pos = t.position, vel = t.velocity or { x = 0, y = 0, z = 0 },
                        scanned = t.scannedTime,
                    }
                end
            end
        end
    end
    return map
end

local tracks = allTracks()

local list = {}
for id, t in pairs(tracks) do
    local vx, vy, vz = t.vel.x or 0, t.vel.y or 0, t.vel.z or 0
    local speed = math.sqrt(vx * vx + vy * vy + vz * vz)
    local keep = not isRadarTrack(t, speed)
    if keep and HIDE_STATIONARY and speed < 0.05 then keep = false end
    if keep then
        local dx = (t.pos.x or 0) - mx
        local dy = (t.pos.y or 0) - my
        local dz = (t.pos.z or 0) - mz
        list[#list + 1] = {
            id = t.id, etype = t.etype, category = t.category,
            pos = t.pos, vel = t.vel, scanned = t.scanned,
            speed = speed,
            range = math.sqrt(dx * dx + dy * dy + dz * dz),
        }
    end
end

-- Sort before trimming, and put what is actually shootable first: moving
-- targets ahead of still ones, then the nearest. Trimming an unsorted list
-- picks in pairs() order, which is random, so the one target worth hitting
-- could be the one dropped.
table.sort(list, function(a, b)
    local am, bm = a.speed >= 0.05, b.speed >= 0.05
    if am ~= bm then return am end
    return a.range < b.range
end)

if #list > MAX_LIST then
    for i = MAX_LIST + 1, #list do
        list[i] = nil
    end
end

if #list == 0 then
    print("")
    print("No usable track. Put a target in the air first.")
    return
end

print("")
print("--- targets ---")
-- One line per target. The terminal is 51x19 and the header already takes
-- eight lines, so two lines each would scroll the first targets off the top
-- and CC cannot scroll back. Details print after a target is picked.
for i, t in ipairs(list) do
    print(("%2d. %-18s %-4s r=%-6s v=%s")
        :format(i, short(t.etype), cat(t.category),
            num(t.range, 1), num(t.speed, 2)))
end

print("")
write("Pick a target number (0 to cancel): ")
local pick = tonumber(read() or "")
if not pick or pick < 1 or pick > #list then
    print("Cancelled.")
    return
end

local target = list[pick]

-- Details of the one chosen, so the list itself can stay one line each.
-- scannedTime is what pins SCAN_LAG down: compare it with the radar's own
-- clock, or watch how it moves between two runs, and the assumed 3 ticks can
-- be replaced by the real age instead of guessed.
print(("picked: %s cat=%s scan=%s")
    :format(short(target.etype), cat(target.category), tostring(target.scanned)))
print(("    pos=(%s,%s,%s) vel=(%s,%s,%s)")
    :format(num(target.pos.x, 1), num(target.pos.y, 1), num(target.pos.z, 1),
        num(target.vel.x or 0, 2), num(target.vel.y or 0, 2), num(target.vel.z or 0, 2)))

--------------------------------------------------------------------------
-- ballistics
--------------------------------------------------------------------------
--
-- Physics taken from the mod itself, not fitted:
--
--   data/createbigcannons/munition_properties/projectiles/flak_autocannon.json
--       "gravity": -0.025, "drag": 0.01, "quadratic_drag": false
--   data/minecraft/dimension_munition_properties/overworld.json
--       "gravity_multiplier": 1, "drag_multiplier": 1
--
--   AbstractCannonProjectile.getForces():
--       dragForce = min(drag * |v|, |v|)          (quadratic only if flagged)
--       force     = normalize(v) * (-dragForce) + (0, gravity, 0)
--
--   normalize(v) * |v| is just v, so the force is linear in v. And tick()
--   integrates it Verlet style, half the force goes into the position:
--       pos = pos + v + 0.5 * F(v)
--       v   = v + F(v)
--
-- One drag coefficient applied to all three components means the horizontal
-- heading never bends, so the flight can be solved in the vertical plane
-- along the barrel. That is what tickPlane() does, one step per tick, the same
-- arithmetic as tick().
--
-- This matters: firing flat, the shell drops about 22 blocks over 260, not the
-- couple of blocks it looked like when watching it fly.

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
        -- pos += v + 0.5 * F(v), with F = (-drag * v) + (0, -gravity, 0)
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
    return nil                      -- never reached the target
end

-- pitch that puts the shell at height dy after crossing R, by bisection.
-- The reachable band must be found first: at near vertical pitch the shell
-- never travels R horizontally, and that must not read as "out of range".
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

local dx = (target.pos.x or 0) - mx
local dy0 = (target.pos.y or 0) - my
local dz = (target.pos.z or 0) - mz
local slant = math.sqrt(dx * dx + dy0 * dy0 + dz * dz)

if slant < MIN_RANGE then
    print("")
    print(("TARGET TOO CLOSE: %s blocks. Below about %s blocks the shell spawns")
        :format(num(slant, 1), MIN_RANGE))
    print("almost on top of the target and there is nothing to aim at.")
    log(("[%s] T15 skipped, too close range=%s"):format(ts(), num(slant, 1)))
    return
end

-- Reach check, off by default. Only useful if shells are seen stopping short
-- in mid air, which points at projectile_lifetime rather than at the aiming.
if SHELL_LIFETIME > 0 then
    local vh = V0
    local travelled = 0
    for _ = 1, SHELL_LIFETIME do
        travelled = travelled + vh * (1 - 0.5 * DRAG)
        vh = vh * (1 - DRAG)
    end
    if slant > travelled then
        print("")
        print(("OUT OF REACH: target is %s blocks away, the shell only flies %s.")
            :format(num(slant, 1), num(travelled, 0)))
        print(("The shell is discarded after %d ticks (projectile_lifetime).")
            :format(SHELL_LIFETIME))
        print("This is the ammo, not the aiming. Either move closer or use a")
        print("barrel material with a longer projectile_lifetime:")
        print("  cast_iron 11 ->  78 blocks    bronze 25 -> 166 blocks")
        print("  example   30 -> 195 blocks    steel  60 -> 339 blocks")
        print("Raise SHELL_LIFETIME at the top once the barrel matches.")
        log(("[%s] T15 out of reach range=%s limit=%s lifetime=%d")
            :format(ts(), num(slant, 1), num(travelled, 0), SHELL_LIFETIME))
        return
    end
    print(("reach ok: %s of %s blocks used by the shell's lifetime")
        :format(num(slant, 0), num(travelled, 0)))
end

-- The shell does not leave the centre of the mount block, it leaves two blocks
-- above it, which is where the mod's own solver starts the trajectory:
--   mount.getBlockPos().above(2).getCenter()
-- Start the iteration there, otherwise the first pass solves a shot from a
-- point 2 blocks too low and the pitch comes out short. Then walk the firing
-- point out along the barrel until the lead and the pitch stop moving.
local sx, sy, sz = mx, my + MUZZLE_UP, mz
local yaw, pitch, t1, dropAtR
local aimX, aimY, aimZ

for pass = 1, 3 do
    -- the track is already SCAN_LAG ticks old when getTracks returns it, and
    -- the target keeps moving for the whole flight
    local lead = (t1 or slant / V0) + SCAN_LAG
    aimX = (target.pos.x or 0) + (target.vel.x or 0) * lead
    aimY = (target.pos.y or 0) + (target.vel.y or 0) * lead
    aimZ = (target.pos.z or 0) + (target.vel.z or 0) * lead

    local vx = aimX - sx
    local vz = aimZ - sz
    local R = math.sqrt(vx * vx + vz * vz)

    yaw = norm180(math.deg(atan2(-vx, vz)))

    local solved, t = solvePitch(R, aimY - sy)
    if not solved then
        print("Target is out of range for this shell.")
        return
    end
    pitch = solved + PITCH_TRIM
    t1 = t
    dropAtR = tickPlane(0, R)

    -- unit vector along the barrel: MC yaw 0 = +z, 90 = -x, pitch up is +y
    local ry2, rp = math.rad(yaw), math.rad(pitch)
    local c = math.cos(rp)
    sx = mx + MUZZLE_FWD * (-math.sin(ry2)) * c
    sy = my + MUZZLE_FWD * math.sin(rp) + MUZZLE_UP
    sz = mz + MUZZLE_FWD * math.cos(ry2) * c

    if pass == 3 then
        print("")
        print(("range: %s blocks   flight time: %s ticks (%s s)")
            :format(num(R, 1), num(t1, 1), num(t1 / 20, 2)))
        print(("lead time: %s ticks (scan lag %s included)")
            :format(num(t1 + SCAN_LAG, 1), SCAN_LAG))
        print(("shell drop at this range: %s blocks below a flat shot")
            :format(num(-dropAtR, 1)))
    end
end

print(("aim point: (%s, %s, %s)"):format(num(aimX, 1), num(aimY, 1), num(aimZ, 1)))
print(("firing point: (%s, %s, %s)")
    :format(num(sx, 1), num(sy, 1), num(sz, 1)))

print(("computed yaw=%s pitch=%s"):format(num(yaw, 2), num(pitch, 2)))
log(("[%s] T15 target=%s range=%s t=%s yaw=%s pitch=%s scan=%s")
    :format(ts(), short(target.etype), num(slant, 1), num(t1, 2),
        num(yaw, 2), num(pitch, 2), tostring(target.scanned)))

--------------------------------------------------------------------------
-- aim and fire
--------------------------------------------------------------------------

local _, run = pcall(mount.isRunning)
if not run then
    if ask("Assemble now? (y/n)") ~= "y" then
        print("Cannot fire while disassembled. Stopping.")
        return
    end
    local ok, res = pcall(mount.assemble)
    print(("assemble -> ok=%s res=%s"):format(tostring(ok), tostring(res)))
    sleep(1)
end

--------------------------------------------------------------------------
-- which way a positive pitch points the barrel
--------------------------------------------------------------------------
--
-- Settled from the bytecode, no guessing needed:
--
--   CannonMountBlockEntity.updateContraptionAngles():
--     contraption.pitch = cannonPitch * sign,  sign = +1 or -1 by orientation
--   PitchOrientedContraptionEntity:
--     setXRot(-pitch)
--
-- The two signs cancel, so a positive cannonPitch raises the barrel whichever
-- way the mount faces. That also matches the in-game check: setPitch(+10) on a
-- mount facing south sent the barrel up. The earlier facing table was wrong.

local sign = PITCH_SIGN

-- the solved pitch is above horizontal, the mount takes it as is
local mountPitch = pitch * sign + PITCH_TRIM * sign
print(("sending to the mount: yaw=%s pitch=%s (trim %s)")
    :format(num(yaw, 2), num(mountPitch, 2), num(PITCH_TRIM, 2)))

if mount.setYaw then
    local ok, err = pcall(mount.setYaw, yaw)
    print(("setYaw(%s) ok=%s %s"):format(num(yaw), tostring(ok), tostring(err)))
end
if mount.setPitch then
    local ok, err = pcall(mount.setPitch, mountPitch)
    print(("setPitch(%s) ok=%s %s"):format(num(mountPitch), tostring(ok), tostring(err)))
end

-- let the contraption pick the angles up, it happens in tick()
sleep(0.3)

local _, ry = pcall(mount.getYaw)
local _, rp = pcall(mount.getPitch)
print(("read back: yaw=%s pitch=%s"):format(num(ry), num(rp)))

-- Both angles have to stick. Compare against what was actually sent, which is
-- the sign-corrected pitch, not the "above horizontal" one. The mount clamps
-- its own pitch to getMaxDepress/getMaxElevate, so a mismatch here is real.
local okYaw = type(ry) == "number" and math.abs(norm180(ry - yaw)) < 3
local okPitch = type(rp) == "number" and math.abs(rp - mountPitch) < 1.0
if not (okYaw and okPitch) then
    print("")
    if not okYaw then
        print("yaw did not take. HANDLE mode (a seat on the breech) or another")
        print("controller owns the mount.")
    end
    if not okPitch then
        print(("pitch clamped: asked %s, got %s. The mount cannot reach this")
            :format(num(mountPitch, 2), num(rp, 2)))
        print("angle, the shot would pass low. Move closer or to a flatter line.")
    end
    print("Firing anyway would miss.")
    if ask("Fire anyway? (y/n)") ~= "y" then
        print("Aborted.")
        return
    end
end

print("")
print("FIRES 1 REAL SHOT.")
if ask("Fire? (y/n)") ~= "y" then
    print("Cancelled.")
    return
end

local okFire, errFire = pcall(mount.fire)
print(("fire -> ok=%s %s"):format(tostring(okFire), tostring(errFire)))
log(("[%s] T15 fire ok=%s %s"):format(ts(), tostring(okFire), tostring(errFire)))

--------------------------------------------------------------------------
-- watch for the hit
--------------------------------------------------------------------------

print("")
print("Watching the target for 3 s...")
local hit = false
local lastRange = slant

for i = 1, 120 do
    local now = allTracks()
    local t = now[target.id]
    if t and t.pos then
        local ddx = (t.pos.x or 0) - mx
        local ddz = (t.pos.z or 0) - mz
        local ddy = (t.pos.y or 0) - my
        local r = math.sqrt(ddx * ddx + ddy * ddy + ddz * ddz)
        if i % 20 == 0 then
            print(("  t+%s ticks  target range=%s"):format(num(i / 2, 0), num(r, 1)))
        end
        lastRange = r
    else
        -- the track vanished. Either the shell connected, or the target left
        -- the radar's 20 block vertical scan window. Judge it by eye.
        print(("  target track gone at t+%s ticks")
            :format(num(i / 2, 0)))
        hit = true
        break
    end
    sleep(0.025)
end

print("")
if hit then
    print("RESULT: track lost. Hit, or the target flew out of the scan window.")
    log(("[%s] T15 RESULT track lost"):format(ts()))
else
    print(("RESULT: target survived, final range %s"):format(num(lastRange, 1)))
    print("")
    print("Compare where the shell actually went, then tune in this order:")
    print("  1. PITCH_TRIM at the top, in degrees. Shell low, raise it; high,")
    print("     lower it. A constant error here means V0 is slightly off.")
    print("  2. MUZZLE_FWD, the distance from the mount block to the muzzle.")
    print("     Shell consistently left or right of the target points here.")
    print("  3. V0, only if you switched ammo. Recalibrate with t14.")
    print("")
    print("gravity and drag are read from the mod's own data files and are not")
    print("fitting parameters, do not touch GRAV or DRAG.")
    log(("[%s] T15 RESULT miss range=%s"):format(ts(), num(lastRange, 1)))
end

print("")
print("Results appended to " .. RESULTS)
