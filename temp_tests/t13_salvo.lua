-- t13_salvo.lua
-- Fire a salvo, one shot per second, and read EVERY radar after each shot.
-- FIRES SHOTS.
--
-- Two questions:
--   1. does the radar see a cannon shell at all, and under which category
--   2. what do the other radars report, not just the first one found
--
-- Instead of trusting category == "PROJECTILE", this takes a full snapshot of
-- every track on every radar before the shot and diffs it afterwards. A new
-- id means the radar saw the shell, and its entityType says what it thinks
-- the shell is.
--
-- Setup:
--   computer touching the cannon mount
--   all radars reachable, directly or over cable
--   cannon assembled and loaded with several rounds
--   clear line of fire, 45 degrees, open sky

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

--------------------------------------------------------------------------
-- find every radar, not just the first
--------------------------------------------------------------------------

local radars = {}

for _, n in ipairs(peripheral.getNames()) do
    local methods = peripheral.getMethods(n) or {}
    local has = {}
    for _, m in ipairs(methods) do has[m] = true end
    if has["getTracks"] then
        radars[#radars + 1] = { name = n, dev = peripheral.wrap(n), has = has }
    end
end

local mount = peripheral.find("cannon_mount")
    or peripheral.find("fixed_mount")
    or peripheral.find("compact_mount")

print("=== T13 salvo, all radars ===")
print("")

if #radars == 0 then print("No radar found. Aborting.") return end
if not mount then print("No cannon mount found. Aborting.") return end

print(("radars found: %d"):format(#radars))
for i, r in ipairs(radars) do
    local _, pos = pcall(r.dev.getPosition)
    local _, rng = pcall(r.dev.getRange)
    local _, dish = pcall(r.dev.getDishCount)
    local _, rot = pcall(r.dev.getRotation)
    print(("  %d. %-34s type=%s"):format(i, r.name, tostring(peripheral.getType(r.name))))
    print(("     pos=(%s,%s,%s) range=%s dishes=%s rot=%s")
        :format(num(pos and pos.x), num(pos and pos.y), num(pos and pos.z),
            tostring(rng), tostring(dish), num(rot)))
    log(("[%s] T13 radar %d name=%s type=%s range=%s dishes=%s pos=%s,%s,%s")
        :format(ts(), i, r.name, tostring(peripheral.getType(r.name)),
            tostring(rng), tostring(dish),
            num(pos and pos.x), num(pos and pos.y), num(pos and pos.z)))
end

print("")
print("mount: " .. peripheral.getName(mount))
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

-- aim
print("")
print("Setting pitch 45, yaw 0.")
if mount.setPitch then pcall(mount.setPitch, 45) end
if mount.setYaw then pcall(mount.setYaw, 0) end
sleep(1)
local _, pitch = pcall(mount.getPitch)
local _, yaw = pcall(mount.getYaw)
print(("pitch=%s yaw=%s"):format(num(pitch), num(yaw)))

--------------------------------------------------------------------------
-- snapshot helpers
--------------------------------------------------------------------------

-- one flat map id -> track, merged over every radar
local function snapshot()
    local all = {}
    for _, r in ipairs(radars) do
        local ok, tracks = pcall(r.dev.getTracks)
        if ok and type(tracks) == "table" then
            for _, t in ipairs(tracks) do
                local id = tostring(t.id)
                -- keep the first radar that reports it, note where it came from
                if not all[id] then
                    all[id] = {
                        id = id,
                        etype = t.entityType,
                        category = t.category,
                        pos = t.position,
                        vel = t.velocity,
                        st = tonumber(t.scannedTime) or 0,
                        from = r.name,
                    }
                end
            end
        end
    end
    return all
end

local function describe(t)
    return ("%s cat=%s pos=(%s,%s,%s) vel=(%s,%s,%s)")
        :format(tostring(t.etype), tostring(t.category),
            num(t.pos and t.pos.x), num(t.pos and t.pos.y), num(t.pos and t.pos.z),
            num(t.vel and t.vel.x, 2), num(t.vel and t.vel.y, 2),
            num(t.vel and t.vel.z, 2))
end

--------------------------------------------------------------------------
-- salvo
--------------------------------------------------------------------------

local SHOTS = 5
local INTERVAL = 1.0          -- one second between shots
local POLLS_PER_SHOT = 16     -- 16 * 50 ms = 0.8 s of watching after each shot

print("")
print(("This fires %d REAL SHOTS, one per second."):format(SHOTS))
print("Clear the line of fire.")
if ask("Start? (y/n)") ~= "y" then
    print("Cancelled.")
    return
end

log(("=== T13 salvo ==="))
log(("[%s] T13 pitch=%s yaw=%s radars=%d")
    :format(ts(), num(pitch), num(yaw), #radars))

local known = snapshot()
print("")
print(("baseline: %d tracks already known"):format(#known and (function()
    local c = 0
    for _ in pairs(known) do c = c + 1 end
    return c
end)() or 0))

local shellCount = 0

for shot = 1, SHOTS do
    print("")
    print(("--- shot %d of %d ---"):format(shot, SHOTS))

    local okFire, errFire = pcall(mount.fire)
    print(("  fire -> ok=%s %s"):format(tostring(okFire), tostring(errFire)))
    log(("[%s] T13 shot=%d fire ok=%s %s")
        :format(ts(), shot, tostring(okFire), tostring(errFire)))

    -- watch every radar for 0.8 s after the shot
    local newIds = {}
    local samples = {}

    for p = 1, POLLS_PER_SHOT do
        local now = snapshot()
        for id, t in pairs(now) do
            if not known[id] then
                -- a track we have never seen, could be our shell
                newIds[id] = newIds[id] or t
                local rec = samples[id]
                if not rec then
                    rec = { id = id, etype = t.etype, category = t.category, pts = {} }
                    samples[id] = rec
                end
                local last = rec.pts[#rec.pts]
                if not last or last.st ~= t.st then
                    rec.pts[#rec.pts + 1] = {
                        st = t.st, poll = p, pos = t.pos, vel = t.vel,
                        speed = vecLen(t.vel), from = t.from,
                    }
                end
            end
        end
        sleep(0.05)
    end

    local n = 0
    for _ in pairs(newIds) do n = n + 1 end

    if n == 0 then
        print("  no new tracks appeared")
        log(("[%s] T13 shot=%d new_tracks=0"):format(ts(), shot))
    else
        print(("  new tracks: %d"):format(n))
        for id, t in pairs(newIds) do
            print(("    %s"):format(describe(t)))
            print(("      seen on: %s"):format(tostring(t.from)))
            log(("[%s] T13 shot=%d NEW id=%s %s from=%s")
                :format(ts(), shot, id, describe(t), tostring(t.from)))

            local rec = samples[id]
            if rec and #rec.pts > 1 then
                for _, pt in ipairs(rec.pts) do
                    print(("        poll %2d st=%d speed=%s pos=(%s,%s,%s)")
                        :format(pt.poll, pt.st, num(pt.speed, 3),
                            num(pt.pos and pt.pos.x), num(pt.pos and pt.pos.y),
                            num(pt.pos and pt.pos.z)))
                    log(("[%s] T13 shot=%d id=%s poll=%d st=%d speed=%s pos=%s,%s,%s")
                        :format(ts(), shot, id, pt.poll, pt.st, num(pt.speed, 4),
                            num(pt.pos and pt.pos.x, 3), num(pt.pos and pt.pos.y, 3),
                            num(pt.pos and pt.pos.z, 3)))
                end
                local first = rec.pts[1]
                if first and first.speed then
                    print(("      speed ~ %s b/tick = %s b/s")
                        :format(num(first.speed, 3), num(first.speed * 20, 1)))
                    shellCount = shellCount + 1
                end
            elseif rec then
                print("        only one scan, speed cannot be derived")
            end

            -- fold into known so the next shot does not re-report it
            known[id] = t
        end
    end

    if shot < SHOTS then
        sleep(INTERVAL)
    end
end

print("")
print("--- verdict ---")
if shellCount > 0 then
    print(("the radar saw %d shells. Speed measured above."):format(shellCount))
    log(("[%s] T13 RESULT shells_seen=%d"):format(ts(), shellCount))
else
    print("no shell was ever reported by any radar.")
    print("")
    print("Most likely: the radar does not track cannon shells at all,")
    print("or the breech was empty and fire() fired nothing.")
    print("Check next: put one cartridge in the breech by hand and watch")
    print("the radar feed while you pull the trigger yourself.")
    log(("[%s] T13 RESULT shells_seen=0"):format(ts()))
end

print("")
print("Results appended to " .. RESULTS)
