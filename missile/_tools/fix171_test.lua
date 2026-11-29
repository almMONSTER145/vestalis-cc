-- v1.7.1: точка по центру экрана и чтение ёмкости бака.
--
-- v2.3: раздел «ОСИ: измерение вращения» (axesReport, spinNow, pulse, dyaw)
-- удалён вместе с наземной диагностикой. Он существовал только для ручной
-- проверки осей на земле и ничего не давал полёту, а пульсную калибровку в
-- воздухе заменил адаптивный детектор знака. Раздел TANK DUMP тоже удалён -
-- дамп баков нужен был админке.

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

print("=== ТОЧКА ПО ЦЕНТРУ ===")
ok("cy = h/2", m:find("local cy = math%.floor%(h / 2%)") ~= nil)
ok("не h-1", m:find("local cy = h %- 1") == nil)

print("")
print("=== ЁМКОСТЬ БАКА ===")
ok("tankCapacityFromMethod есть", m:find("local function tankCapacityFromMethod") ~= nil)
ok("пробует getCapacity", m:find('"getCapacity"') ~= nil)
ok("пробует getFluidCapacity", m:find('"getFluidCapacity"') ~= nil)
ok("fuelNow использует fallback", m:find("if not c or c == 0 then c = tankCapacityFromMethod") ~= nil)
ok("capKnown флаг", m:find("local capKnown = false") ~= nil)
ok("nil если ёмкость неизвестна", m:find("if not capKnown then cap = nil end") ~= nil)

print("")
print("=== НАЗЕМНАЯ ДИАГНОСТИКА УДАЛЕНА ===")
ok("axesReport удалён", m:find("local function axesReport") == nil)
ok("spinNow удалён", m:find("local function spinNow") == nil)
ok("pulse удалён", m:find("local function pulse") == nil)
ok("dyaw не печатается", m:find("dyaw=%%%+.4f") == nil)
ok("пункт меню [8] удалён", m:find("%[8%] Steering axes check") == nil)
ok("tankDump удалён", m:find("local function tankDump") == nil)
ok("пункт меню [0] удалён", m:find("%[0%] Tank internals") == nil)

print("")
print("=== ЧТЕНИЕ ФИЗИКИ ОСТАЛОСЬ ===")
ok("getAngularVelocity читается", m:find('mcall%(SUB, "getAngularVelocity"%)') ~= nil)
ok("subAngVel есть", m:find("local function subAngVel") ~= nil)
ok("subSpin есть", m:find("local function subSpin") ~= nil)
ok("mcall защищает вызовы", m:find("local function mcall") ~= nil)

print("")
if FAIL == 0 then
    print(string.format("ALL %d v1.7.1 TESTS PASSED", PASS))
else
    print(string.format("%d passed, %d FAILED", PASS, FAIL))
    error("v1.7.1 tests failed", 0)
end
