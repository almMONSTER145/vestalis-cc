-- Сверка констант наведения между проектом и проверенной моделью.
-- Модель (_tools/simtest2.lua) — источник истины: 24/24 попаданий в 60 м.
-- Если проект разойдётся с ней по числу, полёт перестанет соответствовать
-- тому, что проверено, поэтому расхождение должно валить этот тест.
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
    if not f then return nil end
    local s = f:read("a")
    f:close()
    return s
end

local proj = assert(readAll("ready/missile/startup.lua"), "project not found")
local sim = assert(readAll("_tools/simtest2.lua"), "sim not found")

local function const(src, name)
    local v = src:match("local " .. name .. "%s*=%s*([%d%.%-]+)")
    return v and tonumber(v)
end

-- Имена, которые обязаны совпадать: это коэффициенты законов управления.
local shared = {
    "TILT_KP", "TILT_KD", "TILT_MAX", "TILT_SCALE", "TILT_AUTHORITY",
    "A_BRAKE", "V_H_MAX", "V_H_DIVE", "K_VH", "A_H_MAX",
    "VY_TARGET", "VY_MIN", "ALT_GAIN", "GLIDE_SLOPE", "H_MIN", "H_MAX",
    "COMMIT_DIST", "COMMIT_VH", "COMMIT_H", "DIVE_THROTTLE", "DIVE_VY",
    "FLIP_RATE_MAX", "FLIP_ALPHA", "FLIP_BASE_POWER", "FLIP_TIMEOUT",
    "FLIP_KP_RATE", "FLIP_DECEL_MARGIN", "NOSE_DOWN_OK", "NOSE_DOWN_MIN",
    "SPIN_DAMP_K", "SPIN_ACCEPT", "SPIN_LIMIT",
}

-- Пары с разными именами: {в проекте, в модели}. Одно и то же число, разные
-- обозначения - в модели вертикальный коэффициент называется K_VY.
local aliases = { { "VY_GAIN", "K_VY" } }

local function modConst(src, name)
    local v = src:match("M%." .. name .. "%s*=%s*([%d%.%-]+)")
    return v and tonumber(v)
end

local modShared = { "DAMP_THROTTLE", "DIVE_ZEM_N", "DIVE_TEFF_SCALE", "COAST_MAX" }

print("=== КОНСТАНТЫ: проект против проверенной модели ===")
for _, name in ipairs(shared) do
    local p, s = const(proj, name), const(sim, name)
    ok(string.format("%s совпадает", name), p ~= nil and s ~= nil and p == s,
        string.format("project=%s sim=%s", tostring(p), tostring(s)))
end
for _, name in ipairs(modShared) do
    local p, s = modConst(proj, name), const(sim, name)
    ok(string.format("%s совпадает", name), p ~= nil and s ~= nil and p == s,
        string.format("project=%s sim=%s", tostring(p), tostring(s)))
end
for _, pair in ipairs(aliases) do
    local p, s = const(proj, pair[1]), const(sim, pair[2])
    ok(string.format("%s совпадает", pair[1]), p ~= nil and s ~= nil and p == s,
        string.format("project=%s sim=%s", tostring(p), tostring(s)))
end
-- Потолок проверяется только в проекте: модель вместо него требует, чтобы
-- пик траектории оставался ниже 8000, и это проверяется в simtest2 отдельно.
local cap = const(proj, "CLIMB_CAP")
ok("CLIMB_CAP не выше 8000", cap ~= nil and cap <= 8000, tostring(cap))
ok("глиссада не подходит к потолку вплотную",
    const(proj, "H_MAX") ~= nil and cap ~= nil and const(proj, "H_MAX") < cap,
    string.format("H_MAX=%s cap=%s", tostring(const(proj, "H_MAX")), tostring(cap)))

print("")
print("=== ЗАКОНЫ: одинаковые формулы ===")
ok("тормозная кривая от цели",
    proj:find("math%.sqrt%(2 %* A_BRAKE %* math%.max%(0, dist%)%)") ~= nil and
    sim:find("math%.sqrt%(2 %* A_BRAKE %* math%.max%(0, dist%)%)") ~= nil)
ok("наклон из ускорения: a / sqrt(a^2 + g^2)",
    proj:find("aH / math%.sqrt%(aH %* aH %+") ~= nil and
    sim:find("aH / math%.sqrt%(aH %* aH %+") ~= nil)
ok("глиссада: H_MIN + GLIDE_SLOPE * dist",
    proj:find("H_MIN %+ GLIDE_SLOPE %* dist") ~= nil and
    sim:find("H_MIN %+ GLIDE_SLOPE %* dist") ~= nil)
ok("ZEM-пикирование с обнулением промаха",
    proj:find("DIVE_ZEM_N %* zemX / %(tRem %* tRem%)") ~= nil and
    sim:find("DIVE_ZEM_N %* zemX / %(tRem %* tRem%)") ~= nil)
ok("ретро-переворот против горизонтальной скорости",
    proj:find("uy %* dirZ, uz %* dirX %- ux %* dirZ, %-uy %* dirX") ~= nil and
    sim:find("uy %* dirZ, uz %* dirX %- ux %* dirZ, %-uy %* dirX") ~= nil)
