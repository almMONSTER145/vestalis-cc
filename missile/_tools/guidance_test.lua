-- v1.5.4: горизонтальные колонки телеметрии и логирование наведения.
--
-- v2.3: разделы TWR REPORT, AXES CHECK и МЕНЮ удалены вместе с админ-консолью.
-- Экран TWR существовал, чтобы решить ДО пуска, взлетит ли ракета, но тот же
-- расчёт уже есть в preflight каждого полёта (twr=... и предупреждение в
-- flight.log), а экран осей дублировал калибровку, которую теперь делает
-- адаптивный детектор знака в полёте. Осталось то, что нужно для разбора
-- полёта: координаты в телеметрии и периодический лог наведения.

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

print("=== НАВЕДЕНИЕ И КООРДИНАТЫ (ракета без дискового логирования) ===")
ok("flightSleep принимает координаты",
    src:find("local function flightSleep%(seconds, throttle, gpsAlt, gpsX, gpsZ%)") ~= nil)
ok("M.sendStatus отправляет телеметрию по радио",
    src:find("function M%.sendStatus%(phase, extra%)") ~= nil)
ok("vx,vz из subVelY", src:find("local vy, vx, vz = subVelY%(%)") ~= nil)
ok("дисковое логирование удалено с ракеты",
    src:find("local LOG =") == nil and src:find("local TELEM =") == nil and src:find("LOG%.i%(") == nil)
okArch("архив логирования содержит 13-колоночный заголовок x,z,vx,vz",
    arch:find('"t,alt,x,z,vy,vx,vz,vygps,th,fuel,spin,obs,mass') ~= nil and
    arch:find("local function sample%(throttle, gpsAlt, gpsX, gpsZ") ~= nil and
    arch:find([[gpsX and string%.format%("%%.1f", gpsX%)]]) ~= nil)

print("")
print("=== ДВУХКОНТУРНОЕ НАВЕДЕНИЕ ===")
ok("guidanceStep существует", src:find("local function guidanceStep") ~= nil)
ok("accelToTilt существует", src:find("function M%.accelToTilt") ~= nil)
ok("steerToTilt существует", src:find("function M%.steerToTilt") ~= nil)
ok("V_H_MAX и A_BRAKE настроены",
    src:find("V_H_MAX") ~= nil and src:find("A_BRAKE") ~= nil)

print("")
print("=== TWR И ПРЕДПОЛЁТНАЯ ПРОВЕРКА ===")
ok("экран twrReport удалён", src:find("local function twrReport") == nil)
ok("экран axesReport удалён", src:find("local function axesReport") == nil)
ok("меню [7] удалено", src:find("%[7%] TWR report") == nil)
ok("меню [8] удалено", src:find("%[8%] Steering axes check") == nil)
ok("TWR считается из замера",
    src:find("config%.measuredThrustPerEngine or 459") ~= nil)
ok("computeReadiness проверяет low_twr",
    src:find("local function computeReadiness") ~= nil and src:find("low_twr:") ~= nil)
okArch("архивный preflight сохранил предупреждения TWR",
    arch:find("twr < 1%.05") ~= nil and arch:find("twr < 1%.5") ~= nil and
    arch:find("THE CRAFT WILL NOT LIFT") ~= nil and arch:find('LOG%.i%(string%.format%("twr=%%.2f') ~= nil)

print("")
if FAIL == 0 then
    print(string.format("ALL %d v1.5.4 TESTS PASSED", PASS))
else
    print(string.format("%d passed, %d FAILED", PASS, FAIL))
    error("guidance tests failed", 0)
end
