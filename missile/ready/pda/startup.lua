-- ====================================================================
--   TACTICAL PDA COMMAND CENTER (CC:TWEAKED) - v2.0
--   Symmetric 26x20 Pocket Command Interface
--
--   Features:
--     * Symmetric, color-coded 26x20 layout with mouse click + keyboard
--       navigation across every view.
--     * Weaponry category menu + paginated Missile Roster with
--       per-missile targeting, naming, launch, abort, and Salvo Strike.
--     * Paginated Satellite Network mesh scanner (nearest-first).
--     * Real-time Flight Monitor & onboard tactical log viewer.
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

local DEFAULT_PASSWORD = "STRIKE"
local ROOT_PASSWORD = "GM145"
local DEFAULT_CHANNEL = 48821
local DEFAULT_HOP_INTERVAL = 30
local PDA_DATA_FILE = "pda_data.dat"
local PDA_LOG_FILE = "pda.log"

LOG.init("PDA", PDA_LOG_FILE, 0)

-- 1. HARDWARE KEYLOCK (PREVENTS CTRL+T TERMINATION)
local rawPull = os.pullEventRaw
os.pullEvent = rawPull

-- 2. PASSWORD HASH (FNV-1a 32-bit)
local function hashString(str)
    local hash = 2166136261
    for i = 1, #str do
        hash = bit.bxor(hash, string.byte(str, i))
        hash = bit.band(hash * 16777619, 0xFFFFFFFF)
    end
    return string.format("%08x", hash)
end

-- 3. LOCATE MODEM
local modem = peripheral.find("modem")
if not modem then
    LOG.e("no modem found - PDA is deaf")
    term.clear()
    term.setCursorPos(1, 1)
    print("NO MODEM FOUND!")
    print("Attach Wireless/Ender.")
    while true do os.sleep(5) end
end
LOG.i("boot modem=OK")

-- 4. CONFIGURATION & SATELLITE DATABASE
local state = {
    passwordHash = hashString(DEFAULT_PASSWORD),
    useFHSS = true,
    channel = DEFAULT_CHANNEL,
    hopInterval = DEFAULT_HOP_INTERVAL,
    knownSatellites = {},
    target = nil,
    -- per-missile targets keyed by computer ID
    missileTargets = {},
    -- human-readable callsigns keyed by computer ID
    missileNames = {},
}

local function saveState()
    local f = fs.open(PDA_DATA_FILE, "w")
    if f then
        f.write(textutils.serialize(state))
        f.close()
    end
end

local function loadState()
    if fs.exists(PDA_DATA_FILE) then
        local f = fs.open(PDA_DATA_FILE, "r")
        if f then
            local data = textutils.unserialize(f.readAll())
            f.close()
            if type(data) == "table" then
                for k, v in pairs(data) do state[k] = v end
            end
        end
    end
end
loadState()
if type(state.missileTargets) ~= "table" then state.missileTargets = {} end
if type(state.missileNames) ~= "table" then state.missileNames = {} end
if type(state.knownSatellites) ~= "table" then state.knownSatellites = {} end

-- 5. FHSS ENGINE (TIME SYNCHRONIZED, NON-OVERFLOWING)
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

local function getCurrentWindow(interval)
    interval = interval or 30
    return math.floor(getEpochSeconds() / interval)
end

local function getHopChannel(hash, windowIndex)
    local h = (tonumber(string.sub(hash, 1, 6), 16) or 123456) % 65536
    local w = windowIndex % 1000000
    local val = (w * 1337 + h * 31 + 17) % 55000
    val = (val * 179 + (w % 97) * 313) % 55000
    return 10000 + val
end

local function updateHoppingChannels()
    if not state.useFHSS then
        if not openChannels[state.channel] then
            modem.open(state.channel)
            openChannels[state.channel] = true
        end
        return state.channel, 0, state.channel
    end

    local interval = state.hopInterval or 30
    local currentWin = getCurrentWindow(interval)
    local currCh = getHopChannel(state.passwordHash, currentWin)
    local prevCh = getHopChannel(state.passwordHash, currentWin - 1)
    local nextCh = getHopChannel(state.passwordHash, currentWin + 1)

    local activeMap = { [currCh] = true, [prevCh] = true, [nextCh] = true }

    for ch in pairs(activeMap) do
        if not openChannels[ch] then
            modem.open(ch)
            openChannels[ch] = true
        end
    end

    for ch in pairs(openChannels) do
        if not activeMap[ch] and ch ~= state.channel then
            modem.close(ch)
            openChannels[ch] = nil
        end
    end

    if currCh ~= lastLoggedChannel then
        LOG.i(string.format("FHSS hop win=%d ch=%d", currentWin, currCh))
        lastLoggedChannel = currCh
    end

    local secondsLeft = interval - (getEpochSeconds() % interval)
    return currCh, secondsLeft, nextCh
end

-- 6. SYMMETRIC 26x20 TACTICAL UI FRAMEWORK
local function cPrint(text, color)
    local w = 26
    local len = #text
    local pad = math.floor((w - len) / 2)
    if pad < 0 then pad = 0 end
    if color and term.isColor and term.isColor() then
        term.setTextColor(color)
    else
        term.setTextColor(colors.white)
    end
    print(string.rep(" ", pad) .. string.sub(text, 1, 26))
end

local function line(char)
    char = char or "-"
    print(string.rep(char, 26))
end

local UI = {
    W = 26,
    H = 20,
    hits = {},
    lastMissiles = {},
    lastScanAt = 0,
    C = {
        bg      = colors.black,
        surface = colors.gray,
        hdrBlue = colors.blue or colors.gray,
        hdrRed  = colors.red,
        hdrCyan = colors.cyan or colors.gray,
        cyan    = colors.cyan or colors.white,
        blue    = colors.lightBlue or colors.cyan or colors.white,
        yellow  = colors.yellow or colors.white,
        lime    = colors.lime or colors.green or colors.white,
        green   = colors.green or colors.lime or colors.white,
        orange  = colors.orange or colors.yellow or colors.red,
        red     = colors.red,
        white   = colors.white,
        muted   = colors.lightGray or colors.gray,
        gray    = colors.gray,
        black   = colors.black,
    },
}

function UI.isColor()
    return term.isColor and term.isColor() or false
end

function UI.setColors(fg, bg)
    if UI.isColor() then
        term.setTextColor(fg or UI.C.white)
        term.setBackgroundColor(bg or UI.C.bg)
    else
        term.setTextColor((fg == UI.C.black) and colors.black or colors.white)
        term.setBackgroundColor((bg and bg ~= UI.C.bg) and colors.gray or colors.black)
    end
end

function UI.pad(text, w, align)
    local s = tostring(text or "")
    if #s > w then s = string.sub(s, 1, w) end
    local diff = w - #s
    if diff <= 0 then return s end
    if align == "center" then
        local left = math.floor(diff / 2)
        return string.rep(" ", left) .. s .. string.rep(" ", diff - left)
    elseif align == "right" then
        return string.rep(" ", diff) .. s
    end
    return s .. string.rep(" ", diff)
end

