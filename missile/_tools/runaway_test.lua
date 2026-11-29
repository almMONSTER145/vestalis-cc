-- Воспроизведение двух пусков 07.11 (v2.2): ракета сразу после подъёма
-- опускает нос и падает.
--
-- ЧТО В ЛОГАХ
--
-- 1. Калибровка знака ПРОПУЩЕНА в обоих пусках:
--      `calib upright tilt=0.445` -> `calib skipped: craft not upright`
--      `calib upright tilt=0.397` -> `calib skipped: craft not upright`
--    Гейт 0.35 рад стоит на платформе с наклоном 0.40-0.45, то есть
--    отключает калибровку ровно тогда, когда она нужна. axisSignFB/LR
--    остались модельными (+1, +1).
--
-- 2. Дальше контур наклона раскачивает ракету. Числа полёта 1:
--      t=42.35 vy=+58.2 vhz=38.3 dist=552
--      t=44.65 vy=+37.2 vhz=43.9 dist=537
--      t=46.95 vy=+ 7.8 vhz=48.3 dist=539
--      t=49.25 vy=-44.9 vhz=70.2 dist=562
--    Падение vy на 22.9 м/с^2 за 2.3 с БОЛЬШЕ g=11: тяга направлена вниз,
--    ось прошла за 90 град. Горизонтальная скорость при этом РАСТЁТ, хотя
--    braking curve просит 33 м/с и меньше. Это положительная обратная связь.
--    К фазе 3 `noseDown=0.99`, и "flip done in 0.2s" только подтверждает,
--    что переворачивать уже было нечего.
--
-- 3. Второй множитель - предел тяги 0.05. Пока vy > VY_TARGET, вертикальный
--    закон просит тягу ниже 5% и она прижимается к полу. На 5% момента
--    хватает на 0.02 рад/с^2, то есть ось физически не успевает отработать,
--    и ракета летит "как получилось" ровно в тот момент, когда скорость
--    подъёма максимальна.
--
-- ЧТО ПРОВЕРЯЕТСЯ
--   1. модельный знак на верной сборке управляем (контроль модели);
--   2. модельный знак на зеркальной сборке даёт разнос, как в логе;
--   3. адаптивный определитель знака по корреляции "команда -> приращение
--      оси" находит знак за первые секунды и на верной, и на зеркальной
--      сборке, при любом наклоне платформы;
--   4. пульсный зонд (v2.2) на наклонной платформе ненадёжен - поэтому его
--      надо УДАЛИТЬ, а не чинить;
--   5. предел тяги 0.30 сохраняет управление там, где 0.05 его теряет.

local g = 11.0
local MASS = 103.5
local A_MAX = 4 * 459 / MASS
local K = 0.027

local TRUE_SIGN = 1          -- как физически собрана ракета
local axisSignFB, axisSignLR = 1, 1   -- что думает контур

local st = {}

local function setPower(side, p) st.P[side] = math.max(0.0, math.min(1.0, p)) end
local function setAll(p)
    st.P.front, st.P.back, st.P.left, st.P.right = p, p, p, p
end

local function rotate(qx, qy, qz, qw, vx, vy, vz)
    local tx = 2 * (qy * vz - qz * vy)
    local ty = 2 * (qz * vx - qx * vz)
    local tz = 2 * (qx * vy - qy * vx)
    return vx + qw * tx + (qy * tz - qz * ty),
           vy + qw * ty + (qz * tx - qx * tz),
           vz + qw * tz + (qx * ty - qy * tx)
end

local function worldUp() return rotate(st.qx, st.qy, st.qz, st.qw, 0, 1, 0) end
local function bodyAxis(n)
    if n == "X" then return rotate(st.qx, st.qy, st.qz, st.qw, 1, 0, 0) end
    if n == "Y" then return rotate(st.qx, st.qy, st.qz, st.qw, 0, 1, 0) end
    return rotate(st.qx, st.qy, st.qz, st.qw, 0, 0, 1)
end

