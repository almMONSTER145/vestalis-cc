-- Re-scores the t31 log at any lead fraction without a new run.
--
--   aim      - the point the gun was pointed at, which is scale 1.0
--   vmeas    - the measured velocity the lead was built from
--   t, age, lag - the three parts of the lead time
--   actual   - where the target really was when the shell should have landed
--
-- so any fraction s aims at  aim + (s - 1) * v * lead, and the best s is the
-- projection of (actual - aim) on the lead vector.

local PATH = [[C:\Users\sabir\AppData\Roaming\Vestalis\game data\CreateYans6\saves\Lua test\computercraft\computer\0\test_results.txt]]

local function num(line, key)
    local s = line:match(key .. "=(%-?%d+%.?%d*)")
    return s and tonumber(s) or nil
end

local function vec(line, key)
    local a, b, c = line:match(key .. "=%((%-?%d+%.?%d*),(%-?%d+%.?%d*),(%-?%d+%.?%d*)%)")
    if not a then return nil end
    return { x = tonumber(a), y = tonumber(b), z = tonumber(c) }
end

local shots, rows = {}, {}
for line in io.lines(PATH) do
    local n = line:match("T31 shot (%d+)")
    if n then
        local s = {
            r = num(line, "range"), age = num(line, "age"), lag = num(line, "lag"),
            v = num(line, "v"), t1 = num(line, "t"),
            coll = line:match("collapse=(%a+)") == "true",
        }
        s.vm = vec(line, "vmeas")
        s.aim = vec(line, "aim")
        if s.vm and s.aim then shots[tonumber(n)] = s end
    else
        local sn = line:match("T31 score (%d+)")
        if sn then
            local s = shots[tonumber(sn)]
            local p = vec(line, "actual")
            if s and p then
                rows[#rows + 1] = { s = s, p = p, e = num(line, "lead_err") }
            end
        end
    end
end

local function median(t)
    if #t == 0 then return 0 end
    local c = {}
    for i = 1, #t do c[i] = t[i] end
    table.sort(c)
    local m = math.floor(#c / 2)
    if #c % 2 == 1 then return c[m + 1] end
    return (c[m] + c[m + 1]) / 2
end

local function mean(t)
    if #t == 0 then return 0 end
    local s = 0
    for i = 1, #t do s = s + t[i] end
    return s / #t
end

local HIT = 0.30
local function inHit(t)
    local c = 0
    for i = 1, #t do if t[i] <= HIT then c = c + 1 end end
    return c
end

print(("re-scored rows: %d of %d shots"):format(#rows, (function()
    local c = 0 for _ in pairs(shots) do c = c + 1 end return c end)()))

local worst = 0
for _, r in ipairs(rows) do
    local d = math.sqrt((r.p.x - r.s.aim.x) ^ 2 + (r.p.y - r.s.aim.y) ^ 2 + (r.p.z - r.s.aim.z) ^ 2)
    worst = math.max(worst, math.abs(d - r.e))
end
print(("sanity: max |recomputed(s=1) - logged| = %.3f"):format(worst))

local function leadOf(s) return (s.t1 or 0) + (s.age or 0) + (s.lag or 0) end

local function scoreAt(scale, sel)
    local e = {}
    for _, r in ipairs(rows) do
        local s = r.s
        if sel(s) then
            local L = leadOf(s)
            local ax = s.aim.x + (scale - 1) * s.vm.x * L
            local az = s.aim.z + (scale - 1) * s.vm.z * L
            e[#e + 1] = math.sqrt((r.p.x - ax) ^ 2 + (r.p.y - s.aim.y) ^ 2 + (r.p.z - az) ^ 2)
        end
    end
    return e
end

print("\n=== best single lead fraction, moving shots (v >= 0.10) ===")
print(("%6s %8s %8s %8s %6s"):format("s", "median", "mean", "inHit%", "n"))
for _, sc in ipairs({ 0.0, 0.25, 0.4, 0.5, 0.6, 0.7, 0.75, 0.8, 0.9, 1.0, 1.1, 1.25 }) do
    local e = scoreAt(sc, function(s) return s.v >= 0.10 end)
    if #e > 0 then
        print(("%6.2f %8.2f %8.2f %7.0f%% %6d"):format(sc, median(e), mean(e),
            100 * inHit(e) / #e, #e))
    end
end

print("\n=== same, but only shots that were NOT collapsed ===")
for _, sc in ipairs({ 0.0, 0.5, 0.7, 0.8, 0.9, 1.0, 1.1 }) do
    local e = scoreAt(sc, function(s) return s.v >= 0.10 and not s.coll end)
    if #e > 0 then
        print(("%6.2f med=%5.2f mean=%5.2f inHit=%3.0f%% n=%d"):format(sc, median(e),
            mean(e), 100 * inHit(e) / #e, #e))
    end
end

print("\n=== per-shot best fraction, by range ===")
for _, b in ipairs({ {0, 30}, {30, 45}, {45, 60}, {60, 75}, {75, 999} }) do
    local fr = {}
    for _, r in ipairs(rows) do
        local s = r.s
        if s.v >= 0.10 and s.r >= b[1] and s.r < b[2] then
            local L = leadOf(s)
            local lx, lz = s.vm.x * L, s.vm.z * L
            local len2 = lx * lx + lz * lz
            if len2 > 0.04 then
                fr[#fr + 1] = 1 + ((r.p.x - s.aim.x) * lx + (r.p.z - s.aim.z) * lz) / len2
            end
        end
    end
    if #fr > 0 then
        print(("range %3d-%3d n=%3d best s med=%5.2f mean=%5.2f"):format(
            b[1], math.min(b[2], 999), #fr, median(fr), mean(fr)))
    end
end

print("\n=== how many shots have an impossible speed ===")
for _, cap in ipairs({ 0.45, 0.42, 0.40, 0.35 }) do
    local dropped = 0
    for _, r in ipairs(rows) do if r.s.v > cap then dropped = dropped + 1 end end
    print(("cap %.2f: %d of %d (%.0f%%)"):format(cap, dropped, #rows, 100 * dropped / #rows))
end

print("\n=== hold fire beyond a range limit ===")
for _, lim in ipairs({ 999, 90, 80, 70, 60, 50, 45 }) do
    local e, kept = {}, 0
    for _, r in ipairs(rows) do
        if r.s.r <= lim then e[#e + 1] = r.e kept = kept + 1 end
    end
    if #e > 0 then
        print(("limit %3d: kept %3d/%d med=%5.2f mean=%5.2f inHit=%d (%.0f%%)")
            :format(lim, kept, #rows, median(e), mean(e), inHit(e), 100 * inHit(e) / #e))
    end
end