function UI.clear()
    UI.hits = {}
    UI.setColors(UI.C.white, UI.C.bg)
    term.clear()
    term.setCursorPos(1, 1)
    term.setCursorBlink(false)
end

function UI.box(x, y, w, text, fg, bg, align)
    term.setCursorPos(x, y)
    UI.setColors(fg, bg)
    term.write(UI.pad(text, w, align or "left"))
end

function UI.row(y, text, fg, bg, align)
    UI.box(1, y, UI.W, text, fg, bg or UI.C.bg, align or "left")
end

function UI.header(title, sub, bgColor)
    UI.row(1, title, UI.C.white, bgColor or UI.C.hdrBlue, "center")
    if sub then
        UI.row(2, sub, UI.C.yellow, UI.C.surface, "center")
    end
end

function UI.divider(y, ch, fg)
    UI.row(y, string.rep(ch or "-", UI.W), fg or UI.C.gray, UI.C.bg, "left")
end

function UI.card(y, title, sub, fg, bg, action)
    -- Symmetric 24-col card centered inside 26 cols (1-col margin left/right)
    UI.box(2, y, 24, " " .. title, fg or UI.C.white, bg or UI.C.surface, "left")
    if sub then
        UI.box(2, y + 1, 24, "   " .. sub, UI.C.muted, bg or UI.C.surface, "left")
    end
    if action then
        UI.hits[#UI.hits + 1] = {
            x1 = 2, y1 = y, x2 = 25, y2 = sub and (y + 1) or y, action = action
        }
    end
end

