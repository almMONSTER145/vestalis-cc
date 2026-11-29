-- Лечит ли выравнивание в фазе 1 стартовый наклон.
--
-- Факт из телеметрии 07.11 (полёт 1): при 100% тяги всех четырёх двигателей и
-- БЕЗ всякого управления боковая скорость росла с самого старта -
--   t=2.05 vx=-0.015   t=5.25 vx=-1.586   t=8.45 vx=-5.663
-- то есть 0.9 м/с^2 бокового ускорения. `calib upright tilt=0.114 rad`:
-- ракета стояла наклонённой на 6.5 градусов, и 6.74 * sin(0.114) = 0.77 м/с^2
-- сходится с наблюдаемым.
--
-- За восемь секунд подъёма это даёт 6 м/с вбок, а к началу наведения ракета
-- уже в 59 блоках позади старта. Никакой контур это потом не выправит: при
-- A_BRAKE = 1.0 м/с^2 торможение с 6 м/с занимает 18 м пути, но пока оно идёт,
-- ракета продолжает уходить.
--
-- Лечение: фаза 1 не должна быть слепой. Контур тангажа с нулевой целью
-- держит ось тяги вертикально всё время подъёма, и стартовый наклон перестаёт
-- быть приговором.
local src = io.open("_tools/simtest2.lua", "rb"):read("a")
local head = src:match("^(.-)%-%- ==== TEST ====")
assert(head, "test marker not found")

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

-- Вертикальный подъём. level=true - контур держит ось вертикально,
-- level=false - все двигатели на 1.0, как в текущем коде.
local function climb(level, height, dt)
    local t0 = st.t
    while st.y < height and st.t - t0 < 60 do
        if level then
            -- Цель (0,0): ось тяги вертикально. Средняя тяга полная.
            steerToTilt(0, 0, 1.0)
        else
            setAll(1.0)
        end
        physics(dt)
    end
    return st.t - t0
end

local function flight(target, tilt0, yaw0, level, opts)
    reset(); K = opts.K or 0.027
    setAttitude(tilt0 or 0, yaw0 or 0)
    local dt = 0.02
    local trace, peak = {}, -44
    local phase = "climb1"
    local commitT, calibEnd
    local startT = st.t
    local lastLog = -100
    local every = opts.every or 10
    local vhAfterClimb = nil

    while st.t - startT < 400 do
        local vx, vy, vz = st.vx, st.vy, st.vz
        local yt = target.y or 70
        local dx, dz = target.x - st.x, target.z - st.z
        local dist = math.sqrt(dx * dx + dz * dz)
        local h = st.y - yt

        if phase == "climb1" then
            if level then steerToTilt(0, 0, 1.0) else setAll(1.0) end
            if st.y >= 160 then
                phase = "calib"; calibEnd = st.t + 3.5
                vhAfterClimb = math.sqrt(st.vx ^ 2 + st.vz ^ 2)
            end
        elseif phase == "calib" then
            if level then steerToTilt(0, 0, 1.0) else setAll(1.0) end
            local t = st.t - (calibEnd - 3.5)
            if t < 0.5 then setPower("front", 0.55)
            elseif t < 1.1 then setAll(1.0)
            elseif t < 1.6 then setPower("left", 0.55) end
            if st.t >= calibEnd then phase = "climb2" end
        elseif phase == "climb2" then
            if level then steerToTilt(0, 0, 1.0) else setAll(1.0) end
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
                return d, peak, trace, st.t - startT, vhAfterClimb
            end
        end

        physics(dt)
        if st.y > peak then peak = st.y end
        if st.t - startT - lastLog > every then
            lastLog = st.t - startT
            table.insert(trace, string.format("t=%5.1f pos=(%5.0f,%5.0f) y=%5.0f d=%5.0f vh=%5.1f %s",
                st.t - startT, st.x, st.z, st.y, dist, math.sqrt(vx * vx + vz * vz), phase))
        end
    end
    return math.sqrt((target.x - st.x) ^ 2 + (target.z - st.z) ^ 2), peak, trace, 400, vhAfterClimb
end
]]

local sim = assert(load(head .. harness .. "\nreturn flight, setAttitude\n"))()
local flight = sim

local function report(label, target, tilt, yaw, level, verbose)
    local d, peak, trace, t, vh = flight(target, tilt, yaw, level, { K = 0.027 })
    print(string.format("%-40s dist=%5.0f peak=%5.0f vh@160=%5.1f t=%5.1f",
        label, d, peak, vh or -1, t))
    if verbose then
        for _, l in ipairs(trace) do print("      " .. l) end
    end
end

print("=== СТАРТОВЫЙ НАКЛОН: слепой подъём против выровненного ===")
print("--- цель 400,200 (полёт 1) ---")
report("слепой, наклон 0", { x = 400, y = -50, z = 200 }, 0, 0, false)
report("слепой, наклон 0.114", { x = 400, y = -50, z = 200 }, 0.114, 0, false)
report("выровненный, наклон 0", { x = 400, y = -50, z = 200 }, 0, 0, true)
report("выровненный, наклон 0.114", { x = 400, y = -50, z = 200 }, 0.114, 0, true, true)
report("выровненный, наклон 0.114, yaw 1.5", { x = 400, y = -50, z = 200 }, 0.114, 1.5, true)

print("")
print("--- цель 4000,1000 (полёт 2) ---")
report("слепой, наклон 0.070", { x = 4000, y = -50, z = 1000 }, 0.070, 0, false)
report("выровненный, наклон 0.070", { x = 4000, y = -50, z = 1000 }, 0.070, 0, true, true)
report("выровненный, наклон 0.114, yaw 2", { x = 4000, y = -50, z = 1000 }, 0.114, 2.0, true)
