-- Разбор реального полёта: t,alt из присланного telem.csv.
-- Считает ускорение по участкам, средний расход, тягу и делает выводы.

local RAW = [[
3.00,-54.00,,0.000,1.000,3990.0
4.05,-40.00,,13.333,1.000,4000.0
5.10,-20.00,,19.048,1.000,4000.0
6.15,6.00,,24.762,1.000,3990.0
7.20,33.00,,25.714,1.000,3990.0
8.25,73.00,,38.095,1.000,3990.0
9.30,102.00,,27.619,1.000,3990.0
10.35,141.00,,37.143,1.000,3990.0
11.40,182.00,,39.048,1.000,3990.0
13.05,228.00,,27.879,0.875,4000.0
13.90,228.00,,0.000,1.000,3990.0
16.35,409.00,,73.878,0.875,3990.0
17.20,409.00,,0.000,1.000,3990.0
19.05,551.00,,76.757,1.000,4000.0
20.30,551.00,,0.000,0.775,3990.0
21.15,593.00,,49.412,1.000,3994.0
22.40,593.00,,0.000,0.775,3998.0
23.25,613.00,,23.529,1.000,3990.0
24.50,613.00,,0.000,0.775,3990.0
25.35,736.00,,144.706,1.000,3996.0
26.60,736.00,,0.000,0.775,4000.0
27.45,763.00,,31.765,1.000,3990.0
28.70,763.00,,0.000,0.775,3998.0
29.55,721.00,,-49.412,1.000,4000.0
30.80,721.00,,0.000,0.775,3990.0
31.65,587.00,,-157.647,1.000,3994.0
32.90,587.00,,0.000,0.775,3998.0
33.75,377.00,,-247.059,1.000,3990.0
35.00,377.00,,0.000,0.775,3990.0
35.85,149.00,,-268.235,1.000,3996.0
37.10,149.00,,0.000,0.775,4000.0
37.95,-51.00,,-235.294,1.000,3990.0
39.20,-51.00,,0.000,0.775,3997.0
40.05,-57.00,,-7.059,1.000,4000.0
]]

local samples = {}
for line in RAW:gmatch("[^\n]+") do
    local t, alt, th, fuel = line:match("([%d%.]+),([%-%d%.]+),,([%d%.]+),([%d%.]+)")
    if t then
        samples[#samples + 1] = {
            t = tonumber(t), alt = tonumber(alt),
            th = tonumber(th), fuel = tonumber(fuel)
        }
    end
end

print(string.format("rows=%d", #samples))

-- Только участки с ростом высоты (набор высоты), между соседними точками.
print("")
print("  dt    dAlt    v_avg   a_avg   th")
local ascent = {}
for i = 2, #samples do
    local a, b = samples[i - 1], samples[i]
    local dt = b.t - a.t
    local dAlt = b.alt - a.alt
    if dt > 0.2 and dAlt > 0 then
        local v = dAlt / dt
        -- ускорение как разница средних скоростей между участками
        ascent[#ascent + 1] = { dt = dt, dAlt = dAlt, v = v, t = a.t, th = b.th }
    end
end

for i = 2, #ascent do
    local p, c = ascent[i - 1], ascent[i]
    local dt = (c.t + c.dt / 2) - (p.t + p.dt / 2)
    local acc = (c.v - p.v) / dt
    print(string.format("%5.2f %7.1f %7.2f %7.2f  %.3f", dt, c.dAlt, c.v, acc, c.th))
end

-- Общий набор высоты: от старта до максимума
local first, peak = samples[1], samples[1]
for _, s in ipairs(samples) do
    if s.alt > peak.alt then peak = s end
end
print("")
print(string.format("start  t=%.2f alt=%.1f", first.t, first.alt))
print(string.format("peak   t=%.2f alt=%.1f", peak.t, peak.alt))
print(string.format("climb  %.1f m in %.2f s", peak.alt - first.alt, peak.t - first.t))

-- Расход: минимальное и максимальное показание за полёт
local fmin, fmax = math.huge, -math.huge
for _, s in ipairs(samples) do
    if s.fuel < fmin then fmin = s.fuel end
    if s.fuel > fmax then fmax = s.fuel end
end
print("")
print(string.format("fuel min=%.1f max=%.1f", fmin, fmax))

-- Расход на участке 100%: от t=3 до t=11.4
local function fuelAt(tq)
    for i = 2, #samples do
        if samples[i].t >= tq then
            local a, b = samples[i - 1], samples[i]
            local k = (tq - a.t) / (b.t - a.t)
            return a.fuel + (b.fuel - a.fuel) * k
        end
    end
    return samples[#samples].fuel
end
local f1, f2 = fuelAt(3.0), fuelAt(11.4)
print(string.format("full-throttle window 3.0..11.4s: %.1f -> %.1f mB", f1, f2))

-- Свободное падение в конце: 37.95 -> 40.05
print("")
print("fall segment:")
for i = 2, #samples do
    local a, b = samples[i - 1], samples[i]
    if a.t >= 27.4 then
        local dt = b.t - a.t
        if dt > 0.2 then
            print(string.format("  t=%5.2f alt=%7.1f  v=%8.2f m/s", b.t, b.alt, (b.alt - a.alt) / dt))
        end
    end
end
