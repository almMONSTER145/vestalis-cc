-- ====================================================================
--   AUTONOMOUS MESH GPS SATELLITE (CC:TWEAKED) - v2.1-LOG
--   Base: v2.0 FHSS STEALTH (unchanged logic)
--
--   v2.1 changes:
--     * embedded LOG module -> sat.log, tagged SAT<id> so four identical
--       nodes can be told apart in the log
--     * logs boot hardware, mesh calibration result, relocation, FHSS hops
--       (only on real change), throttled PING/PONG, bad auth, abort relay
--     * admin menu: [7] View Log
--     * handlers wrapped in LOG.guard so a crash is recorded, not silent
-- ====================================================================

-- ==================================================================
--   EMBEDDED LOGGING MODULE v1 (self-contained, quota-aware)
-- ==================================================================
local function nowMs()
    if os.epoch then
        local ms = os.epoch("utc")
        if type(ms) == "number" and ms > 0 then return ms end
        ms = os.epoch("ingame")
        if type(ms) == "number" and ms > 0 then return ms end
    end
    return (os.clock and os.clock() or 0) * 1000
end
local function nowSec() return nowMs() / 1000 end

local LOG = (function()
    local path, tag, maxCols = "node.log", "?", 0
    local buf, bufN, bufB = {}, 0, 0
    local t0, lastFlush = 0, 0
    local on = true
    local FLUSH_N, FLUSH_T, FLUSH_B = 18, 2.0, 3072

    local function free()
        local ok, v = pcall(fs.getFreeSpace, "/")
        if ok and type(v) == "number" then return v end
        return 16384
    end
    local function fsize()
        local ok, a = pcall(fs.attributes, path)
        if ok and type(a) == "table" then return a.size or 0 end
        return 0
    end
    local function clock() return nowSec() end
    local function stamp() return string.format("%7.2f", clock() - t0) end

    local function trim(frac)
        local ok, h = pcall(fs.open, path, "r")
        if not ok or not h then return end
        local ok2, txt = pcall(h.readAll)
        pcall(h.close)
        if not ok2 or type(txt) ~= "string" then return end
        local lines = {}
        for ln in txt:gmatch("[^\n]+") do lines[#lines + 1] = ln end
        local keep = math.floor(#lines * frac)
        if keep < 6 then keep = 6 end
        local out = { string.format("[%s] --- log trimmed %d -> %d lines ---", stamp(), #lines, keep) }
        for i = math.max(1, #lines - keep + 1), #lines do out[#out + 1] = lines[i] end
        local ok3, w = pcall(fs.open, path, "w")
        if ok3 and w then pcall(w.write, table.concat(out, "\n") .. "\n"); pcall(w.close) end
    end

    local function flush()
        if bufN == 0 then return end
        local need, guard = bufB + 512, 0
        while free() < need and guard < 5 do trim(0.35); guard = guard + 1 end
        local ok, h = pcall(fs.open, path, "a")
        if ok and h then
            for i = 1, bufN do pcall(h.write, buf[i]) end
            pcall(h.close)
        end
        buf, bufN, bufB = {}, 0, 0
        lastFlush = clock()
    end

    local function put(lvl, msg)
        if not on then return end
        local s = tostring(msg)
        if maxCols > 0 and #s > maxCols then s = s:sub(1, maxCols) end
        local line = string.format("%s %s %s\n", stamp(), lvl, s)
        bufN = bufN + 1
        buf[bufN] = line
        bufB = bufB + #line
        if bufN >= FLUSH_N or bufB >= FLUSH_B then flush() end
    end

    local api = {}
    function api.init(name, file, cols)
        tag, path, maxCols = name or "?", file or "node.log", cols or 0
        t0, lastFlush = clock(), clock()
        local head = string.format("\n[%s] === %s up id=%s cc=%s ===\n", stamp(), tag,
            tostring(os.getComputerID and os.getComputerID() or "?"),
            tostring(os.version and os.version() or "?"))
        local ok, h = pcall(fs.open, path, "a")
        if ok and h then pcall(h.write, head); pcall(h.close) end
        put("I", string.format("log ready free=%dB size=%dB", free(), fsize()))
    end
    api.i     = function(m) put("I", m) end
    api.w     = function(m) put("W", m) end
    api.e     = function(m) put("E", m); flush() end
    api.d     = function(m) put(".", m) end
    api.raw   = function(m) put(" ", m) end
    api.tick  = function() if bufN > 0 and clock() - lastFlush >= FLUSH_T then flush() end end
    api.flush = flush
    api.tail  = function(n)
        local ok, h = pcall(fs.open, path, "r")
        if not ok or not h then return "log empty" end
        local ok2, txt = pcall(h.readAll)
        pcall(h.close)
        if not ok2 then return "log unreadable" end
        local lines = {}
        for ln in (txt or ""):gmatch("[^\n]+") do lines[#lines + 1] = ln end
        local out = {}
        for i = math.max(1, #lines - (n or 20) + 1), #lines do out[#out + 1] = lines[i] end
        return table.concat(out, "\n")
    end
    api.size = function() return fsize(), free() end
    function api.guard(label, fn, ...)
        local res = table.pack(pcall(fn, ...))
        if not res[1] then
            put("E", string.format("CRASH in %s: %s", tostring(label), tostring(res[2])))
            flush()
        end
        return table.unpack(res, 1, res.n)
    end
    return api
end)()

local DEFAULT_CHANNEL = 48821       -- Static fallback channel
local DEFAULT_PASSWORD = "STRIKE"   -- Initial access password
local DEFAULT_HOP_INTERVAL = 30     -- Frequency hop every 30 seconds
local CONFIG_FILE = "sat_config.dat"
local SAT_LOG_FILE = "sat.log"

local SAT_ID = (os.getComputerID and os.getComputerID()) or 0
LOG.init(string.format("SAT%d", SAT_ID), SAT_LOG_FILE, 0)

-- 1. HARDWARE KEYLOCK (PREVENTS CTRL+T TERMINATION)
local rawPull = os.pullEventRaw
os.pullEvent = rawPull

-- 2. PASSWORD HASH FUNCTION (FNV-1a 32-bit)
local function hashString(str)
    local hash = 2166136261
    for i = 1, #str do
        hash = bit.bxor(hash, string.byte(str, i))
        hash = bit.band(hash * 16777619, 0xFFFFFFFF)
    end
    return string.format("%08x", hash)
end

-- 3. LOCATE MODEM (WIRELESS OR ENDER MODEM)
local modem = peripheral.find("modem")
if not modem then
    LOG.e("no modem found - satellite is deaf")
    term.clear()
    term.setCursorPos(1, 1)
    print("[ERROR] No modem attached!")
    print("Please attach Wireless or Ender Modem.")
    while true do os.sleep(5) end
end
LOG.i(string.format("boot modem=OK id=%d", SAT_ID))

-- 4. CONFIGURATION MANAGEMENT
local config = {
    x = nil,
    y = nil,
    z = nil,
    channel = DEFAULT_CHANNEL,
    passwordHash = hashString(DEFAULT_PASSWORD),
    isConfigured = false,
    isMaster = false,
    useFHSS = true,
    hopInterval = DEFAULT_HOP_INTERVAL
}

local function saveConfig()
    local f = fs.open(CONFIG_FILE, "w")
    if f then
        f.write(textutils.serialize(config))
        f.close()
    end
end

local function loadConfig()
    if fs.exists(CONFIG_FILE) then
        local f = fs.open(CONFIG_FILE, "r")
        if f then
            local data = textutils.unserialize(f.readAll())
            f.close()
            if type(data) == "table" then
                for k, v in pairs(data) do config[k] = v end
            end
        end
    end
end
loadConfig()

LOG.i(string.format("config cfg=%s master=%s fhss=%s pos=(%s,%s,%s)",
    tostring(config.isConfigured), tostring(config.isMaster), tostring(config.useFHSS),
    tostring(config.x), tostring(config.y), tostring(config.z)))

-- 5. FREQUENCY-HOPPING SPREAD SPECTRUM (FHSS) ENGINE
local openChannels = {}
local lastLoggedChannel = nil

local function getEpochSeconds()
    local ms = nil
    if os.epoch then
        ms = os.epoch("utc")
        if not ms or ms == 0 then
            ms = os.epoch("ingame")
        end
    end
    if not ms or ms == 0 then
        local day = (os.day and os.day()) or 1
        local hour = os.time() or 0
        ms = (day * 24000 + hour * 1000) * 50
    end
    return math.floor(ms / 1000)
end

local function getCurrentWindow(hopInterval)
    hopInterval = hopInterval or 30
    return math.floor(getEpochSeconds() / hopInterval)
end

local function getHopChannel(hash, windowIndex)
    local h = (tonumber(string.sub(hash, 1, 6), 16) or 123456) % 65536
    local w = windowIndex % 1000000
    local val = (w * 1337 + h * 31 + 17) % 55000
    val = (val * 179 + (w % 97) * 313) % 55000
    return 10000 + val
end

local function updateHoppingChannels()
    if not config.useFHSS then
        if not openChannels[config.channel] then
            modem.open(config.channel)
            openChannels[config.channel] = true
        end
        return config.channel, 0, config.channel
    end

    local interval = config.hopInterval or 30
    local currentWin = getCurrentWindow(interval)
    local currCh = getHopChannel(config.passwordHash, currentWin)
    local prevCh = getHopChannel(config.passwordHash, currentWin - 1)
    local nextCh = getHopChannel(config.passwordHash, currentWin + 1)

    local activeMap = {
        [currCh] = true,
        [prevCh] = true,
        [nextCh] = true
    }

    for ch in pairs(activeMap) do
        if not openChannels[ch] then
            modem.open(ch)
            openChannels[ch] = true
        end
    end

    -- Close expired channels outside the 3-window bracket
    for ch in pairs(openChannels) do
        if not activeMap[ch] and ch ~= config.channel then
            modem.close(ch)
            openChannels[ch] = nil
        end
    end

    -- Log only a real hop: this runs every event, so unconditional logging
    -- would burn the whole quota in a couple of minutes.
    if currCh ~= lastLoggedChannel then
        LOG.i(string.format("FHSS hop win=%d ch=%d open=%d", currentWin, currCh,
            (function() local n = 0 for _ in pairs(openChannels) do n = n + 1 end return n end)()))
        lastLoggedChannel = currCh
    end

    local secondsLeft = interval - (getEpochSeconds() % interval)
    return currCh, secondsLeft, nextCh
end

-- 6. 3D TRILATERATION SOLVER (ALL-COMBINATIONS ROBUST ENGINE)
local function solveSingleQuad(beacons)
    local p1 = beacons[1]
    local A = {}
    local b = {}

    for k = 2, 4 do
        local pk = beacons[k]
        local row = k - 1
        A[row] = {
            2 * (p1.x - pk.x),
            2 * (p1.y - pk.y),
            2 * (p1.z - pk.z)
        }
        local d1Sq = p1.d * p1.d
        local dkSq = pk.d * pk.d
        local p1Norm = p1.x*p1.x + p1.y*p1.y + p1.z*p1.z
        local pkNorm = pk.x*pk.x + pk.y*pk.y + pk.z*pk.z
        b[row] = (dkSq - d1Sq) - pkNorm + p1Norm
    end

    local function det3(m)
        return m[1][1] * (m[2][2]*m[3][3] - m[2][3]*m[3][2])
             - m[1][2] * (m[2][1]*m[3][3] - m[2][3]*m[3][1])
             + m[1][3] * (m[2][1]*m[3][2] - m[2][2]*m[3][1])
    end

    local dMain = det3(A)
    if math.abs(dMain) < 0.05 then
        return nil, dMain
    end

    local Ax = {
        { b[1], A[1][2], A[1][3] },
        { b[2], A[2][2], A[2][3] },
        { b[3], A[3][2], A[3][3] }
    }
    local Ay = {
        { A[1][1], b[1], A[1][3] },
        { A[2][1], b[2], A[2][3] },
        { A[3][1], b[3], A[3][3] }
    }
    local Az = {
        { A[1][1], A[1][2], b[1] },
        { A[2][1], A[2][2], b[2] },
        { A[3][1], A[3][2], b[3] }
    }

    local x = det3(Ax) / dMain
    local y = det3(Ay) / dMain
    local z = det3(Az) / dMain

    return { x = math.floor(x + 0.5), y = math.floor(y + 0.5), z = math.floor(z + 0.5) }, dMain
end

local function solveTrilateration(beacons)
    if #beacons < 4 then return nil, "Requires at least 4 satellites" end

    local bestRes = nil
    local maxDet = 0

    local n = #beacons
    for i = 1, n - 3 do
        for j = i + 1, n - 2 do
            for k = j + 1, n - 1 do
                for l = k + 1, n do
                    local quad = { beacons[i], beacons[j], beacons[k], beacons[l] }
                    local res, detVal = solveSingleQuad(quad)
                    if res and math.abs(detVal) > maxDet then
                        maxDet = math.abs(detVal)
                        bestRes = res
                    end
                end
            end
        end
    end

    if bestRes then
        return bestRes.x, bestRes.y, bestRes.z
    end
    return nil, "Geometric error: all node combinations are coplanar"
end

-- 7. MESH AUTO-CALIBRATION (FHSS AWARE + MULTI-PULSE)
local function calibrateFromMesh(totalTimeout)
    totalTimeout = totalTimeout or 4.5
    local replyPort = 10000 + math.random(100, 9999)
    modem.open(replyPort)

    local responses = {}
    local seen = {}
    local startTime = os.clock()
    local nextPulse = 0
    local pulsesSent = 0

    local pingPacket = {
        protocol = "MESH_GPS_SECURE",
        cmd = "PING",
        auth = config.passwordHash
    }

    while (os.clock() - startTime) < totalTimeout do
        local targetCh = updateHoppingChannels()

        if pulsesSent < 3 and (os.clock() - startTime) >= nextPulse then
            modem.transmit(targetCh, replyPort, pingPacket)
            pulsesSent = pulsesSent + 1
            nextPulse = nextPulse + 0.8
        end

        local timer = os.startTimer(0.3)
        local event, p1, p2, p3, p4, p5 = rawPull()

        if event == "modem_message" then
            local side, channel, replyChannel, msg, distance = p1, p2, p3, p4, p5
            if (channel == replyPort or openChannels[channel]) and type(msg) == "table" and msg.protocol == "MESH_GPS_SECURE" then
                if msg.cmd == "PONG" and msg.auth == config.passwordHash and distance then
                    local key = string.format("%d,%d,%d", msg.x, msg.y, msg.z)
                    if not seen[key] then
                        seen[key] = true
                        table.insert(responses, {
                            x = msg.x,
                            y = msg.y,
                            z = msg.z,
                            d = distance
                        })
                    end
                end
            end
        end
    end

    modem.close(replyPort)

    if #responses < 4 then
        LOG.w(string.format("calib mesh fail got=%d pulses=%d t=%.1f", #responses, pulsesSent, totalTimeout))
        return false, string.format("Found only %d of 4 needed nodes (timeout)", #responses)
    end

    local x, y, z = solveTrilateration(responses)
    if not x then
        LOG.w(string.format("calib mesh coplanar nodes=%d", #responses))
        return false, "Geometric error: all satellites in same flat plane"
    end

    config.x = x
    config.y = y
    config.z = z
    config.isConfigured = true
    config.isMaster = false
    saveConfig()
    LOG.i(string.format("calib mesh ok pos=(%d,%d,%d) nodes=%d", x, y, z, #responses))
    return true, string.format("OK: X=%d Y=%d Z=%d (from %d nodes)", x, y, z, #responses)
end

-- 8. STEALTH ANIMATION (RUNNING DOT)
local stealthPosition = 1
local stealthDirection = 1
local stealthTrackWidth = 12

local function renderStealthTick()
    local w, h = term.getSize()
    local cy = math.floor(h / 2)
    local cx = math.floor((w - (stealthTrackWidth + 4)) / 2)

    term.setCursorBlink(false)
    term.setCursorPos(cx, cy)
    term.setTextColor(colors.gray)
    term.write("[ ")

    for i = 1, stealthTrackWidth do
        if i == stealthPosition then
            term.setTextColor(colors.white)
            term.write("*")
        else
            term.setTextColor(colors.black)
            term.write(".")
        end
    end

    term.setTextColor(colors.gray)
    term.write(" ]")

    stealthPosition = stealthPosition + stealthDirection
    if stealthPosition > stealthTrackWidth then
        stealthPosition = stealthTrackWidth - 1
        stealthDirection = -1
    elseif stealthPosition < 1 then
        stealthPosition = 2
        stealthDirection = 1
    end
end

-- 9. SECURE ADMIN CONSOLE (ENTER + PASSWORD)
local function readMaskedPassword()
    local pass = ""
    while true do
        local event, charOrKey = rawPull()
        if event == "char" then
            pass = pass .. charOrKey
            write("*")
        elseif event == "key" then
            if charOrKey == keys.enter then
                print("")
                return pass
            elseif charOrKey == keys.backspace and #pass > 0 then
                pass = string.sub(pass, 1, #pass - 1)
                local cx, cy = term.getCursorPos()
                term.setCursorPos(cx - 1, cy)
                term.write(" ")
                term.setCursorPos(cx - 1, cy)
            end
        end
    end
end

local function showLog()
    local lineNo = 1
    while true do
        local w, h = term.getSize()
        local bodyLines = h - 4
        local txt = LOG.tail(lineNo + bodyLines - 1)
        local all = {}
        for ln in (txt .. "\n"):gmatch("([^\n]*)\n") do all[#all + 1] = ln end
        local from = math.max(1, #all - bodyLines - lineNo + 2)
        local to   = math.min(#all, from + bodyLines - 1)

        term.clear()
        term.setCursorPos(1, 1)
        term.setTextColor(colors.cyan)
        local sz, fr = LOG.size()
        print(string.format("SAT%d LOG %dB free %dB", SAT_ID, sz, fr))
        term.setTextColor(colors.white)
        for i = from, to do print(all[i]) end
        term.setTextColor(colors.yellow)
        term.setCursorPos(1, h - 1)
        print(string.format("[%d-%d/%d] U/D/B", from, to, #all))
        local _, k = rawPull("key")
        if k == keys.up then lineNo = lineNo + 6
        elseif k == keys.down then lineNo = math.max(1, lineNo - 6)
        elseif k == keys.b or k == keys.q or k == keys.enter or k == keys.backspace then return
        end
    end
end

local function openAdminPanel()
    term.clear()
    term.setCursorPos(1, 2)
    term.setTextColor(colors.yellow)
    print("=== ACCESS AUTHORIZATION ===")
    term.setTextColor(colors.white)
    write("Enter password: ")
    term.setCursorBlink(true)

    local inputPass = readMaskedPassword()
    term.setCursorBlink(false)

    if hashString(inputPass) ~= config.passwordHash then
        LOG.w(string.format("admin auth REJECT len=%d", #inputPass))
        term.setTextColor(colors.red)
        print("\n[ACCESS DENIED]")
        os.sleep(1.5)
        term.clear()
        return
    end
    LOG.i("admin auth OK")

    while true do
        local currCh, secLeft, nextCh = updateHoppingChannels()
        term.clear()
        term.setCursorPos(1, 1)
        term.setTextColor(colors.cyan)
        print("=== SATELLITE CONTROL CENTER ===")
        term.setTextColor(colors.white)
        print(string.format("Status:   %s", config.isConfigured and "ACTIVE (HOST)" or "NOT CONFIGURED"))
        print(string.format("Role:     %s", config.isMaster and "MASTER (FIXED)" or "SECONDARY (AUTO-MESH)"))
        print(string.format("Position: X=%s, Y=%s, Z=%s",
            tostring(config.x), tostring(config.y), tostring(config.z)))
        if config.useFHSS then
            print(string.format("Radio:    FHSS DYNAMIC (%ds)", config.hopInterval or 30))
            print(string.format("Current:  CH %d [Hop in %ds]", currCh, secLeft))
            print(string.format("Next:     CH %d", nextCh))
        else
            print(string.format("Radio:    STATIC CHANNEL %d", config.channel))
        end
        print("---------------------------------")
        print("[1] Auto-calibrate via Mesh network")
        print("[2] Set coordinates manually (Master)")
        print(string.format("[3] Toggle Dynamic FHSS (Currently: %s)", config.useFHSS and "ON" or "OFF"))
        print("[4] Change access password")
        print("[5] Return to stealth mode")
        print("[6] Unlock CraftOS Shell")
        print("[7] View Log")
        term.setTextColor(colors.yellow)
        write("\nSelect [1-7]: ")

        local _, key = rawPull("key")
        if key == keys.one or key == keys.numPad1 then
            term.clear()
            term.setCursorPos(1, 2)
            print("Pinging active satellites via FHSS...")
            local ok, msg = calibrateFromMesh(4.5)
            if ok then
                config.isMaster = false
                saveConfig()
                term.setTextColor(colors.green)
                print("[SUCCESS] " .. msg)
            else
                term.setTextColor(colors.red)
                print("[ERROR] " .. msg)
            end
            os.sleep(2.5)

        elseif key == keys.two or key == keys.numPad2 then
            term.clear()
            term.setCursorPos(1, 2)
            print("--- MANUAL COORDINATES (F3) ---")
            term.setCursorBlink(true)
            write("X: ") local inX = tonumber(read())
            write("Y: ") local inY = tonumber(read())
            write("Z: ") local inZ = tonumber(read())
            term.setCursorBlink(false)
            if inX and inY and inZ then
                config.x = math.floor(inX)
                config.y = math.floor(inY)
                config.z = math.floor(inZ)
                config.isConfigured = true
                config.isMaster = true
                saveConfig()
                LOG.i(string.format("manual coords set pos=(%d,%d,%d) master=1",
                    config.x, config.y, config.z))
                term.setTextColor(colors.green)
                print("\n[SAVED] Master node active!")
            else
                LOG.w("manual coords rejected: not a number")
                term.setTextColor(colors.red)
                print("\n[ERROR] Invalid coordinates!")
            end
            os.sleep(1.8)

        elseif key == keys.three or key == keys.numPad3 then
            config.useFHSS = not config.useFHSS
            saveConfig()
            updateHoppingChannels()
            LOG.i(string.format("FHSS toggled -> %s", tostring(config.useFHSS)))
            term.setTextColor(colors.green)
            print(string.format("\n[SAVED] FHSS Dynamic Mode: %s", config.useFHSS and "ENABLED" or "DISABLED"))
            os.sleep(1.5)

        elseif key == keys.four or key == keys.numPad4 then
            term.clear()
            term.setCursorPos(1, 2)
            write("New Password: ")
            term.setCursorBlink(true)
            local np = readMaskedPassword()
            term.setCursorBlink(false)
            if #np >= 3 then
                config.passwordHash = hashString(np)
                saveConfig()
                updateHoppingChannels()
                LOG.i("password changed, FHSS seed rotated")
                term.setTextColor(colors.green)
                print("\n[SAVED] Password updated! FHSS seeds re-synchronized.")
            else
                LOG.w(string.format("password change rejected len=%d", #np))
                term.setTextColor(colors.red)
                print("\n[ERROR] Password must be >= 3 chars!")
            end
            os.sleep(1.8)

        elseif key == keys.five or key == keys.numPad5 then
            term.clear()
            break

        elseif key == keys.six or key == keys.numPad6 then
            term.clear()
            term.setCursorPos(1, 1)
            term.setTextColor(colors.white)
            print("CraftOS shell unlocked.")
            LOG.w("admin -> shell")
            os.pullEvent = rawPull
            return "SHELL"

        elseif key == keys.seven or key == keys.numPad7 then
            showLog()
        end
    end
end

-- 10. BOOT SEQUENCE & POSITION VERIFICATION
term.clear()
term.setCursorPos(1, 1)

if not config.isConfigured then
    -- Brand new unconfigured satellite:
    term.setTextColor(colors.yellow)
    print("=== SATELLITE INITIALIZATION ===")
    term.setTextColor(colors.white)
    print("Searching for active mesh via FHSS...")

    local ok, res = calibrateFromMesh(4.5)
    if ok then
        config.isMaster = false
        saveConfig()
        term.setTextColor(colors.green)
        print("\n[MESH FOUND] Coordinates calculated!")
        print(string.format("Current: X=%d Y=%d Z=%d", config.x, config.y, config.z))
        os.sleep(1.8)
    else
        term.setTextColor(colors.red)
        print("\n[MESH NOT FOUND]")
        print("Active nodes in ether < 4.")
        term.setTextColor(colors.yellow)
        print("\nThis is a MASTER satellite.")
        print("Please enter coordinates manually:")
        print("---------------------------------")
        term.setTextColor(colors.white)
        term.setCursorBlink(true)
        write("Coordinate X (from F3): ") local inX = tonumber(read())
        write("Coordinate Y (from F3): ") local inY = tonumber(read())
        write("Coordinate Z (from F3): ") local inZ = tonumber(read())
        write("Password (Enter for 'STRIKE'): ")
        local pInput = read()
        term.setCursorBlink(false)

        if inX and inY and inZ then
            config.x = math.floor(inX)
            config.y = math.floor(inY)
            config.z = math.floor(inZ)
            if pInput and #pInput >= 3 then
                config.passwordHash = hashString(pInput)
            end
            config.isConfigured = true
            config.isMaster = true
            saveConfig()
            LOG.i(string.format("boot master pos=(%d,%d,%d)", config.x, config.y, config.z))
            term.setTextColor(colors.green)
            print("\n[SUCCESS] Master node saved!")
            print(string.format("X=%d Y=%d Z=%d", config.x, config.y, config.z))
            os.sleep(2)
        else
            LOG.e("boot master coords invalid - node stuck")
            term.setTextColor(colors.red)
            print("\n[ERROR] Invalid coords! Please reboot.")
            while true do os.sleep(5) end
        end
    end

elseif not config.isMaster then
    -- Secondary satellite already configured:
    -- ALWAYS re-verify position on boot to check if it was moved!
    term.setTextColor(colors.yellow)
    print("=== SATELLITE BOOT SEQUENCE ===")
    term.setTextColor(colors.white)
    print("Verifying current position in mesh...")

    local oldX, oldY, oldZ = config.x, config.y, config.z
    local ok, res = calibrateFromMesh(3.5)

    if ok then
        if oldX ~= config.x or oldY ~= config.y or oldZ ~= config.z then
            term.setTextColor(colors.lime)
            print("\n[RELOCATION DETECTED!]")
            print(string.format("Old: X=%d Z=%d", oldX, oldZ))
            print(string.format("New: X=%d Z=%d", config.x, config.z))
            LOG.w(string.format("relocation old=(%s,%s,%s) new=(%d,%d,%d)",
                tostring(oldX), tostring(oldY), tostring(oldZ),
                config.x, config.y, config.z))
        else
            term.setTextColor(colors.green)
            print("\n[POSITION CONFIRMED]")
            print(string.format("Node: X=%d Y=%d Z=%d", config.x, config.y, config.z))
            LOG.i(string.format("boot position confirmed (%d,%d,%d)",
                config.x, config.y, config.z))
        end
        os.sleep(1.8)
    else
        -- If mesh temporarily unavailable (e.g. server restart), use cached coordinates
        term.setTextColor(colors.orange)
        print("\n[MESH PENDING] Using cached position.")
        print(string.format("Cached: X=%d Y=%d Z=%d", config.x, config.y, config.z))
        LOG.w("boot mesh pending - cached position used")
        os.sleep(1.5)
    end
else
    -- Master node: fixed coordinates
    term.setTextColor(colors.yellow)
    print("=== MASTER NODE INITIALIZED ===")
    term.setTextColor(colors.white)
    print(string.format("Fixed Base: X=%d Y=%d Z=%d", config.x, config.y, config.z))
    LOG.i(string.format("boot master fixed (%d,%d,%d)", config.x, config.y, config.z))
    os.sleep(1.2)
end

-- 11. MAIN SERVER LOOP (HOST + FHSS + STEALTH)
term.clear()
local stealthTimer = os.startTimer(0.2)
local pingCount = 0
local lastBadAuth = 0
local lastRadioErr = 0

local exitShell = false
while not exitShell do
    LOG.guard("mainLoop", function()
        -- Keep hopping channels synchronized every tick
        local activeCh = updateHoppingChannels()

        local event, p1, p2, p3, p4, p5 = rawPull()
        LOG.tick()

        -- Stealth dot animation tick
        if event == "timer" and p1 == stealthTimer then
            renderStealthTick()
            stealthTimer = os.startTimer(0.2)

        -- Open admin panel on ENTER key
        elseif event == "key" and p1 == keys.enter then
            local action = openAdminPanel()
            if action == "SHELL" then LOG.flush(); exitShell = true; return end
            term.clear()

        -- Encrypted GPS ping / relay received
        elseif event == "modem_message" then
            local side, channel, replyChannel, msg, distance = p1, p2, p3, p4, p5

            -- Accept traffic ONLY on authorized active FHSS hopping channels
            if openChannels[channel] and type(msg) == "table" and msg.protocol == "MESH_GPS_SECURE" then
                if msg.auth == config.passwordHash then
                    if msg.cmd == "PING" and config.isConfigured then
                        pingCount = pingCount + 1
                        local replyPacket = {
                            protocol = "MESH_GPS_SECURE",
                            cmd = "PONG",
                            x = config.x,
                            y = config.y,
                            z = config.z,
                            auth = config.passwordHash
                        }
                        local ok = pcall(modem.transmit, replyChannel or activeCh, activeCh, replyPacket)
                        if not ok then
                            local now = nowSec()
                            if now - lastRadioErr > 5 then
                                LOG.w("transmit failed on PONG")
                                lastRadioErr = now
                            end
                        end
                        -- Hot path: a missile pings several times a second.
                        if pingCount % 20 == 1 then
                            LOG.d(string.format("PING #%d ch=%d dist=%s -> PONG",
                                pingCount, channel, distance and string.format("%.1f", distance) or "?"))
                        end

                    -- HIGH-ALTITUDE MESH RELAY: Retransmit emergency abort & flight status once
                    elseif msg.cmd == "MISSILE_ABORT" or msg.cmd == "MISSILE_STATUS" then
                        -- Relay ONCE. Every satellite listens on the same FHSS
                        -- channels, so an unmarked relay was picked up by the
                        -- neighbours and re-relayed forever: the missile logged
                        -- 20 identical aborts. Marking the packet stops the loop.
                        if not msg.relayed then
                            if msg.cmd == "MISSILE_ABORT" then
                                LOG.w(string.format("ABORT relay ch=%d -> retransmit once", channel))
                            else
                                LOG.d(string.format("STATUS relay #%s %s ch=%d",
                                    tostring(msg.id), tostring(msg.phase), channel))
                            end
                            msg.relayed = true
                            pcall(modem.transmit, activeCh, activeCh, msg)
                            pcall(modem.transmit, DEFAULT_CHANNEL, DEFAULT_CHANNEL, msg)
                        end
                    end
                else
                    local now = nowSec()
                    if now - lastBadAuth > 5 then
                        LOG.w(string.format("pkt BAD AUTH cmd=%s ch=%d",
                            tostring(msg.cmd), channel))
                        lastBadAuth = now
                    end
                end
            end

        -- Ignore Ctrl+T termination attempt
        elseif event == "terminate" then
        end
    end)
end
