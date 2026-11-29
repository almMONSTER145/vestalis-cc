-- Стелс-режим ракеты: экран ож ИДАНИЯ не должен выдавать ничего.
--
-- v2.3: админ-консоль удалена. Ракета запускается только по радио, поэтому
-- пароли, root-shell, панель диагностики и дамп баков больше не нужны - они
-- ели место и токены, но ничего не делали для полёта. Тест проверяет, что
-- экран ожидания остался пустым, а всё удалённое действительно удалено.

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

print("=== СТЕЛС: экран ожидания пустой ===")
ok("drawStealth существует", m:find("local function drawStealth") ~= nil)
ok("чистит экран", m:find("local function drawStealth%(%)%s*\n%s*term%.clear%(%)") ~= nil)
ok("не печатает данные",
    m:find("drawStealth%(%)%s*\n%s*term%.clear%(%)%s*\n%s*term%.setTextColor%(colors%.black%)") ~= nil)
ok("старый drawIdleScreen удалён", m:find("local function drawIdleScreen") == nil)
ok("нет статуса на стелс-экране", m:find("=== MISSILE STANDBY ===") == nil)
ok("вызывается при старте", m:find("\ndrawStealth%(%)") ~= nil)
ok("вызывается после полёта", m:find("flight program finished") ~= nil and m:find("isFlightAborted = false%s*\n%s*drawStealth%(%)") ~= nil)

print("")
print("=== ЧИСТКА: интерфейса оператора больше нет ===")
ok("openAdmin удалена", m:find("local function openAdmin") == nil)
ok("readMasked удалена", m:find("local function readMasked") == nil)
ok("drawStatusPanel удалена", m:find("local function drawStatusPanel") == nil)
ok("tankDump удалена", m:find("local function tankDump") == nil)
ok("benchTest удалена", m:find("local function benchTest") == nil)
ok("twrReport удалена", m:find("local function twrReport") == nil)
ok("axesReport удалена", m:find("local function axesReport") == nil)
ok("showLog удалена", m:find("local function showLog") == nil)
ok("showTelem удалена", m:find("local function showTelem") == nil)
ok("root-пароль удалён", m:find("ROOT_PASSWORD") == nil)
ok("root-shell удалён", m:find("CraftOS shell unlocked") == nil)
ok("пункт меню [9] удалён", m:find("%[9%] CraftOS shell") == nil)
ok("пункт меню [0] удалён", m:find("%[0%] Tank internals") == nil)
ok("нет обработчика Enter в главном цикле",
    m:find('event == "key" and p1 == keys%.enter') == nil)

print("")
print("=== ПАРОЛЬ ОСТАЛСЯ ТОЛЬКО ДЛЯ РАДИО ===")
ok("пароль по умолчанию есть", m:find('DEFAULT_PASSWORD = "STRIKE"') ~= nil)
ok("хеш проверяется", m:find("hashString%(DEFAULT_PASSWORD%)") ~= nil)
ok("радио сверяет auth", m:find("msg%.auth == config%.passwordHash") ~= nil)
ok("смоук: pullEvent не подменяется навсегда",
    m:find("os%.pullEvent = rawPull") ~= nil)

print("")
print("=== ТОПЛИВО: только чтение ===")
ok("tankNum существует", m:find("local function tankNum") ~= nil)
ok("AMOUNT_KEYS", m:find("local AMOUNT_KEYS") ~= nil)
ok("CAPACITY_KEYS", m:find("local CAPACITY_KEYS") ~= nil)
ok("amount ищется по алиасам", m:find('"amount", "Amount", "quantity", "stored"') ~= nil)
ok("capacity по алиасам", m:find('"capacity", "Capacity", "max", "limit", "total"') ~= nil)
ok("fuelNow читает баки", m:find("function fuelNow%(%)") ~= nil)

print("")
if FAIL == 0 then
    print(string.format("ALL %d STEALTH TESTS PASSED", PASS))
else
    print(string.format("%d passed, %d FAILED", PASS, FAIL))
    error("stealth tests failed", 0)
end
