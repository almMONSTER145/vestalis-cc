-- Offline Lua 5.4 smoke-test for the missile inline logger and the standalone
-- logger module. Run from the project root:
--   C:\Users\sabir\AppData\Local\Programs\Lua\bin\lua.exe _tools\smoketest.lua
local mock = dofile("_tools/ccmock.lua")
local say = print      -- real print, before the CC mock overrides it
local realExit = os.exit -- ditto: the mock replaces the whole os table

local fails = 0
local function check(name, cond, extra)
    if cond then
        say("PASS  " .. name)
    else
        fails = fails + 1
        say("FAIL  " .. name .. (extra and ("   [" .. tostring(extra) .. "]") or ""))
    end
end

say("=== COMPILE CHECK ===")
local loggerProbe = io.open("cc-tweaked/logging/logger.lua", "rb")
if loggerProbe then
    loggerProbe:close()
    local ok1, err1 = loadfile("cc-tweaked/logging/logger.lua")
    check("logger.lua compiles", ok1 ~= nil, err1)
end

local mf = assert(io.open("ready/missile/startup.lua", "r"))
local missileSrc = mf:read("*a")
mf:close()
local okM, errM = load(missileSrc, "missile_startup.lua")
check("missile_startup.lua compiles", okM ~= nil, errM)

local missileCodeOnly = missileSrc:gsub("%-%-[^\n]*", "")
local hasInlineLog = missileCodeOnly:find("local LOG = (function()", 1, true) ~= nil
    or missileCodeOnly:find("local TELEM = (function()", 1, true) ~= nil
    or missileCodeOnly:find("LOG%.init%(") ~= nil
    or missileCodeOnly:find("TELEM%.sample%(") ~= nil
check("missile_startup.lua has no disk LOG/TELEM", not hasInlineLog)

local archiveMod, archiveErr = loadfile("backups/missile_logging/missile_logging_module.lua")
if archiveMod then
    check("archived missile_logging_module.lua compiles", true)
else
    say("SKIP  archived missile_logging_module.lua not present")
end

local function makeArchivedLogger()
    local function nowMs()
        if os.epoch then
            local ms = os.epoch("utc")
            if type(ms) == "number" and ms > 0 then return ms end
        end
        return (os.clock and os.clock() or 0) * 1000
    end
    local function nowSec() return nowMs() / 1000 end
    local Mstub = {
        engineList = {},
        minObstruction = function() return 10 end,
        gravity = function() return 9.81 end,
    }
    return archiveMod()({
        nowSec = nowSec,
        fs = fs,
        os = os,
        M = Mstub,
        subVelY = function() return 0, 0, 0 end,
        fuelNow = function() return 1000, "tanks", 1, 2000 end,
        subSpin = function() return 0 end,
        subMass = function() return 100 end,
    })
end

local function readFile(p)
    local h = fs.open(p, "r")
    if not h then return nil end
    local s = h.readAll()
    h.close()
    return s
end

