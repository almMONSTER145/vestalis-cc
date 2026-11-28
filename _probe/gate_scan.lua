-- Пересчёт t35 при разных MAX_FLIGHT: не процент, а попадания в секунду.
--
-- Процент попаданий обманчив (раздел 1 дока): он зависит от того, сколько
-- цель стояла. Сравнивать пороги можно только по hits/sec, потому что
-- порог меняет и число выстрелов.
--
-- Логика: выстрел с t > порога не состоялся бы. Значит из лога выбрасываем
-- такие выстрелы, считаем оставшиеся попадания и делим на время прогона.
local LOG = "t35_log.txt"
local DURATION = 90.0   -- секунд, t35 следит 90 с

local function num(line, key)
    return tonumber(line:match(key .. "=(-?[%d%.%-]+)"))
end

local shots = {}
for line in io.lines(LOG) do
    local n = line:match("T35 shot (%d+)")
    if n then
        shots[#shots + 1] = {
            n = tonumber(n),
            t = num(line, "t"),
            v = num(line, "v"),
            range = num(line, "range"),
        }
    end
    local m = line:match("T35 score (%d+)")
    if m then
        local d = line:match("lead_err=([%d%.]+)") or line:match("extrapolated_err=([%d%.]+)")
        if d then
            for _, s in ipairs(shots) do
                if s.n == tonumber(m) then s.err = tonumber(d) end
            end
        end
    end
end

-- второй проход: score может идти после своего shot, но не после следующего
local errs = {}
for line in io.lines(LOG) do
    local m = line:match("T35 score (%d+)")
    if m then
        local d = line:match("lead_err=([%d%.]+)") or line:match("extrapolated_err=([%d%.]+)")
        if d then errs[tonumber(m)] = tonumber(d) end
    end
end
for _, s in ipairs(shots) do s.err = errs[s.n] end

local total = #shots
print(("всего выстрелов: %d, за %.0f с"):format(total, DURATION))
print("")
print("порог  выстр  поп  %поп  поп/с   поп/с_по_всем   med")
print("-----  -----  ---  ----  -----   ------------   ----")

for _, gate in ipairs({ 3, 4, 4.5, 5, 5.5, 6, 6.5, 7, 8, 99 }) do
    local n, hit, errList = 0, 0, {}
    for _, s in ipairs(shots) do
        if s.t and s.t <= gate then
            n = n + 1
            if s.err then
                errList[#errList + 1] = s.err
                if s.err <= 0.6 then hit = hit + 1 end
            end
        end
    end
    if n > 0 then
        table.sort(errList)
        local med = errList[math.max(1, math.ceil(#errList / 2))] or 0
        local label = gate >= 99 and "без" or tostring(gate)
        print(("%5s  %5d  %3d  %4.0f%%  %5.2f   %5.2f          %5.2f"):format(
            label, n, hit, hit / n * 100,
            hit / DURATION,
            -- нормировка на то, что времени хватило бы на все проходы
            hit / DURATION * (n / total),
            med))
    end
end

print("")
print("-- отдельно: только стоячая цель (v<0.10)")
for _, gate in ipairs({ 5, 6, 7, 99 }) do
    local n, hit = 0, 0
    for _, s in ipairs(shots) do
        if s.t and s.t <= gate and (s.v or 1) < 0.10 then
            n = n + 1
            if s.err and s.err <= 0.6 then hit = hit + 1 end
        end
    end
    print(("  порог %-4s: выстр %3d, поп %3d (%.0f%%)"):format(
        gate >= 99 and "без" or tostring(gate), n, hit, n > 0 and hit / n * 100 or 0))
end
