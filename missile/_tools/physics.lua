-- Расчёт физики ракеты из реального полёта + калибровка CoM.

local G = 11.0          -- aero.getGravity(), м/с^2 (замерено ранее)
local MASS = 123.0      -- sublevel.getMass(), кг

print("=== ФИЗИКА ПО ТЕЛЕМЕТРИИ ===")
print("")

-- Стабильные участки набора высоты, 100% тяги, до калибровки.
-- Из telem.csv: v_avg по участкам.
local seg = {
    { v = 13.333, t = 4.05 },
    { v = 19.048, t = 5.10 },
    { v = 24.762, t = 6.15 },
    { v = 25.714, t = 7.20 },
    { v = 38.095, t = 8.25 },
    { v = 27.619, t = 9.30 },
    { v = 37.143, t = 10.35 },
    { v = 39.048, t = 11.40 },
}

-- Первые три участка самые чистые (до шума калибровки)
local acc = {}
for i = 2, 4 do
    local a, b = seg[i - 1], seg[i]
    local dt = b.t - a.t
    acc[#acc + 1] = (b.v - a.v) / dt
end

local sum, n = 0, 0
for _, a in ipairs(acc) do sum = sum + a; n = n + 1 end
local aMeas = sum / n

print(string.format("ускорение на 100%%: %.2f м/с^2 (по %d участкам)", aMeas, n))
print(string.format("гравитация:        %.2f м/с^2", G))
print(string.format("тяга даёт:         %.2f м/с^2 (a + g)", aMeas + G))
print("")

local forceN = MASS * (aMeas + G)
print(string.format("масса:             %.1f кг", MASS))
print(string.format("суммарная тяга:    %.0f Н = %.3f кН", forceN, forceN / 1000))
print(string.format("на двигатель (4):  %.0f Н = %.3f кН", forceN / 4, forceN / 4000))
print("")

local twr = (aMeas + G) / G
print(string.format("TWR:               %.2f : 1", twr))
print("")

-- Сравнение с показанием API
local apiKN = 586.667
print("=== СВЕРКА С API ===")
print(string.format("getCurrentThrustKN @100%% = %.3f", apiKN))
print(string.format("если это Ньютоны:  %.3f кН на двигатель", apiKN / 1000))
print(string.format("суммарно:          %.3f кН", apiKN * 4 / 1000))
print(string.format("ожидаемое a:       %.2f м/с^2", apiKN * 4 / 1000 * 1000 / MASS - G))
print(string.format("замерено:          %.2f м/с^2", aMeas))
print("")
print(string.format("расхождение:       x%.2f", (apiKN * 4 / MASS - G) / aMeas))
print("")

-- Расход
print("=== РАСХОД ===")
local fuelStart, fuelEnd = 4000.0, 4000.0
local tStart, tEnd = 3.0, 40.05
print(string.format("топливо: %.0f mB, за %.2f с полёта", fuelStart, tEnd - tStart))
print(string.format("видимый расход: %.3f mB/с", (fuelStart - fuelEnd) / (tEnd - tStart)))
print(string.format("заявлено конфигом: 80 mB/с (4 x 20)"))
print(string.format("=> чтение топлива не отражает реальный расход"))
print("")

-- Дальность/скорость
print("=== ПОЛЁТ ===")
local climbM, climbS = 817.0, 24.45
print(string.format("подъём: %.0f м за %.2f с", climbM, climbS))
print(string.format("средняя скорость набора: %.1f м/с", climbM / climbS))
print(string.format("теоретический потолок при a=%.2f: %.0f м за %.1f с",
    aMeas, 0.5 * aMeas * climbS * climbS, climbS))
print("")

-- CoM калибровка
print("=== CoM КАЛИБРОВКА ===")
local m1, y1 = 123.000, 133.371443
local m2, y2 = 123.500, 133.400304
local mMarker, yMarker = 0.500, 140.500022

local mBlock = m2 - m1
local yBlock = (y2 * m2 - y1 * m1) / mBlock

print(string.format("масса без блока:   %.3f кг, CoM.y = %.4f", m1, y1))
print(string.format("масса с блоком:    %.3f кг, CoM.y = %.4f", m2, y2))
print(string.format("масса блока:       %.3f кг", mBlock))
print("")
print(string.format("вычислено y блока: %.4f", yBlock))
print(string.format("MARKER сообщает:   %.4f", yMarker))
print(string.format("сходимость:        %.4f", math.abs(yBlock - yMarker)))
print("")

-- Блок поставлен на высоте 16 (по словам пользователя)
local markerWorldY = 16.0
local scale = (yMarker - y1) / (markerWorldY - (yMarker - y1) - markerWorldY)
-- проще: предполагаем 1:1
local comWorldY = markerWorldY - (yMarker - y1)
print(string.format("если блок на высоте %.1f, масштаб 1:1:", markerWorldY))
print(string.format("  CoM ракеты на высоте %.2f блоков", comWorldY))
print(string.format("  высота ракеты 15 блоков -> CoM на %.1f%% высоты", comWorldY / 15 * 100))
