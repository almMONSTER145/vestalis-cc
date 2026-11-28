-- t12_calibrate45.lua
-- Measure shell speed at 45 degrees. FIRES SHOTS.
--
-- Why the last run found nothing:
--   RadarScanningBlockBehavior.tick() only scans when
--       level.getGameTime() % 5 == 1        -- once every 5 ticks
--   and the instance config has
--       radarYScanRange = 20                -- only 20 blocks of vertical view
--   Firing straight up at pitch 90 sent the shell out of that 20 block band
--   before a single scan happened.
--
--   At 45 degrees the shell climbs slowly and travels forward, so it stays
--   inside the cone long enough to be sampled a few times.
--
-- Setup:
--   computer touching the cannon mount
--   radar reachable, range >= 70 blocks in the firing direction
--   cannon assembled and loaded, clear line of fire
--
-- Fire along open ground or sky, not into a wall.

local RESULTS = "test_results.txt"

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

local function vecLen(v)
    if type(v) ~= "table" then return nil end
    local x, y, z = v.x or 0, v.y or 0, v.z or 0
    return math.sqrt(x * x + y * y + z * z)
end

local radar, radarName
for _, n in ipairs(peripheral.getNames()) do
    local methods = peripheral.getMethods(n) or {}
    local has = {}
    for _, m in ipairs(methods) do has[m] = true end
    if has["getTracks"] and has["getDishCount"] then
        radar, radarName = peripheral.wrap(n), n
        break
    end
end

local mount = peripheral.find("cannon_mount")
    or peripheral.find("fixed_mount")
    or peripheral.find("compact_mount")

print("=== T12 calibration at 45 degrees ===")
print("")

if not radar then print("No radar found. Aborting.") return end
if not mount then print("No cannon mount found. Aborting.") return end

local mountName = peripheral.getName(mount)
print("radar: " .. radarName)
print("mount: " .. mountName)

local _, rpos = pcall(radar.getPosition)
local _, rrange = pcall(radar.getRange)
print(("radar at (%s,%s,%s) range %s")
    :format(num(rpos and rpos.x, 1), num(rpos and rpos.y, 1),
        num(rpos and rpos.z, 1), tostring(rrange)))

local _, run = pcall(mount.isRunning)
print("assembled: " .. tostring(run))

if not run then
    if ask("Assemble now? (y/n)") ~= "y" then
        print("A disassembled cannon cannot fire. Stopping.")
        return
    end
    local ok, res = pcall(mount.assemble)
    print(("assemble -> ok=%s res=%s"):format(tostring(ok), tostring(res)))
    sleep(1)
end

-- 45 degrees, as requested
print("")
print("Setting pitch 45, yaw 0.")
if mount.setPitch then pcall(mount.setPitch, 45) end
if mount.setYaw then pcall(mount.setYaw, 0) end
sleep(1)

local _, pitch = pcall(mount.getPitch)
local _, yaw = pcall(mount.getYaw)
print(("pitch=%s yaw=%s"):format(num(pitch), num(yaw)))
log(("[%s] T12 setup pitch=%s yaw=%s radar=%s range=%s")
    :format(ts(), num(pitch), num(yaw), radarName, tostring(rrange)))

print("")
print("This fires REAL SHOTS. The shell must fly into open sky for 70 blocks.")
if ask("Fire 1 shot and measure? (y/n)") ~= "y" then
    print("Cancelled.")
    return
end

log(("=== T12 calibration at 45 ==="))

