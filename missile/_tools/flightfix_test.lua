-- Регрессии по итогам реального полёта.
--
-- v2.3: раздел калибровки по скорости удалён вместе с пульсной калибровкой -
-- знак осей теперь измеряется адаптивно, а не пульсами (см. runaway_test).
-- GPS-окна тоже больше нет, поэтому abort внутри него проверять нечего.
-- Осталось то, что действительно летит ракету: физика из глобальных API,
-- отказ при отсутствии высоты и возврат в дежурство после полёта.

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

local src = readAll("ready/missile/startup.lua")

print("=== ФИЗИКА: глобальные API, а не периферия ===")
ok("SUB из глобальной sublevel", src:find('type%(sublevel%) == "table"') ~= nil)
ok("AERO из глобальной aero", src:find('type%(aero%) == "table"') ~= nil)
ok("нет вызова peripheral.find для sublevel", src:find('= peripheral%.find%("sublevel"%)') == nil)
ok("нет вызова peripheral.find для aero", src:find('= peripheral%.find%("aero"%)') == nil)

print("")
print("=== ГРАВИТАЦИЯ: getGravity возвращает вектор ===")
ok("gravity читает .x/.y/.z", src:find("local x = num%(g%.x%)") ~= nil)
ok("gravity считает модуль", src:find("math%.sqrt%(x %* x %+ y %* y %+ z %* z%)") ~= nil)
ok("gravity отбрасывает нулевой вектор", src:find("if mag > 0 then return mag end") ~= nil)

print("")
print("=== ЗНАК ОСЕЙ: измеряется адаптивно ===")
-- v2.3: пульсный зонд оставлял вращение и уводил ось, а гейт `tilt < 0.35`
-- отключал его ровно на наклонах 0.397/0.445 из логов. Знак теперь читается
-- из корреляции команды контура с приращением оси.
ok("axisSignFeed существует", src:find("local function axisSignFeed") ~= nil)
ok("старый measureAxis удалён", src:find("local function measureAxis") == nil)
ok("старого velXZ-зонда нет", src:find("local v0x, v0z = velXZ%(%)") == nil)
ok("старого порога dot 0.35 нет", src:find("math%.abs%(dot%) > 0%.35") == nil)
ok("старого отказа по dot нет", src:find("NOT orthogonal") == nil)
ok("старого GPS-дрейфа нет", src:find("calib FB len=") == nil)
ok("старого гейта наклона нет", src:find("craft not upright") == nil)

print("")
print("=== ABORT: все живые пути ===")
ok("abort в flightSleep", src:find('M%.sendStatus%("ABORT", "radio"%)') ~= nil)
ok("abort в главном цикле", src:find("MISSILE_ABORT on ground") ~= nil)
ok("главный цикл НЕ выходит после полёта",
    src:find("do NOT break out of the main loop") ~= nil)
ok("возврат в standby", src:find("standby, modem listening") ~= nil)
ok("сброс флага после полёта",
    src:find("isFlightAborted = false%s*\n%s*drawStealth") ~= nil)

print("")
print("=== ОТКАЗ БЕЗ ВЫСОТЫ ===")
-- v1.7.3: без высоты нельзя знать, когда закончить подъём, и старый код молча
-- летел на дефолте 70, пока оператор не нажмёт аборт.
ok("отказ при отсутствии высоты", src:find("NO ALTITUDE SOURCE") ~= nil)
ok("двигатели глушатся перед отказом",
    src:find("phase1 abort: neither mesh nor sublevel pose") ~= nil)

print("")
print("=== ОРИЕНТАЦИЯ ДЛЯ БУДУЩЕГО ===")
ok("subOrientation читает кватернион", src:find("local function subOrientation") ~= nil)
ok("обе формы кватерниона поддержаны", src:find("type%(q%.v%) == \"table\"") ~= nil)

print("")
if FAIL == 0 then
    print(string.format("ALL %d v1.5.x FLIGHT TESTS PASSED", PASS))
else
    print(string.format("%d passed, %d FAILED", PASS, FAIL))
    error("flight tests failed", 0)
end
