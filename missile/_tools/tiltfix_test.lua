-- Проверки v2.0: двухконтурное управление с тормозной кривой.
--
-- Полевые данные 07.11, которые эти тесты должны ловить:
--   * зигзаг из-за отсутствия торможения (внешний контур с braking curve);
--   * оси были стейл-векторами после переворота (engineAxis из кватерниона);
--   * инверсия знака в пике (steerToTilt(-tx, -tz)) — убрана;
--   * кувырок от чередования пар (flipNoseDown: rate-profile вместо impulse);
--   * высота 6146 м без ограничения (vyTarget=30, climbThrottle).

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
local code = src:gsub("%-%-[^\r\n]*", "")

print("=== КВАТЕРНИОН: поворот вектора ===")
ok("rotateByQuat существует", src:find("local function rotateByQuat") ~= nil)
ok("worldUp существует", src:find("local function worldUp") ~= nil)
ok("thrustTilt существует", src:find("local function thrustTilt") ~= nil)
ok("не зависит от глобального quaternion API",
    src:find("quaternion%.fromComponents") == nil or
    src:find("local function rotateByQuat") ~= nil)
ok("atan2 вместо atan (портабельность CraftOS)",
    src:find("math%.atan2%(horiz") ~= nil)

-- v2.0: кватернион всё та же база для engineAxis и bodyAxisWorld.
ok("разбирается форма {v=,a=} от cc_sable",
    src:find("type%(q%.v%) == \"table\"") ~= nil)
ok("разбирается форма {x,y,z,w}",
    src:find("num%(q%.x%) or num%(q%[1%]%)") ~= nil)
ok("w берётся из q.a для формы v/a",
    src:find("w = num%(q%.a%)") ~= nil)
ok("worldUp не падает без ориентации",
    src:find("if not qx then return 0, 1, 0 end") ~= nil)

-- Модель разбора: обе формы должны дать одинаковый результат.
local function num(v) if type(v) == "number" then return v end return nil end
local function parseQuat(q)
    local x, y, z, w
    if type(q.v) == "table" then
        x = num(q.v.x) or num(q.v[1])
        y = num(q.v.y) or num(q.v[2])
        z = num(q.v.z) or num(q.v[3])
        w = num(q.a)
    else
        x = num(q.x) or num(q[1])
        y = num(q.y) or num(q[2])
        z = num(q.z) or num(q[3])
        w = num(q.w) or num(q[4])
    end
    if not (x and y and z and w) then return nil end
    return x, y, z, w
end

local px, py, pz, pw = parseQuat({ v = { x = 0, y = 0, z = 0.7071 }, a = 0.7071 })
ok("форма v/a разбирается", px == 0 and pw == 0.7071,
    tostring(px) .. "," .. tostring(pw))
local fx, fy, fz, fw = parseQuat({ x = 0, y = 0, z = 0.7071, w = 0.7071 })
ok("форма x,y,z,w разбирается", fx == 0 and fw == 0.7071)
ok("обе формы дают одно и то же", px == fx and py == fy and pz == fz and pw == fw)

-- Проверяем саму математику: тождественный кватернион не должен вращать.
local function rotateByQuat(qx, qy, qz, qw, vx, vy, vz)
    local tx = 2 * (qy * vz - qz * vy)
    local ty = 2 * (qz * vx - qx * vz)
    local tz = 2 * (qx * vy - qy * vx)
    return vx + qw * tx + (qy * tz - qz * ty),
           vy + qw * ty + (qz * tx - qx * tz),
           vz + qw * tz + (qx * ty - qy * tx)
end

local x, y, z = rotateByQuat(0, 0, 0, 1, 0, 1, 0)
ok("identity не меняет вектор", math.abs(x) < 1e-9 and math.abs(y - 1) < 1e-9 and math.abs(z) < 1e-9)

-- Поворот на 90 градусов вокруг Z: (0,1,0) -> (-1,0,0).
local s = math.sin(math.pi / 4)
local c = math.cos(math.pi / 4)
x, y, z = rotateByQuat(0, 0, s, c, 0, 1, 0)
ok("поворот 90° вокруг Z", math.abs(x + 1) < 1e-6 and math.abs(y) < 1e-6, string.format("%.4f,%.4f", x, y))

-- Поворот на 90 вокруг X: (0,1,0) -> (0,0,1).
x, y, z = rotateByQuat(s, 0, 0, c, 0, 1, 0)
ok("поворот 90° вокруг X", math.abs(z - 1) < 1e-6 and math.abs(y) < 1e-6, string.format("%.4f,%.4f", y, z))

