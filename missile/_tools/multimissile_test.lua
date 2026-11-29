-- Тест v1.3 ПДА / v1.6 ракеты: адресация по ID, реестр ракет, пагинация.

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

local pda = readAll("ready/pda/startup.lua")
local msl = readAll("ready/missile/startup.lua")

print("=== РАКЕТА: адресация по ID ===")
ok("читает свой ID", msl:find("local MY_ID = os%.getComputerID") ~= nil)
ok("проверяет targetId", msl:find("local addressedToMe") ~= nil)
ok("broadcast при targetId 0", msl:find("msg%.targetId == 0") ~= nil)
ok("PONG отдаёт id", msl:find("id = MY_ID") ~= nil)
ok("PONG отдаёт name", msl:find("name = config%.callsign") ~= nil)
ok("PONG отдаёт mass", msl:find("mass = subMass%(%)") ~= nil)
ok("PONG отдаёт fuel", msl:find("fuel = fuelNow%(%)") ~= nil)
ok("PONG отдаёт armed", msl:find("armed = config%.target") ~= nil)
ok("abort проверяет адресата", msl:find("if not addressedToMe then") ~= nil)
ok("launch проверяет адресата", msl:find("LAUNCH for id=%%s ignored") ~= nil)
ok("ACK содержит id", msl:find("id = MY_ID,%s*\n%s*status = \"AIRBORNE\"") ~= nil)

print("")
print("=== ПДА: сканер ракет ===")
ok("scanMissiles существует", pda:find("local function scanMissiles") ~= nil)
ok("шлёт MISSILE_PING", pda:find('cmd = "MISSILE_PING"') ~= nil)
ok("ждёт MISSILE_PONG", pda:find('msg%.cmd == "MISSILE_PONG"') ~= nil)
ok("дедуп по id", pda:find("if id and not seen%[id%] then") ~= nil)
ok("берёт distance", pda:find("dist = distance and math%.floor") ~= nil)
ok("сортирует по дистанции", pda:find("if a%.dist ~= b%.dist then return a%.dist < b%.dist end") ~= nil)

print("")
print("=== ПДА: цели по ID ===")
ok("missileTargets в state", pda:find("missileTargets = {}") ~= nil)
ok("missileNames в state", pda:find("missileNames = {}") ~= nil)
ok("сохраняет цель по id", pda:find("state%.missileTargets%[m%.id%] = ") ~= nil)
ok("читает цель по id", pda:find("state%.missileTargets%[m%.id%]") ~= nil)

print("")
print("=== ПДА: реестр вместо одиночной ракеты ===")
ok("viewMissileRoster есть", pda:find("local function viewMissileRoster") ~= nil)
ok("старая функция удалена", pda:find("local function viewBallisticMissile") == nil)
ok("меню вызывает реестр", pda:find("viewMissileRoster%(%)") ~= nil)
ok("показывает Found", pda:find('cPrint%("MISSILE ROSTER"') ~= nil)
ok("показывает ID", pda:find('"  #%%d %%s%%s"') ~= nil)
ok("листает U/D", pda:find("k == keys%.up") ~= nil)
ok("Aim [1]", pda:find("%[1%] Aim") ~= nil)
ok("Fire [2]", pda:find("%[2%] Fire") ~= nil)
ok("Abort [3]", pda:find("%[3%] Abort") ~= nil)

print("")
print("=== ПДА: запуск по ID ===")
ok("launchMissileById есть", pda:find("local function launchMissileById") ~= nil)
ok("старая launch удалена", pda:find("local function launchMissileFromPDA") == nil)
ok("шлёт targetId", pda:find("targetId = missileId") ~= nil)
ok("показывает номер", pda:find('"MISSILE #%%d"') ~= nil)
ok("ACK фильтрует по id", pda:find("msg%.id == missileId") ~= nil)

print("")
print("=== ПДА: спутники с пагинацией ===")
ok("PER_PAGE определён", pda:find("local PER_PAGE = 4") ~= nil)
ok("сортировка по d", pda:find("local function sortByDistance") ~= nil)
ok("переключение страниц", pda:find("page = math%.max%(1, page %- 1%)") ~= nil)
ok("показывает pX/Y", pda:find('"CH %%d %(%%ds%)  p%%d/%%d"') ~= nil)
ok("ранг глобальный", pda:find('"%%d%. X:%%d Z:%%d"') ~= nil)

print("")
if FAIL == 0 then
    print(string.format("ALL %d MULTI-MISSILE TESTS PASSED", PASS))
else
    print(string.format("%d passed, %d FAILED", PASS, FAIL))
    error("multi-missile tests failed", 0)
end
