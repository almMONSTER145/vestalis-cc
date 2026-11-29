-- Подбор контура тангажа для выравнивания в фазе 1.
--
-- Из отладки: при наклоне 0.114 рад выравнивание сходится при yaw=0
-- (u -> (0,1,0)), но расходится при yaw=1.5 и yaw=3.0. Причина - член D
-- (TILT_KD) в формулировке u_h: пока наклон мал, |u_h| = sin(tilt) = 0.11,
-- а скорость изменения u_h при 0.1 рад/с тоже ~0.1, поэтому KD*rx
-- (2.6*0.1 = 0.26) перебивает KP*e (1.8*0.11 = 0.2) и команда меняет знак
-- раньше, чем наклон успевает убраться. Остаётся медленный дрейф.
--
-- Перебираю KP, KD, SCALE, AUTHORITY и требую сходимости при всех yaw.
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

-- Подъём с выравниванием: цель (0,0), полная средняя тяга.
-- Возвращает боковую скорость и остаточный наклон через sec секунд.
local function level(tilt, yaw, sec)
    reset(); K = 0.027
    setAttitude(tilt, yaw)
    local n = math.floor(sec / 0.02)
    for i = 1, n do
        steerToTilt(0, 0, 1.0)
        physics(0.02)
    end
    local ux, uy, uz = worldUp()
    return math.sqrt(st.vx ^ 2 + st.vz ^ 2), math.sqrt(ux ^ 2 + uz ^ 2), st.y
end
]]

local function build(kp, kd, scale, auth)
    local code = head
    code = code:gsub("local TILT_KP = [%d%.]+", "local TILT_KP = " .. kp)
    code = code:gsub("local TILT_KD = [%d%.]+", "local TILT_KD = " .. kd)
    code = code:gsub("local TILT_SCALE = [%d%.]+", "local TILT_SCALE = " .. scale)
    code = code:gsub("local TILT_AUTHORITY = [%d%.]+", "local TILT_AUTHORITY = " .. auth)
    return assert(load(code .. harness .. "\nreturn level\n"))()
end

local yaws = { 0, 0.8, 1.6, 2.4, 3.1 }
print("KP    KD    SCALE AUTH  | vh по yaw (8 с)                  | макс |u_h| | итог")
local best, bestScore = nil, 1e18
for _, kp in ipairs({ 1.8, 3.0 }) do
    for _, kd in ipairs({ 2.6, 1.2, 0.6, 0.3 }) do
        for _, scale in ipairs({ 2.2, 1.2 }) do
            for _, auth in ipairs({ 0.85, 0.55 }) do
                local level = build(kp, kd, scale, auth)
                local parts, worst, worstUh = {}, 0, 0
                for _, yaw in ipairs(yaws) do
                    local vh, uh = level(0.114, yaw, 8)
                    parts[#parts + 1] = string.format("%5.1f", vh)
                    if vh > worst then worst = vh end
                    if uh > worstUh then worstUh = uh end
                end
                print(string.format("%.1f  %.1f  %.1f   %.2f  | %s | %5.1f  | %.3f %s",
                    kp, kd, scale, auth, table.concat(parts, " "), worst, worstUh,
                    worst < 1.5 and "OK" or ""))
                if worst < bestScore then
                    bestScore = worst
                    best = { kp = kp, kd = kd, scale = scale, auth = auth, worst = worst }
                end
            end
        end
    end
end
print("")
print(string.format("лучший: KP=%.1f KD=%.1f SCALE=%.1f AUTH=%.2f -> худшая vh=%.2f м/с за 8 с",
    best.kp, best.kd, best.scale, best.auth, best.worst))
