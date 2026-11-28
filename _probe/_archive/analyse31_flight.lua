-- Why does the horizontal miss grow with range while the vertical one does
-- not? A constant-speed lead is exact for a target that keeps its heading, so
-- the growth must come from the target changing heading during the flight.
--
-- The test: at a fixed speed, is the miss proportional to the flight time?
-- If it is, the heading is not stable and no lead built on the last two scans
-- can fix it. If it is not, the lead itself is wrong.

local PATH = [[C:\Users\sabir\AppData\Roaming\Vestalis\game data\CreateYans6\saves\Lua test\computercraft\computer\0\test_results.txt]]

local shots, rows = {}, {}
for line in io.lines(PATH) do
    local n, v, t1 = line:match("T30 shot (%d+) .-v=(%d+%.?%d*) cd=[%d%.]+ yaw=.-pitch=.-t=(%d+%.?%d*)")
    if not n then
        n, v = line:match("T30 shot (%d+) .-v=(%d+%.?%d*)")
    end
    if n then
        shots[tonumber(n)] = { v = tonumber(v), t1 = tonumber(t1) }
    else
        local sn, err, hz, rng =
            line:match("T30 score (%d+) lead_err=(%d+%.?%d*) horiz=(%d+%.?%d*).-range=(%d+%.?%d*)")
        if sn then
            local s = shots[tonumber(sn)]
            if s then
                rows[#rows + 1] = { v = s.v, t1 = s.t1, e = tonumber(err),
                                    hz = math.abs(tonumber(hz)), r = tonumber(rng) }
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

local haveT = 0
for _, r in ipairs(rows) do if r.t1 then haveT = haveT + 1 end end
print(("rows %d, with flight time %d"):format(#rows, haveT))

-- moving shots only: a standing target has no lead to get wrong
local moving = {}
for _, r in ipairs(rows) do
    if r.v >= 0.20 and r.t1 then moving[#moving + 1] = r end
end
print(("moving shots with flight time: %d"):format(#moving))

print("\n=== |horiz| by flight time, v >= 0.20 ===")
print(("%10s %4s %8s %8s %8s"):format("flight", "n", "med|h|", "mean|h|", "med|h|/t"))
for _, b in ipairs({ {0, 4}, {4, 7}, {7, 10}, {10, 13}, {13, 99} }) do
    local hz, ratio = {}, {}
    for _, r in ipairs(moving) do
        if r.t1 >= b[1] and r.t1 < b[2] then
            hz[#hz + 1] = r.hz
            ratio[#ratio + 1] = r.hz / r.t1
        end
    end
    if #hz > 0 then
        print(("%10s %4d %8.2f %8.2f %8.3f")
            :format(("%d-%d"):format(b[1], math.min(b[2], 99)), #hz,
                median(hz), (function() local s = 0 for _, x in ipairs(hz) do s = s + x end return s / #hz end)(),
                median(ratio)))
    end
end

-- the same, split by speed, to see whether a faster target misses more at the
-- same flight time (which would point at the lead, not at the heading)
print("\n=== med|horiz| at flight 7-13, by speed ===")
for _, b in ipairs({ {0.20, 0.24}, {0.24, 0.28}, {0.28, 0.33}, {0.33, 0.45}, {0.45, 99} }) do
    local hz = {}
    for _, r in ipairs(moving) do
        if r.t1 >= 7 and r.t1 < 13 and r.v >= b[1] and r.v < b[2] then hz[#hz + 1] = r.hz end
    end
    if #hz >= 3 then
        print(("  v %.2f-%.2f n=%3d med=%5.2f"):format(b[1], math.min(b[2], 99), #hz, median(hz)))
    end
end

-- how much of the miss a fixed time offset would explain: if the lead were
-- short by dt ticks, the miss is v*dt, so dt = |h| / v
print("\n=== implied lead shortfall dt = |h| / v, v >= 0.20 ===")
for _, b in ipairs({ {0, 25}, {25, 45}, {45, 65}, {65, 999} }) do
    local dt = {}
    for _, r in ipairs(moving) do
        if r.r >= b[1] and r.r < b[2] then dt[#dt + 1] = r.hz / r.v end
    end
    if #dt > 0 then
        print(("  range %3d-%3d n=%3d med dt=%.2f ticks"):format(
            b[1], math.min(b[2], 999), #dt, median(dt)))
    end
end
