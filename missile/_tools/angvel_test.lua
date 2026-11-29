-- В КАКОЙ СИСТЕМЕ SABLE ОТДАЁТ УГЛОВУЮ СКОРОСТЬ.
--
-- Это не академический вопрос. tiltRate() считает d(u_h)/dt = (w x u)_xz,
-- то есть трактует w как МИРОВОЙ вектор. Если Sable отдаёт ТЕЛЕСНЫЙ, то при
-- повёрнутом корпусе проекция неверна, и член D в контуре наклона работает
-- против P. Ровно это видно в модели: при yaw=0 наклон гасится, при yaw~pi
-- расходится (0.114 -> 1.13 рад за 8 с).
--
-- Проверка, которая не требует доверия к модели: численная производная u_h.
-- u_h измеряется из кватерниона, значит du_h/dt берётся разностью двух замеров
-- и НЕ зависит от того, в какой системе w. Если она расходится с (w x u)_xz,
-- значит трактовка w неверна.
--
-- Второй результат: контур с численной производной должен гасить наклон при
-- ЛЮБОМ рыскании. Это и есть то, что нужно фазе 1.
local src = io.open("_tools/simtest2.lua", "rb"):read("a")
local head = src:match("^(.-)%-%- ==== TEST ====")
assert(head, "marker not found")

-- Вариант модели, где getAngularVelocity отдаёт ТЕЛЕСНУЮ угловую скорость,
-- как это делают физические движки на основе Bullet/Rapier.
local bodyMode = head:gsub(
    "local function subAngVel%(%) return st%.wx, st%.wy, st%.wz end",
    [[
local function subAngVel()
    -- Телесная проекция мирового w: w_body = R^T w_world.
    local bx, by, bz = bodyAxis("X")
    local cx, cy, cz = bodyAxis("Y")
    local dx, dy, dz = bodyAxis("Z")
    return st.wx * bx + st.wy * by + st.wz * bz,
           st.wx * cx + st.wy * cy + st.wz * cz,
           st.wx * dx + st.wy * dy + st.wz * dz
end
]])

local harness = [[
-- Формула из проекта: d(u_h)/dt = (w x u)_xz, w трактуется как МИРОВОЙ.
local function tiltRateProject()
    local wx, wy, wz = subAngVel()
    local ux, uy, uz = worldUp()
    wx, wy, wz = wx or 0, wy or 0, wz or 0
    ux, uy, uz = ux or 0, uy or 1, uz or 0
    return wy * uz - wz * uy, wx * uy - wy * ux
end

local function setAttitude(tilt, yaw)
    local ax, ay, az, aw = math.sin(tilt / 2), 0, 0, math.cos(tilt / 2)
    local bx, by, bz, bw = 0, math.sin(yaw / 2), 0, math.cos(yaw / 2)
    st.qx = bw * ax + bx * aw + by * az - bz * ay
    st.qy = bw * ay - bx * az + by * aw + bz * ax
    st.qz = bw * az + bx * ay - by * ax + bz * aw
    st.qw = bw * aw - bx * ax - by * ay - bz * az
    st.wx, st.wy, st.wz = 0, 0, 0
end

-- Сравнение предсказания с фактическим изменением u_h.
local function compareRate(tilt, yaw)
    reset(); K = 0.027
    setAttitude(tilt, yaw)
    st.wx, st.wy, st.wz = 0.3, 0.0, -0.2
    local u0x, _, u0z = worldUp()
    local px, pz = tiltRateProject()
    local dt = 0.001
    physics(dt)
    local u1x, _, u1z = worldUp()
    local nx, nz = (u1x - u0x) / dt, (u1z - u0z) / dt
    return px, pz, nx, nz
end

-- Численная производная u_h как замена tiltRate.
local prevUx, prevUz, prevT = nil, nil, nil
local function tiltRateNumeric()
    local ux, uz = currentTiltVec()
    local t = st.t
    local rx, rz = 0, 0
    if prevUx and prevT then
        local dt = t - prevT
        if dt > 1e-6 then rx, rz = (ux - prevUx) / dt, (uz - prevUz) / dt end
    end
    prevUx, prevUz, prevT = ux, uz, t
    return rx, rz
end

-- Контур наклона на численной производной, всё остальное как в проекте.
local function levelNumeric(tilt, yaw, sec)
    reset(); K = 0.027
    setAttitude(tilt, yaw)
    prevUx, prevUz, prevT = nil, nil, nil
    local dt = 0.02
    local n = math.floor(sec / dt)
    local worst = 0
    for i = 1, n do
        local ux0, uy0, uz0 = worldUp()
        local rx, rz = tiltRateNumeric()
        local ex, ez = -ux0, -uz0
        local elen = math.sqrt(ex * ex + ez * ez)
        if elen > SIN_MAX then ex, ez = ex / elen * SIN_MAX, ez / elen * SIN_MAX end
        local ux = (ex * TILT_KP - rx * TILT_KD) / TILT_SCALE
        local uz = (ez * TILT_KP - rz * TILT_KD) / TILT_SCALE
        ux = math.max(-1, math.min(1, ux))
        uz = math.max(-1, math.min(1, uz))
        -- те же оси, что в tiltToPowers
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
        setPower("front", cl(1 - math.max(0, wantFB)))
        setPower("back",  cl(1 - math.max(0, -wantFB)))
        setPower("left",  cl(1 - math.max(0, wantLR)))
        setPower("right", cl(1 - math.max(0, -wantLR)))
        physics(dt)
        local vh = math.sqrt(st.vx ^ 2 + st.vz ^ 2)
        if vh > worst then worst = vh end
    end
    local ux, uy, uz = worldUp()
    return worst, math.sqrt(ux ^ 2 + uz ^ 2), st.y
end
]]

local yaws = { 0, 0.8, 1.6, 2.4, 3.1 }

print("=== 1. ЧТО ПРЕДСКАЗЫВАЕТ tiltRate ПРОТИВ ФАКТА ===")
print("(если модель отдаёт телесную w, предсказание разойдётся с фактом при yaw~pi)")
for _, mode in ipairs({ { "мировая w", head }, { "телесная w", bodyMode } }) do
    print("--- модель: " .. mode[1] .. " ---")
    local f = assert(load(mode[2] .. harness .. "\nreturn compareRate\n"))()
    for _, yaw in ipairs({ 0, 1.6, 3.1 }) do
        local px, pz, nx, nz = f(0.114, yaw)
        local err = math.sqrt((px - nx) ^ 2 + (pz - nz) ^ 2)
        local mag = math.sqrt(nx * nx + nz * nz)
        print(string.format("  yaw=%.1f  предсказано=(%7.4f,%7.4f)  факт=(%7.4f,%7.4f)  ошибка=%.4f (%.0f%% от %.4f)",
            yaw, px, pz, nx, nz, err, mag > 1e-9 and err / mag * 100 or 0, mag))
    end
end

print("")
print("=== 2. КОНТУР НА ЧИСЛЕННОЙ ПРОИЗВОДНОЙ ===")
print("наклон yaw | худшая vh | остаточный наклон")
for _, tilt in ipairs({ 0.114, 0.25 }) do
    for _, yaw in ipairs(yaws) do
        local f = assert(load(head .. harness .. "\nreturn levelNumeric\n"))()
        local vh, uh = f(tilt, yaw, 10)
        print(string.format("%.3f  %.1f  | %8.2f  | %.3f %s", tilt, yaw, vh, uh,
            vh < 3 and uh < 0.15 and "OK" or ""))
    end
end
