-- Дальность снаряда автопушки с учётом projectile_lifetime.
-- v0 = baseSpeed + speedIncreasePerBarrel * min(barrels, maxSpeedIncreases)
-- Интегратор игры: Верле, F = -drag*|v|*v_hat + (0,g,0), clamp drag<=|v|
local K    = 0.01
local G    = -0.025
local DRAG_LIMIT = true

local materials = {
    { name = "bronze",    base = 3, per = 1.5, maxInc = 3, life = 25, barrels = 5, spread = 2.5, red = 2.0 },
    { name = "cast_iron", base = 5, per = 2.0, maxInc = 2, life = 11, barrels = 3, spread = 1.5, red = 1.5 },
    { name = "example",   base = 5, per = 1.0, maxInc = 2, life = 30, barrels = 6, spread = 0.5, red = 0.5 },
    { name = "steel",     base = 3, per = 1.5, maxInc = 4, life = 60, barrels = 7, spread = 1.5, red = 1.5 },
}

local function simulate(v0, g, life, th)
    local px, py = 0.0, 0.0
    local vx, vy = v0 * math.cos(th), v0 * math.sin(th)
    local peak = 0.0
    for _ = 1, life do
        local sp = math.sqrt(vx * vx + vy * vy)
        local force = K * sp
        if DRAG_LIMIT then force = math.min(force, sp) end
        local fx, fy
        if sp > 1e-9 then
            fx = -(vx / sp) * force
            fy = -(vy / sp) * force + g
        else
            fx, fy = 0, g
        end
        local nx = px + vx + 0.5 * fx
        local ny = py + vy + 0.5 * fy
        vx, vy = vx + fx, vy + fy
        px, py = nx, ny
        if py > peak then peak = py end
    end
    return px, py, peak
end

print(string.format("drag=%.2f  g=%.3f", K, G))
print("material   barrels  v0     life  spread  range  drop   peak")
for _, m in ipairs(materials) do
    local inc = math.min(m.barrels, m.maxInc)
    local v0 = m.base + m.per * inc
    -- горизонтальный выстрел: максимальная дальность по X
    local rx, ry, peak = simulate(v0, G, m.life, 0)
    -- разброс: base_spread - barrels*spread_reduction_per_barrel, минимум 0.05
    local spread = math.max(m.spread - m.barrels * m.red, 0.05)
    print(string.format("%-10s %5d  %5.2f  %5d  %6.2f  %6.1f  %6.1f  %5.1f",
        m.name, m.barrels, v0, m.life, spread, rx, ry, peak))
end

print()
print("-- steel, разное число стволов (v0 растёт до 4-го сегмента)")
for b = 0, 7 do
    local inc = math.min(b, 4)
    local v0 = 3 + 1.5 * inc
    local rx, ry = simulate(v0, G, 60, 0)
    print(string.format("  barrels=%d  v0=%.2f  range=%.1f  drop=%.1f", b, v0, rx, ry))
end

print()
print("-- проверка: 3 сегмента стали -> v0")
print(string.format("  3 + 1.5*3 = %.2f  (измерено в t14/t16: 7.520 / 7.5116)", 3 + 1.5 * 3))
