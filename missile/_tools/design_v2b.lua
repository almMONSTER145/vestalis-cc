-- Пересчёт под реальную массу 99.5 кг (com.txt от 06.11)

local G = 11.0
local M = 99.5
local THRUST_N = 1836     -- 4 двигателя, из замера полёта

print("=== КОНСТРУКЦИЯ v2, масса 99.5 кг ===")
print("")
print(string.format("масса:    %.1f кг (было 123.0, стало легче на %.1f)", M, 123.0 - M))
print(string.format("вес:      %.1f Н", M * G))
print(string.format("тяга:     %.0f Н (4 двигателя)", THRUST_N))
print("")

local twr = THRUST_N / (M * G)
local acc = (THRUST_N - M * G) / M
print(string.format("TWR:      %.2f : 1", twr))
print(string.format("ускорение %.2f м/с^2 вверх", acc))
print("")

-- Сравнение с прошлым полётом
print("=== СРАВНЕНИЕ С ПРОШЛЫМ ПОЛЁТОМ ===")
print(string.format("прошлый: 123.0 кг, TWR 1.36, 3.93 м/с^2, 817 м за 24.5 с"))
print(string.format("новый:    %.1f кг, TWR %.2f, %.2f м/с^2", M, twr, acc))
print("")
local ratio = acc / 3.93
print(string.format("ускорение выросло в %.2f раза", ratio))
print(string.format("потолок за то же время: %.0f м вместо 817", 817 * ratio))
print("")

-- Время до 1000 м
local function timeTo(h, a)
    return math.sqrt(2 * h / a)
end
print("=== ВРЕМЯ ПОДЪЁМА ===")
for _, h in ipairs({ 400, 800, 1000, 2000 }) do
    local t = timeTo(h, acc)
    print(string.format("до %4d м: %5.1f с", h, t))
end
print("")

-- Топливо
print("=== ТОПЛИВО ===")
local FUEL = 72000
local burn = 80
print(string.format("бак %d mB, расход %d mB/с (4 двигателя)", FUEL, burn))
print(string.format("время работы: %.0f с (%.1f мин)", FUEL / burn, FUEL / burn / 60))
print("")

-- Сколько двигателей для TWR 3
print("=== ДЛЯ TWR 3 ===")
local perEngine = THRUST_N / 4
local need = 3 * M * G
print(string.format("нужно тяги: %.0f Н", need))
print(string.format("двигателей: %.1f -> %d штук", need / perEngine, math.ceil(need / perEngine)))
print("")

print("=== ВЫВОД ===")
print("Летит. TWR 1.68 — рабочий, но медленный разгон.")
print("Для оружия хочется TWR 3+, то есть 8-9 двигателей.")
print("Но и при 4 полёт будет в 1.9 раза быстрее прошлого.")
