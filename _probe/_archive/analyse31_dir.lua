-- Is the miss along the direction of travel, or across it?
--
-- A lead that is a few ticks short leaves the aim behind the target, so the
-- error vector points along the target's velocity. A lead with the wrong
-- heading leaves it to the side, so the error is perpendicular. The t30 log
-- carries both the aim point and the scored target position, so the two can
-- be separated without a new run.

local PATH = [[C:\Users\sabir\AppData\Roaming\Vestalis\game data\CreateYans6\saves\Lua test\computercraft\computer\0\test_results.txt]]

local shots, rows = {}, {}
for line in io.lines(PATH) do
    local n, v, vx, vy, vz, t1 =
        line:match("T30 shot (%d+) .-v=(%d+%.?%d*) cd=[%d%.]+ yaw=.-pitch=.-t=(%d+%.?%d*) vmeas=%((%-?%d+%.?%d*),(%-?%d+%.?%d*),(%-?%d+%.?%d*)%)")
    if n then
        shots[tonumber(n)] = { v = tonumber(v), vx = tonumber(vx), vy = tonumber(vy),
                               vz = tonumber(vz), t1 = tonumber(t1) }
    else
        local sn, err, hz, ax, ay, az, px, py, pz =
            line:match("T30 score (%d+) lead_err=(%d+%.?%d*) horiz=(%d+%.?%d*).-aim=%((%-?%d+%.?%d*),(%-?%d+%.?%d*),(%-?%d+%.?%d*)%) actual=%((%-?%d+%.?%d*),(%-?%d+%.?%d*),(%-?%d+%.?%d*)%)")
        if sn then
            local s = shots[tonumber(sn)]
            if s then
                rows[#rows + 1] = {
                    v = s.v, t1 = s.t1, e = tonumber(err),
                    -- error vector, target minus aim
                    ex = tonumber(px) - tonumber(ax),
                    ey = tonumber(py) - tonumber(ay),
                    ez = tonumber(pz) - tonumber(az),
                    vx = s.vx, vz = s.vz,
                }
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

print(("rows %d"):format(#rows))

-- split the error into "along the velocity" and "across it"
local along, across, vert = {}, {}, {}
for _, r in ipairs(rows) do
    if r.v >= 0.15 then
        local sp = math.sqrt(r.vx * r.vx + r.vz * r.vz)
        if sp > 0.05 then
            local ux, uz = r.vx / sp, r.vz / sp
            local a = r.ex * ux + r.ez * uz
            local c = -r.ex * uz + r.ez * ux
            along[#along + 1] = a
            across[#across + 1] = c
            vert[#vert + 1] = r.ey
        end
    end
end

print(("\nmoving shots split by velocity: %d"):format(#along))
print(("along  the velocity: med=%6.2f mean=%6.2f  (positive = aim behind the target)"):format(
    median(along), mean(along)))
print(("across the velocity: med=%6.2f mean=%6.2f"):format(median(across), mean(across)))
print(("vertical           : med=%6.2f mean=%6.2f"):format(median(vert), mean(vert)))

local posAlong = 0
for _, a in ipairs(along) do if a > 0.3 then posAlong = posAlong + 1 end end
print(("aim clearly behind (>0.3): %d of %d (%d%%)"):format(
    posAlong, #along, math.floor(100 * posAlong / #along)))

-- the same by range: if a short lead is the cause, `along` grows with range
print("\n=== along / across by range, moving shots ===")
for _, b in ipairs({ {0, 25}, {25, 45}, {45, 65}, {65, 999} }) do
    local a, c = {}, {}
    for _, r in ipairs(rows) do
        if r.v >= 0.15 and r.t1 and r.t1 >= 0 then
            local rng = math.sqrt((r.ex) ^ 2 + (r.ez) ^ 2)
            -- reuse the range from the flight time band is not available here,
            -- so fall back to the horizontal size of the shot
        end
    end
end

-- instead: along vs flight time, which is what range really changes
print("=== along by flight time, moving shots ===")
for _, b in ipairs({ {0, 4}, {4, 7}, {7, 10}, {10, 99} }) do
    local a = {}
    for _, r in ipairs(rows) do
        if r.v >= 0.15 and r.t1 >= b[1] and r.t1 < b[2] then
            local sp = math.sqrt(r.vx * r.vx + r.vz * r.vz)
            if sp > 0.05 then
                a[#a + 1] = (r.ex * r.vx + r.ez * r.vz) / sp
            end
        end
    end
    if #a > 0 then
        print(("  flight %2d-%2d n=%3d along med=%6.2f mean=%6.2f"):format(
            b[1], math.min(b[2], 99), #a, median(a), mean(a)))
    end
end