print("")
print("=== УПРАВЛЕНИЕ: двухконтурное вместо одного ===")
-- v2.1: guidanceStep (позиция+скорость -> тормозная кривая -> наклон),
-- boostVertical (глиссада -> тяга).
ok("guidanceStep существует (внешний контур)", src:find("local function guidanceStep") ~= nil)
ok("boostVertical существует (вертикальный канал)", src:find("local function boostVertical") ~= nil)
ok("workAlt существует (глиссада)", src:find("local function workAlt") ~= nil)
ok("diveThrottle существует (тяга падения)", src:find("local function diveThrottle") ~= nil)
ok("есть демпфирование вращения", src:find("TILT_KD") ~= nil)
ok("читается вектор угловой скорости", src:find("local function subAngVel") ~= nil)
ok("фаза 2 не пульсирует", code:find("steerTowardsTargetImpulse%(toX") == nil)
ok("фаза 2 использует steerToTilt", code:find("steerToTilt%(tx, tz") ~= nil)
-- v2.1: в фазе 2 steerToTilt -> flightSleep (один шаг на тик, throttle передан).
ok("фаза 2 передает throttle в flightSleep",
    code:find("flightSleep%(0%.10, throttle") ~= nil)
-- v2.1: старая связка desiredSpeed/climbThrottle удалена вместе с LEAD.
ok("старый desiredSpeed удален", code:find("local function desiredSpeed") == nil)
ok("старый climbThrottle удален", code:find("local function climbThrottle") == nil)
ok("старый LEAD-прицел удален", code:find("vx %* LEAD") == nil)

-- Модель замкнутого PD-контроллера. Ошибка считается от фактического u_h,
-- а не от demand'а. v2.0 использует горизонтальную часть up-вектора.
local function tiltToPowersMock(cx, cz, rx, rz, tx, tz, fb, lr, kp, kd)
    local ex = (tx - cx) * kp - rx * kd
    local ez = (tz - cz) * kp - rz * kd
    local wantFB = ex * fb.x + ez * fb.z
    local wantLR = ex * lr.x + ez * lr.z
    local pFront = 1.0 - math.max(0, wantFB)
    local pBack  = 1.0 - math.max(0, -wantFB)
    local pLeft  = 1.0 - math.max(0, wantLR)
    local pRight = 1.0 - math.max(0, -wantLR)
    local function cl(v) return math.max(0.0, math.min(1.0, v)) end
    return { front = cl(pFront), back = cl(pBack), left = cl(pLeft), right = cl(pRight) }
end

local fb = { x = 0.0, z = 1.0 }
local lr = { x = -1.0, z = 0.0 }
local KP, KD = 1.8, 2.6

-- Ровно на цели, не вращается: коррекции нет, всё на полной.
local p = tiltToPowersMock(0.3, 0.2, 0, 0, 0.3, 0.2, fb, lr, KP, KD)
ok("на цели без вращения все двигатели на 1.0",
    p.front == 1.0 and p.back == 1.0 and p.left == 1.0 and p.right == 1.0)

-- Вращение должно демпфироваться даже при нулевой ошибке. Ось fb=(0,1), а
-- вращение дано по rx, поэтому коррекция уходит в пару left/right.
local spin = tiltToPowersMock(0, 0, 0.8, 0, 0, 0, fb, lr, KP, KD)
ok("вращение демпфируется при нулевой ошибке",
    spin.left ~= 1.0 or spin.right ~= 1.0,
    string.format("left=%.2f right=%.2f", spin.left, spin.right))

-- Запрос наклона в +z при fb=(0,1) должен тронуть пару front/back.
p = tiltToPowersMock(0, 0, 0, 0, 0, 0.4, fb, lr, KP, KD)
ok("наклон в +z трогает front/back", p.front ~= 1.0 or p.back ~= 1.0,
    string.format("front=%.2f back=%.2f", p.front, p.back))

-- И не должен трогать left/right: оси ортогональны.
ok("наклон в +z не трогает left/right", p.left == 1.0 and p.right == 1.0)

-- Мощности всегда в допустимых пределах.
local okRange = true
for _, cx in ipairs({ -2, -0.5, 0, 0.5, 2 }) do
    for _, rx in ipairs({ -4, 0, 4 }) do
        for _, want in ipairs({ -1, 0, 1 }) do
            local q = tiltToPowersMock(cx, 0, rx, 0, want, 0, fb, lr, KP, KD)
            for _, v in pairs(q) do
                if v < 0 or v > 1 then okRange = false end
            end
        end
    end
