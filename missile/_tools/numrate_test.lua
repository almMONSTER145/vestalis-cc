-- Численная производная u_h вместо (w x u).
--
-- Замер из теста angvel_test: формула проекта d(u_h)/dt = (w x u)_xz точна
-- ровно тогда, когда w и u в ОДНОЙ системе отсчёта. При повороте корпуса
-- предсказание расходится с фактом на 144-200%, и контур наклона начинает
-- работать против себя: при yaw~pi наклон 0.114 рад уходил в 1.13 за 8 с.
--
-- Какая система у Sable, из кода не видно, и угадывать нельзя. Численная
-- производная u_h этого вопроса не задаёт: u_h измеряется из кватерниона,
-- значит её производная - просто разность двух замеров.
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

-- Состояние производной между тактами.
local prevUx, prevUz, prevT = nil, nil, nil
local function resetRate()
    prevUx, prevUz, prevT = nil, nil, nil
end
local function tiltRateNumeric()
    local ux, uy, uz = worldUp()
    local t = st.t
    local rx, rz = 0, 0
    if prevUx and prevT then
        local dt = t - prevT
        if dt > 1e-6 then rx, rz = (ux - prevUx) / dt, (uz - prevUz) / dt end
    end
    prevUx, prevUz, prevT = ux, uz, t
    return rx, rz
end

-- Один шаг контура наклона. numeric=true - численная производная,
-- false - формула (w x u) из проекта.
local function tiltStep(tx, tz, base, numeric)
    local ux0, uy0, uz0 = worldUp()
    local rx, rz
    if numeric then
        rx, rz = tiltRateNumeric()
    else
        local wx, wy, wz = subAngVel()
        rx = (wy or 0) * uz0 - (wz or 0) * uy0
        rz = (wx or 0) * uy0 - (wy or 0) * ux0
    end
    local ex, ez = tx - ux0, tz - uz0
    local elen = math.sqrt(ex * ex + ez * ez)
    if elen > SIN_MAX then ex, ez = ex / elen * SIN_MAX, ez / elen * SIN_MAX end
    local ux = (ex * TILT_KP - rx * TILT_KD) / TILT_SCALE
    local uz = (ez * TILT_KP - rz * TILT_KD) / TILT_SCALE
    ux = math.max(-1, math.min(1, ux))
    uz = math.max(-1, math.min(1, uz))
    local fx, fy, fz = bodyAxis("Z")
    local lx, ly, lz = bodyAxis("X")
    local function axisLean(dx, dy, dz)
        local dot = dx * ux0 + dy * uy0 + dz * uz0
        local px, pz = dx - ux0 * dot, dz - uz0 * dot
        local l = math.sqrt(px * px + pz * pz)
        if l < 1e-3 then return 0, 0 end
        return px / l, pz / l
    end
    local ax, az = axisLean(fx, fy, fz)
    local bx, bz = axisLean(lx, ly, lz)
    local wantFB = (ux * ax + uz * az) * TILT_AUTHORITY
    local wantLR = (ux * bx + uz * bz) * TILT_AUTHORITY
    local function cl(v) return math.max(0, math.min(1, v)) end
    setPower("front", cl(base - math.max(0, wantFB)))
    setPower("back",  cl(base - math.max(0, -wantFB)))
    setPower("left",  cl(base - math.max(0, wantLR)))
    setPower("right", cl(base - math.max(0, -wantLR)))
end

-- Подъём с удержанием оси тяги вертикально.
local function level(tilt, yaw, sec, numeric)
    reset(); K = 0.027
    setAttitude(tilt, yaw)
    resetRate()
    local dt = 0.02
    local n = math.floor(sec / dt)
    local worst = 0
    for i = 1, n do
        tiltStep(0, 0, 1.0, numeric)
        physics(dt)
        local vh = math.sqrt(st.vx ^ 2 + st.vz ^ 2)
        if vh > worst then worst = vh end
    end
    local ux, uy, uz = worldUp()
    return worst, math.sqrt(ux ^ 2 + uz ^ 2), st.y
end
]]

local level = assert(load(head .. harness .. "\nreturn level\n"))()

print("=== ПОДЪЁМ С ВЫРАВНИВАНИЕМ: 10 СЕКУНД ===")
print("наклон yaw | (w x u) vh | числ. vh | (w x u) наклон | числ. наклон")
for _, tilt in ipairs({ 0.114, 0.25 }) do
    for _, yaw in ipairs({ 0, 0.8, 1.6, 2.4, 3.1 }) do
        local vhOld, uhOld = level(tilt, yaw, 10, false)
        local vhNew, uhNew = level(tilt, yaw, 10, true)
        print(string.format("%.3f  %.1f  | %10.2f | %8.2f | %14.3f | %.3f %s",
            tilt, yaw, vhOld, vhNew, uhOld, uhNew,
            (vhNew < 3 and uhNew < 0.12) and "OK" or "FAIL"))
    end
end
