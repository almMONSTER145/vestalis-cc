-- Фаза 1 как удержание над точкой старта, а не выравнивание наклона.
--
-- Из логов 07.11: платформа стоит с наклоном 6.5 градусов, и за 8 секунд
-- подъёма это даёт 6 м/с боковой скорости - ракета уходит в 59 блоках от
-- старта ещё до начала наведения.
--
-- Выравнивать НАКЛОН контуром u_h не получается: при рыскании около 180
-- градусов ось u_h почти вырождена, член D перебивает P, и контур раскачивает
-- ракету вместо стабилизации (проверено: при yaw=3.1 наклон уходит с 0.114 до
-- 1.13 рад за 8 с).
--
-- Управлять СКОРОСТЬЮ такой проблемы не имеет: ошибка - вектор, а не проекция.
-- Виртуальная цель = точка старта, и работает уже проверенный закон:
--   vh_cmd = min(V_H_MAX, sqrt(2*A_BRAKE*dist)) к точке старта
-- При нулевом смещении команда нулевая; при наклоне платформы смещение растёт,
-- команда появляется и гасит его.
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

-- Удержание над точкой (x0,z0): та же тормозная кривая, но по смещению.
local function holdPoint(x0, z0, sec, kp, kd)
    local dt = 0.02
    local n = math.floor(sec / dt)
    local worst = 0
    for i = 1, n do
        local dx, dz = x0 - st.x, z0 - st.z
        local dist = math.sqrt(dx * dx + dz * dz)
        local ux, uz = 0, 0
        if dist > 0.01 then ux, uz = dx / dist, dz / dist end
        -- Команда скорости гасит смещение; ограничение то же, что в бусте.
        local vh = math.sqrt(2 * A_BRAKE * dist)
        if vh > 20 then vh = 20 end
        local wx, wz = ux * vh, uz * vh
        local dvx, dvz = wx - st.vx, wz - st.vz
        local dlen = math.sqrt(dvx * dvx + dvz * dvz)
        local aH = K_VH * dlen
        if aH > A_H_MAX then aH = A_H_MAX end
        local tx, tz = 0, 0
        if dlen > 1e-3 and aH > 1e-3 then
            local s = aH / math.sqrt(aH * aH + g * g)
            tx, tz = dvx / dlen * s, dvz / dlen * s
        end
        steerToTilt(tx, tz, 1.0)
        physics(dt)
        local vhNow = math.sqrt(st.vx ^ 2 + st.vz ^ 2)
        if vhNow > worst then worst = vhNow end
    end
    local ux, uy, uz = worldUp()
    local dx, dz = x0 - st.x, z0 - st.z
    return worst, math.sqrt(dx * dx + dz * dz), math.sqrt(ux ^ 2 + uz ^ 2)
end
]]

local holdPoint, reset, setAttitude = assert(load(head .. harness .. "\nreturn holdPoint, reset, setAttitude\n"))()

print("=== ФАЗА 1 КАК УДЕРЖАНИЕ НАД ТОЧКОЙ СТАРТА ===")
print("наклон yaw | худшая vh | смещение через 12 с | остаточный наклон")
local worstAll = 0
for _, tilt in ipairs({ 0.114, 0.20, 0.35 }) do
    for _, yaw in ipairs({ 0, 0.8, 1.6, 2.4, 3.1 }) do
        reset(); K = 0.027
        setAttitude(tilt, yaw)
        local vh, drift, uh = holdPoint(0, 0, 12)
        if vh > worstAll then worstAll = vh end
        print(string.format("%.3f  %.1f  | %8.2f  | %10.1f          | %.3f %s",
            tilt, yaw, vh, drift, uh, vh < 3 and drift < 15 and "OK" or ""))
    end
end
print("")
print(string.format("худшая боковая скорость за все случаи: %.2f м/с", worstAll))