end
ok("мощности всегда в [0,1]", okRange)

print("")
print("=== ЗАМКНУТЫЙ КОНТУР: u_h вместо угла наклона ===")
-- v2.0: currentTiltVec возвращает (ux, uz) — горизонтальную часть up-вектора.
ok("currentTiltVec существует", src:find("local function currentTiltVec") ~= nil)
ok("tiltRate существует", src:find("local function tiltRate") ~= nil)
-- v2.2: скорость u_h ИЗМЕРЯЕТСЯ разностью двух замеров, а не берётся из w x u.
-- Формула верна только если w и u в одной системе отсчёта, а в какой отдаёт
-- Sable - из документации не видно. Замер по модели: при yaw=0 формула совпадает
-- с фактом, при yaw=90 расходится на 144%, при 180 - на 200%.
ok("скорость u_h измеряется, а не выводится из w",
    code:find("wy %* uz %- wz %* uy") == nil)
ok("есть накопитель предыдущего замера",
    src:find("local prevUx, prevUz, prevT") ~= nil)
ok("производная сглажена (TILT_RATE_LP)",
    src:find("TILT_RATE_LP") ~= nil)
ok("есть сброс накопителя при входе в контур",
    src:find("local function resetTiltRate") ~= nil)
ok("ошибка считается от фактического u_h",
    src:find("local ex, ez = tx %- cx, tz %- cz") ~= nil)
ok("мощность ограничена TILT_AUTHORITY", src:find("TILT_AUTHORITY") ~= nil)
ok("есть защита от насыщения реле", src:find("TILT_SCALE") ~= nil)
ok("при сильном вращении только демпфирование", src:find("if spin and spin > SPIN_LIMIT then%s*\n%s*tx, tz = 0, 0") ~= nil)

-- v2.0: engineAxis из кватерниона, не кэш мировых векторов.
ok("engineAxis существует", src:find("local function engineAxis") ~= nil)
ok("bodyAxisWorld существует", src:find("local function bodyAxisWorld") ~= nil)
ok("оси пересчитываются каждый такт (не кэш)",
    code:find('local fx, fz = engineAxis%("front"%)') ~= nil)

print("")
print("=== ВНЕШНИЙ КОНТУР: тормозная кривая от цели ===")
-- v2.1: guidanceStep строит скорость из sqrt(2 * A_BRAKE * dist) по дистанции.
ok("тормозная кривая sqrt(2 * A_BRAKE * dist)",
    src:find("math%.sqrt%(2 %* A_BRAKE %* math%.max%(0, dist%)%)") ~= nil)
ok("A_BRAKE отдельная константа", src:find("local A_BRAKE") ~= nil)
ok("V_H_MAX ограничивает горизонтальную скорость",
    src:find("local V_H_MAX") ~= nil)
ok("V_H_DIVE ограничивает скорость в падении",
    src:find("local V_H_DIVE") ~= nil)
ok("VY_TARGET ограничивает вертикальную",
    src:find("VY_TARGET") ~= nil)
ok("boostVertical управляет вертикалью",
    src:find("local function boostVertical") ~= nil)
ok("вертикальная команда считается из workAlt",
    src:find("workAlt%(dist%)") ~= nil)
ok("глиссада ограничена H_MIN и H_MAX",
    src:find("local H_MIN") ~= nil and src:find("local H_MAX") ~= nil)

-- Модель тормозной кривой v2.1.
local function vhCmdMock(dist, brake, cap)
    local v = math.sqrt(2 * brake * math.max(0, dist))
    if v > cap then v = cap end
    return v
end
local s1 = vhCmdMock(18000, 1.0, 35)
ok("на 18 км команда упирается в крейсер", s1 == 35, string.format("vh=%.1f", s1))
local s2 = vhCmdMock(400, 1.0, 35)
ok("на 400 м команда падает до тормозной",
    math.abs(s2 - math.sqrt(800)) < 1e-9, string.format("vh=%.1f", s2))
local s3 = vhCmdMock(100, 1.0, 35)
ok("на 100 м скорость вдвое ниже, чем на 400",
    math.abs(s3 - math.sqrt(200)) < 1e-9, string.format("vh=%.1f", s3))
ok("на 0 м скорость нулевая", vhCmdMock(0, 1.0, 35) == 0)
-- Монотонность: команда не растёт по мере приближения (это и есть антизигзаг).
local prev, mono = 1e9, true
for d = 18000, 0, -50 do
    local v = vhCmdMock(d, 1.0, 35)
    if v > prev + 1e-9 then mono = false end
    prev = v