-- Угловая скорость и момент - в ТЕЛЕСНОЙ системе, интегрирование телесной
-- формулой. Иначе модель расходится с кватернионом на весь угол (эта ошибка
-- была найдена в simtest2 и здесь повторена уже исправленной).
local function physics(dt)
    local tx = TRUE_SIGN * A_MAX * K * (st.P.back - st.P.front)
    local tz = TRUE_SIGN * A_MAX * K * (st.P.left - st.P.right)
    st.wx = st.wx + tx * dt
    st.wz = st.wz + tz * dt
    local dqx = 0.5 * (st.qw * st.wx + st.qy * st.wz - st.qz * st.wy)
    local dqy = 0.5 * (st.qw * st.wy + st.qz * st.wx - st.qx * st.wz)
    local dqz = 0.5 * (st.qw * st.wz + st.qx * st.wy - st.qy * st.wx)
    local dqw = -0.5 * (st.qx * st.wx + st.qy * st.wy + st.qz * st.wz)
    st.qx, st.qy, st.qz, st.qw = st.qx + dqx * dt, st.qy + dqy * dt,
        st.qz + dqz * dt, st.qw + dqw * dt
    local ql = math.sqrt(st.qx ^ 2 + st.qy ^ 2 + st.qz ^ 2 + st.qw ^ 2)
    if ql < 1e-9 then st.qx, st.qy, st.qz, st.qw = 0, 0, 0, 1; ql = 1 end
    st.qx, st.qy, st.qz, st.qw = st.qx / ql, st.qy / ql, st.qz / ql, st.qw / ql

    local pmean = (st.P.front + st.P.back + st.P.left + st.P.right) * 0.25
    local a = A_MAX * pmean
    local ux, uy, uz = worldUp()
    st.vx = st.vx + a * ux * dt
    st.vy = st.vy + (a * uy - g) * dt
    st.vz = st.vz + a * uz * dt
    st.x = st.x + st.vx * dt
    st.y = st.y + st.vy * dt
    st.z = st.z + st.vz * dt
    st.t = st.t + dt
end

local function reset(lean, yaw)
    lean, yaw = lean or 0, yaw or 0
    st.x, st.y, st.z = 0, -44, 0
    st.vx, st.vy, st.vz = 0, 0, 0
    local sl, cl = math.sin(lean / 2), math.cos(lean / 2)
    local sy, cy = math.sin(yaw / 2), math.cos(yaw / 2)
    st.qx = cy * sl
    st.qy = sy * cl
    st.qz = -sy * sl
    st.qw = cy * cl
    st.wx, st.wy, st.wz = 0, 0, 0
    st.P = { front = 0, back = 0, left = 0, right = 0 }
    st.t = 0
    axisSignFB, axisSignLR = 1, 1
end

-- ==== КОНТУР НАКЛОНА (как в проекте) ====
local TILT_MAX = 0.45
local TILT_KP = 1.8
local TILT_KD = 2.6
local TILT_SCALE = 2.2
local TILT_AUTHORITY = 0.85
local SIN_MAX = math.sin(TILT_MAX)
local SPIN_LIMIT = 1.20
local TILT_RATE_LP = 0.35

local prevUx, prevUz
local rateFx, rateFz = 0, 0

local function resetTiltRate()
    prevUx, prevUz = nil, nil
    rateFx, rateFz = 0, 0
end

local function uhoriz()
    local ux, _, uz = worldUp()
    return ux or 0, uz or 0
end

local function tiltRate(dt)
    local ux, uz = uhoriz()
    if prevUx and dt > 1e-4 then
        local rx, rz = (ux - prevUx) / dt, (uz - prevUz) / dt
        rateFx = rateFx + (rx - rateFx) * TILT_RATE_LP
        rateFz = rateFz + (rz - rateFz) * TILT_RATE_LP
    end
    prevUx, prevUz = ux, uz
    return rateFx, rateFz
end

local function engineAxis(side)
    local dx, dy, dz
    if side == "front" then
        dx, dy, dz = bodyAxis("Z")
    elseif side == "back" then
        local x, y, z = bodyAxis("Z"); dx, dy, dz = -x, -y, -z
    elseif side == "left" then
        dx, dy, dz = bodyAxis("X")
    else
        local x, y, z = bodyAxis("X"); dx, dy, dz = -x, -y, -z
    end
    local ux, uy, uz = worldUp()
    ux, uy, uz = ux or 0, uy or 1, uz or 0
    local dot = dx * ux + dy * uy + dz * uz
    local lx, lz = dx - ux * dot, dz - uz * dot
    local len = math.sqrt(lx * lx + lz * lz)
    if not (len > 1e-3) then return nil end
    return lx / len, lz / len
end

local lastCmd = { fb = 0, lr = 0, fx = 0, fz = 1, lx = -1, lz = 0, ux0 = 0, uz0 = 0 }
local signUpdate  -- forward declaration, определён ниже

