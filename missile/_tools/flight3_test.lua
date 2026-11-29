-- Что в реальном полёте отличается от модели.
--
-- 07.11, полёт 1 (цель 400,200): `phase2 range=502`, а через секунду
-- `pos=(-59,-11)` - ракета уже в 59 блоках ПОЗАДИ старта, со скоростью 13 м/с
-- от цели. Телеметрия показывает, что боковая скорость росла с самого старта:
--   t=2.05 vx=-0.02   t=5.25 vx=-1.59   t=8.45 vx=-5.66
-- то есть 0.9 м/с^2 бокового ускорения ещё в ФАЗЕ 1, где все двигатели на 1.0
-- и никакого управления нет.
--
-- `calib upright tilt=0.114 rad`: ракета стояла наклонённой на 6.5 градусов.
-- 6.74 м/с^2 * sin(0.114) = 0.77 м/с^2 - сходится с наблюдаемым.
--
-- Второе отличие: калибровка вернула signFB=-1, и замер был шумным -
-- dtilt len=0.0273 рад за пульс, а направление почти противоположно модели.
--
-- Этот тест вводит оба возмущения в модель и смотрит, справляется ли контур.
local src = io.open("_tools/simtest2.lua", "rb"):read("a")
local head = src:match("^(.-)%-%- ==== TEST ====")
assert(head, "test marker not found")

-- Знаки калибровки и стартовый наклон как параметры модели.
head = head:gsub("local wantFB = %(ux %* ax %+ uz %* az%) %* TILT_AUTHORITY",
    "local wantFB = (ux * ax + uz * az) * TILT_AUTHORITY * axisSignFB")
head = head:gsub("local wantLR = %(ux %* bx %+ uz %* bz%) %* TILT_AUTHORITY",
    "local wantLR = (ux * bx + uz * bz) * TILT_AUTHORITY * axisSignLR")
head = "local axisSignFB, axisSignLR = 1, 1\n" .. head

local harness = [[
local function setAttitude(tilt, yaw)
    local ax, ay, az, aw = math.sin(tilt / 2), 0, 0, math.cos(tilt / 2)
    local bx, by, bz, bw = 0, math.sin(yaw / 2), 0, math.cos(yaw / 2)
    st.qx = bw * ax + bx * aw + by * az - bz * ay
    st.qy = bw * ay - bx * az + by * aw + bz * ax
    st.qz = bw * az + bx * ay - by * ax + bz * aw
    st.qw = bw * aw - bx * ax - by * ay - bz * az
    st.wx, st.wy, st.wz = 0, 0, 0
end

-- Полёт с тем же профилем, что в игре: фаза 1 до 160, калибровочные пульсы,
-- подъём до 270, потом фаза 2.
local function flight(target, tilt0, yaw0, sgnFB, sgnLR, opts)
    reset(); K = opts.K or 0.027
    axisSignFB, axisSignLR = sgnFB, sgnLR
    setAttitude(tilt0 or 0, yaw0 or 0)
    local trace, peak = {}, -44
    local dt = 0.02
    local phase = "climb1"
    local commitT, calibEnd
    local startT = st.t
    local lastLog = -100
    local logEvery = opts.every or 10

    while st.t - startT < 400 do
        local vx, vy, vz = st.vx, st.vy, st.vz
        local yt = target.y or 70
        local dx, dz = target.x - st.x, target.z - st.z
        local dist = math.sqrt(dx * dx + dz * dz)
        local h = st.y - yt

        if phase == "climb1" then
            setAll(1.0)
            if st.y >= 160 then phase = "calib"; calibEnd = st.t + 3.5 end
        elseif phase == "calib" then
            -- Калибровка в игре: 3.5 с пульсов по одному двигателю.
            setAll(1.0)
            local t = st.t - (calibEnd - 3.5)
            if t < 0.5 then
                setPower("front", 0.55)
            elseif t < 1.1 then
                setAll(1.0)
            elseif t < 1.6 then
                setPower("left", 0.55)
            end
            if st.t >= calibEnd then phase = "climb2" end
        elseif phase == "climb2" then
            setAll(1.0)
            if st.y >= 270 then phase = "boost" end
        elseif phase == "boost" then
            local tx, tz, _, th = guidanceStep(target, st.x, st.y, st.z, vx, vy, vz, "boost")
            steerToTilt(tx, tz, th)
            if dist <= COMMIT_DIST and math.sqrt(vx * vx + vz * vz) <= COMMIT_VH and h >= COMMIT_H then
                phase = "coast"; commitT = st.t
            end
        elseif phase == "coast" then
            setAll(0.0)
            if vy < 0.5 or st.t - commitT > 4 then phase = "flip" end
        elseif phase == "flip" then
            flipNoseDown(); phase = "damp"
        elseif phase == "damp" then
            dampSpin(2.5, 0.25); phase = "dive"
        elseif phase == "dive" then
            local tx, tz, d = guidanceStep(target, st.x, st.y, st.z, vx, vy, vz, "dive")
            steerToTilt(tx, tz, DIVE_THROTTLE)
            if st.y <= yt + 12 then
                return d, peak, trace, st.t - startT
            end
        end

        physics(dt)
        if st.y > peak then peak = st.y end
        if st.t - startT - lastLog > logEvery then
            lastLog = st.t - startT
            table.insert(trace, string.format("t=%5.1f pos=(%5.0f,%5.0f) y=%5.0f d=%5.0f vh=%5.1f %s",
                st.t - startT, st.x, st.z, st.y, dist, math.sqrt(vx * vx + vz * vz), phase))
        end
    end
    return math.sqrt((target.x - st.x) ^ 2 + (target.z - st.z) ^ 2), peak, trace, 400
end
]]

local function buildSim()
    local code = head .. harness .. "\nreturn flight, setAttitude\n"
    return assert(load(code))()
end

local flight = buildSim()

local function report(label, target, tilt, yaw, sfb, slr, verbose)
    local d, peak, trace, t = flight(target, tilt, yaw, sfb, slr, { K = 0.027 })
    print(string.format("%-34s dist=%5.0f peak=%5.0f t=%5.1f", label, d, peak, t))
    if verbose then
        for _, l in ipairs(trace) do print("      " .. l) end
    end
    return d
end

print("=== A. СТАРТОВЫЙ НАКЛОН (как в полёте 1: 0.114 рад) ===")
report("цель 400,200 без наклона", { x = 400, y = -50, z = 200 }, 0, 0, 1, 1)
report("цель 400,200 наклон 0.114", { x = 400, y = -50, z = 200 }, 0.114, 0, 1, 1, true)
report("цель 400,200 наклон 0.114, yaw 1", { x = 400, y = -50, z = 200 }, 0.114, 1.0, 1, 1)

print("")
print("=== B. ЗНАК КАЛИБРОВКИ (в полёте 1 пришёл signFB=-1) ===")
report("без наклона, signFB=-1", { x = 400, y = -50, z = 200 }, 0, 0, -1, 1, true)
report("наклон 0.114, signFB=-1", { x = 400, y = -50, z = 200 }, 0.114, 0, -1, 1)

print("")
print("=== C. СРЕДНЯЯ ДИСТАНЦИЯ (полёт 2: цель 4000,1000) ===")
report("без наклона", { x = 4000, y = -50, z = 1000 }, 0, 0, 1, 1)
report("наклон 0.070 (как в полёте 2)", { x = 4000, y = -50, z = 1000 }, 0.070, 0, 1, 1, true)