end
ok("команда скорости не растёт при приближении", mono)

print("")
print("=== КАЛИБРОВКА: адаптивный знак осей ===")
-- v2.3: пульсная калибровка удалена. Пульс оставляет угловую скорость, поэтому
-- три пульса уводят ось на 0.2-0.4 рад, а гейт `tilt < 0.35` отключал её
-- ровно на тех платформах (0.397 и 0.445), где она была нужна. Вместо неё -
-- корреляция команды контура с фактическим приращением оси.
ok("axisSignFeed существует", src:find("local function axisSignFeed") ~= nil)
ok("resetAxisSignSearch существует", src:find("local function resetAxisSignSearch") ~= nil)
ok("детектор копит доказательства", src:find("SIGN_EVIDENCE") ~= nil)
ok("порог по накопленной энергии", src:find("signMagFB = signMagFB %+ math%.abs%(p%)") ~= nil)
ok("команда канала без знака", src:find("local cmdFB = %(ux %* fx %+ uz %* fz%) %* TILT_AUTHORITY") ~= nil)
ok("знак применяется к мощности", src:find("local wantFB = cmdFB %* axisSignFB") ~= nil)
ok("каналы решаются независимо", src:find("if not signDoneFB then") ~= nil)
ok("знак фиксируется в signDoneFB", src:find("signDoneFB = true") ~= nil and src:find("M%.signDoneLR = true") ~= nil)
ok("сброс на старте полёта", src:find("resetAxisSignSearch%(%)") ~= nil)
ok("пульсная калибровка удалена", code:find("measureTiltAxis") == nil)
ok("calibrateAxesFromOrientation удалена",
    code:find("calibrateAxesFromOrientation") == nil)
ok("старая measureAxis по скорости удалена", code:find("local function measureAxis") == nil)
ok("старая calibrateDualAxesInFlight удалена",
    code:find("calibrateDualAxesInFlight") == nil)
ok("гейта craft not upright больше нет", code:find("craft not upright") == nil)
ok("пульсов больше нет", code:find("CALIB_PULSES") == nil)
ok("есть axisSignFB", src:find("axisSignFB") ~= nil)
ok("есть axisSignLR", src:find("axisSignLR") ~= nil)
ok("нет отказа по dot в калибровке", code:find("NOT orthogonal") == nil)

print("")
print("=== ПРОФИЛЬ: конец фазы по сближению и топливу ===")
-- v2.1: сброс по близости И малой скорости И достаточной высоте.
ok("фаза 2 кончается по готовности к сбросу", src:find("if distXZ <= COMMIT_DIST and vhNow <= COMMIT_VH and hAbove >= COMMIT_H then%s*\n%s*break") ~= nil)
ok("сброс требует малую скорость", src:find("vhNow <= COMMIT_VH") ~= nil)
ok("сброс требует высоту", src:find("hAbove >= COMMIT_H") ~= nil)
ok("фаза 2 кончается по топливу", src:find("fuelNowMb and fuelNowMb < 500") ~= nil)
ok("фаза 2 кончается по отсутствию прогресса", src:find("nowSec%(%) %- lastProgress > M%.STALL_GRACE") ~= nil)
ok("CLIMB_CAP есть и проверяется в фазе 2", src:find("local CLIMB_CAP") ~= nil)
ok("потолок проверяется в фазе 2", code:find("curY or 0%) >= CLIMB_CAP") ~= nil)
ok("дистанция отслеживается по лучшему результату", src:find("bestDist") ~= nil)
ok("таймаут фазы 2", src:find("nowSec%(%) %- phase2Start > 600") ~= nil)
ok("таймаут фазы 3", src:find('M%.sendStatus%("TIMEOUT", "phase3"%)') ~= nil)

print("")
print("=== ТЕЛЕМЕТРИЯ: координаты не теряются ===")
ok("фаза 2 передает координаты", code:find("flightSleep%(0%.10, throttle, curY, curX, curZ%)") ~= nil)
ok("в лог пишется tilt (guidanceStep)", src:find("tx, tz") ~= nil)

print("")
print("=== ИСТОЧНИК КООРДИНАТ: только поза ===")
-- 07.11: трилатерация выдала x=1434 при фактическом x=571, а спутниковая сеть
-- в каждом логе отвечала `gps ok=0`. GPS-трилатерация удалена целиком.
ok("currentPos предпочитает позу", code:find('return px, py, pz, "pose"') ~= nil)
ok("поза проверяется первой", code:find("local px, py, pz = subPosition%(%)%s*\n%s*if py then") ~= nil)
ok("GPS-запасного пути нет", code:find('return gx, gy, gz, "gps"') == nil)
ok("getMeshGPS удалён", code:find("getMeshGPS") == nil)
ok("трилатерация удалена", code:find("trilaterateNodes") == nil)
ok("детерминант 3x3 удалён", code:find("local function det3") == nil)
ok("счётчиков gps нет", code:find("gpsOk") == nil)

