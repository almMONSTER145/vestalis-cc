-- v1.5.2: топливо читается из бака, а не из буфера двигателя.
--
-- v2.3: benchTest удалён вместе с админкой. Наземный прожиг ничего не даёт
-- полёту: расход в полёте виден в telem.csv (колонка fuel), а тяга на
-- двигатель уже измерена и лежит в missile_config.dat. Проверки экрана прожига
-- поэтому сняты; осталось то, что определяет поведение ракеты.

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

local missile = readAll("ready/missile/startup.lua")
local sat = readAll("ready/satellite/startup.lua")

print("=== БАК: поиск по типу блока ===")
ok("findMainTank удалён (заменён на allTanks)",
    missile:find("local function findMainTank") == nil)
ok("allTanks ищет по типу", missile:find("local function allTanks") ~= nil)
ok("проверяет наличие tanks()", missile:find('type%(p%.tanks%) == "function"') ~= nil)
ok("tankAmount суммирует amount",
    missile:find("local v = tankNum%(tank, AMOUNT_KEYS%)") ~= nil)

print("")
print("=== fuelNow: бак в приоритете ===")
ok("fuelNow существует", missile:find("function fuelNow%(%)") ~= nil)
ok("fuelNow возвращает источник",
    missile:find('return amount, "tanks", #list, cap') ~= nil)
ok("fuelNow перебирает баки", missile:find("local list = allTanks%(%)") ~= nil)

print("")
print("=== ПРОЖИГ НА ЗЕМЛЕ УДАЛЁН ===")
ok("benchTest удалён", missile:find("local function benchTest") == nil)
ok("bench prefill удалён", missile:find("bench prefill moved=") == nil)
ok("меню прожига удалено", missile:find("Bench test 100%% %(8s%)") == nil)
ok("меню [1] удалено", missile:find("%[1%] Bench test") == nil)
ok("меню [2] удалено", missile:find("%[2%] Bench test") == nil)
ok("refuelEngines остался для полёта",
    missile:find("local function refuelEngines") ~= nil)

print("")
print("=== ABORT: без спама ===")
ok("дебаунс на ракете", missile:find("lastAbortHandled > 5") ~= nil)
ok("переменная объявлена", missile:find("local lastAbortHandled = 0") ~= nil)
ok("лог не чаще раза в 5 с",
    missile:find("engines idle, ignored") ~= nil)

print("")
print("=== РЕТРАНСЛЯЦИЯ: без бесконечного цикла ===")
ok("флаг relayed проверяется", sat:find("if not msg%.relayed then") ~= nil)
ok("флаг ставится", sat:find("msg%.relayed = true") ~= nil)
ok("лог говорит once", sat:find("retransmit once") ~= nil)

print("")
if FAIL == 0 then
    print(string.format("ALL %d v1.5.2 TESTS PASSED", PASS))
else
    print(string.format("%d passed, %d FAILED", PASS, FAIL))
    error("benchfix tests failed", 0)
end
