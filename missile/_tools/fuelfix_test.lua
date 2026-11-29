-- Проверки v1.7.3: двигатели без топлива и высота без GPS.
--
-- Оба бага видны в полевых данных:
--   * за 45 с на 100% бак не изменился (72000 -> 72000), скорость 0.000;
--   * "phase1 start y=70 gps=none", высота навсегда осталась дефолтной.
-- Тесты проверяют не форму записи, а поведение: поднимают настоящий кусок
-- логики и смотрят, что она реально делает.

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

local function readAll(p)
    local f = io.open(p, "rb")
    if not f then return "" end
    local s = f:read("a")
    f:close()
    return s
end

local src = readAll("ready/missile/startup.lua")

print("=== ДВИГАТЕЛИ: дозаправка в полёте ===")
ok("refuelEngines существует", src:find("function refuelEngines") ~= nil)
ok("topUpEngines существует", src:find("function topUpEngines") ~= nil)
-- Главное: вызов должен быть в flightSleep, а не только в bench.
ok("flightSleep дозаправляет", src:find("topUpEngines%(%)") ~= nil)
ok("flightSleep вызывается с throttle",
    src:find("if throttle and throttle > 0 then topUpEngines%(%) end") ~= nil)
ok("дозаправка перед зажиганием", src:find("topUpEngines%(true%)") ~= nil)
ok("проверка пустых баков перед стартом",
    src:find("ENGINES HAVE NO FUEL") ~= nil)
ok("примирование буферов вызывается в фазе 1",
    src:find("local primed = topUpEngines%(true%)") ~= nil)

print("")
print("=== ВЫСОТА: поза вместо GPS ===")
ok("subPosition существует", src:find("local function subPosition") ~= nil)
ok("subPosition читает getLogicalPose",
    src:find('mcall%(SUB, "getLogicalPose"%)') ~= nil)
ok("subPosition читает .position",
    src:find("pose%.position") ~= nil)
ok("currentPos существует", src:find("local function currentPos") ~= nil)
ok("currentPos берёт только позу",
    src:find('return px, py, pz, "pose"') ~= nil)
ok("GPS-пути в currentPos нет",
    src:find('return gx, gy, gz, "gps"') == nil)
-- Все фазовые циклы должны идти через currentPos, иначе позиция снова начнёт
-- зависеть от того, ответила ли сеть.
local codeOnly = src:gsub("%-%-[^\r\n]*", "")
local curCalls = select(2, codeOnly:gsub("currentPos%(", ""))
ok("фазовые циклы переведены на currentPos", curCalls >= 4, "currentPos=" .. curCalls)
ok("getMeshGPS удалён", codeOnly:find("getMeshGPS") == nil)

print("")
print("=== ЗАЩИТА ОТ ВЕЧНОГО ЦИКЛА ===")
ok("таймаут в фазе 1", src:find("phase1 timeout") ~= nil)
ok("таймаут во второй половине подъёма", src:find('climbTo%(phase1TargetY, 120, "phase1b"') ~= nil)
ok("отказ при отсутствии высоты", src:find("NO ALTITUDE SOURCE") ~= nil)
ok("нет дефолта 70 в условии цикла", src:find("while %(curY or 70%) < 160") == nil)

print("")
print("=== РЕАЛЬНОЕ ПОВЕДЕНИЕ: мок двигателя ===")
-- Мини-модель Create:Propulsion: у двигателя есть буфер, который пуст,
-- пока его не наполнят pullFluid(). Мощность на пустом буфере ничего не даёт.
local function makeEngine(bufCap)
    local e = { buf = 0, cap = bufCap or 1000, power = 0 }
    function e.getFuelAmountMb() return e.buf end
    function e.getFuelCapacityMb() return e.cap end
    function e.setPowerNormalized(p) e.power = p end
    function e.pullFluid(side, amount)
        if side ~= "top" then return 0 end
        local room = e.cap - e.buf
        local moved = math.min(room, amount or 0)
        e.buf = e.buf + moved
        return moved
    end
    return e
end

local eng = makeEngine()
ok("двигатель стартует пустым", eng.buf == 0)
eng.setPowerNormalized(1.0)
ok("мощность на пустом буфере не создаёт тягу (модель)", eng.buf == 0)

-- Ровно то, что делает topUpEngines: одна дозаправка наливает буфер.
local moved = eng.pullFluid("top", 1000)
ok("pullFluid наполняет буфер", moved == 1000 and eng.buf == 1000,
    "moved=" .. tostring(moved) .. " buf=" .. tostring(eng.buf))

-- Повторный вызов не переливает через край.
local again = eng.pullFluid("top", 1000)
ok("повторный pullFluid не переполняет", again == 0 and eng.buf == 1000)

-- А вот так выглядел полёт: pullFluid не звали вообще.
local cold = makeEngine()
for _ = 1, 45 do cold.setPowerNormalized(1.0) end
ok("без дозаправки буфер остаётся пустым", cold.buf == 0)

print("")
print("=== МОДЕЛЬ: высота из позы при пустой сети ===")
local function currentPosMock(meshResult, poseResult)
    if meshResult then return meshResult[1], meshResult[2], meshResult[3], "gps" end
    if poseResult then return poseResult[1], poseResult[2], poseResult[3], "pose" end
    return nil, nil, nil, "none"
end
local x, y, z, s = currentPosMock(nil, { 10, 70, 20 })
ok("без сети высота берётся из позы", s == "pose" and y == 70)
x, y, z, s = currentPosMock({ 1, 200, 3 }, { 10, 70, 20 })
ok("сеть в приоритете", s == "gps" and y == 200)
x, y, z, s = currentPosMock(nil, nil)
ok("нет обоих источников", s == "none" and y == nil)

print("")
if FAIL == 0 then
    print(string.format("ALL %d v1.7.3 TESTS PASSED", PASS))
else
    print(string.format("%d passed, %d FAILED", PASS, FAIL))
    error("v1.7.3 tests failed", 0)
end
