-- t10_radar.lua
-- Read the radar track table and check the mount can be aimed.
-- Nothing fires. Read only.
--
-- Purpose: get the exact shape of getTracks() so the lead computation can be
-- written against real data instead of assumptions.
--
-- Setup: computer touching the Radar Bearing, or a wired modem to it.
--        The cannon mount must also be reachable.
--        Put a target in the air (any moving thing) and let the radar see it.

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

local function dump(v, max)
    max = max or 400
    if type(v) == "table" then
        local ok, s = pcall(textutils.serialize, v)
        if ok then
            s = s:gsub("%s+", " ")
            if #s > max then s = s:sub(1, max) .. "..." end
            return s
        end
        return "table"
    end
    return tostring(v)
end

local function num(v)
    if type(v) == "number" then return ("%.2f"):format(v) end
    return tostring(v)
end

print("=== T10 radar ===")
print("")

-- find the radar: its block type is create_radar:radar_bearing, so a plain
-- peripheral.find("radar") will not match. Look for the methods instead.
local radarName, radar
for _, n in ipairs(peripheral.getNames()) do
    local methods = peripheral.getMethods(n) or {}
    local has = {}
    for _, m in ipairs(methods) do has[m] = true end
    if has["getTracks"] and has["getDishCount"] then
        radarName, radar = n, peripheral.wrap(n)
        break
    end
end

if not radar then
    print("No Radar Bearing found (needs getTracks + getDishCount).")
    print("Attached:")
    for _, n in ipairs(peripheral.getNames()) do
        print(("  %s -> %s"):format(n, tostring(peripheral.getType(n))))
    end
    return
end

print("radar: " .. radarName .. "  type: " .. tostring(peripheral.getType(radarName)))
log(("[%s] T10 radar=%s type=%s")
    :format(ts(), radarName, tostring(peripheral.getType(radarName))))

-- static reads -------------------------------------------------------------
print("")
print("--- radar state ---")
for _, m in ipairs({ "getPosition", "getRange", "getRotation", "getRotationSpeed", "getDishCount" }) do
    if radar[m] then
        local ok, res = pcall(radar[m])
        print(("  %-18s -> %s"):format(m, ok and dump(res, 120) or "ERROR " .. tostring(res)))
        log(("[%s] T10 %s=%s"):format(ts(), m, ok and dump(res, 120) or "err"))
    else
        print(("  %-18s -- absent"):format(m))
    end
end

-- tracks -------------------------------------------------------------------
print("")
print("--- tracks ---")

local okTracks, tracks = pcall(radar.getTracks)
if not okTracks then
    print("getTracks ERROR: " .. tostring(tracks))
    log(("[%s] T10 getTracks ERROR %s"):format(ts(), tostring(tracks)))
    return
end

if type(tracks) ~= "table" then
    print("getTracks returned " .. type(tracks) .. ": " .. tostring(tracks))
    return
end

local count = #tracks
print("tracks found: " .. count)
log(("[%s] T10 track_count=%d"):format(ts(), count))

if count == 0 then
    print("")
    print("No tracks. The radar sees nothing.")
    print("Put a moving target in the air, or set one manually on the Monitor,")
    print("then run this again.")
    return
end

-- full dump of the first track, that is the structure we need
print("")
print("--- first track, full ---")
print(dump(tracks[1], 700))
log(("[%s] T10 track1=%s"):format(ts(), dump(tracks[1], 700)))

-- field by field, so a missing key is obvious
print("")
print("--- fields ---")
local t1 = tracks[1]
local keys = {}
for k in pairs(t1) do keys[#keys + 1] = k end
table.sort(keys)
for _, k in ipairs(keys) do
    local v = t1[k]
    local line
    if type(v) == "table" then
        line = ("x=%s y=%s z=%s"):format(num(v.x), num(v.y), num(v.z))
    else
        line = tostring(v)
    end
    print(("  %-14s %s"):format(k, line))
    log(("[%s] T10 field %s=%s"):format(ts(), k, line))
end

-- every track in one line, to see how ids look
print("")
print("--- all tracks, one line each ---")
for i, t in ipairs(tracks) do
    local line = ("%d id=%s type=%s cat=%s pos=(%s,%s,%s) vel=(%s,%s,%s)")
        :format(i, tostring(t.id), tostring(t.entityType), tostring(t.category),
            num(t.position and t.position.x), num(t.position and t.position.y),
            num(t.position and t.position.z), num(t.velocity and t.velocity.x),
            num(t.velocity and t.velocity.y), num(t.velocity and t.velocity.z))
    print("  " .. line)
    log(("[%s] T10 track %s"):format(ts(), line))
end

-- the mount side -----------------------------------------------------------
print("")
print("--- cannon mount ---")
local mount = peripheral.find("cannon_mount")
    or peripheral.find("fixed_mount")
    or peripheral.find("compact_mount")

if not mount then
    print("  no mount reachable")
    log(("[%s] T10 mount=none"):format(ts()))
else
    local mp = peripheral.getName(mount)
    local methods = peripheral.getMethods(mp) or {}
    print("  name: " .. mp)
    print("  methods: " .. table.concat(methods, ","))

    local _, run = pcall(mount.isRunning)
    local _, yaw = pcall(mount.getYaw)
    local _, pitch = pcall(mount.getPitch)
    print(("  running=%s yaw=%s pitch=%s")
        :format(tostring(run), num(yaw), num(pitch)))
    log(("[%s] T10 mount=%s running=%s yaw=%s pitch=%s")
        :format(ts(), mp, tostring(run), num(yaw), num(pitch)))
end

-- what the lead calculation needs -----------------------------------------
print("")
print("--- what a lead shot needs ---")
print("  target position : " .. (t1.position and "yes" or "NO"))
print("  target velocity : " .. (t1.velocity and "yes" or "NO"))
print("  radar position  : see getPosition above")
print("  mount angles    : " .. (mount and "yes" or "NO"))
print("  shell speed     : NOT exposed to CC, must be measured or tabulated")
print("  shell drag      : NOT exposed to CC")
print("  shell gravity   : NOT exposed to CC")

print("")
print("Results appended to " .. RESULTS)
