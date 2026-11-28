-- ====================================================================
--   CENTRE OF MASS PROBE (CC:TWEAKED + cc_sable) - v2.0
--
--   Two readings, one answer:
--     A  bare craft             (taken automatically on the first run)
--     B  craft + marker block   (after you place the marker and re-assemble)
--
--   WHY A MARKER. Sable puts the craft's rotation point AT its centre of
--   mass, so subtracting the two is always zero - v1.0 printed exactly that:
--   d = 0.000 0.000 0.000. The centre of mass relative to the HULL cannot be
--   read from a single pose. It has to be moved: add a block of known place,
--   watch how far the centre of mass shifts, and solve for where the block
--   ended up.
--
--     m2*c2 = m1*c1 + mb*rb      mb = m2 - m1
--     rb - c1 = m2 / (m2 - m1) * (c2 - c1)
--
--   The marker's own mass cancels out, so its material does not matter, and
--   mb = m2 - m1 falls out for free - the log reports how heavy your marker
--   was, which is a useful check that it actually joined the craft.
--
--   UNITS. getCenterOfMass() is in PLOT space: Sable's internal assembly
--   coordinates, which run into the millions and are not world blocks. The
--   offset is therefore reported twice - in plot units and multiplied by
--   pose.scale, which is the only conversion the pose offers. If scale is not
--   1.0 the second line is a guess; the first is exact.
--
--   PRECISION. Plot coordinates are ~2e7, so a single block (a few hundred kg
--   against a hundred tonnes) moves the centre of mass by a fraction of a
--   unit. SAMPLES readings are averaged and their spread is printed: if the
--   spread is a large part of the shift, the answer is noise and the log says
--   so. A heavier marker (a stack, not one block) is the cure.
--
--   LOG. Everything lands in com_log.txt as grep-able key=value lines, so a
--   re-assembly that reboots the computer does not lose reading A.
-- ====================================================================

local LOG_FILE = "com_log.txt"
local SAMPLES = 5

local SUB = (type(sublevel) == "table") and sublevel or nil

-- 1. HELPERS
local function num(v)
    if type(v) == "number" then return v end
    return tonumber(v)
end

local function call(obj, name, ...)
    if type(obj) ~= "table" then return nil end
    local f = obj[name]
    if type(f) ~= "function" then return nil end
    local ok, a = pcall(f, ...)
    if not ok then return nil end
    return a
end

local function vec(v)
    if type(v) ~= "table" then return nil end
    local x = num(v.x) or num(v[1])
    local y = num(v.y) or num(v[2])
    local z = num(v.z) or num(v[3])
    if not (x or y or z) then return nil end
    return x or 0, y or 0, z or 0
end

local function fmt3(x, y, z)
    return string.format("%12.3f %12.3f %12.3f", x or 0, y or 0, z or 0)
end

local function nowMs()
    if os.epoch then
        local ms = os.epoch("utc")
        if ms and ms ~= 0 then return ms end
        return os.epoch("ingame") or 0
    end
    return math.floor((os.clock and os.clock() or 0) * 1000)
end

-- 2. LOG FILE
local function append(line)
    local h = fs.open(LOG_FILE, "a")
    if not h then return end
    h.write(line .. "\n")
    h.close()
end

local function readLog()
    if not fs.exists(LOG_FILE) then return nil end
    local h = fs.open(LOG_FILE, "r")
    if not h then return nil end
    local s = h.readAll()
    h.close()
    return s
end

local function clearLog()
    local h = fs.open(LOG_FILE, "w")
    if h then h.close() end
end