function UI.btnPair(y, lLabel, lFg, lBg, lAct, rLabel, rFg, rBg, rAct)
    -- Symmetric dual 11-col buttons: col 2..12 | 2-col gap | col 15..25
    if lLabel then
        UI.box(2, y, 11, lLabel, lFg or UI.C.white, lBg or UI.C.surface, "center")
        if lAct then
            UI.hits[#UI.hits + 1] = { x1 = 2, y1 = y, x2 = 12, y2 = y, action = lAct }
        end
    end
    if rLabel then
        UI.box(15, y, 11, rLabel, rFg or UI.C.white, rBg or UI.C.surface, "center")
        if rAct then
            UI.hits[#UI.hits + 1] = { x1 = 15, y1 = y, x2 = 25, y2 = y, action = rAct }
        end
    end
end

function UI.hitCheck(x, y)
    for i = #UI.hits, 1, -1 do
        local h = UI.hits[i]
        if x >= h.x1 and x <= h.x2 and y >= h.y1 and y <= h.y2 then
            return h.action
        end
    end
    return nil
end

function UI.waitInput()
    while true do
        local ev, p1, p2, p3 = rawPull()
        if ev == "key" and p1 ~= nil then
            return "key", p1
        elseif ev == "mouse_click" and type(p2) == "number" and type(p3) == "number" then
            local act = UI.hitCheck(p2, p3)
            if act then return "click", act end
        end
    end
end

function UI.notice(title, sub, fg, delaySec)
    UI.clear()
    UI.row(8, "+" .. string.rep("-", 22) .. "+", fg or UI.C.yellow, UI.C.bg, "center")
    UI.box(2, 9, 24, title, fg or UI.C.white, UI.C.surface, "center")
    UI.box(2, 10, 24, sub or "", UI.C.muted, UI.C.surface, "center")
    UI.row(11, "+" .. string.rep("-", 22) .. "+", fg or UI.C.yellow, UI.C.bg, "center")
    UI.setColors(UI.C.white, UI.C.bg)
    os.sleep(delaySec or 1.0)
end

local function readMaskedPassword(cx, cy, maxLen)
    local pass = ""
    maxLen = maxLen or 12
    local function redrawField()
        if cx and cy then
            local masked = string.rep("*", math.min(#pass, maxLen))
            UI.box(cx, cy, maxLen, masked, UI.C.yellow, UI.C.surface, "left")
            term.setCursorPos(cx + math.min(#pass, maxLen - 1), cy)
        end
    end
    if cx and cy then redrawField() end
    while true do
        local event, p1 = rawPull()
        if event == "char" and type(p1) == "string" then
            pass = pass .. p1
            if cx and cy then redrawField() else write("*") end
        elseif event == "key" and p1 ~= nil then
            if p1 == keys.enter then
                if not cx then print("") end
                return pass
            elseif p1 == keys.backspace and #pass > 0 then
                pass = string.sub(pass, 1, #pass - 1)
                if cx and cy then
                    redrawField()
                else
                    local x, y = term.getCursorPos()
                    term.setCursorPos(x - 1, y)
                    term.write(" ")
                    term.setCursorPos(x - 1, y)
                end
            end
        end
    end
end

-- 6a. TEXT & NUMBER INPUT HELPERS (SYMMETRIC 26-COL BOXED)
local function readLineBox(title, promptStr, defaultStr, numericOnly)
    UI.clear()
    UI.header(title or "INPUT DATA", promptStr or "", UI.C.hdrBlue)
    UI.box(2, 5, 24, "+" .. string.rep("-", 22) .. "+", UI.C.cyan, UI.C.bg, "center")
    UI.box(2, 6, 24, "| " .. UI.pad("Curr: " .. tostring(defaultStr or ""), 20, "left") .. " |", UI.C.muted, UI.C.bg, "left")
    UI.box(2, 7, 24, "| > " .. string.rep(" ", 18) .. " |", UI.C.white, UI.C.surface, "left")
    UI.box(2, 8, 24, "+" .. string.rep("-", 22) .. "+", UI.C.cyan, UI.C.bg, "center")
    UI.row(10, "[Enter] Keep / Confirm", UI.C.yellow, UI.C.bg, "center")
    UI.row(11, "[Bksp]  Delete char", UI.C.muted, UI.C.bg, "center")

    local s = ""
    local function redraw()
        UI.box(6, 7, 17, s, UI.C.yellow, UI.C.surface, "left")
        term.setCursorPos(6 + math.min(#s, 16), 7)
    end
    redraw()
    term.setCursorBlink(true)
    while true do
        local event, p1 = rawPull()
        if event == "char" and type(p1) == "string" and #s < 16 then
            local okChar = true
            if numericOnly then
                okChar = (p1 >= "0" and p1 <= "9") or (p1 == "-" and #s == 0)
            end
            if okChar then
                s = s .. p1
                redraw()
            end
        elseif event == "key" and p1 ~= nil then
            if p1 == keys.enter then
                term.setCursorBlink(false)
                UI.setColors(UI.C.white, UI.C.bg)
                return s
            elseif p1 == keys.backspace and #s > 0 then
                s = string.sub(s, 1, #s - 1)
                redraw()
            end
        end
    end
end

local function readNumber(promptStr, defaultVal)
    local s = readLineBox("TARGET ENTRY", promptStr, tostring(defaultVal or 0), true)
    if #s == 0 then return defaultVal end
    return tonumber(s) or defaultVal
end

local function formatFuel(f)
    if not f then return "?" end
    if f >= 1000 then return string.format("%.0fk", f / 1000) end
    return string.format("%d", f)
end

-- 7b. MISSILE SCANNER
-- Every missile answers MISSILE_PING with its computer ID and callsign, so the
-- PDA builds a live roster instead of assuming there is exactly one rocket.
-- Distance comes from the modem itself, which is why the list can be sorted
-- nearest-first.
local function scanMissiles(timeout)
    timeout = timeout or 2.0
    local replyPort = 10000 + math.random(100, 9999)
    modem.open(replyPort)

    local targetCh = updateHoppingChannels()
    local pingPacket = {
        protocol = "MESH_GPS_SECURE",
        cmd = "MISSILE_PING",
        auth = state.passwordHash
    }

    modem.transmit(targetCh, replyPort, pingPacket)
    os.sleep(0.25)
    modem.transmit(targetCh, replyPort, pingPacket)

    local list = {}
    local seen = {}
    local deadline = nowSec() + timeout
    local pollTimer = os.startTimer(0.25)

    while nowSec() < deadline do
        local event, p1, p2, p3, p4, p5 = rawPull()

        if event == "timer" and p1 == pollTimer then
            pollTimer = os.startTimer(0.25)
        elseif event == "modem_message" then
            local side, channel, replyChannel, msg, distance = p1, p2, p3, p4, p5
            if (channel == replyPort or openChannels[channel])
                and type(msg) == "table"
                and msg.protocol == "MESH_GPS_SECURE"
                and msg.cmd == "MISSILE_PONG"
                and msg.auth == state.passwordHash then
                local id = msg.id
                if id and not seen[id] then
                    seen[id] = true
                    local customName = state.missileNames and state.missileNames[id]
                    list[#list + 1] = {
                        id = id,
                        name = customName or msg.name or ("MSL-" .. tostring(id)),
                        dist = distance and math.floor(distance + 0.5) or 99999,
                        engines = msg.engines,
                        ready = msg.ready,
                        readyReason = msg.readyReason,
                        twr = msg.twr,
                        mass = msg.mass,
                        fuel = msg.fuel,
                        armed = msg.armed,
                        target = state.missileTargets and state.missileTargets[id],
                        lastSeen = os.time(),
                    }
                end
            end
        end
    end

    modem.close(replyPort)

    -- Nearest first: the operator is usually firing at something close.
    table.sort(list, function(a, b)
        if a.dist ~= b.dist then return a.dist < b.dist end
        return a.id < b.id
    end)

    UI.lastMissiles = list
    UI.lastScanAt = nowSec()
    LOG.i(string.format("scan missiles=%d", #list))
    return list
end

-- 7. SATELLITE NETWORK SCANNER
local function scanSatellites(timeout)
    timeout = timeout or 2.5
    local replyPort = 10000 + math.random(100, 9999)
    modem.open(replyPort)

    local targetCh = updateHoppingChannels()
    local pingPacket = {
        protocol = "MESH_GPS_SECURE",
        cmd = "PING",
        auth = state.passwordHash
    }

    modem.transmit(targetCh, replyPort, pingPacket)
    os.sleep(0.3)
    modem.transmit(targetCh, replyPort, pingPacket)

    local activeList = {}
    local seen = {}
    local deadline = nowSec() + timeout
    local pollTimer = os.startTimer(0.3)

    while nowSec() < deadline do
        local event, p1, p2, p3, p4, p5 = rawPull()

        if event == "timer" and p1 == pollTimer then
            pollTimer = os.startTimer(0.3)
        elseif event == "modem_message" then
            local side, channel, replyChannel, msg, distance = p1, p2, p3, p4, p5
            if (channel == replyPort or openChannels[channel]) and type(msg) == "table" and msg.protocol == "MESH_GPS_SECURE" then
                if msg.cmd == "PONG" and msg.auth == state.passwordHash and distance then
                    local key = string.format("%d,%d,%d", msg.x, msg.y, msg.z)
                    if not seen[key] then
                        seen[key] = true
                        local sat = {
                            x = msg.x,
                            y = msg.y,
                            z = msg.z,
                            d = math.floor(distance + 0.5),
                            active = true
                        }
                        table.insert(activeList, sat)
                        state.knownSatellites[key] = {
                            x = msg.x,
                            y = msg.y,
                            z = msg.z,
                            lastSeen = os.time()
                        }
                    end
                elseif msg.cmd ~= "PONG" and msg.cmd ~= "MISSILE_STATUS" then
                    LOG.w(string.format("pkt BAD AUTH cmd=%s ch=%d",
                        tostring(msg.cmd), channel))
                end
            end
        end
    end

    modem.close(replyPort)
    saveState()
    LOG.i(string.format("scan sats=%d ch=%d t=%.1fs", #activeList, targetCh, timeout))
    if #activeList < 4 then
        LOG.w(string.format("scan sats LOW (%d) - GPS unavailable", #activeList))
    end
    return activeList
end

-- 8. VIEW 1: SATELLITES
local function viewSatellites()
    UI.notice("SCANNING MESH", "Listening for relays...", UI.C.cyan, 0.05)
    local lastActiveList = scanSatellites(2.0)
    local function sortByDistance(t)
        table.sort(t, function(a, b)
            if a.d ~= b.d then return a.d < b.d end
            return (a.x * 31 + a.z) < (b.x * 31 + b.z)
        end)
        return t
    end
    lastActiveList = sortByDistance(lastActiveList)
    local page = 1
    local PER_PAGE = 4

    while true do
        local currCh, secLeft = updateHoppingChannels()
        UI.clear()
        UI.header("SATELLITE NETWORK", nil, UI.C.hdrCyan)

        local totalKnown = 0
        for _ in pairs(state.knownSatellites) do
            totalKnown = totalKnown + 1
        end
        local activeCount = #lastActiveList
        local inactiveCount = math.max(0, totalKnown - activeCount)
        local pages = math.max(1, math.ceil(activeCount / PER_PAGE))
        if page > pages then page = pages end

        UI.row(2, string.format("Tot:%d Act:%d Off:%d", totalKnown, activeCount, inactiveCount),
            inactiveCount > 0 and UI.C.orange or UI.C.lime, UI.C.surface, "center")
        UI.row(3, string.format("CH %d (%ds)  p%d/%d", currCh, secLeft, page, pages),
            UI.C.cyan, UI.C.bg, "center")
        UI.divider(4, "-", UI.C.gray)

        if activeCount == 0 then
            UI.box(2, 7, 24, "NO ACTIVE SATELLITES", UI.C.red, UI.C.surface, "center")
            UI.box(2, 8, 24, "Check modems & FHSS", UI.C.muted, UI.C.surface, "center")
        else
            local from = (page - 1) * PER_PAGE + 1
            local to = math.min(activeCount, from + PER_PAGE - 1)
            local y = 5
            for i = from, to do
                local s = lastActiveList[i]
                local rowBg = (i % 2 == 1) and UI.C.surface or UI.C.bg
                local rankFg = (i <= 4) and UI.C.lime or UI.C.white
                UI.box(2, y, 24, string.format("%d. X:%d Z:%d", i, s.x, s.z), rankFg, rowBg, "left")
                UI.box(2, y + 1, 24, string.format("   Y:%d   %dm", s.y or 0, s.d), UI.C.muted, rowBg, "left")
                y = y + 2
            end
        end

        UI.divider(14, "-", UI.C.gray)
        UI.btnPair(15, "< Prev", UI.C.white, UI.C.surface, "prev",
                       "Next >", UI.C.white, UI.C.surface, "next")
        UI.btnPair(17, "[R] Scan", UI.C.cyan, UI.C.hdrBlue, "scan",
                       "[B] Back", UI.C.yellow, UI.C.surface, "back")
        UI.row(19, "U/D: Page   R: Rescan", UI.C.muted, UI.C.bg, "center")

        local kind, val = UI.waitInput()
        if (kind == "click" and val == "scan") or (kind == "key" and keys.r and val == keys.r) then
            UI.notice("SCANNING MESH", "Polling active nodes...", UI.C.cyan, 0.05)
            lastActiveList = sortByDistance(scanSatellites(2.5))
            page = 1
        elseif (kind == "click" and val == "prev") or (kind == "key" and (val == keys.up or (keys.left and val == keys.left))) then
            page = math.max(1, page - 1)
        elseif (kind == "click" and val == "next") or (kind == "key" and (val == keys.down or (keys.right and val == keys.right))) then
            page = math.min(pages, page + 1)
        elseif (kind == "click" and val == "back") or (kind == "key" and (val == keys.b or val == keys.q or val == keys.backspace)) then
            break
        end
    end
end

-- 8b. LAUNCH BY ID & FLIGHT MONITOR
local function sendAbortTo(missileId)
    local ch = updateHoppingChannels()
    local abortPacket = {
        protocol = "MESH_GPS_SECURE",
        cmd = "MISSILE_ABORT",
        auth = state.passwordHash,
        targetId = missileId,
        sender = "PDA_COMMAND"
    }
    for _ = 1, 3 do
        modem.transmit(ch, ch, abortPacket)
        os.sleep(0.05)
    end
end

local function transmitLaunchPacket(missileId, tgt)
    local replyPort = 10000 + math.random(100, 9999)
    modem.open(replyPort)

    local targetCh = updateHoppingChannels()
    local launchPacket = {
        protocol = "MESH_GPS_SECURE",
        cmd = "MISSILE_LAUNCH",
        target = tgt,
        targetId = missileId,
        auth = state.passwordHash,
        sender = "PDA_COMMAND"
    }

    LOG.i(string.format("LAUNCH #%d ch=%d target=(%d,%d,%d)",
        missileId, targetCh, tgt.x, tgt.y or 70, tgt.z))

    modem.transmit(targetCh, replyPort, launchPacket)
    os.sleep(0.3)
    modem.transmit(targetCh, replyPort, launchPacket)

    local ackReceived = false
    local deadline = nowSec() + 2.5
    local pollTimer = os.startTimer(0.25)
    while nowSec() < deadline do
        local event, p1, p2, p3, p4 = rawPull()
        if event == "timer" and p1 == pollTimer then
            pollTimer = os.startTimer(0.25)
        elseif event == "modem_message" then
            local _, ch, _, msg = p1, p2, p3, p4
            if (ch == replyPort or openChannels[ch]) and type(msg) == "table" and msg.protocol == "MESH_GPS_SECURE" then
                if msg.cmd == "MISSILE_LAUNCH_ACK" and msg.auth == state.passwordHash then
                    if msg.id == nil or msg.id == missileId then
                        ackReceived = true
                        LOG.i(string.format("ACK #%s status=%s", tostring(msg.id), tostring(msg.status)))
                        break
                    end
                end
            end
        end
    end
    modem.close(replyPort)
    if not ackReceived then
        LOG.w(string.format("no ACK from #%d in 2.5s ch=%d", missileId, targetCh))
    end
    return ackReceived
end

local function launchMissileById(missileId, tgt, displayName)
    UI.clear()
    UI.header("LAUNCH AUTHORIZATION", displayName or ("UNIT #" .. tostring(missileId)), UI.C.hdrRed)
    UI.box(2, 4, 24, string.format("MISSILE #%d", missileId), UI.C.white, UI.C.surface, "center")
    UI.box(2, 6, 24, string.format(" Target X : %-10d", tgt.x), UI.C.yellow, UI.C.bg, "left")
    UI.box(2, 7, 24, string.format(" Target Y : %-10d", tgt.y or 70), UI.C.yellow, UI.C.bg, "left")
    UI.box(2, 8, 24, string.format(" Target Z : %-10d", tgt.z), UI.C.yellow, UI.C.bg, "left")
    UI.divider(10, "-", UI.C.gray)
    UI.box(2, 11, 24, "WARHEAD: HIGH EXPLOSIVE", UI.C.red, UI.C.surface, "center")
    UI.row(13, "Confirm Live Ignition?", UI.C.white, UI.C.bg, "center")
    UI.btnPair(15, "[Y] FIRE", UI.C.white, UI.C.red, "confirm",
                   "[N] ABORT", UI.C.white, UI.C.surface, "cancel")

    local confirmed = false
    while true do
        local kind, val = UI.waitInput()
        if (kind == "click" and val == "confirm") or (kind == "key" and keys.y and val == keys.y) then
            confirmed = true
            break
        elseif (kind == "click" and val == "cancel") or (kind == "key" and ((keys.n and val == keys.n) or val == keys.b or val == keys.q or val == keys.backspace)) then
            break
        end
    end

    if not confirmed then
        LOG.i(string.format("launch of #%d cancelled", missileId))
        UI.notice("LAUNCH CANCELLED", "Engines remain idle", UI.C.orange, 0.9)
        return
    end

    UI.clear()
    UI.header("FIRE CONTROL ACTIVE", "Transmitting launch code", UI.C.hdrRed)
    UI.box(2, 9, 24, string.format("UPLINK -> MSL #%d", missileId), UI.C.cyan, UI.C.surface, "center")
    local ackReceived = transmitLaunchPacket(missileId, tgt)

    local lastStatus = {
        phase = ackReceived and "AIRBORNE" or "NO ACK",
        alt = nil,
        dist = nil,
        vy = nil,
        fuel = nil,
        detail = ackReceived and "tracking..." or "blind",
    }

    local function drawFlightWatch()
        local currCh = updateHoppingChannels()
        UI.clear()
        UI.header("FLIGHT MONITOR", string.format("MSL #%d  CH:%d", missileId, currCh), UI.C.hdrRed)
        local ph = tostring(lastStatus.phase)
        local phCol = (ph == "IMPACT") and UI.C.lime
            or ((ph == "ABORT" or ph == "CRASH" or ph == "TIMEOUT") and UI.C.red or UI.C.yellow)
        UI.box(2, 4, 24, "PHASE: " .. string.sub(ph, 1, 16), phCol, UI.C.surface, "center")
        UI.box(2, 6, 24, string.format("ALT: %-6s VY: %-6s",
            lastStatus.alt and tostring(lastStatus.alt) or "?",
            lastStatus.vy and tostring(lastStatus.vy) or "?"), UI.C.white, UI.C.bg, "left")
        UI.box(2, 7, 24, string.format("DST: %-6s FL: %-6s",
            lastStatus.dist and (tostring(lastStatus.dist) .. "m") or "?",
            lastStatus.fuel and formatFuel(lastStatus.fuel) or "?"), UI.C.cyan, UI.C.bg, "left")
        UI.divider(9, "-", UI.C.gray)
        UI.box(2, 10, 24, tostring(lastStatus.detail or ""), UI.C.muted, UI.C.surface, "center")
        UI.divider(13, "-", UI.C.gray)
        UI.btnPair(15, "[X] ABORT", UI.C.white, UI.C.red, "abort",
                       "[B] BACK", UI.C.yellow, UI.C.surface, "back")
        UI.row(18, "Live telemetry feed", UI.C.muted, UI.C.bg, "center")
    end

    drawFlightWatch()
    local watchTimer = os.startTimer(1.0)
    while true do
        updateHoppingChannels()
        local ev, p1, p2, p3, p4 = rawPull()
        if ev == "timer" and p1 == watchTimer then
            watchTimer = os.startTimer(1.0)
            drawFlightWatch()
        elseif ev == "modem_message" then
            local _, ch, _, msg = p1, p2, p3, p4
            if openChannels[ch] and type(msg) == "table"
                and msg.protocol == "MESH_GPS_SECURE"
                and msg.auth == state.passwordHash
                and msg.cmd == "MISSILE_STATUS"
                and (msg.id == nil or msg.id == missileId) then
                lastStatus.phase = msg.phase or lastStatus.phase
                lastStatus.alt = msg.alt or lastStatus.alt
                lastStatus.dist = msg.dist or lastStatus.dist
                lastStatus.vy = msg.vy or lastStatus.vy
                lastStatus.fuel = msg.fuel or lastStatus.fuel
                lastStatus.detail = msg.detail or ""
                LOG.i(string.format("STATUS #%d %s alt=%s dist=%s %s",
                    missileId, tostring(lastStatus.phase), tostring(lastStatus.alt),
                    tostring(lastStatus.dist), tostring(lastStatus.detail)))
                drawFlightWatch()
            end
        elseif (ev == "key" and p1 ~= nil) or (ev == "mouse_click" and type(p2) == "number") then
            local act = (ev == "mouse_click") and UI.hitCheck(p2, p3) or nil
            if act == "abort" or (ev == "key" and (p1 == keys.x or p1 == keys.a)) then
                sendAbortTo(missileId)
                LOG.w(string.format("ABORT sent to #%d after launch", missileId))
                UI.notice(">>> ABORT SENT <<<", "#" .. missileId .. " engines cut", UI.C.red, 1.3)
                break
            elseif act == "back" or (ev == "key" and (p1 == keys.enter or p1 == keys.b or p1 == keys.space)) then
                break
            end
        end
    end
end

-- Helper: aim & arm a single missile by unit record
local function aimMissile(m)
    local cur = state.missileTargets[m.id]
    local tx = readNumber("Target X (#" .. m.id .. "):", cur and cur.x or 0)
    local ty = readNumber("Target Y (70):", cur and cur.y or 70)
    local tz = readNumber("Target Z (#" .. m.id .. "):", cur and cur.z or 0)
    local newTgt = { x = tx, y = ty, z = tz }
    state.missileTargets[m.id] = newTgt
    saveState()
    local ch = updateHoppingChannels()
    pcall(modem.transmit, ch, ch, {
        protocol = "MESH_GPS_SECURE",
        cmd = "MISSILE_ARM",
        auth = state.passwordHash,
        targetId = m.id,
        target = newTgt,
    })
    m.armed = true
    m.target = newTgt
    LOG.i(string.format("aim missile #%d -> (%d,%d,%d)", m.id, tx, ty, tz))
    UI.notice("[AIM SAVED]", string.format("#%d -> %d,%d,%d", m.id, tx, ty, tz), UI.C.lime, 0.9)
end

-- 9. VIEW: BALLISTIC MISSILE ROSTER (INDIVIDUAL UNIT SELECTOR)
local function viewMissileRoster()
    UI.notice("SCANNING ARSENAL", "Pinging missile units...", UI.C.yellow, 0.05)
    local list = scanMissiles(2.0)
    local sel = 1
    local PER_PAGE = 3

    while true do
        local currCh, secLeft = updateHoppingChannels()
        UI.clear()

        -- Row 1: exact cPrint("MISSILE ROSTER", ...) header over full red bar
        UI.row(1, "", UI.C.white, UI.C.hdrRed)
        term.setCursorPos(1, 1)
        UI.setColors(UI.C.white, UI.C.hdrRed)
        cPrint("MISSILE ROSTER", UI.C.white)

        if #list == 0 then
            UI.row(2, string.format("Found: 0   CH:%d (%ds)", currCh, secLeft), UI.C.cyan, UI.C.surface, "center")
            UI.divider(3, "-", UI.C.gray)
            UI.box(2, 6, 24, "NO MISSILES IN RANGE", UI.C.orange, UI.C.surface, "center")
            UI.box(2, 7, 24, "Check modem & FHSS", UI.C.muted, UI.C.surface, "center")
            UI.divider(14, "-", UI.C.gray)
            UI.btnPair(15, "[R] Scan", UI.C.white, UI.C.hdrBlue, "scan",
                           "[B] Back", UI.C.yellow, UI.C.surface, "back")
        else
            if sel < 1 then sel = 1 end
            if sel > #list then sel = #list end
            local pages = math.max(1, math.ceil(#list / PER_PAGE))
            local page = math.floor((sel - 1) / PER_PAGE) + 1
            local from = (page - 1) * PER_PAGE + 1
            local to = math.min(#list, from + PER_PAGE - 1)

            UI.row(2, string.format("Units:%d p%d/%d  (%ds)", #list, page, pages, secLeft),
                UI.C.cyan, UI.C.surface, "center")
            UI.divider(3, "-", UI.C.gray)

            local y = 4
            for i = from, to do
                local m = list[i]
                local isSel = (i == sel)
                local bg = isSel and UI.C.hdrBlue or ((i % 2 == 1) and UI.C.surface or UI.C.bg)
                local tgt = state.missileTargets[m.id]
                local mark = isSel and ">" or " "
                local name = string.sub(tostring(m.name or ("MSL-" .. m.id)), 1, 12)
                local topLine = string.format("%s%d.%-12s %4dm", mark, i, name, m.dist)
                UI.box(2, y, 24, topLine, isSel and UI.C.yellow or UI.C.white, bg, "left")

                local twrTag = m.twr and string.format(" T:%.1f", m.twr) or ""
                local stateTag = (m.ready == false) and ("NO:" .. tostring(m.readyReason or "?"))
                    or (tgt and "ARMED" or "idle")
                local botColor = isSel and UI.C.white
                    or (m.ready == false and UI.C.red or (tgt and UI.C.lime or UI.C.muted))
                local botLine = string.sub(string.format("  #%d %s%s", m.id, stateTag, twrTag), 1, 24)
                UI.box(2, y + 1, 24, botLine, botColor, bg, "left")

                UI.hits[#UI.hits + 1] = {
                    x1 = 2, y1 = y, x2 = 25, y2 = y + 1, action = "sel:" .. tostring(i)
                }
                y = y + 2
            end

            -- Selected Unit Inspector (Rows 10-13)
            local m = list[sel]
            local mTgt = state.missileTargets[m.id]
            UI.divider(10, "-", UI.C.gray)
            local rBadge = (m.ready == false) and "FAULT" or (mTgt and "ARMED" or "READY")
            local rCol = (m.ready == false) and UI.C.red or (mTgt and UI.C.lime or UI.C.cyan)
            UI.box(2, 11, 24, string.format("#%d %-10s [%s]",
                m.id, string.sub(tostring(m.name), 1, 10), rBadge), rCol, UI.C.surface, "left")
            if mTgt then
                UI.box(2, 12, 24, string.format("Tgt: %d, %d, %d", mTgt.x, mTgt.y or 70, mTgt.z),
                    UI.C.yellow, UI.C.bg, "left")
            else
                UI.box(2, 12, 24, "Tgt: NONE (Press [1])", UI.C.orange, UI.C.bg, "left")
            end
            UI.box(2, 13, 24, string.format("Fuel:%-4s Eng:%s TWR:%s",
                formatFuel(m.fuel),
                m.engines and tostring(m.engines) or "?",
                m.twr and string.format("%.1f", m.twr) or "?"), UI.C.muted, UI.C.bg, "left")
            UI.divider(14, "-", UI.C.gray)

            -- Symmetric 2-Column Tactile Action Grid (Rows 15, 17, 19)
            UI.btnPair(15, "[1] Aim", UI.C.black, UI.C.yellow, "aim",
                           "[2] Fire", UI.C.white, (mTgt and m.ready ~= false) and UI.C.green or UI.C.hdrRed, "fire")
            UI.btnPair(17, "[3] Abort", UI.C.white, UI.C.red, "abort",
                           "[R] Scan", UI.C.white, UI.C.hdrBlue, "scan")
            UI.btnPair(19, "[N] Name", UI.C.cyan, UI.C.surface, "rename",
                           "[B] Back", UI.C.yellow, UI.C.surface, "back")
            UI.row(20, "U/D:Unit  L/R:Page", UI.C.muted, UI.C.bg, "center")
        end

        local kind, k = UI.waitInput()
        if kind == "click" and type(k) == "string" and k:sub(1, 4) == "sel:" then
            local idx = tonumber(k:sub(5))
            if idx and idx >= 1 and idx <= #list then sel = idx end
        elseif kind == "key" and k == keys.up and #list > 0 then
            sel = (sel > 1) and (sel - 1) or #list
        elseif kind == "key" and k == keys.down and #list > 0 then
            sel = (sel < #list) and (sel + 1) or 1
        elseif kind == "key" and keys.left and k == keys.left and #list > 0 then
            sel = math.max(1, sel - PER_PAGE)
        elseif kind == "key" and keys.right and k == keys.right and #list > 0 then
            sel = math.min(#list, sel + PER_PAGE)
        elseif (kind == "click" and k == "scan") or (kind == "key" and keys.r and k == keys.r) then
            UI.notice("SCANNING ARSENAL", "Refreshing units...", UI.C.yellow, 0.05)
            list = scanMissiles(2.5)
        elseif (kind == "click" and k == "back") or (kind == "key" and (k == keys.b or k == keys.q or k == keys.backspace)) then
            break
        elseif #list > 0 and ((kind == "click" and k == "aim") or (kind == "key" and (k == keys.one or (keys.numPad1 and k == keys.numPad1)))) then
            aimMissile(list[sel])
        elseif #list > 0 and ((kind == "click" and k == "rename") or (kind == "key" and keys.n and k == keys.n)) then
            local m = list[sel]
            local newName = readLineBox("RENAME MISSILE", "Unit #" .. tostring(m.id), m.name, false)
            if newName and #newName > 0 then
                state.missileNames[m.id] = string.sub(newName, 1, 12)
                m.name = state.missileNames[m.id]
                saveState()
                UI.notice("[CALLSIGN UPDATED]", "#" .. m.id .. " -> " .. m.name, UI.C.cyan, 0.8)
            end
        elseif #list > 0 and ((kind == "click" and k == "fire") or (kind == "key" and (k == keys.two or (keys.numPad2 and k == keys.numPad2)))) then
            local m = list[sel]
            local tgt = state.missileTargets[m.id]
            if not tgt then
                UI.notice("NO AIM FOR #" .. tostring(m.id), "Press [1] to set target", UI.C.red, 1.1)
            else
                launchMissileById(m.id, tgt, m.name)
                list = scanMissiles(1.5)
            end
        elseif #list > 0 and ((kind == "click" and k == "abort") or (kind == "key" and (k == keys.three or (keys.numPad3 and k == keys.numPad3)))) then
            local m = list[sel]
            sendAbortTo(m.id)
            LOG.w(string.format("ABORT sent to missile #%d", m.id))
            UI.notice("ABORT SENT", "Target unit #" .. tostring(m.id), UI.C.red, 1.0)
        end
    end
end

-- 9b. VIEW: SALVO BATTERY (COORDINATED MULTI-MISSILE LAUNCH)
local function viewSalvoBattery()
    UI.notice("SCANNING BATTERY", "Polling armed units...", UI.C.orange, 0.05)
    local list = scanMissiles(2.0)
    local selectedIds = {}
    for _, m in ipairs(list) do
        if m.ready ~= false and state.missileTargets[m.id] then
            selectedIds[m.id] = true
        end
    end
    local sel = 1
    local PER_PAGE = 4

    while true do
        local currCh, secLeft = updateHoppingChannels()
        UI.clear()
        UI.header("SALVO BATTERY", string.format("CH:%d (%ds)", currCh, secLeft), UI.C.hdrRed)

        local armedCount = 0
        for _, m in ipairs(list) do
            if selectedIds[m.id] then armedCount = armedCount + 1 end
        end
        UI.row(3, string.format("Queued:%d / Units:%d", armedCount, #list),
            armedCount > 0 and UI.C.lime or UI.C.orange, UI.C.surface, "center")
        UI.divider(4, "-", UI.C.gray)

        if #list == 0 then
            UI.box(2, 7, 24, "NO MISSILES ONLINE", UI.C.orange, UI.C.surface, "center")
            UI.btnPair(15, "[R] Scan", UI.C.white, UI.C.hdrBlue, "scan",
                           "[B] Back", UI.C.yellow, UI.C.surface, "back")
        else
            if sel > #list then sel = #list end
            if sel < 1 then sel = 1 end
            local page = math.floor((sel - 1) / PER_PAGE) + 1
            local from = (page - 1) * PER_PAGE + 1
            local to = math.min(#list, from + PER_PAGE - 1)
            local y = 5
            for i = from, to do
                local m = list[i]
                local isCur = (i == sel)
                local queued = selectedIds[m.id] == true
                local tgt = state.missileTargets[m.id]
                local bg = isCur and UI.C.hdrBlue or ((i % 2 == 1) and UI.C.surface or UI.C.bg)
                local chk = queued and "[*]" or "[ ]"
                local tStr = tgt and string.format("%d,%d", tgt.x, tgt.z) or "NO AIM"
                UI.box(2, y, 24, string.format("%s#%d %-7s %s",
                    chk, m.id, string.sub(tostring(m.name), 1, 7), tStr),
                    queued and UI.C.lime or UI.C.white, bg, "left")
                UI.hits[#UI.hits + 1] = { x1 = 2, y1 = y, x2 = 25, y2 = y, action = "tog:" .. tostring(i) }
                y = y + 2
            end

            UI.divider(14, "-", UI.C.gray)
            UI.btnPair(15, "[Ent] Tog", UI.C.cyan, UI.C.surface, "toggle",
                           "[2] SALVO", UI.C.white, armedCount > 0 and UI.C.red or UI.C.gray, "fire_salvo")
            UI.btnPair(17, "[3] AbAll", UI.C.white, UI.C.hdrRed, "abort_all",
                           "[B] Back", UI.C.yellow, UI.C.surface, "back")
            UI.row(19, "Tap/Enter: Queue unit", UI.C.muted, UI.C.bg, "center")
        end

        local kind, val = UI.waitInput()
        if kind == "click" and type(val) == "string" and val:sub(1, 4) == "tog:" then
            local idx = tonumber(val:sub(5))
            if idx and list[idx] then
                sel = idx
                local mid = list[idx].id
                if state.missileTargets[mid] then
                    selectedIds[mid] = not selectedIds[mid]
                else
                    aimMissile(list[idx])
                    selectedIds[mid] = true
                end
            end
        elseif kind == "key" and val == keys.up and #list > 0 then
            sel = (sel > 1) and (sel - 1) or #list
        elseif kind == "key" and val == keys.down and #list > 0 then
            sel = (sel < #list) and (sel + 1) or 1
        elseif (kind == "click" and val == "toggle") or (kind == "key" and (val == keys.enter or val == keys.space) and #list > 0) then
            local m = list[sel]
            if state.missileTargets[m.id] then
                selectedIds[m.id] = not selectedIds[m.id]
            else
                aimMissile(m)
                selectedIds[m.id] = true
            end
        elseif (kind == "click" and val == "scan") or (kind == "key" and keys.r and val == keys.r) then
            UI.notice("SCANNING BATTERY", "Refreshing units...", UI.C.orange, 0.05)
            list = scanMissiles(2.0)
        elseif (kind == "click" and val == "abort_all") or (kind == "key" and (val == keys.three or (keys.numPad3 and val == keys.numPad3))) then
            sendAbortTo(0)
            LOG.w("SALVO ABORT broadcast (targetId=0)")
            UI.notice("ABORT BROADCAST", "All missiles halted", UI.C.red, 1.1)
        elseif (kind == "click" and val == "fire_salvo") or (kind == "key" and (val == keys.two or (keys.numPad2 and val == keys.numPad2))) then
            local queue = {}
            for _, m in ipairs(list) do
                if selectedIds[m.id] and state.missileTargets[m.id] then
                    queue[#queue + 1] = m
                end
            end
            if #queue == 0 then
                UI.notice("EMPTY SALVO", "Aim & queue units first", UI.C.orange, 1.1)
            else
                local fired = 0
                for _, m in ipairs(queue) do
                    UI.clear()
                    UI.header("SALVO FIRING", string.format("%d/%d -> MSL #%d", fired + 1, #queue, m.id), UI.C.hdrRed)
                    transmitLaunchPacket(m.id, state.missileTargets[m.id])
                    fired = fired + 1
                    os.sleep(0.35)
                end
                UI.notice("SALVO DISPATCHED", string.format("%d unit(s) airborne", fired), UI.C.lime, 1.3)
                break
            end
        elseif (kind == "click" and val == "back") or (kind == "key" and (val == keys.b or val == keys.q or val == keys.backspace)) then
            break
        end
    end
end

-- 10. VIEW 2: WEAPONRY (WEAPON TYPE + INDIVIDUAL SELECTION HUB)
local function viewWeaponry()
    local selType = 1
    while true do
        local currCh, secLeft = updateHoppingChannels()
        local cachedN = #UI.lastMissiles
        local armedN = 0
        for _ in pairs(state.missileTargets) do armedN = armedN + 1 end

        UI.clear()
        UI.header("WEAPON SYSTEMS", string.format("CH:%d (%ds) | ARM:%d", currCh, secLeft, armedN), UI.C.hdrRed)

        local mslSub = (cachedN > 0) and string.format("%d unit(s) - pick unit", cachedN)
            or "Select & aim individual"
        UI.card(4, "[1] BALLISTIC MISSILE", mslSub,
            selType == 1 and UI.C.yellow or UI.C.white,
            selType == 1 and UI.C.hdrBlue or UI.C.surface, "type_1")

        UI.card(7, "[2] SALVO BATTERY", "Coordinated multi-launch",
            selType == 2 and UI.C.yellow or UI.C.white,
            selType == 2 and UI.C.hdrBlue or UI.C.surface, "type_2")

        UI.card(10, "[3] NETWORK SCAN", string.format("Cached units: %d", cachedN),
            selType == 3 and UI.C.yellow or UI.C.cyan,
            selType == 3 and UI.C.hdrBlue or UI.C.surface, "type_3")

        UI.divider(13, "-", UI.C.gray)
        UI.box(2, 14, 24, string.format("Mode: POCKET | Armed: %d", armedN), UI.C.muted, UI.C.bg, "center")
        UI.divider(15, "-", UI.C.gray)
        UI.btnPair(17, "[Ent] Open", UI.C.white, UI.C.hdrRed, "open",
                       "[B] Back", UI.C.yellow, UI.C.surface, "back")
        UI.row(19, "U/D or 1-3: Weapon type", UI.C.muted, UI.C.bg, "center")

        local kind, val = UI.waitInput()
        if kind == "click" and val == "type_1" then
            viewMissileRoster()
        elseif kind == "click" and val == "type_2" then
            viewSalvoBattery()
        elseif (kind == "click" and val == "type_3") or (kind == "key" and keys.r and val == keys.r) or (kind == "key" and (val == keys.three or (keys.numPad3 and val == keys.numPad3))) then
            UI.notice("SCANNING ARSENAL", "Checking active nodes...", UI.C.cyan, 0.05)
            scanMissiles(2.0)
        elseif kind == "key" and (val == keys.one or (keys.numPad1 and val == keys.numPad1)) then
            selType = 1
            viewMissileRoster()
        elseif kind == "key" and (val == keys.two or (keys.numPad2 and val == keys.numPad2)) then
            selType = 2
            viewSalvoBattery()
        elseif kind == "key" and val == keys.up then
            selType = (selType > 1) and (selType - 1) or 3
        elseif kind == "key" and val == keys.down then
            selType = (selType < 3) and (selType + 1) or 1
        elseif (kind == "click" and val == "open") or (kind == "key" and (val == keys.enter or val == keys.space)) then
            if selType == 1 then viewMissileRoster()
            elseif selType == 2 then viewSalvoBattery()
            else
                UI.notice("SCANNING ARSENAL", "Checking active nodes...", UI.C.cyan, 0.05)
                scanMissiles(2.0)
            end
        elseif (kind == "click" and val == "back") or (kind == "key" and (val == keys.b or val == keys.q or val == keys.backspace)) then
            break
        end
    end
end

-- 11. LOG VIEWER
local function showLog()
    local lineNo = 1
    while true do
        local w, h = term.getSize()
        local bodyLines = math.max(4, h - 5)
        local txt = LOG.tail(lineNo + bodyLines - 1)
        local all = {}
        for ln in (txt .. "\n"):gmatch("([^\n]*)\n") do all[#all + 1] = ln end
        local from = math.max(1, #all - bodyLines - lineNo + 2)
        local to   = math.min(#all, from + bodyLines - 1)

        UI.clear()
        local sz, fr = LOG.size()
        UI.header("TACTICAL LOG", string.format("%dB used | %dB free", sz, fr), UI.C.hdrCyan)
        local row = 3
        for i = from, to do
            UI.box(1, row, math.min(w, 26), all[i], UI.C.white, (row % 2 == 1) and UI.C.bg or UI.C.surface, "left")
            row = row + 1
        end
        UI.btnPair(h - 2, "[U] Older", UI.C.cyan, UI.C.surface, "up",
                          "[D] Newer", UI.C.cyan, UI.C.surface, "down")
        UI.btnPair(h - 1, string.format("%d-%d/%d", from, to, #all), UI.C.muted, UI.C.bg, nil,
                          "[B] Back", UI.C.yellow, UI.C.surface, "back")

        local kind, val = UI.waitInput()
        if (kind == "click" and val == "up") or (kind == "key" and val == keys.up) then
            lineNo = lineNo + 4
        elseif (kind == "click" and val == "down") or (kind == "key" and val == keys.down) then
            lineNo = math.max(1, lineNo - 4)
        elseif (kind == "click" and val == "back") or (kind == "key" and (val == keys.b or val == keys.q or val == keys.enter or val == keys.backspace)) then
            return
        end
    end
end

-- 12. LOGIN SCREEN (AUTHENTICATION ON BOOT)
local function loginScreen()
    local tries = 0
    while true do
        UI.clear()
        UI.header("TACTICAL PDA", "COMMAND UPLINK v2.0", UI.C.hdrBlue)
        UI.box(2, 5, 24, "+" .. string.rep("-", 22) .. "+", UI.C.cyan, UI.C.bg, "center")
        UI.box(2, 6, 24, "|  ACCESS AUTH NEEDED  |", UI.C.white, UI.C.surface, "center")
        UI.box(2, 7, 24, "|                      |", UI.C.white, UI.C.surface, "center")
        UI.box(2, 8, 24, "| Pass: [            ] |", UI.C.yellow, UI.C.surface, "left")
        UI.box(2, 9, 24, "+" .. string.rep("-", 22) .. "+", UI.C.cyan, UI.C.bg, "center")

        if tries > 0 then
            UI.row(11, string.format("DENIED (%d attempt%s)", tries, tries == 1 and "" or "s"),
                UI.C.red, UI.C.bg, "center")
        else
            UI.row(11, "STATUS: [ LOCKED ]", UI.C.orange, UI.C.bg, "center")
        end
        UI.row(19, "FHSS ENCRYPTED TERMINAL", UI.C.muted, UI.C.bg, "center")

        term.setCursorBlink(true)
        local input = readMaskedPassword(11, 8, 12)
        term.setCursorBlink(false)

        if input == DEFAULT_PASSWORD then
            LOG.i("auth OK")
            UI.notice("[ACCESS GRANTED]", "Secure uplink active", UI.C.lime, 0.7)
            break
        else
            tries = tries + 1
            LOG.w(string.format("auth REJECT #%d len=%d", tries, #input))
            UI.notice("[ACCESS DENIED]", "Invalid tactical key", UI.C.red, 1.0)
        end
    end
end

-- ====================================================================
--  STARTUP SEQUENCE
-- ====================================================================
loginScreen()

-- 13. MAIN MENU (SYMMETRIC 26x20)
while true do
    local currCh, secLeft = updateHoppingChannels()
    LOG.tick()

    local armedN = 0
    for _ in pairs(state.missileTargets) do armedN = armedN + 1 end
    local satKnown = 0
    for _ in pairs(state.knownSatellites) do satKnown = satKnown + 1 end

    UI.clear()
    UI.header("TACTICAL PDA v2.0", string.format("CH:%d (%ds) | POCKET", currCh, secLeft), UI.C.hdrBlue)

    UI.card(4, "[1] SATELLITES", string.format("Mesh relays (%d known)", satKnown),
        UI.C.cyan, UI.C.surface, "sat")
    UI.card(7, "[2] WEAPONRY", string.format("Missiles & Salvo (%d arm)", armedN),
        UI.C.red, UI.C.surface, "wep")

    UI.divider(10, "-", UI.C.gray)
    UI.box(2, 11, 24, string.format("Units:%d  Armed:%d  Sat:%d",
        #UI.lastMissiles, armedN, satKnown), UI.C.yellow, UI.C.bg, "center")
    UI.divider(12, "-", UI.C.gray)

    UI.btnPair(14, "[4] LOG", UI.C.white, UI.C.hdrBlue, "log",
                   "[3] EXIT", UI.C.white, UI.C.hdrRed, "exit")
    UI.row(17, "Tap tile or press 1-4", UI.C.muted, UI.C.bg, "center")
    UI.row(19, "MESH_GPS_SECURE  FHSS", UI.C.gray, UI.C.bg, "center")

    local kind, val = UI.waitInput()
    if (kind == "click" and val == "sat") or (kind == "key" and (val == keys.one or (keys.numPad1 and val == keys.numPad1))) then
        viewSatellites()
    elseif (kind == "click" and val == "wep") or (kind == "key" and (val == keys.two or (keys.numPad2 and val == keys.numPad2))) then
        viewWeaponry()
    elseif (kind == "click" and val == "log") or (kind == "key" and (val == keys.four or (keys.numPad4 and val == keys.numPad4))) then
        showLog()
    elseif (kind == "click" and val == "exit") or (kind == "key" and (val == keys.three or (keys.numPad3 and val == keys.numPad3))) then
        UI.clear()
        UI.header("SECURITY OVERRIDE", "CraftOS Shell Unlock", UI.C.hdrRed)
        UI.box(2, 5, 24, "+" .. string.rep("-", 22) .. "+", UI.C.red, UI.C.bg, "center")
        UI.box(2, 6, 24, "| Root: [            ] |", UI.C.white, UI.C.surface, "left")
        UI.box(2, 7, 24, "+" .. string.rep("-", 22) .. "+", UI.C.red, UI.C.bg, "center")
        term.setCursorBlink(true)
        local overrideKey = readMaskedPassword(10, 6, 12)
        term.setCursorBlink(false)

        if overrideKey == ROOT_PASSWORD then
            LOG.w("root password -> shell")
            UI.notice("[SHELL UNLOCKED]", "Returning to CraftOS", UI.C.lime, 0.7)
            UI.clear()
            print("CraftOS shell unlocked.")
            os.pullEvent = rawPull
            break
        else
            LOG.w(string.format("root REJECT len=%d", #overrideKey))
            UI.notice("[ACCESS DENIED]", "Invalid root key", UI.C.red, 1.0)
        end
    end
end

LOG.flush()
