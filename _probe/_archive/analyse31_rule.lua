-- Two questions on the t30 log:
--
--  1. What does the collapse rule actually buy, scored on the same shots?
--  2. Why does the lead stop helping past 45 blocks - is it horizontal or
--     vertical error that grows there?

local PATH = [[C:\Users\sabir\AppData\Roaming\Vestalis\game data\CreateYans6\saves\Lua test\computercraft\computer\0\test_results.txt]]

local shots, rows = {}, {}
for line in io.lines(PATH) do
    local n, v = line:match("T30 shot (%d+) .-v=(%d+%.?%d*)")
    if n then
        shots[tonumber(n)] = tonumber(v)
    else
        local sn, err, hz, vt, rng, none =
            line:match("T30 score (%d+) lead_err=(%d+%.?%d*) horiz=(%d+%.?%d*) vert=(-?%d+%.?%d*).-range=(%d+%.?%d*).-none=(%d+%.?%d*)")
        if sn then
            local id = tonumber(sn)
            if shots[id] then
                rows[#rows + 1] = { v = shots[id], e = tonumber(err), hz = tonumber(hz),
                                    vt = tonumber(vt), r = tonumber(rng), n0 = tonumber(none) }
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

-- the player hitbox is 0.6 wide, so a horizontal miss under 0.3 can still hit
local HIT = 0.30
local function inHit(t) local c = 0 for i = 1, #t do if t[i] <= HIT then c = c + 1 end end return c end

print(("rows: %d"):format(#rows))

print("\n=== the collapse rule, scored on the same shots ===")
local rule, applied, none = {}, {}, {}
for _, r in ipairs(rows) do
    applied[#applied + 1] = r.e
    none[#none + 1] = r.n0
    rule[#rule + 1] = (r.v < 0.10) and r.n0 or r.e
end
print(("applied   med=%5.2f mean=%5.2f  inHit=%3d/%3d (%2d%%)")
    :format(median(applied), mean(applied), inHit(applied), #applied,
        math.floor(100 * inHit(applied) / #applied)))
print(("none      med=%5.2f mean=%5.2f  inHit=%3d/%3d (%2d%%)")
    :format(median(none), mean(none), inHit(none), #none,
        math.floor(100 * inHit(none) / #none)))
print(("collapse  med=%5.2f mean=%5.2f  inHit=%3d/%3d (%2d%%)")
    :format(median(rule), mean(rule), inHit(rule), #rule,
        math.floor(100 * inHit(rule) / #rule)))

-- and what the log's own numbers say the switch touches
local switched, better, worse = 0, 0, 0
for _, r in ipairs(rows) do
    if r.v < 0.10 then
        switched = switched + 1
        if r.n0 < r.e then better = better + 1 elseif r.e < r.n0 then worse = worse + 1 end
    end
end
print(("switched shots: %d, no-lead better on %d, lead better on %d"):format(switched, better, worse))

print("\n=== horizontal vs vertical error by range ===")
print(("%12s %4s %8s %8s %8s %8s"):format("range", "n", "med|h|", "mean|h|", "med|v|", "mean|v|"))
for _, b in ipairs({ {0, 25}, {25, 45}, {45, 65}, {65, 999} }) do
    local hz, vt = {}, {}
    for _, r in ipairs(rows) do
        if r.r >= b[1] and r.r < b[2] then
            hz[#hz + 1] = math.abs(r.hz)
            vt[#vt + 1] = math.abs(r.vt)
        end
    end
    if #hz > 0 then
        print(("%12s %4d %8.2f %8.2f %8.2f %8.2f")
            :format(("%d-%d"):format(b[1], math.min(b[2], 999)), #hz,
                median(hz), mean(hz), median(vt), mean(vt)))
    end
end

print("\n=== is the far error lead-related? (only v >= 0.20) ===")
for _, b in ipairs({ {0, 25}, {25, 45}, {45, 65}, {65, 999} }) do
    local hz, vv = {}, {}
    for _, r in ipairs(rows) do
        if r.v >= 0.20 and r.r >= b[1] and r.r < b[2] then
            hz[#hz + 1] = math.abs(r.hz)
            vv[#vv + 1] = r.v
        end
    end
    if #hz > 0 then
        print(("%12s n=%3d med|h|=%5.2f  vmed=%.2f"):format(
            ("%d-%d"):format(b[1], math.min(b[2], 999)), #hz, median(hz), median(vv)))
    end
end
