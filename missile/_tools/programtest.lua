-- Проверка трёх поставляемых программ: синтаксис, наличие LOG,
-- ключевые точки логирования и отсутствие мёртвых вызовов API.

local PASS, FAIL = 0, 0
local function ok(name, cond, extra)
    if cond then
        PASS = PASS + 1
        print("PASS  " .. name)
    else
        FAIL = FAIL + 1
        print("FAIL  " .. name .. (extra and ("  [" .. tostring(extra) .. "]") or ""))
    end
end

local function readAll(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("a")
    f:close()
    return s
end

local function compile(path)
    local f = io.open(path, "rb")
    if not f then return false, "missing" end
    local src = f:read("a")
    f:close()
    local fn, err = load(src, "@" .. path)
    if fn then return true end
    return false, err
end

local FILES = {
    { key = "missile", path = "ready/missile/startup.lua", log = "flight.log" },
    { key = "sat",     path = "ready/satellite/startup.lua", log = "sat.log" },
    { key = "pda",     path = "ready/pda/startup.lua", log = "pda.log" },
}

for _, f in ipairs(FILES) do
    print("=== " .. f.key:upper() .. " (" .. f.path .. ") ===")

    local good, err = compile(f.path)
    ok(f.key .. " compiles", good, err)

    local src = readAll(f.path) or ""

    ok(f.key .. " has LOG module", src:find("local LOG = %(function%(%)") ~= nil)
    ok(f.key .. " LOG.init called", src:find("LOG%.init%(") ~= nil)
    ok(f.key .. " log file " .. f.log, src:find(f.log, 1, true) ~= nil)
    ok(f.key .. " exposes guard", src:find("api%.guard") ~= nil)
    ok(f.key .. " calls LOG.tick", src:find("LOG%.tick%(%)") ~= nil)
    ok(f.key .. " calls LOG.flush", src:find("LOG%.flush%(%)") ~= nil)
    print("")
end

print("=== MISSILE: dead API removed ===")
local missile = readAll("ready/missile/startup.lua") or ""
ok("no setVector call", missile:find('mcall%(eng, "setVector"') == nil
    and missile:find("eng%.setVector%(") == nil)
ok("no setThrustNormalized call", missile:find("%.setThrustNormalized%(") == nil
    and missile:find('"setThrustNormalized"') == nil)
ok("uses setPowerNormalized", missile:find('"setPowerNormalized"') ~= nil)
ok("reads getCurrentThrustKN", missile:find('"getCurrentThrustKN"') ~= nil)
ok("reads getObstruction", missile:find('"getObstruction"') ~= nil)
ok("reads getFuelAmountMb", missile:find('"getFuelAmountMb"') ~= nil)
ok("reads getLinearVelocity", missile:find('"getLinearVelocity"') ~= nil)
ok("reads getAngularVelocity", missile:find('"getAngularVelocity"') ~= nil)
ok("reads getMass", missile:find('"getMass"') ~= nil)
ok("reads aero getGravity", missile:find('"getGravity"') ~= nil)
ok("refuel via pullFluid", missile:find('"pullFluid"') ~= nil)
ok("writes telem.csv", missile:find('"telem.csv"') ~= nil)
ok("telem header columns", missile:find("t,alt,vy,vygps,th,fuel,spin,obs,mass") ~= nil)
ok("telem sample in flightSleep", missile:find("TELEM%.sample%(throttle, gpsAlt%)") ~= nil)
ok("telem first sample not skipped", missile:find("lastSample = t0 %- TELEM_PERIOD") ~= nil)
ok("logs preflight mass", missile:find("mass=%%.3f kg") ~= nil)
ok("bench test exists", missile:find("local function benchTest") ~= nil)
ok("bench logs rate", missile:find("bench done used=") ~= nil)
ok("admin has 6 items", missile:find("%[6%] View Telemetry CSV") ~= nil)
print("")

print("=== SAT: logging points ===")
local sat = readAll("ready/satellite/startup.lua") or ""
ok("logs boot modem", sat:find("boot modem=OK") ~= nil)
ok("logs FHSS hop", sat:find("FHSS hop win=") ~= nil)
ok("hop logged on change only", sat:find("if currCh ~= lastLoggedChannel then") ~= nil)
ok("logs calib ok", sat:find("calib mesh ok") ~= nil)
ok("logs calib fail", sat:find("calib mesh fail") ~= nil)
ok("logs coplanar", sat:find("calib mesh coplanar") ~= nil)
ok("logs relocation", sat:find("relocation old=") ~= nil)
ok("logs bad auth throttled", sat:find("lastBadAuth > 5") ~= nil)
ok("logs abort relay", sat:find("ABORT relay ch=") ~= nil)
ok("PING throttled", sat:find("pingCount %% 20 == 1") ~= nil)
ok("admin has View Log", sat:find("%[7%] View Log") ~= nil)
ok("tagged with computer id", sat:find('LOG.init%(string%.format%("SAT%%d"') ~= nil)
print("")

print("=== PDA: logging points ===")
local pda = readAll("ready/pda/startup.lua") or ""
ok("logs auth OK", pda:find('LOG%.i%("auth OK"%)') ~= nil)
ok("logs auth reject", pda:find("auth REJECT #") ~= nil)
ok("logs scan result", pda:find("scan sats=") ~= nil)
ok("logs scan low", pda:find("scan sats LOW") ~= nil)
ok("logs target manual", pda:find("target set manual") ~= nil)
ok("logs target gps", pda:find("target set gps") ~= nil)
ok("logs launch sent", pda:find("LAUNCH sent ch=") ~= nil)
ok("logs ACK", pda:find("ACK status=") ~= nil)
ok("logs no ACK", pda:find("no ACK in 2.5s") ~= nil)
ok("logs abort", pda:find("ABORT sent ch=") ~= nil)
ok("logs root to shell", pda:find("root password %-> shell") ~= nil)
ok("menu has View Log", pda:find("%[4%] VIEW LOG") ~= nil)
print("")

print("=== 26-column PDA layout preserved ===")
ok("cPrint still 26 cols", pda:find("local w = 26") ~= nil)
ok("line() still 26 chars", pda:find("string.rep%(char, 26%)") ~= nil)

print("")
if FAIL == 0 then
    print(string.format("ALL %d PROGRAM TESTS PASSED", PASS))
else
    print(string.format("%d passed, %d FAILED", PASS, FAIL))
    error("program tests failed", 0)
end
