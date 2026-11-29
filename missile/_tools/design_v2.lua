-- Расчёт новой конструкции: 4 двигателя + бак 3x3x1 (72 000 mB) + до 80 фугасов.
-- Цель: понять массу, TWR и запас топлива ДО постройки.

local G = 11.0

print("=== НОВАЯ КОНСТРУКЦИЯ ===")
print("")
print("Послойно снизу вверх:")
print("  1. Ender-модем")
print("  2. Компьютер")
print("  3. 4 двигателя по бокам от компьютера")
print("  4. Бак 3x3x1 = 9 блоков x 8000 mB = 72 000 mB")
print("  5. Корпус с фугасами, до 80 штук")
print("  6. Стабилизаторы-паруса по 4 сторонам")
print("")

-- Масса из прошлого замера
local M_OLD = 123.0
print(string.format("Масса прошлой ракеты: %.1f кг", M_OLD))
print("")

-- Прирост от топлива
local FUEL_MB = 72000
-- Плотность: 1000 mB = 1 ведро. Масса ведра в Sable неизвестна,
-- но прошлый бак 4000 mB входил в 123 кг. Считаем, что топливо
-- не влияет на массу в физике Sable (жидкости обычно не имеют веса).
print(string.format("Топливо: %d mB (было 4000)", FUEL_MB))
print("Предположение: жидкость не даёт массы (проверить замером)")
print("")

-- Тяга из замера
local A_MEAS = 3.93
local thrustN = M_OLD * (A_MEAS + G)
local thrustPerEngine = thrustN / 4
print("=== ТЯГА (из замера полёта) ===")
print(string.format("Ускорение @100%%: %.2f м/с^2", A_MEAS))
print(string.format("Тяга суммарная:  %.0f Н = %.3f кН", thrustN, thrustN / 1000))
print(string.format("На двигатель:    %.0f Н = %.3f кН", thrustPerEngine, thrustPerEngine / 1000))
print("")

-- TWR при разных массах
print("=== TWR ПРИ РАЗНЫХ МАССАХ ===")
print("масса   вес      тяга    TWR    a_вверх")
for _, m in ipairs({ 123, 150, 200, 250, 300, 400, 500 }) do
    local weight = m * G
    local twr = thrustN / weight
    local a = (thrustN - weight) / m
    print(string.format("%5d  %7.0f  %7.0f  %5.2f  %6.2f",
        m, weight, thrustN, twr, a))
end
print("")

-- Сколько двигателей нужно для TWR 3
print("=== СКОЛЬКО ДВИГАТЕЛЕЙ НУЖНО ===")
for _, m in ipairs({ 123, 200, 300 }) do
    local need = 3 * m * G
    local engines = math.ceil(need / thrustPerEngine)
    print(string.format("масса %d кг: для TWR 3 нужно %.0f Н = %d двигателей",
        m, need, engines))
end
print("")

-- Запас топлива
print("=== ЗАПАС ТОПЛИВА ===")
local BURN_100 = 80   -- mB/s из конфига, 4 двигателя
for _, n in ipairs({ 4, 6, 8 }) do
    local burn = 20 * n
    local endurance = FUEL_MB / burn
    print(string.format("%d двигателей: %d mB/с -> %.0f с (%.1f мин)",
        n, burn, endurance, endurance / 60))
end
print("")

-- Сколько нужно на полёт до 1000 м
print("=== ТОПЛИВО НА ПОДЪЁМ ===")
print("Прошлый полёт: 817 м за 24.45 с, израсходовано ~0 mB (не измерили)")
print("По конфигу 80 mB/с x 24.45 с = ~1956 mB")
print(string.format("При баке %d mB запас: %.1f таких подъёмов", FUEL_MB, FUEL_MB / 1956))
print("")

-- Масса фугасов
print("=== ФУГАСЫ ===")
print("До 80 штук. Масса одного фугаса неизвестна.")
for _, mf in ipairs({ 1, 2, 5 }) do
    for _, n in ipairs({ 40, 80 }) do
        print(string.format("  %d фугасов x %d кг = %d кг", n, mf, n * mf))
    end
end
print("")
print("Если фугас 1 кг и их 80: +80 кг к базовым 123 = 203 кг")
print(string.format("TWR при 203 кг: %.2f", thrustN / (203 * G)))
print("")
print("ВЫВОД: при 4 двигателях TWR упадёт ниже 1.2. Нужно 8+ двигателей,")
print("либо лёгкое топливо (kerosene 230/90 даёт x2.3 по расходу,")
print("но не по тяге), либо меньше фугасов.")
