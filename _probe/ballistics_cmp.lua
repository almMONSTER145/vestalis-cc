-- Сравнение двух интеграторов полёта снаряда flak_autocannon.
-- Игра (AbstractCannonProjectile.tick): Верле
--   pos += v + 0.5*F ; v += F,  F = -drag*v + (0,g,0)
-- Мод (CBCBallistics.estimateTofAndDrop): симпатический Эйлер
--   pos += v ; v += (0,g,0) ; v = applyDrag(v)   -- v *= (1-drag)
local V0     = 7.52
local DRAG   = 0.01
local GRAV   = -0.025
local PITCH  = 0.0      -- стрельба горизонтально, чтобы мерить чистый промах по Y

local function game()
    local px, py = 0.0, 0.0
    local vx, vy = V0 * math.cos(PITCH), V0 * math.sin(PITCH)
    local out = {}
    for t = 1, 400 do
        local fx, fy = -DRAG * vx, -DRAG * vy + GRAV
        px = px + vx + 0.5 * fx
        py = py + vy + 0.5 * fy
        vx = vx + fx
        vy = vy + fy
        out[t] = { x = px, y = py }
    end
    return out
end

local function mod()
    local px, py = 0.0, 0.0
    local vx, vy = V0 * math.cos(PITCH), V0 * math.sin(PITCH)
    local out = {}
    for t = 1, 400 do
        px = px + vx
        py = py + vy
        vy = vy + GRAV
        vx = vx * (1 - DRAG)
        vy = vy * (1 - DRAG)
        out[t] = { x = px, y = py }
    end
    return out
end

local g, m = game(), mod()

-- высота игры в момент, когда мод прошёл X блоков по горизонтали
local function yGameAt(x)
    for t = 1, #g - 1 do
        if g[t].x <= x and g[t + 1].x >= x then
            local k = (x - g[t].x) / (g[t + 1].x - g[t].x)
            return g[t].y + k * (g[t + 1].y - g[t].y), t
        end
    end
    return nil, nil
end

local function yModAt(x)
    for t = 1, #m - 1 do
        if m[t].x <= x and m[t + 1].x >= x then
            local k = (x - m[t].x) / (m[t + 1].x - m[t].x)
            return m[t].y + k * (m[t + 1].y - m[t].y), t
        end
    end
    return nil, nil
end

print(string.format("v0=%.3f drag=%.2f g=%.3f", V0, DRAG, GRAV))
print("range  y_game   y_mod    diff   ticks_game ticks_mod")
for _, x in ipairs({ 10, 20, 35, 50, 70, 100, 130, 160 }) do
    local yg, tg = yGameAt(x)
    local ym, tm = yModAt(x)
    if yg and ym then
        print(string.format("%5d  %7.3f  %7.3f  %+6.3f  %8d %8d", x, yg, ym, ym - yg, tg, tm))
    else
        print(string.format("%5d  вне досягаемости", x))
    end
end

-- полная дальность
print(string.format("max range game=%.1f mod=%.1f", g[#g].x, m[#m].x))
