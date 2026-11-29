-- Фаза 1: что делать со стартовым наклоном.
--
-- Факт из телеметрии 07.11 (оба полёта): при 100% тяги и БЕЗ управления
-- боковая скорость растёт с самого старта.
--   t=2.05 vx=-0.015  t=5.25 vx=-1.586  t=8.45 vx=-5.663   (0.9 м/с^2)
-- `calib upright tilt=0.114 rad` в логе: платформа стоит с наклоном 6.5 градусов,
-- и 6.74 * sin(0.114) = 0.77 м/с^2 сходится с наблюдаемым.
-- За 8 секунд подъёма это 6 м/с вбок и 59 блоков в стороне от старта - ещё до
-- того, как наведение вообще включилось.
--
-- Что проверяется здесь:
--   A. наивный подъём (как сейчас) - насколько уводит;
--   B. демпфирование боковой скорости - гасит ли причину;
--   C. удержание точки старта тормозной кривой - гасит ли следствие.
local src = io.open("_tools/simtest2.lua", "rb"):read("a")
local head = src:match("^(.-)%-%- ==== TEST ====")
assert(head, "marker not found")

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

-- Приводит ошибку (ex,ez) в горизонтальное ускорение, затем в наклон.
local function demand(ex, ez, gain)
    local len = math.sqrt(ex * ex + ez * ez)
    local a = gain * len
    if a > A_H_MAX then a = A_H_MAX end
    if len < 1e-4 or a < 1e-4 then return 0, 0 end
    local s = a / math.sqrt(a * a + g * g)
    return ex / len * s, ez / len * s
end

-- Режимы: "blind", "vel", "point".
local function run(mode, sec, gain)
    local dt = 0.02
    local n = math.floor(sec / dt)
    local worstVh, lateSum, lateN = 0, 0, 0
    local x0, z0 = st.x, st.z
    for i = 1, n do
        local tx, tz = 0, 0
        if mode == "vel" then
            tx, tz = demand(-st.vx, -st.vz, gain)
        elseif mode == "point" then
            -- тормозная кривая от точки старта, как в бусте
            local dx, dz = x0 - st.x, z0 - st.z
            local d = math.sqrt(dx * dx + dz * dz)
            local vh = math.sqrt(2 * A_BRAKE * d)
            if vh > 20 then vh = 20 end
            local ux, uz = 0, 0
            if d > 0.05 then ux, uz = dx / d, dz / d end
            tx, tz = demand(ux * vh - st.vx, uz * vh - st.vz, gain)
        end
        steerToTilt(tx, tz, 1.0)
        physics(dt)
        local vh = math.sqrt(st.vx ^ 2 + st.vz ^ 2)
        if vh > worstVh then worstVh = vh end
        if i > n * 0.6 then lateSum = lateSum + vh; lateN = lateN + 1 end
    end
    local drift = math.sqrt((st.x - x0) ^ 2 + (st.z - z0) ^ 2)
    return worstVh, lateSum / math.max(1, lateN), drift, st.y
end
]]

local run, reset, setAttitude = assert(load(head .. harness ..
    "\nreturn run, reset, setAttitude\n"))()

print("=== ФАЗА 1, 14 СЕКУНД, наклон 0.114 рад ===")
print("режим  усил | худшая vh | vh в конце | снос | высота")
for _, mode in ipairs({ "blind", "vel", "point" }) do
    for _, gain in ipairs({ 0.15, 0.3, 0.6 }) do
        local worstAll, lateAll, driftAll, yEnd = 0, 0, 0, 0
        for _, yaw in ipairs({ 0, 1.6, 3.1 }) do
            reset(); K = 0.027
            setAttitude(0.114, yaw)
            local w, l, d, y = run(mode, 14, gain)
            if w > worstAll then worstAll = w end
            if l > lateAll then lateAll = l end
            if d > driftAll then driftAll = d end
            yEnd = y
        end
        print(string.format("%-6s %.2f | %9.2f | %10.2f | %4.0f | %5.0f %s",
            mode, gain, worstAll, lateAll, driftAll, yEnd,
            (lateAll < 1.5 and driftAll < 20) and "OK" or ""))
    end
end