-- collect projectile tracks, keyed by id so one shell is followed over time
local function projectileTracks()
    local ok, tracks = pcall(radar.getTracks)
    if not ok or type(tracks) ~= "table" then return {} end
    local out = {}
    for _, t in ipairs(tracks) do
        if t.category == "PROJECTILE" then out[#out + 1] = t end
    end
    return out
end

print("")
print("Firing...")
local okFire, errFire = pcall(mount.fire)
print(("fire -> ok=%s %s"):format(tostring(okFire), tostring(errFire)))
log(("[%s] T12 fire ok=%s %s"):format(ts(), tostring(okFire), tostring(errFire)))

-- 120 polls at 50 ms = 6 s, the radar refreshes every 5 ticks
-- so this covers ~24 scan cycles
local seen = {}
local order = {}
local polls = 120

for i = 1, polls do
    local tracks = projectileTracks()
    for _, t in ipairs(tracks) do
        local id = tostring(t.id)
        local rec = seen[id]
        if not rec then
            rec = { id = id, first = i, count = 0, samples = {} }
            seen[id] = rec
            order[#order + 1] = rec
        end
        -- a scan updates position and velocity in place, so only record a
        -- sample when scannedTime moves on
        local st = tonumber(t.scannedTime) or 0
        local last = rec.samples[#rec.samples]
        if not last or last.st ~= st then
            rec.samples[#rec.samples + 1] = {
                st = st,
                poll = i,
                pos = t.position,
                vel = t.velocity,
                speed = vecLen(t.velocity),
                etype = t.entityType,
            }
            rec.count = rec.count + 1
        end
    end
    sleep(0.05)
end

print("")
if #order == 0 then
    print("Still no PROJECTILE track.")
    print("")
    print("Checks, in order of likelihood:")
    print("  1. was the cannon actually loaded? fire() returns ok even when")
    print("     the breech is empty and nothing comes out")
    print("  2. did the shell leave the 90 degree cone or the 70 block range")
    print("     before the first scan, which happens once every 5 ticks")
    print("  3. does this radar see projectiles at all, check the detection")
    print("     filter on the Monitor, projectile must be enabled")
    log(("[%s] T12 RESULT no-projectile-track"):format(ts()))
else
    print(("projectiles followed: %d"):format(#order))
    log(("[%s] T12 projectiles=%d"):format(ts(), #order))

    for idx, rec in ipairs(order) do
        print("")
        print(("--- projectile %d  id=%s ---"):format(idx, rec.id))
        print(("  samples: %d"):format(rec.count))
        log(("[%s] T12 projectile id=%s samples=%d")
            :format(ts(), rec.id, rec.count))

        for _, s in ipairs(rec.samples) do
            print(("   poll %3d  speed=%-7s pos=(%s,%s,%s) vel=(%s,%s,%s)")
                :format(s.poll, num(s.speed, 3),
                    num(s.pos and s.pos.x), num(s.pos and s.pos.y), num(s.pos and s.pos.z),
                    num(s.vel and s.vel.x, 3), num(s.vel and s.vel.y, 3),
                    num(s.vel and s.vel.z, 3)))
            log(("[%s] T12 s id=%s poll=%d speed=%s pos=%s,%s,%s vel=%s,%s,%s")
                :format(ts(), rec.id, s.poll, num(s.speed, 4),
                    num(s.pos and s.pos.x, 3), num(s.pos and s.pos.y, 3),
                    num(s.pos and s.pos.z, 3), num(s.vel and s.vel.x, 4),
                    num(s.vel and s.vel.y, 4), num(s.vel and s.vel.z, 4)))
        end

        -- distance between consecutive scans tells the real speed even if
        -- the velocity field turns out to be something else
        if #rec.samples >= 2 then
            print("")
            print("  --- speed from positions ---")
            for i = 2, #rec.samples do
                local a, b = rec.samples[i - 1], rec.samples[i]
                if a.pos and b.pos then
                    local dx = (b.pos.x or 0) - (a.pos.x or 0)
                    local dy = (b.pos.y or 0) - (a.pos.y or 0)
                    local dz = (b.pos.z or 0) - (a.pos.z or 0)
                    local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
                    local dticks = (b.st - a.st)
                    local perTick = dticks > 0 and (dist / dticks) or 0
                    print(("   %d->%d  dist=%s over %s ticks = %s b/tick")
                        :format(i - 1, i, num(dist, 3), tostring(dticks),
                            num(perTick, 4)))
                    log(("[%s] T12 derived id=%s dist=%s dticks=%s bpt=%s")
                        :format(ts(), rec.id, num(dist, 4), tostring(dticks),
                            num(perTick, 4)))
                end
            end
        end

        local first = rec.samples[1]
        if first and first.speed then
            print("")
            print(("  muzzle speed ~ %s b/tick = %s b/s")
                :format(num(first.speed, 3), num(first.speed * 20, 1)))
            log(("[%s] T12 RESULT id=%s speed_bpt=%s speed_bps=%s type=%s")
                :format(ts(), rec.id, num(first.speed, 4),
                    num(first.speed * 20, 1), tostring(first.etype)))
        end
    end
end

print("")
print("Results appended to " .. RESULTS)
