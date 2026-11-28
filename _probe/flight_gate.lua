-- Сколько выстрелов t35 было заблокировано порогом MAX_FLIGHT=7,
-- и можно ли было по ним стрелять.
--
-- t35 пишет строку только по состоявшимся выстрелам, а заблокированные
-- считает счётчиком flight=360. Восстановить их по одной строке нельзя.
-- Но можно проверить главное: каково РАСПРЕДЕЛЕНИЕ времени полёта (t=)
-- у состоявшихся выстрелов и насколько порог 7 отсекает то, что всё равно
-- промахивалось.
local LOG = "t35_log.txt"

local function num(line, key)
    return tonumber(line:match(key .. "=(-?[%d%.%-]+)"))
end
local function vec(line, key)
    local s = line:match(key .. "=%(([^%)]*)%)")
    if not s then return nil end
    local a, b, c = s:match("([^,]+),([^,]+),([^,]+)")
    return tonumber(a), tonumber(b), tonumber(c)
end

local shots, scores = {}, {}
for line in io.lines(LOG) do
    local n = line:match("T35 shot (%d+)")
    if n then
        shots[#shots + 1] = {
            n = tonumber(n),
            range = num(line, "range"),
            age = num(line, "age"),
            v = num(line, "v"),
            t = num(line, "t"),
            collapse = line:match("collapse=(%a+)"),
        }
    end
    local m = line:match("T35 score (%d+)")
    if m then
        local d = line:match("lead_err=([%d%.]+)") or line:match("extrapolated_err=([%d%.]+)")
        if d then scores[tonumber(m)] = tonumber(d) end
    end
end

print(("выстрелов: %d, оценено: %d"):format(#shots, (function()
    local c = 0 for _ in pairs(scores) do c = c + 1 end return c end)()))

-- распределение времени полёта
table.sort(shots, function(a, b) return (a.t or 0) < (b.t or 0) end)
print("\n-- распределение t (время полёта, тики)")
local buckets = { [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0, [6] = 0, [7] = 0, [99] = 0 }
for _, s in ipairs(shots) do
    local t = s.t or 0
    local b = math.ceil(t)
    if b > 7 then b = 99 end
    if b < 1 then b = 1 end
    buckets[b] = buckets[b] + 1
end
for i = 1, 7 do
    print(("  t<=%d : %3d"):format(i, buckets[i]))
end
print(("  t>7   : %3d"):format(buckets[99]))

-- точность по времени полёта: растёт ли промах с t?
print("\n-- промах против времени полёта")
local bands = { {0, 2}, {2, 3}, {3, 4}, {4, 5}, {5, 6}, {6, 7}, {7, 99} }
for _, b in ipairs(bands) do
    local errs = {}
    for _, s in ipairs(shots) do
        local e = scores[s.n]
        if e and s.t and s.t >= b[1] and s.t < b[2] then errs[#errs + 1] = e end
    end
    if #errs > 0 then
        table.sort(errs)
        local med = errs[math.max(1, math.ceil(#errs / 2))]
        local hit = 0
        for _, e in ipairs(errs) do if e <= 0.6 then hit = hit + 1 end end
        print(("  t %d-%d : n=%3d  med=%5.2f  hit<=0.6: %d (%.0f%%)"):format(
            b[1], b[2], #errs, med, hit, hit / #errs * 100))
    end
end

-- сколько выстрелов шло по стоячей цели и с каким t
print("\n-- стоячая цель (v<0.10) и время полёта")
local still, stillFar = 0, 0
for _, s in ipairs(shots) do
    if (s.v or 1) < 0.10 then
        still = still + 1
        if (s.t or 0) > 7 then stillFar = stillFar + 1 end
    end
end
print(("  стоячих: %d, из них t>7: %d"):format(still, stillFar))

-- сколько состоявшихся выстрелов имели t>7 (должно быть 0 при MAX_FLIGHT=7)
local over = 0
for _, s in ipairs(shots) do if (s.t or 0) > 7 then over = over + 1 end end
print(("\n  выстрелов с t>7 в логе: %d (порог работает)"):format(over))
