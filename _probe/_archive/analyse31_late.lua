-- The scorer winds the target back to the moment the shell arrives:
--
--     px = actual.x - v.x * late
--
-- `late` is how much later than the arrival the scan was taken, and `v` is the
-- measured velocity. Both are estimates. If `late` is large and `v` is off,
-- the wind-back moves the scored point by a lot, and the far-range miss could
-- be an artefact of the scorer rather than a miss in the air.
--
-- Test: does |horiz| track |late| once the flight time is held fixed?

local PATH = [[C:\Users\sabir\AppData\Roaming\Vestalis\game data\CreateYans6\saves\Lua test\computercraft\computer\0\test_results.txt]]

local shots, rows = {}, {}
for line in io.lines(PATH) do
    local n, v, t1 = line:match("T30 shot (%d+) .-v=(%d+%.?%d*) cd=[%d%.]+ yaw=.-pitch=.-t=(%d+%.?%d*)")
    if n then
        shots[tonumber(n)] = { v = tonumber(v), t1 = tonumber(t1) }
    else
        local sn, err, hz, rng, late =
            line:match("T30 score (%d+) lead_err=(%d+%.?%d*) horiz=(%d+%.?%d*).-range=(%d+%.?%d*).-late=(-?%d+%.?%d*)")
        if sn then
            local s = shots[tonumber(sn)]
            if s then
                rows[#rows + 1] = { v = s.v, t1 = s.t1, e = tonumber(err),
                                    hz = math.abs(tonumber(hz)), r = tonumber(rng),
                                    late = tonumber(late) }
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

local moving = {}
for _, r in ipairs(rows) do
    if r.v >= 0.20 then moving[#moving + 1] = r end
end

print(("rows %d, moving %d"):format(#rows, #moving))

print("\n=== |horiz| by |late|, v >= 0.20 ===")
print(("%10s %4s %8s %8s"):format("|late|", "n", "med|h|", "mean|h|"))
for _, b in ipairs({ {0, 0.5}, {0.5, 1.5}, {1.5, 2.5}, {2.5, 4}, {4, 99} }) do
    local hz = {}
    for _, r in ipairs(moving) do
        if math.abs(r.late) >= b[1] and math.abs(r.late) < b[2] then hz[#hz + 1] = r.hz end
    end
    if #hz > 0 then
        local s = 0
        for _, x in ipairs(hz) do s = s + x end
        print(("%10s %4d %8.2f %8.2f"):format(("%.1f-%.1f"):format(b[1], math.min(b[2], 9)),
            #hz, median(hz), s / #hz))
    end
end

-- the same at short flight only, so range cannot explain the pattern
print("\n=== |horiz| by |late|, v >= 0.20 and flight 0-7 ===")
for _, b in ipairs({ {0, 0.5}, {0.5, 1.5}, {1.5, 2.5}, {2.5, 4}, {4, 99} }) do
    local hz = {}
    for _, r in ipairs(moving) do
        if r.t1 < 7 and math.abs(r.late) >= b[1] and math.abs(r.late) < b[2] then hz[#hz + 1] = r.hz end
    end
    if #hz > 0 then
        print(("  |late| %.1f-%.1f n=%3d med=%5.2f"):format(b[1], math.min(b[2], 9), #hz, median(hz)))
    end
end

-- how big is the wind-back itself, in blocks? that is the size of the error
-- the scorer could be injecting
print("\n=== wind-back size v*|late| ===")
local wb = {}
for _, r in ipairs(moving) do wb[#wb + 1] = r.v * math.abs(r.late) end
print(("  median %.2f blocks, mean %.2f"):format(median(wb),
    (function() local s = 0 for _, x in ipairs(wb) do s = s + x end return s / #wb end)()))

-- and the residual: the miss that would remain if the wind-back were exact,
-- i.e. |horiz| with the target left where the scan put it
print("\n=== does a lead error of one tick explain the rest? (v >= 0.20, flight 0-7) ===")
for _, b in ipairs({ {0, 0.5}, {0.5, 1.5}, {1.5, 2.5}, {2.5, 4} }) do
    local dt = {}
    for _, r in ipairs(moving) do
        if r.t1 < 7 and math.abs(r.late) >= b[1] and math.abs(r.late) < b[2] then
            dt[#dt + 1] = r.hz / r.v
        end
    end
    if #dt > 0 then
        print(("  |late| %.1f-%.1f: implied dt med=%.2f ticks"):format(b[1], b[2], median(dt)))
    end
end