-- Re-taking a reading must replace the old one: averaging a fresh baseline
-- with a stale one silently mixes two different craft states.
local function dropTag(tag)
    local txt = readLog()
    if not txt then return end
    local kept = {}
    for line in txt:gmatch("[^\n]+") do
        if line:sub(1, #tag + 1) ~= tag .. " " and
           line:sub(1, #tag + 4) ~= tag .. "_avg" then
            kept[#kept + 1] = line
        end
    end
    local h = fs.open(LOG_FILE, "w")
    if not h then return end
    for _, line in ipairs(kept) do h.write(line .. "\n") end
    h.close()
end

-- Every reading is one line; the tag ("A" or "B") is the first field, so a
-- plain prefix search finds a reading again after a reboot.
local function logLine(tag, s)
    return string.format(
        "%s t=%d mass=%.6f comx=%.6f comy=%.6f comz=%.6f " ..
        "qx=%.6f qy=%.6f qz=%.6f qw=%.6f " ..
        "sx=%.6f sy=%.6f sz=%.6f posx=%.3f posy=%.3f posz=%.3f",
        tag, nowMs(), s.mass,
        s.com.x, s.com.y, s.com.z,
        s.q.x, s.q.y, s.q.z, s.q.w,
        s.scale.x, s.scale.y, s.scale.z,
        s.pos.x, s.pos.y, s.pos.z)
end

-- 3. ONE READING
local function readOnce()
    if not SUB then return nil, "sublevel API missing" end
    local mass = num(call(SUB, "getMass"))
    if not mass then return nil, "getMass failed" end
    local cx, cy, cz = vec(call(SUB, "getCenterOfMass"))
    if not cx then return nil, "getCenterOfMass failed" end

    local pose = call(SUB, "getLogicalPose")
    local qx, qy, qz, qw = 0, 0, 0, 1
    local sx, sy, sz = 1, 1, 1
    local px, py, pz = 0, 0, 0
    if type(pose) == "table" then
        local q = pose.orientation
        if type(q) == "table" then
            -- cc_sable returns {v = vector, a = number}: imaginary part in v,
            -- real part in a. Reading q.x on that shape yields nil, which is
            -- how v1.0 printed 0.000 for every component.
            if type(q.v) == "table" then
                qx = num(q.v.x) or num(q.v[1]) or 0
                qy = num(q.v.y) or num(q.v[2]) or 0
                qz = num(q.v.z) or num(q.v[3]) or 0
                qw = num(q.a) or 1
            else
                qx = num(q.x) or num(q[1]) or 0
                qy = num(q.y) or num(q[2]) or 0
                qz = num(q.z) or num(q[3]) or 0
                qw = num(q.w) or num(q[4]) or 1
            end
        end
        local sc = pose.scale
        if type(sc) == "table" then
            sx, sy, sz = vec(sc)
            sx, sy, sz = sx or 1, sy or 1, sz or 1
        end
        local p = pose.position
        if type(p) == "table" then px, py, pz = vec(p) end
    end

    return {
        mass = mass,
        com = { x = cx, y = cy, z = cz },
        q = { x = qx, y = qy, z = qz, w = qw },
        scale = { x = sx, y = sy, z = sz },
        pos = { x = px or 0, y = py or 0, z = pz or 0 },
    }
end

-- 4. AVERAGED READING
-- SAMPLES back-to-back readings, logged individually and averaged. The spread
-- is what tells noise from signal: at ~2e7 plot units a float's last digits
-- are worth whole units, so a one-block shift can hide in the rounding.
local function measure(tag)
    dropTag(tag)
    local sumM, sx, sy, sz = 0, 0, 0, 0
    local minX, maxX = math.huge, -math.huge
    local got = 0
    local first
    for i = 1, SAMPLES do
        local s, err = readOnce()
        if not s then return nil, err end
        first = first or s
        got = got + 1
        sumM = sumM + s.mass
        sx = sx + s.com.x
        sy = sy + s.com.y
        sz = sz + s.com.z
        if s.com.x < minX then minX = s.com.x end
        if s.com.x > maxX then maxX = s.com.x end
        append(logLine(tag, s))
    end
    local avg = {
        mass = sumM / got,
        com = { x = sx / got, y = sy / got, z = sz / got },
        q = first.q,
        scale = first.scale,
        pos = first.pos,
    }
    avg.spread = (maxX - minX)
    avg.samples = got
    return avg
end

-- 5. READINGS BACK OUT OF THE LOG
local function parseTag(tag)
    local txt = readLog()
    if not txt then return nil end
    local sumM, sx, sy, sz = 0, 0, 0, 0
    local n = 0
    local qx, qy, qz, qw = 0, 0, 0, 1
    local sX, sY, sZ = 1, 1, 1
    for line in txt:gmatch("[^\n]+") do
        if line:sub(1, #tag + 1) == tag .. " " then
            local m = tonumber(line:match("mass=([%-%d%.]+)"))
            local cx = tonumber(line:match("comx=([%-%d%.]+)"))
            local cy = tonumber(line:match("comy=([%-%d%.]+)"))
            local cz = tonumber(line:match("comz=([%-%d%.]+)"))
            if m and cx and cy and cz then
                n = n + 1
                sumM = sumM + m
                sx = sx + cx
                sy = sy + cy
                sz = sz + cz
                qx = tonumber(line:match("qx=([%-%d%.]+)")) or qx
                qy = tonumber(line:match("qy=([%-%d%.]+)")) or qy
                qz = tonumber(line:match("qz=([%-%d%.]+)")) or qz
                qw = tonumber(line:match("qw=([%-%d%.]+)")) or qw
                sX = tonumber(line:match("sx=([%-%d%.]+)")) or sX
                sY = tonumber(line:match("sy=([%-%d%.]+)")) or sY
                sZ = tonumber(line:match("sz=([%-%d%.]+)")) or sZ
            end
        end
    end
    if n == 0 then return nil end
    return {
        mass = sumM / n,
        com = { x = sx / n, y = sy / n, z = sz / n },
        q = { x = qx, y = qy, z = qz, w = qw },
        scale = { x = sX, y = sY, z = sZ },
        samples = n,
    }
end

-- 6. THE SOLUTION
local function solve(a, b)
    local dm = b.mass - a.mass
    if dm <= 1e-9 then
        return nil, string.format(
            "marker added no mass (dm=%.6f) - it did not join the craft", dm)
    end
    local dx = b.com.x - a.com.x
    local dy = b.com.y - a.com.y
    local dz = b.com.z - a.com.z
    local k = b.mass / dm
    -- rb - c1: where the marker sits, measured from the centre of mass.
    local ox, oy, oz = k * dx, k * dy, k * dz
    local d = math.sqrt(ox * ox + oy * oy + oz * oz)
    local tiltA = 2 * math.acos(math.max(-1, math.min(1, a.q.w or 1)))
    local tiltB = 2 * math.acos(math.max(-1, math.min(1, b.q.w or 1)))
    return {
        dmass = dm,
        delta = { x = dx, y = dy, z = dz },
        offset = { x = ox, y = oy, z = oz },
        dist = d,
        tiltA = tiltA,
        tiltB = tiltB,
        scale = a.scale,
    }
end

-- 7. SCREENS
local function showReading(tag, r)
    print(string.format("%s samples=%d mass=%.3f", tag, r.samples or 0, r.mass))
    print("  com " .. fmt3(r.com.x, r.com.y, r.com.z))
end

local function takeBaseline()
    term.clear()
    term.setCursorPos(1, 1)
    print("=== A: BARE CRAFT ===")
    print("Marker must NOT be on the craft.")
    print("")
    print("[ENTER] measure   [q] cancel")
    local s = read()
    if s and s:lower() == "q" then return end
    local r, err = measure("A")
    if not r then
        print("ERROR: " .. tostring(err))
        print("")
        print("press ENTER")
        read()
        return
    end
    print("")
    showReading("A", r)
    print(string.format("  spread=%.4f plot units", r.spread or 0))
    append(string.format("A_avg mass=%.6f comx=%.6f comy=%.6f comz=%.6f",
        r.mass, r.com.x, r.com.y, r.com.z))
    print("")
    print("recorded. Now place the marker")
    print("block(s) on the craft in a spot")
    print("you can point at, re-assemble,")
    print("and pick [2].")
    print("")
    print("press ENTER")
    read()
end

local function takeMarker()
    term.clear()
    term.setCursorPos(1, 1)
    print("=== B: CRAFT + MARKER ===")
    local a = parseTag("A")
    if not a then
        print("No reading A in " .. LOG_FILE)
        print("Take [1] first.")
        print("")
        print("press ENTER")
        read()
        return
    end
    print(string.format("A on file: mass=%.3f", a.mass))
    print("")
    print("[ENTER] measure   [q] cancel")
    local s = read()
    if s and s:lower() == "q" then return end
    local b, err = measure("B")
    if not b then
        print("ERROR: " .. tostring(err))
        print("")
        print("press ENTER")
        read()
        return
    end
    print("")
    showReading("B", b)
    print(string.format("  spread=%.4f plot units", b.spread or 0))

    local res, serr = solve(a, b)
    if not res then
        print("")
        print("ERROR: " .. tostring(serr))
        append("ERROR " .. tostring(serr))
        print("")
        print("press ENTER")
        read()
        return
    end

    print("")
    print(string.format("marker mass=%.3f (m2-m1)", res.dmass))
    print("shift of CoM (plot units):")
    print("  " .. fmt3(res.delta.x, res.delta.y, res.delta.z))
    print("marker position from CoM:")
    print("  " .. fmt3(res.offset.x, res.offset.y, res.offset.z))
    print(string.format("distance=%.4f plot units", res.dist))

    local sc = res.scale or { x = 1, y = 1, z = 1 }
    print(string.format("distance=%.4f blocks (x scale %.3f)",
        res.dist * (sc.x or 1), sc.x or 1))

    -- Noise check: the average shift has to stand well clear of the spread,
    -- otherwise a heavier marker is the only way to get a usable answer.
    local spread = math.max(a.spread or 0, b.spread or 0)
    local shift = math.sqrt(res.delta.x ^ 2 + res.delta.y ^ 2 + res.delta.z ^ 2)
    local quality = "good"
    if spread > 0 and shift > 0 and spread / shift > 0.25 then
        quality = "NOISY - use a heavier marker"
    elseif shift < 1e-6 then
        quality = "ZERO SHIFT - marker not detected"
    end
    print("quality=" .. quality)

    local rot = math.abs(res.tiltB - res.tiltA)
    if rot > 0.15 then
        print(string.format("WARNING orientation moved %.3f rad", rot))
        print("the marker shifted the craft's balance")
    end

    append(string.format(
        "RESULT dmass=%.6f shiftx=%.6f shifty=%.6f shiftz=%.6f " ..
        "offx=%.6f offy=%.6f offz=%.6f dist=%.6f blocks=%.6f quality=%s",
        res.dmass, res.delta.x, res.delta.y, res.delta.z,
        res.offset.x, res.offset.y, res.offset.z,
        res.dist, res.dist * (sc.x or 1), quality))

    print("")
    print("logged to " .. LOG_FILE)
    print("press ENTER")
    read()
end

local function showLog()
    term.clear()
    term.setCursorPos(1, 1)
    local txt = readLog()
    if not txt then
        print("no " .. LOG_FILE .. " yet")
    else
        -- Tail, because the terminal scrolls and the log is the artefact.
        local lines = {}
        for line in txt:gmatch("[^\n]+") do lines[#lines + 1] = line end
        local from = math.max(1, #lines - 14)
        for i = from, #lines do
            print(lines[i]:sub(1, 51))
        end
        print("")
        print(string.format("%d lines in %s", #lines, LOG_FILE))
    end
    print("")
    print("press ENTER")
    read()
end

local function showResult()
    local a = parseTag("A")
    local b = parseTag("B")
    if not (a and b) then return end
    local res = solve(a, b)
    if not res then return end
    print(string.format("solved: marker %.4f from CoM (%.4f blocks)",
        res.dist, res.dist * ((res.scale and res.scale.x) or 1)))
    print("  " .. fmt3(res.offset.x, res.offset.y, res.offset.z))
end

-- 8. MAIN
local function main()
    term.clear()
    term.setCursorPos(1, 1)
    if not SUB then
        print("sublevel API MISSING")
        print("cc_sable absent, or this computer")
        print("is not attached to a craft.")
        return
    end
    print("craft=" .. tostring(call(SUB, "getName") or "?"))

    local a = parseTag("A")
    if not a then
        -- First run: the baseline is taken immediately, which is what "put the
        -- program on the computer and it reads straight away" means.
        print("no baseline yet - measuring now")
        print("")
        takeBaseline()
    else
        print(string.format("baseline A on file (mass=%.3f)", a.mass))
        if parseTag("B") then
            showResult()
        else
            print("place the marker, then pick [2]")
        end
        print("")
        print("press ENTER for the menu")
        read()
    end

    while true do
        term.clear()
        term.setCursorPos(1, 1)
        print("=== CENTRE OF MASS ===")
        local a2 = parseTag("A")
        local b2 = parseTag("B")
        print(string.format("A=%s  B=%s",
            a2 and string.format("mass %.3f", a2.mass) or "none",
            b2 and string.format("mass %.3f", b2.mass) or "none"))
        if a2 and b2 then showResult() end
        print("")
        print("[1] baseline A  [2] marker B + solve")
        print("[3] log         [4] clear log")
        print("[q] quit")
        write("> ")
        local s = read()
        if not s then break end
        s = s:lower()
        if s == "q" then break
        elseif s == "1" then takeBaseline()
        elseif s == "2" then takeMarker()
        elseif s == "3" then showLog()
        elseif s == "4" then
            clearLog()
            print("log cleared")
            os.sleep(0.5)
        end
    end
end

main()
