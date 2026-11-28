-- Проверка фактического наведения create_radar 0.4.9.4.
--
-- Угол считается НЕ симуляцией, а аналитической формулой линейного
-- сопротивления (CannonTargeting.calculateProjectileYatX). Байткод:
--   t = ln(1 - k*x/(v0*cos(th)))                      // БЕЗ деления на k
--   y = x*tan(th) + x*G/(k*v0*cos(th)) + G*t/(k*k)     // G = |gravity|
-- и решается BrentSolver-ом по th в [-90, 90] с шагом 1 градус.
--
-- ВАЖНО: в формулу передаётся Math.abs(gravity), т.е. +0.025.
-- При этом два гравитационных члена имеют противоположные знаки и
-- сокращаются до точного решения -g*x/(k*v0*cos) + (g/k)*t_true.
--
-- Игра (AbstractCannonProjectile.tick) — Верле с g = -0.025.
--
-- Вопрос: насколько промахивается снаряд, если угол взят из аналитики.
local V0 = 7.52
local K  = 0.01
local G  = -0.025            -- для интегратора игры
local GA = math.abs(G)       -- в формулу мода идёт модуль

local function yAnalytic(x, th)
    local c = math.cos(th)
    if c <= 1e-9 then return nil end
    local arg = 1 - K * x / (V0 * c)
    if arg <= 0 then return nil end
    local t = math.log(arg)
    return x * math.tan(th) + x * GA / (K * V0 * c) + GA * t / (K * K)
end

local function solvePitch(x, yT)
    local roots = {}
    local prevTh, prevF
    for th = -89, 89 do
        local y = yAnalytic(x, math.rad(th))
        if y then
            local f = y - yT
            if prevF and prevF * f < 0 then
                local a, b, fa = prevTh, th, prevF
                for _ = 1, 60 do
                    local m = (a + b) / 2
                    local ym = yAnalytic(x, math.rad(m))
                    local fm = (ym or 1e9) - yT
                    if fa * fm <= 0 then b = m else a, fa = m, fm end
                end
                roots[#roots + 1] = (a + b) / 2
            end
            prevTh, prevF = th, f
        end
    end
    return roots
end

local function gameY(x, th)
    local px, py = 0.0, 0.0
    local vx, vy = V0 * math.cos(th), V0 * math.sin(th)
    for _ = 1, 900 do
        local fx, fy = -K * vx, -K * vy + G
        local nx = px + vx + 0.5 * fx
        local ny = py + vy + 0.5 * fy
        vx, vy = vx + fx, vy + fy
        if px <= x and nx >= x and nx ~= px then
            local s = (x - px) / (nx - px)
            return py + s * (ny - py)
        end
        px, py = nx, ny
        if ny < -300 then return nil end
    end
    return nil
end

-- то же, но интегратор мода (полуэйлер) - чтобы видеть, где он врёт по времени
local function modTicks(x, th)
    local px, py = 0.0, 0.0
    local vx, vy = V0 * math.cos(th), V0 * math.sin(th)
    for t = 1, 900 do
        px = px + vx
        py = py + vy
        vy = vy + G
        vx = vx * (1 - K)
        vy = vy * (1 - K)
        if px >= x then return t end
    end
    return nil
end

local function gameTicks(x, th)
    local px, py = 0.0, 0.0
    local vx, vy = V0 * math.cos(th), V0 * math.sin(th)
    for t = 1, 900 do
        local fx, fy = -K * vx, -K * vy + G
        local nx = px + vx + 0.5 * fx
        px, py = nx, py + vy + 0.5 * fy
        vx, vy = vx + fx, vy + fy
        if px >= x then return t end
    end
    return nil
end

print(string.format("v0=%.3f  drag=%.3f  g=%.3f", V0, K, G))
print("dist  pitch_flat   miss_Y      miss_%   t_mod  t_game  dt")
for _, x in ipairs({ 10, 20, 35, 50, 70, 100, 130, 160, 200 }) do
    local roots = solvePitch(x, 0.0)
    if #roots == 0 then
        print(string.format("%4d  net resheniya", x))
    else
        local th = roots[1]
        local m = gameY(x, math.rad(th))
        local tm = modTicks(x, math.rad(th))
        local tg = gameTicks(x, math.rad(th))
        print(string.format("%4d  %10.2f  %+9.3f  %+7.2f%%  %5s  %6s  %s",
            x, th, m and (m - 0.0) or 0/0, m and ((m) / x * 100) or 0/0,
            tostring(tm or "-"), tostring(tg or "-"),
            (tm and tg) and string.format("%+d", tm - tg) or "-"))
    end
end