-- Модель: приоритет позы не должен зависеть от ответа сети.
local function currentPosMock(pose)
    if pose then return pose[1], pose[2], pose[3], "pose" end
    return nil, nil, nil, "none"
end
local a1, a2, a3, asrc = currentPosMock({ 571, 900, 812 })
ok("поза выигрывает", asrc == "pose" and a1 == 571,
    tostring(a1) .. "/" .. tostring(asrc))
a1, a2, a3, asrc = currentPosMock(nil)
ok("без позы позиции нет", asrc == "none" and a1 == nil)

print("")
print("=== ПЕРЕВОРОТ: геодезическая ось и body-момент ===")
ok("noseDownAmount существует", src:find("local function noseDownAmount") ~= nil)
ok("flipNoseDown существует", src:find("local function flipNoseDown") ~= nil)
ok("ось переворота задаёт ретро-опрокидывание с fallback u x (-Y)",
    src:find("uz, 0, %-ux") ~= nil and src:find("uy %* dirZ") ~= nil)
ok("угол считается до целевой ориентации acos(-u.y)",
    src:find("math%.acos%(math%.max%(%-1, math%.min%(1, %-%(uyNow or 1%)%)%)%)") ~= nil)
ok("темп по тормозной кривой с запасом",
    src:find("FLIP_DECEL_MARGIN %* FLIP_ALPHA %* remaining") ~= nil)
ok("момент задаётся в body-осях (FLIP_KP_RATE)",
    src:find("FLIP_KP_RATE") ~= nil)
ok("насыщение вектора, а не покомпонентно",
    src:find("math%.min%(1%.0, amag / FLIP_ALPHA%) / amag") ~= nil)
ok("старый flipAxis удален", code:find("local function flipAxis") == nil)
ok("переворот повторяется при неудаче",
    src:find("if nd < NOSE_DOWN_MIN and nowSec%(%) %- lastRefix > 6") ~= nil)
ok("фаза 3 начинается с переворота",
    code:find("flipNoseDown%(curY, curX, curZ%)") ~= nil)
ok("гашение вращения вызывается в фазе 3 на малой тяге",
    code:find("dampSpin%(2%.5, M%.DAMP_THROTTLE") ~= nil)
-- v2.0/v2.1: НЕТ инверсии знака в пике — steerDive передает tx/tz напрямую.
ok("падение БЕЗ инверсии знака (steerToTilt без минусов)",
    src:find("steerToTilt%(%-tx, %-tz") == nil)
ok("в статус падения передаётся nd (noseDown)", src:find("nd=%%%.2f") ~= nil)

-- Модель noseDownAmount: up=(0,1,0) -> 0, up=(0,-1,0) -> 1.
local function noseDownMock(uy)
    return (-(uy or 1) + 1) * 0.5
end
ok("ровно стоит: noseDown=0", noseDownMock(1) == 0)
ok("перевернулась: noseDown=1", noseDownMock(-1) == 1)
ok("лежит на боку: noseDown=0.5", noseDownMock(0) == 0.5)

-- Модель угла до целевой ориентации: при наклоне 1.0 рад половина оборота
-- даёт uy=-0.54, и acos(-uy) честно говорит, что осталось ещё 0.79 рад.
local function remainingMock(uy)
    return math.acos(math.max(-1, math.min(1, -uy)))
end
ok("из вертикали осталось ровно pi", math.abs(remainingMock(1) - math.pi) < 1e-9)
ok("из наклона 1.0 осталось больше половины оборота",
    remainingMock(math.cos(1.0)) > math.pi / 2,
    string.format("%.3f", remainingMock(math.cos(1.0))))

-- v2.5: порог срабатывания переворота NOSE_DOWN_OK = 0.95.
ok("порог срабатывания переворота 0.95",
    src:find("NOSE_DOWN_OK = 0%.95") ~= nil)

print("")
if FAIL == 0 then
    print(string.format("ALL %d v2.1 GUIDANCE TESTS PASSED", PASS))
else
    print(string.format("%d passed, %d FAILED", PASS, FAIL))
    error("v2.1 guidance tests failed", 0)
end