say("")
say("=== ARCHIVED MISSILE LOGGER (backups/missile_logging) ===")
if archiveMod then
    mock.install(_G, mock.newDisk(65536))
    local mod = makeArchivedLogger()
    local LOG = mod.LOG
    local TELEM = mod.TELEM

    LOG.init("MISSILE", "flight.log", 44)
    local head = readFile("flight.log")
    check("init wrote header", head ~= nil and head:find("MISSILE", 1, true) ~= nil, head)

    for i = 1, 40 do LOG.i("standby line " .. i) end
    LOG.flush()
    local body = readFile("flight.log")
    check("buffered lines flushed", body ~= nil and body:find("standby line 40", 1, true) ~= nil)

    local tail = LOG.tail(3)
    local n = 0
    for _ in tostring(tail):gmatch("[^\n]+") do n = n + 1 end
    check("tail returns requested lines", n == 3, "got " .. n)

    local okG, res = LOG.guard("goodfn", function(x) return x * 2 end, 21)
    check("guard passes return values through", okG == true and res == 42)

    LOG.guard("badfn", function() error("boom") end)
    LOG.flush()
    check("guard records crash message", readFile("flight.log"):find("CRASH in badfn", 1, true) ~= nil)

    -- Long message must be wrapped to the terminal width, never overflow a line.
    LOG.i(string.rep("z", 200))
    LOG.flush()
    local wrapped = readFile("flight.log")
    local longest = 0
    for ln in wrapped:gmatch("[^\n]+") do longest = math.max(longest, #ln) end
    check("long message truncated", longest <= 44 + 16, "longest=" .. longest)

    -- Quota pressure: shrink the disk under the logger and keep writing.
    _G.disk.cap = 4096
    for i = 1, 400 do LOG.i(string.rep("x", 30) .. i) end
    LOG.flush()
    local after = readFile("flight.log") or ""
    check("survives full disk", #after <= 6144, "size=" .. #after)
    check("trim marker written", after:find("log trimmed", 1, true) ~= nil)

    LOG.tick()
    LOG.e("final error line")
    check("error() flushes at once", (readFile("flight.log") or ""):find("final error line", 1, true) ~= nil)

    local sz, fr = LOG.size()
    check("size() returns numbers", type(sz) == "number" and type(fr) == "number")
    check("free space never negative", fr >= 0, "free=" .. fr)

    -- Also verify TELEM from the archived module works end-to-end.
    _G.disk.cap = 65536
    TELEM.open()
    TELEM.sample(1.0, 120, 10, 20)
    TELEM.close()
    local csv = readFile("telem.csv") or ""
    check("archived TELEM writes header + row", csv:find("t,alt,x,z,vy,vx,vz", 1, true) ~= nil and TELEM.rows() == 1)
end

say("")
local standaloneProbe = io.open("cc-tweaked/logging/logger.lua", "rb")
if standaloneProbe then
    standaloneProbe:close()
    say("=== STANDALONE MODULE (cc-tweaked/logging/logger.lua) ===")
    mock.install(_G, mock.newDisk(65536))
    local L = assert(loadfile("cc-tweaked/logging/logger.lua"))()

    L.init("PDA", "pda.log", 16)
    check("module init wrote header", (readFile("pda.log") or ""):find("PDA logger up", 1, true) ~= nil)

    for i = 1, 60 do L.info("evt " .. i) end
    L.debug("dbg line")
    L.warn("warn line")
    L.error("err line")
    local m = readFile("pda.log") or ""
    check("error flushed the buffer", m:find("err line", 1, true) ~= nil)
    check("warn line present", m:find("warn line", 1, true) ~= nil)
    check("debug line present (DEBUG_ON)", m:find("dbg line", 1, true) ~= nil)

    local st = L.stats()
    check("stats() returns numbers", type(st) == "table" and type(st.size) == "number" and type(st.cap) == "number")

    for i = 1, 500 do L.info(string.rep("y", 40) .. i) end
    L.flush()
    local big = readFile("pda.log") or ""
    check("module respects KB cap", #big <= 18 * 1024, "size=" .. #big)
    check("rotation marker written", big:find("log rotated", 1, true) ~= nil)
    check("tail works", #L.tail(5) > 0)

    L.init("PDA", "pda.log", 16)
    L.flush()
    check("reboot path appends", (readFile("pda.log") or ""):find("reboot", 1, true) ~= nil)

    check("module exposes guard()", type(L.guard) == "function",
        "add guard() for parity with the inline logger")

    if type(L.guard) == "function" then
        local gok, gres = L.guard("goodfn", function(x) return x * 3 end, 7)
        check("module guard passes values through", gok == true and gres == 21)
        L.guard("badfn2", function() error("kaput") end)
        check("module guard records crash", (readFile("pda.log") or ""):find("CRASH in badfn2", 1, true) ~= nil)
    end

    if type(L.clear) == "function" then
        L.clear()
        local cleared = readFile("pda.log") or ""
        check("clear() truncates the log", #cleared < 200, "size=" .. #cleared)
        check("clear() leaves a marker", cleared:find("log cleared", 1, true) ~= nil)
        L.info("after clear")
        L.flush()
        check("logging still works after clear", (readFile("pda.log") or ""):find("after clear", 1, true) ~= nil)
    end
end

say("")
say(fails == 0 and "ALL TESTS PASSED" or (fails .. " TEST(S) FAILED"))
if realExit then
    realExit(fails == 0 and 0 or 1)
elseif fails > 0 then
    error(fails .. " test(s) failed", 0)
end
