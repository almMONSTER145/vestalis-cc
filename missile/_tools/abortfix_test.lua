-- Тест v1.5.5: аборт на земле не залипает, экран восстанавливается.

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
    if not f then return "" end
    local s = f:read("a")
    f:close()
    return s
end

local m = readAll("ready/missile/startup.lua")
local sat = readAll("ready/satellite/startup.lua")

print("=== АБОРТ НА ЗЕМЛЕ ===")
ok("не затирает экран баннером", m:find("EMERGENCY LAUNCH ABORT RECVD") == nil)
ok("логируется как ignored", m:find("engines idle, ignored") ~= nil)
ok("дебаунс 5 секунд", m:find("lastAbortHandled > 5") ~= nil)
ok("двигатели глушатся", m:find("setAllPower%(0%.0%)%s*\n%s*isFlightAborted = true") ~= nil)

print("")
print("=== ЭКРАН ПОСЛЕ ПОЛЁТА ===")
-- v2.3: админки больше нет, поэтому и «сброс флага после openAdmin» проверять
-- не на чем. Осталось главное: после полёта ракета возвращается в стелс и
-- снова слушает модем.
ok("флаг сбрасывается после полёта", m:find("isFlightAborted = false%s*\n%s*drawStealth") ~= nil)
ok("возврат в стелс после полёта", m:find("drawStealth%(%)%s*\n%s*beaconTimer") ~= nil)
ok("модем снова слушает", m:find("standby, modem listening") ~= nil)

print("")
print("=== СПУТНИК: однократная ретрансляция ===")
ok("проверяет флаг relayed", sat:find("if not msg%.relayed then") ~= nil)
ok("ставит флаг", sat:find("msg%.relayed = true") ~= nil)

print("")
print("=== ВО ВРЕМЯ ПОЛЁТА аборт работает ===")
ok("abort в flightSleep", m:find('M%.sendStatus%("ABORT", "radio"%)') ~= nil)
ok("abort проверяется в каждом тике", m:find("if isFlightAborted then setAllPower%(0%.0%)") ~= nil)
-- v2.3: GPS-окна больше нет, поэтому и abort внутри него проверять нечего.
ok("GPS-окно удалено", m:find("inside GPS window") == nil)

print("")
if FAIL == 0 then
    print(string.format("ALL %d v1.5.5 TESTS PASSED", PASS))
else
    print(string.format("%d passed, %d FAILED", PASS, FAIL))
    error("v1.5.5 tests failed", 0)
end
