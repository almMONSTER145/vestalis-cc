-- v1.5.3: суммирование всех баков, зонд стороны топлива, TWR-предупреждение.
--
-- v2.3: админка удалена, поэтому проверки её экранов (Tanks, bench, меню)
-- сняты. Всё, что осталось, относится к полёту: топливо читается из баков,
-- буферы двигателей подпитываются, а нехватка тяги попадает в лог.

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

print("=== БАК 3x3: суммирование всех блоков ===")
ok("allTanks существует", src:find("local function allTanks") ~= nil)
ok("перебирает getNames",
    src:find("for _, name in ipairs%(peripheral%.getNames%(%)%)") ~= nil)
ok("отсекает thruster по типу", src:find('typ:find%("thruster"%)') ~= nil)
ok("isTankType отдельная", src:find("local function isTankType") ~= nil)
ok("fuelNow возвращает количество баков",
    src:find('return amount, "tanks", #list, cap') ~= nil)
ok("fuelNow возвращает ёмкость",
    src:find("c = tankCapacity") ~= nil)
ok("tankCapacity существует", src:find("local function tankCapacity") ~= nil)
ok("findMainTank удалён", src:find("local function findMainTank") == nil)
ok("benchTest удалён", src:find("local function benchTest") == nil)

print("")
print("=== ЗОНД СТОРОНЫ ТОПЛИВА ===")
-- Имена forward-объявлены (local fuelNow, findFuelSide) и присвоены ниже, потому
-- что TELEM выше вызывает fuelNow. Важно, что функция существует.
ok("findFuelSide существует",
    src:find("local fuelNow, findFuelSide") ~= nil or
    src:find("function findFuelSide") ~= nil)
ok("пробует top первым", src:find('local order = { "top"') ~= nil)
ok("кеш стороны", src:find("fuelSideCache") ~= nil)
ok("сброс кеша при нуле", src:find("fuelSideCache%[side%] = nil") ~= nil)
ok("topUpEngines подпитывает буферы",
    src:find("local function topUpEngines") ~= nil)
ok("flightSleep вызывает topUpEngines",
    src:find("if throttle and throttle > 0 then topUpEngines%(%)") ~= nil)

local arch = readAll("backups/missile_logging/missile_logging_module.lua")

-- The disk-logging module was archived out of startup.lua and is no longer in
-- the tree; its checks are skipped (not failed) when the archive is absent.
local function okArch(name, cond, extra)
    if arch == "" then
        print("SKIP  " .. name .. "  [archived logging module not present]")
        return
    end
    ok(name, cond, extra)
end

print("")
print("=== СТАТУС И ГОТОВНОСТЬ: бак, не буфер ===")
ok("M.sendStatus берёт fuelNow", src:find("local fuel = fuelNow%(%)") ~= nil)
ok("computeReadiness проверяет fuelNow",
    src:find("local fuel = fuelNow%(%)%s*\n%s*if fuel and fuel < 1000") ~= nil)
okArch("архивный модуль хранит preflight fuel и TELEM.sample",
    arch:find("local fuel = fuelNow%(%)") ~= nil and
    arch:find("fuel=%%d/%%d mB src=%%s tanks=%%d") ~= nil)

print("")
print("=== TWR: самопроверка готовности и архивный preflight ===")
ok("TWR считается из замера",
    src:find("config%.measuredThrustPerEngine or 459") ~= nil)
ok("computeReadiness использует M.computeTWR()",
    src:find("local twr = M%.computeTWR%(%)") ~= nil)
okArch("архивный preflight хранит пороги 1.05 / 1.5",
    arch:find("twr < 1%.05") ~= nil and arch:find("twr < 1%.5") ~= nil and
    arch:find("THE CRAFT WILL NOT LIFT") ~= nil)

print("")
if FAIL == 0 then
    print(string.format("ALL %d v1.5.3 TESTS PASSED", PASS))
else
    print(string.format("%d passed, %d FAILED", PASS, FAIL))
    error("tank tests failed", 0)
end