local function tiltToPowers(tx, tz, dt)
    local cx, cz = uhoriz()
    local rx, rz = tiltRate(dt)
    local ex, ez = tx - cx, tz - cz
    local elen = math.sqrt(ex * ex + ez * ez)
    if elen > SIN_MAX then ex, ez = ex / elen * SIN_MAX, ez / elen * SIN_MAX end
    local ux = (ex * TILT_KP - rx * TILT_KD) / TILT_SCALE
    local uz = (ez * TILT_KP - rz * TILT_KD) / TILT_SCALE
    ux = math.max(-1.0, math.min(1.0, ux))
    uz = math.max(-1.0, math.min(1.0, uz))
    local fx, fz = engineAxis("front")
    local lx, lz = engineAxis("left")
    if not fx then fx, fz = 0, 1 end
    if not lx then lx, lz = -1, 0 end
    -- Команда канала БЕЗ знака: он применяется только к мощности. Детектор
    -- должен видеть именно то, что попросил PD, иначе он измеряет сам себя.
    local cmdFB = (ux * fx + uz * fz) * TILT_AUTHORITY
    local cmdLR = (ux * lx + uz * lz) * TILT_AUTHORITY
    lastCmd.fb, lastCmd.lr = cmdFB, cmdLR
    lastCmd.fx, lastCmd.fz, lastCmd.lx, lastCmd.lz = fx, fz, lx, lz
    lastCmd.ux0, lastCmd.uz0 = cx, cz
    local wantFB = cmdFB * axisSignFB
    local wantLR = cmdLR * axisSignLR
    local function clamp(v) return math.max(0.0, math.min(1.0, v)) end
    return {
        front = clamp(1.0 - math.max(0, wantFB)),
        back  = clamp(1.0 - math.max(0, -wantFB)),
        left  = clamp(1.0 - math.max(0, wantLR)),
        right = clamp(1.0 - math.max(0, -wantLR)),
    }
end

local function steerToTilt(tx, tz, base, dt)
    local spin = math.sqrt(st.wx ^ 2 + st.wy ^ 2 + st.wz ^ 2)
    if spin > SPIN_LIMIT then tx, tz = 0, 0 end
    local p = tiltToPowers(tx, tz, dt)
    local mean = (p.front + p.back + p.left + p.right) * 0.25
    base = base or 1.0
    local function cl(v) return math.max(0.0, math.min(1.0, v)) end
    setPower("front", cl(base + (p.front - mean)))
    setPower("back",  cl(base + (p.back  - mean)))
    setPower("left",  cl(base + (p.left  - mean)))
    setPower("right", cl(base + (p.right - mean)))
end

local function signFeed()
    local ux1, uz1 = uhoriz()
    signUpdate(lastCmd.fb, lastCmd.lr, lastCmd.fx, lastCmd.fz,
        lastCmd.lx, lastCmd.lz, ux1 - lastCmd.ux0, uz1 - lastCmd.uz0)
end

-- ==== НАВЕДЕНИЕ (как в проекте) ====
local H_MIN, H_MAX, GLIDE_SLOPE = 700, 7200, 0.40
local ALT_GAIN, VY_TARGET, VY_MIN, VY_GAIN = 0.30, 30, -35, 0.9
local K_VH, A_H_MAX, A_BRAKE = 0.10, 4.5, 1.0
local V_H_MAX, V_H_DIVE = 35, 22
local COMMIT_DIST, COMMIT_VH, COMMIT_H = 70, 25, 180
local MIN_THROTTLE = 0.30

local function workAlt(dist)
    local h = H_MIN + GLIDE_SLOPE * dist
    if h > H_MAX then h = H_MAX end
    if h < H_MIN then h = H_MIN end
    return h
end

local function accelToTilt(ax, az)
    local a = math.sqrt(ax * ax + az * az)
    if a < 1e-4 then return 0, 0 end
    local s = a / math.sqrt(a * a + g * g)
    return ax / a * s, az / a * s
end

local HOLD_VEL_GAIN, HOLD_VEL_MAX = 0.20, 4.5

local function holdVelocity(vx, vz)
    local ax, az = -HOLD_VEL_GAIN * vx, -HOLD_VEL_GAIN * vz
    local a = math.sqrt(ax * ax + az * az)
    if a > HOLD_VEL_MAX then ax, az = ax / a * HOLD_VEL_MAX, az / a * HOLD_VEL_MAX end
    return accelToTilt(ax, az)
end

