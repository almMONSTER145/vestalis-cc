-- Does the applied lead actually beat no lead in the real log? The t30 score
-- line carries both numbers for the same shot, so this needs no new run.
--
-- `full=` in the t30 line is a copy of `lead_err`; the no-lead variant is
-- `none=`.

local PATH = [[C:\Users\sabir\AppData\Roaming\Vestalis\game data\CreateYans6\saves\Lua test\computercraft\computer\0\test_results.txt]]

local shots, rows = {}, {}
for line in io.lines(PATH) do
    local n, v = line:match("T30 shot (%d+) .-v=(%d+%.?%d*)")
    if n then
        shots[tonumber(n)] = tonumber(v)
    else
        local sn, err, rng, none =
            line:match("T30 score (%d+) lead_err=(%d+%.?%d*).-range=(%d+%.?%d*).-none=(%d+%.?%d*)")
        if sn then
            local id = tonumber(sn)
            if shots[id] then
                rows[#rows + 1] = { v = shots[id], e = tonumber(err), n0 = tonumber(none), r = tonumber(rng) }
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

print(("scored with both variants: %d"):format(#rows))

local function report(label, sel)
    local a, n, winA, winN = {}, {}, 0, 0
    for _, r in ipairs(rows) do
        if sel(r) then
            a[#a + 1] = r.e
            n[#n + 1] = r.n0
            if r.e < r.n0 then winA = winA + 1 elseif r.n0 < r.e then winN = winN + 1 end
        end
    end
    if #a == 0 then return end
    print(("%-22s n=%3d applied med=%5.2f mean=%5.2f | none med=%5.2f mean=%5.2f | lead better %3d%% (%d/%d)")
        :format(label, #a, median(a), mean(a), median(n), mean(n),
            math.floor(100 * winA / #a), winA, #a))
end

print("\n=== all shots ===")
report("everything", function() return true end)

print("\n=== by measured speed ===")
for _, b in ipairs({ {0, 0.10}, {0.10, 0.15}, {0.15, 0.20}, {0.20, 0.24}, {0.24, 0.30}, {0.30, 99} }) do
    report(("%.2f-%.2f"):format(b[1], math.min(b[2], 99), b[1]),
        function(r) return r.v >= b[1] and r.v < b[2] end)
end

print("\n=== by range ===")
for _, b in ipairs({ {0, 25}, {25, 45}, {45, 65}, {65, 999} }) do
    report(("range %d-%d"):format(b[1], math.min(b[2], 999)),
        function(r) return r.r >= b[1] and r.r < b[2] end)
end

print("\n=== by range, only v >= 0.20 (moving) ===")
for _, b in ipairs({ {0, 25}, {25, 45}, {45, 999} }) do
    report(("range %d-%d"):format(b[1], math.min(b[2], 999)),
        function(r) return r.r >= b[1] and r.r < b[2] and r.v >= 0.20 end)
end
