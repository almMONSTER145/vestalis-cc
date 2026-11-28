-- Reads the t30 log and asks one question: does the miss grow as the measured
-- speed falls? If it does, the collapse threshold has data behind it.

local PATH = [[C:\Users\sabir\AppData\Roaming\Vestalis\game data\CreateYans6\saves\Lua test\computercraft\computer\0\test_results.txt]]

local shots, scores = {}, {}
for line in io.lines(PATH) do
    local n, v = line:match("T30 shot (%d+) .-v=(%d+%.?%d*)")
    if n then
        shots[tonumber(n)] = tonumber(v)
    else
        local sn, err, rng = line:match("T30 score (%d+) lead_err=(%d+%.?%d*).-range=(%d+%.?%d*)")
        if sn then
            local id = tonumber(sn)
            if shots[id] then
                scores[#scores + 1] = { v = shots[id], e = tonumber(err), r = tonumber(rng) }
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

print(("scored: %d"):format(#scores))
print(("%14s %4s %7s %7s %6s"):format("v bin", "n", "median", "mean", ">1.0"))

local bins = { {0, 0.10}, {0.10, 0.15}, {0.15, 0.20}, {0.20, 0.24}, {0.24, 0.30}, {0.30, 99} }
for _, b in ipairs(bins) do
    local lo, hi = b[1], b[2]
    local errs, over = {}, 0
    for _, s in ipairs(scores) do
        if s.v >= lo and s.v < hi then
            errs[#errs + 1] = s.e
            if s.e > 1.0 then over = over + 1 end
        end
    end
    print(("%14s %4d %7.2f %7.2f %6d"):format(("%.2f-%.2f"):format(lo, hi),
        #errs, median(errs), mean(errs), over))
end

print()
for _, thr in ipairs({ 0.10, 0.13, 0.15, 0.18, 0.20 }) do
    local lo, hi = {}, {}
    for _, s in ipairs(scores) do
        if s.v < thr then lo[#lo + 1] = s.e else hi[#hi + 1] = s.e end
    end
    if #lo > 0 and #hi > 0 then
        print(("thr=%.2f: below n=%3d med=%5.2f | above n=%3d med=%5.2f")
            :format(thr, #lo, median(lo), #hi, median(hi)))
    end
end

print()
local rbins = { {0, 20}, {20, 40}, {40, 60}, {60, 999} }
for _, b in ipairs(rbins) do
    local errs = {}
    for _, s in ipairs(scores) do
        if s.v >= 0.10 and s.r >= b[1] and s.r < b[2] then errs[#errs + 1] = s.e end
    end
    if #errs > 0 then
        print(("range %3d-%3d: n=%3d med=%5.2f mean=%5.2f")
            :format(b[1], math.min(b[2], 999), #errs, median(errs), mean(errs)))
    end
end