local function guidanceStep(target, phase)
    local dx, dz = target.x - st.x, target.z - st.z
    local dist = math.sqrt(dx * dx + dz * dz)
    local ux, uz = 0, 0
    if dist > 0.5 then ux, uz = dx / dist, dz / dist end
    local cap = (phase == "dive") and V_H_DIVE or V_H_MAX
    local vhCmd = math.sqrt(2 * A_BRAKE * math.max(0, dist))
    if vhCmd > cap then vhCmd = cap end
    local dvx, dvz = ux * vhCmd - st.vx, uz * vhCmd - st.vz
    local dlen = math.sqrt(dvx * dvx + dvz * dvz)
    local aH = K_VH * dlen
    if aH > A_H_MAX then aH = A_H_MAX end
    local tx, tz = 0, 0
    if dlen > 1e-3 and aH > 1e-3 then
        local s = aH / math.sqrt(aH * aH + g * g)
        tx, tz = dvx / dlen * s, dvz / dlen * s
    end
    return tx, tz, dist
end

local function boostVertical(target, tx, tz, dist, minTh)
    local yCmd = (target.y or 70) + workAlt(dist)
    local vyCmd = ALT_GAIN * (yCmd - st.y)
    if vyCmd > VY_TARGET then vyCmd = VY_TARGET end
    if vyCmd < VY_MIN then vyCmd = VY_MIN end
    local cosT = math.sqrt(1 - math.min(0.99, tx * tx + tz * tz))
    local aWant = (g + VY_GAIN * (vyCmd - st.vy)) / math.max(0.5, cosT)
    local th = aWant / A_MAX
    return math.max(minTh or MIN_THROTTLE, math.min(1.0, th))
end

-- ==== АДАПТИВНЫЙ ЗНАК ====
--
-- Это единственный признак, который не зависит от наклона платформы.
--
-- Контур выдаёт команду наклона в мировых координатах (ux, uz); каждый канал
-- вкладывается в неё проекцией на свою ось: cmdFB = ux*fx + uz*fz, где
-- (fx,fz) - горизонталь телесной оси Z. При верном знаке модели ось идёт
-- ВДОЛЬ этой оси, то есть приращение горизонтали d(u_h) имеет положительную
-- проекцию на (fx,fz) при положительном cmdFB. При зеркальной сборке -
-- отрицательную.
--
-- Наклон платформы даёт постоянный дрейф, но он не коррелирует со знаком
-- команды: в среднем по окну он сокращается, а произведение cmd*dU - нет.
-- Поэтому детектор работает и при наклоне 0.45 рад, где пульсы бесполезны.
--
-- Сроков нет: детектор копит доказательства, пока их не наберётся. Если
-- команда всё время нулевая (идеально ровная платформа, нулевая скорость),
-- остаётся модельный знак - и это безопасно, потому что без команды нет и
-- обратной связи, которую можно перевернуть.
local SIGN_EVIDENCE = 0.004   -- сумма |cmd*dU| на канал, после которой знак доказан

local accFB, accLR = 0, 0
local magFB, magLR = 0, 0
local doneFB, doneLR = false, false

local function resetSignSearch()
    accFB, accLR, magFB, magLR = 0, 0, 0, 0
    doneFB, doneLR = false, false
    axisSignFB, axisSignLR = 1, 1
end

signUpdate = function(cmdFB, cmdLR, fx, fz, lx, lz, dux, duz)
    if not doneFB then
        local p = cmdFB * (dux * fx + duz * fz)
        accFB = accFB + p
        magFB = magFB + math.abs(p)
        if magFB > SIGN_EVIDENCE then
            axisSignFB = (accFB > 0) and 1 or -1
            doneFB = true
        end
    end
    if not doneLR then
        local p = cmdLR * (dux * lx + duz * lz)
        accLR = accLR + p
        magLR = magLR + math.abs(p)
        if magLR > SIGN_EVIDENCE then
            axisSignLR = (accLR > 0) and 1 or -1
            doneLR = true
        end
    end
end

-- ==== ПУЛЬСНЫЙ ЗОНД v2.2 (проверяем, что он ненадёжен) ====
local CALIB_PULSES = 3
local CALIB_MIN_LEAN = 0.02

