-- t14_horizontal.lua
-- Fire flat, towards the radars, and watch for the shell. FIRES SHOTS.
--
-- Why this angle:
--   radarYScanRange = 20   -- the radar only sees 20 blocks up and down
--   the scanner runs once every 5 ticks (getGameTime() % 5 == 1)
--   a shell at 45 degrees climbs out of that 20 block band before the first
--   scan happens, so it is never reported
--
--   Firing flat keeps the shell at the same height as the radar for its whole
--   flight, so the only thing that can hide it is the horizontal field of
--   view, which is 90 degrees.
--
-- Also: the radars sit north of the cannon, and yaw 0 is south, so the shell
-- was flying away from them. This fires at yaw 180, straight at the radars.
--
-- Setup: cannon assembled and loaded, clear line of fire towards the radars.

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
    if type(v) == "number" then return ("%." .. (d or 1) .. "f"):format(v) end
    return tostring(v)
end

local function vecLen(v)
    if type(v) ~= "table" then return nil end
    local x, y, z = v.x or 0, v.y or 0, v.z or 0
    return math.sqrt(x * x + y * y + z * z)
end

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

print("=== T14 flat shot at the radars ===")
print("")

if #radars == 0 then print("No radar. Aborting.") return end
if not mount then print("No mount. Aborting.") return end

