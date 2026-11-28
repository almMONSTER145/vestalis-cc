-- Does the v-dependence survive a fixed range band? The t30 log mixes long
-- shots (which miss more anyway) with the collapse shots, so a raw v-vs-error
-- table can be reading range, not speed.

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

-- fixed range band, v down the side
local vbins = { {0, 0.10}, {0.10, 0.15}, {0.15, 0.20}, {0.20, 0.24}, {0.24, 0.30}, {0.30, 99} }
for _, rb in ipairs({ {0, 25}, {25, 45}, {45, 999} }) do
    print(("=== range %d-%d ==="):format(rb[1], math.min(rb[2], 999)))
    for _, b in ipairs(vbins) do
        local errs = {}
        for _, s in ipairs(scores) do
            if s.r >= rb[1] and s.r < rb[2] and s.v >= b[1] and s.v < b[2] then
                errs[#errs + 1] = s.e
            end
        end
        if #errs >= 3 then
            print(("  v %.2f-%.2f n=%3d med=%5.2f"):format(b[1], math.min(b[2], 99), #errs, median(errs)))
        end
    end
end

-- what a "no lead below X" rule would have done, measured as the error of the
-- shot actually taken vs the error of aiming at the raw track position. The
-- second number is only available where the log carries `none=`.
print()
local gain, lost, keep = 0, 0, 0
for _, thr in ipairs({ 0.10, 0.15, 0.20, 0.24 }) do
    gain, lost = 0, 0
    local sumA, sumN, n = 0, 0, 0
    for line in io.lines(PATH) do
        local sn, err, none = line:match("T30 score (%d+) lead_err=(%d+%.?%d*).-full=(%d+%.?%d*)")
        if not sn then
            sn, err, none = line:match("T30 score (%d+) lead_err=(%d+%.?%d*).-none=(%d+%.?%d*)")
        end
        if sn then
            local id = tonumber(sn)
            local v = shots[id]
            if v and v < thr and none then
                sumA = sumA + tonumber(err)
                sumN = sumN + tonumber(none)
                n = n + 1
            end
        end
    end
    if n > 0 then
        print(("no-lead below %.2f: n=%3d applied=%.2f none=%.2f"):format(thr, n, sumA / n, sumN / n))
    end
end