local function measureAxis(side, lowPower, pulse, settle)
    local sx, sz, n = 0, 0, 0
    local lens = {}
    for _ = 1, CALIB_PULSES do
        local t0x, t0z = uhoriz()
        setPower(side, lowPower)
        local t = 0
        while t < pulse do physics(0.02); t = t + 0.02 end
        local t1x, t1z = uhoriz()
        setAll(1.0)
        t = 0
        while t < settle do physics(0.02); t = t + 0.02 end
        local dx, dz = t1x - t0x, t1z - t0z
        local len = math.sqrt(dx * dx + dz * dz)
        lens[#lens + 1] = len
        if len > 1e-6 then sx, sz = sx + dx / len, sz + dz / len; n = n + 1 end
    end
    if n == 0 then return nil end
    local rlen = math.sqrt(sx * sx + sz * sz)
    local meanLen = 0
    for _, l in ipairs(lens) do meanLen = meanLen + l end
    meanLen = meanLen / math.max(1, #lens)
    if meanLen < CALIB_MIN_LEAN or rlen / n < 0.75 then return nil end
    return sx / rlen, sz / rlen
end

local function probeSign(lowPower, pulse, settle)
    local out = {}
    for _, side in ipairs({ "front", "left" }) do
        local mx, mz = measureAxis(side, lowPower, pulse, settle)
        local ax, az = engineAxis(side)
        if mx and ax then
            out[#out + 1] = { side = side, dot = mx * ax + mz * az }
        else
            out[#out + 1] = { side = side, dot = nil }
        end
    end
    return out
end

-- ==== ПОЛЁТ ====
local function runFlight(target, opts)
    opts = opts or {}
    reset(opts.lean or 0.114, opts.yaw or 0)
    resetSignSearch()
    local res = { ndMax = 0, tiltMax = 0, vyMin = 1e9, peak = -44 }
    local adapt = opts.adapt ~= false

    setAll(1.0)
    resetTiltRate()

    local dt = 0.02
    local function track()
        local _, uy, _ = worldUp()
        local nd = (-(uy or 1) + 1) * 0.5
        if nd > res.ndMax then res.ndMax = nd end
        local hx, hz = uhoriz()
        local tilt = math.sqrt(hx * hx + hz * hz)
        if tilt > res.tiltMax then res.tiltMax = tilt end
        if st.vy < res.vyMin then res.vyMin = st.vy end
        if st.y > res.peak then res.peak = st.y end
    end

    -- Фаза 1: набор высоты с выравниванием боковой скорости. Именно она даёт
    -- детектору команду наклона, на которой можно измерить знак.
    while st.y < 270 do
        local tx, tz = holdVelocity(st.vx, st.vz)
        steerToTilt(tx, tz, 1.0, dt)
        physics(dt)
        if adapt then signFeed() end
        track()
        if st.t > 120 then break end
    end
    res.tiltAtRelease = res.tiltMax
    res.signFB, res.signLR = axisSignFB, axisSignLR
    res.signDone = doneFB and doneLR
    res.accFB, res.magFB, res.accLR, res.magLR = accFB, magFB, accLR, magLR

    -- Фаза 2: разгон по braking curve.
    local phase = "boost"
    while st.t < 400 and phase == "boost" do
        local dx, dz = target.x - st.x, target.z - st.z
        local dist = math.sqrt(dx * dx + dz * dz)
        local vh = math.sqrt(st.vx ^ 2 + st.vz ^ 2)
        if dist <= COMMIT_DIST and vh <= COMMIT_VH and st.y - (target.y or 70) >= COMMIT_H then
            phase = "commit"
            break
        end
        local tx, tz = guidanceStep(target, "boost")
        local th = boostVertical(target, tx, tz, dist, opts.minTh)
        steerToTilt(tx, tz, th, dt)
        physics(dt)
        if adapt then signFeed() end
        track()
        local _, uy, _ = worldUp()
        if (-(uy or 1) + 1) * 0.5 > 0.9 then phase = "lost" end
        if st.y < (target.y or 70) then phase = "lost" end
    end
    res.phase = phase
    res.signFB, res.signLR = axisSignFB, axisSignLR
    res.signDone = doneFB and doneLR
    res.miss = math.sqrt((target.x - st.x) ^ 2 + (target.z - st.z) ^ 2)
    return res
end

-- ==== ТЕСТЫ ====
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

print(string.format("A_MAX=%.2f g=%.0f K=%.3f", A_MAX, g, K))

local target = { x = 500, y = -50, z = 300 }

-- 1. Контроль модели: верный знак, без адаптации.
TRUE_SIGN = 1
local r1 = runFlight(target, { adapt = false })
ok("верный знак: ось не заваливается", r1.ndMax < 0.5,
    string.format("nd=%.2f tilt=%.2f", r1.ndMax, r1.tiltAtRelease))
ok("верный знак: vy не проваливается", r1.vyMin > -40,
    string.format("vyMin=%.1f", r1.vyMin))

-- 2. Зеркальная сборка + модельный знак: это и было в игре 07.11.
TRUE_SIGN = -1
local r2 = runFlight(target, { adapt = false })
ok("зеркало без детектора: ось заваливается за 90", r2.ndMax > 0.85,
    string.format("nd=%.2f tilt=%.2f", r2.ndMax, r2.tiltAtRelease))
ok("зеркало без детектора: тяга вниз, vy<-40", r2.vyMin < -40,
    string.format("vyMin=%.1f", r2.vyMin))

-- 3. Тот же полёт с адаптивным определителем.
TRUE_SIGN = -1
local r3 = runFlight(target, {})
ok("детектор нашёл знак -1", r3.signFB == -1 and r3.signLR == -1 and r3.signDone,
    string.format("fb=%d lr=%d done=%s accFB=%.5f accLR=%.5f",
        r3.signFB, r3.signLR, tostring(r3.signDone), r3.accFB, r3.accLR))
ok("с найденным знаком ось держится", r3.ndMax < 0.5,
    string.format("nd=%.2f tilt=%.2f", r3.ndMax, r3.tiltAtRelease))
ok("с найденным знаком vy не проваливается", r3.vyMin > -40,
    string.format("vyMin=%.1f", r3.vyMin))

-- 4. Верная сборка: детектор обязан согласиться с моделью.
TRUE_SIGN = 1
local r4 = runFlight(target, {})
ok("верная сборка: знак остался +1", r4.signFB == 1 and r4.signLR == 1 and r4.signDone,
    string.format("fb=%d lr=%d done=%s accFB=%.5f", r4.signFB, r4.signLR,
        tostring(r4.signDone), r4.accFB))
ok("верная сборка: ось держится", r4.ndMax < 0.5, string.format("nd=%.2f", r4.ndMax))

-- 5. Наклон платформы, как в логах, при зеркальной сборке.
for _, lean in ipairs({ 0.0, 0.070, 0.114, 0.397, 0.445 }) do
    TRUE_SIGN = -1
    local r = runFlight(target, { lean = lean, yaw = 0.7 })
    ok(string.format("lean=%.3f: знак найден", lean),
        r.signFB == -1 and r.signLR == -1 and r.signDone,
        string.format("fb=%d lr=%d done=%s", r.signFB, r.signLR, tostring(r.signDone)))
    ok(string.format("lean=%.3f: ось держится", lean), r.ndMax < 0.6,
        string.format("nd=%.2f tilt=%.2f", r.ndMax, r.tiltAtRelease))
end

-- 6. Пульсный зонд v2.2 ненадёжен на наклонной платформе - поэтому удаляем.
local unreliable, total = 0, 0
for _, lean in ipairs({ 0.070, 0.114, 0.397, 0.445 }) do
    TRUE_SIGN = -1
    reset(lean, 0.7)
    setAll(1.0)
    local pr = probeSign(0.30, 0.70, 0.70)
    local strong = true
    for _, r in ipairs(pr) do
        if not (r.dot and math.abs(r.dot) > 0.75) then strong = false end
    end
    total = total + 1
    if not strong then unreliable = unreliable + 1 end
end
ok("пульсный зонд отбракован хотя бы на одном наклоне", unreliable > 0,
    string.format("ненадёжен на %d из %d", unreliable, total))

-- 7. Предел тяги. На 5% момента хватает на 0.02 рад/с^2 - ось не отработает.
reset(0.114, 0)
st.vy = 58
local thLow = boostVertical(target, 0.05, 0.05, 552, 0.05)
local thMin = boostVertical(target, 0.05, 0.05, 552, 0.30)
ok("старый предел 0.05 даёт тягу 5%", thLow < 0.10, string.format("th=%.2f", thLow))
ok("новый предел 0.30 держит 30%", thMin >= 0.29, string.format("th=%.2f", thMin))
local alphaLow = A_MAX * K * 0.05 * TILT_AUTHORITY
local alphaMin = A_MAX * K * 0.30 * TILT_AUTHORITY
ok("на 5% угловое ускорение ниже 0.03 рад/с2", alphaLow < 0.03,
    string.format("alpha=%.3f", alphaLow))
ok("на 30% угловое ускорение выше 0.10 рад/с2", alphaMin > 0.10,
    string.format("alpha=%.3f", alphaMin))

print("")
if FAIL == 0 then print(string.format("ALL %d PASSED", PASS))
else print(string.format("%d passed, %d FAILED", PASS, FAIL)) end