local mountName = peripheral.getName(mount)
print(("radars: %d"):format(#radars))
print("mount: " .. mountName)

local _, mx = pcall(mount.getX)
local _, my = pcall(mount.getY)
local _, mz = pcall(mount.getZ)
local _, mdir = pcall(mount.getDirection)
print(("mount at (%s,%s,%s) facing %s")
    :format(tostring(mx), tostring(my), tostring(mz), tostring(mdir)))

-- where are the radars relative to the cannon
local _, r1pos = pcall(radars[1].dev.getPosition)
if r1pos then
    print(("first radar at (%s,%s,%s)")
        :format(num(r1pos.x), num(r1pos.y), num(r1pos.z)))
    if type(mz) == "number" and type(r1pos.z) == "number" then
        local dz = r1pos.z - mz
        print(("  radar is %s blocks in z, so it is to the %s")
            :format(num(math.abs(dz), 1), dz < 0 and "north (-z)" or "south (+z)"))
    end
end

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

-- flat, towards the radars
print("")
print("pitch 0, yaw 180 (north, towards the radars).")
print("Aim the barrel so the shell flies over open ground to the radars.")
if mount.setPitch then pcall(mount.setPitch, 0) end
if mount.setYaw then pcall(mount.setYaw, 180) end
sleep(1)
local _, pitch = pcall(mount.getPitch)
local _, yaw = pcall(mount.getYaw)
print(("pitch=%s yaw=%s"):format(num(pitch), num(yaw)))

print("")
print("FIRES 3 REAL SHOTS, one every 2 seconds.")
if ask("Start? (y/n)") ~= "y" then
    print("Cancelled.")
    return
end

log(("=== T14 flat shot ==="))
log(("[%s] T14 pitch=%s yaw=%s radars=%d mount=%s")
    :format(ts(), num(pitch), num(yaw), #radars, mountName))

local function snapshot()
    local all = {}
    for _, r in ipairs(radars) do
        local ok, tracks = pcall(r.dev.getTracks)
        if ok and type(tracks) == "table" then
            for _, t in ipairs(tracks) do
                local id = tostring(t.id)
                if not all[id] then
                    all[id] = {
                        id = id, etype = t.entityType, category = t.category,
                        pos = t.position, vel = t.velocity,
                        st = tonumber(t.scannedTime) or 0, from = r.name,
                    }
                end
            end
        end
    end
    return all
end

local known = snapshot()
local baseCount = 0
for _ in pairs(known) do baseCount = baseCount + 1 end
print(("baseline tracks: %d"):format(baseCount))

local SHOTS = 3
local totalShells = 0

for shot = 1, SHOTS do
    print("")
    print(("--- shot %d ---"):format(shot))

    local okFire, errFire = pcall(mount.fire)
    print(("  fire ok=%s %s"):format(tostring(okFire), tostring(errFire)))
    log(("[%s] T14 shot=%d fire ok=%s"):format(ts(), shot, tostring(okFire)))

    local samples = {}

    -- 100 polls at 25 ms = 2.5 s, twice as fine as before, so even a fast
    -- shell gets more than one scan
    for p = 1, 100 do
        local now = snapshot()
        for id, t in pairs(now) do
            if not known[id] then
                local rec = samples[id]
                if not rec then
                    rec = { id = id, etype = t.etype, category = t.category,
                            from = t.from, pts = {} }
                    samples[id] = rec
                end
                local last = rec.pts[#rec.pts]
                if not last or last.st ~= t.st then
                    rec.pts[#rec.pts + 1] = {
                        st = t.st, poll = p, pos = t.pos, vel = t.vel,
                        speed = vecLen(t.vel),
                    }
                end
            end
        end
        sleep(0.025)
    end

    local found = 0
    for id, rec in pairs(samples) do
        found = found + 1
        print(("  NEW %s cat=%s from %s"):format(
            tostring(rec.etype), tostring(rec.category), tostring(rec.from)))
        log(("[%s] T14 shot=%d NEW id=%s type=%s cat=%s from=%s")
            :format(ts(), shot, id, tostring(rec.etype),
                tostring(rec.category), tostring(rec.from)))

        for _, pt in ipairs(rec.pts) do
            print(("    st=%d speed=%s pos=(%s,%s,%s) vel=(%s,%s,%s)")
                :format(pt.st, num(pt.speed, 3),
                    num(pt.pos and pt.pos.x), num(pt.pos and pt.pos.y),
                    num(pt.pos and pt.pos.z), num(pt.vel and pt.vel.x, 2),
                    num(pt.vel and pt.vel.y, 2), num(pt.vel and pt.vel.z, 2)))
            log(("[%s] T14 shot=%d id=%s st=%d speed=%s pos=%s,%s,%s vel=%s,%s,%s")
                :format(ts(), shot, id, pt.st, num(pt.speed, 4),
                    num(pt.pos and pt.pos.x, 3), num(pt.pos and pt.pos.y, 3),
                    num(pt.pos and pt.pos.z, 3), num(pt.vel and pt.vel.x, 3),
                    num(pt.vel and pt.vel.y, 3), num(pt.vel and pt.vel.z, 3)))
        end

        if #rec.pts >= 2 then
            print("    --- speed from position delta ---")
            for i = 2, #rec.pts do
                local a, b = rec.pts[i - 1], rec.pts[i]
                if a.pos and b.pos then
                    local dx = (b.pos.x or 0) - (a.pos.x or 0)
                    local dy = (b.pos.y or 0) - (a.pos.y or 0)
                    local dz = (b.pos.z or 0) - (a.pos.z or 0)
                    local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
                    local dt = b.st - a.st
                    local bpt = dt > 0 and (dist / dt) or 0
                    print(("      dist=%s over %s ticks = %s b/tick")
                        :format(num(dist, 3), tostring(dt), num(bpt, 4)))
                    log(("[%s] T14 shot=%d derived id=%s dist=%s dt=%s bpt=%s")
                        :format(ts(), shot, id, num(dist, 4), tostring(dt),
                            num(bpt, 4)))
                end
            end
        else
            print("    only one scan, too few to derive speed")
        end

        known[id] = rec
        if rec.category == "PROJECTILE" or (rec.etype or ""):find("projectile") then
            totalShells = totalShells + 1
        end
    end

    if found == 0 then
        print("  no new track at all")
        log(("[%s] T14 shot=%d new=0"):format(ts(), shot))
    end

    if shot < SHOTS then sleep(2) end
end

print("")
print("--- verdict ---")
if totalShells > 0 then
    print(("the radar reported the shell %d times"):format(totalShells))
    log(("[%s] T14 RESULT shells=%d"):format(ts(), totalShells))
else
    print("still nothing that looks like a shell.")
    print("")
    print("Next lever: raise radarYScanRange in")
    print("  config/create_radar-server.toml")
    print("from 20 to 200 and rerun. That widens the vertical window.")
    log(("[%s] T14 RESULT shells=0"):format(ts()))
end

print("")
print("Results appended to " .. RESULTS)