ok("знак diveThrottle исправлен (vy < DIVE_VY)",
    proj:find("if vy and vy < DIVE_VY then return 1%.0 end") ~= nil and
    sim:find("if vy and vy < DIVE_VY then return 1%.0 end") ~= nil)
ok("резервная ось переворота u x (-Y)",
    proj:find("uz, 0, %-ux") ~= nil and
    sim:find("uz, 0, %-ux") ~= nil)
ok("угол до цели acos(-u.y)",
    proj:find("%-%(uyNow or 1%)") ~= nil and sim:find("%-%(uyNow or 1%)") ~= nil)
ok("темп переворота sqrt(margin * alpha * remaining)",
    proj:find("FLIP_DECEL_MARGIN %* FLIP_ALPHA %* remaining") ~= nil and
    sim:find("FLIP_DECEL_MARGIN %* FLIP_ALPHA %* remaining") ~= nil)
ok("насыщение момента вектором",
    proj:find("math%.min%(1%.0, amag / FLIP_ALPHA%) / amag") ~= nil and
    sim:find("math%.min%(1%.0, amag / FLIP_ALPHA%) / amag") ~= nil)

print("")
print("=== УСЛОВИЕ СБРОСА: все три критерия ===")
ok("проект требует дистанцию, скорость и высоту",
    proj:find("distXZ <= COMMIT_DIST and vhNow <= COMMIT_VH and hAbove >= COMMIT_H") ~= nil)
ok("модель требует те же три",
    sim:find("dist <= COMMIT_DIST and vh <= COMMIT_VH and h > COMMIT_H") ~= nil)

print("")
print("=== ОТСУТСТВИЕ СТАРЫХ ЗАКОНОВ ===")
ok("нет lead-прицела", proj:find("vx %* LEAD") == nil)
ok("нет деления на accelRef в наведении",
    proj:find("dlen / accelRef") == nil)
ok("accelRef удалён", proj:find("local function accelRef") == nil)
ok("нет умножения дифференциала на тягу",
    proj:find("p %* base") == nil)
ok("нет старого flipAxis", proj:find("local function flipAxis") == nil)

print("")
print("=== ПОЛ ТЯГИ: контур должен иметь авторитет ===")
-- 07.11: на 5% тяги разность мощностей ограничена базой, то есть 0.05
-- авторитета и 0.02 рад/с^2 момента. Оба полёта летели на этом полу при
-- vy=58 против цели 30 - именно тогда руль был нужен.
local minTh = const(proj, "MIN_THROTTLE")
ok("MIN_THROTTLE определён", minTh ~= nil, tostring(minTh))
ok("MIN_THROTTLE не ниже 0.25", minTh ~= nil and minTh >= 0.25, tostring(minTh))
ok("MIN_THROTTLE не выше 0.5", minTh ~= nil and minTh <= 0.5, tostring(minTh))
ok("boostVertical использует MIN_THROTTLE",
    proj:find("math%.max%(MIN_THROTTLE, math%.min%(1%.0, th%)%)") ~= nil)
ok("старого пола 0.05 нет",
    proj:find("math%.max%(0%.05, math%.min%(1%.0, th%)%)") == nil)
local minThSim = const(sim, "MIN_THROTTLE")
ok("модель использует тот же пол", minThSim ~= nil and minThSim == minTh,
    string.format("project=%s sim=%s", tostring(minTh), tostring(minThSim)))

print("")
print("=== ЗНАК ОСЕЙ: измеряется, а не угадывается ===")
-- v2.3: пульсная калибровка удалена (пульс оставляет вращение и уводит ось),
-- гейт `tilt < 0.35` отключал её на наклонах 0.397 и 0.445. Знак теперь
-- определяется корреляцией команды контура с приращением оси.
ok("axisSignFeed есть", proj:find("local function axisSignFeed") ~= nil)
ok("resetAxisSignSearch есть", proj:find("local function resetAxisSignSearch") ~= nil)
ok("знак сбрасывается на старте полёта",
    proj:find("resetAxisSignSearch%(%)") ~= nil)
ok("порог доказательства определён", const(proj, "SIGN_EVIDENCE") ~= nil)
ok("команда без знака сохраняется",
    proj:find("local cmdFB = %(ux %* fx %+ uz %* fz%)") ~= nil)
ok("знак применяется только к мощности",
    proj:find("local wantFB = cmdFB %* axisSignFB") ~= nil)
ok("пульсов больше нет", proj:find("CALIB_PULSES") == nil)
ok("гейта наклона больше нет", proj:find("craft not upright") == nil)
ok("measureTiltAxis удалён", proj:find("measureTiltAxis") == nil)
ok("calibrateAxesFromOrientation удалён",
    proj:find("calibrateAxesFromOrientation") == nil)

print("")
print("=== ПОЗИЦИЯ: только поза ===")
ok("GPS-трилатерация удалена", proj:find("trilaterateNodes") == nil)
ok("getMeshGPS удалён", proj:find("getMeshGPS") == nil)
ok("currentPos берёт позу", proj:find('return px, py, pz, "pose"') ~= nil)
ok("currentPos без GPS-ветки", proj:find('return gx, gy, gz, "gps"') == nil)

print("")
if FAIL == 0 then
    print(string.format("ALL %d PARITY TESTS PASSED", PASS))
else
    print(string.format("%d passed, %d FAILED", PASS, FAIL))
    error("guidance parity failed", 0)
end
