-- Is height-vs-pitch monotonic on [-60, hi]? Where is the peak?
-- If the bisection range crosses the peak, it can converge to the high arc,
-- which is what produced one wild shot in 80.

local V0, DRAG, GRAV = 7.520, 0.01, 0.025

local function tickPlane(pitchDeg, R)
    local rp = math.rad(pitchDeg)
    local hPrev, yPrev = 0, 0
    local vh = V0 * math.cos(rp)
    local vy = V0 * math.sin(rp)
    for t = 1, 400 do
        local h = hPrev + vh * (1 - 0.5 * DRAG)
        local y = yPrev + vy - 0.5 * GRAV
        if h >= R and h > hPrev then
            local f = (R - hPrev) / (h - hPrev)
            return yPrev + (y - yPrev) * f, (t - 1) + f
        end
        hPrev, yPrev = h, y
        vh = vh * (1 - DRAG)
        vy = vy * (1 - DRAG) - GRAV
    end
    return nil
end

print("=== angle of maximum height at range R (the arc peak) ===")
print(("%-8s %10s %14s"):format("R", "peak deg", "peak height"))
for _, R in ipairs({ 30, 60, 100, 150, 183, 200, 250 }) do
    local bestP, bestY = nil, -1e9
    for p = -60, 80, 0.5 do
        local y = tickPlane(p, R)
        if y and y > bestY then bestP, bestY = p, y end
    end
    print(("%-8s %10.1f %14.2f"):format(R, bestP or -999, bestY))
end

print("")
print("=== is height monotonic on [-60, 35]? ===")
local bad = 0
for _, R in ipairs({ 30, 60, 100, 150, 183, 200, 250 }) do
    local prev, monotonic = nil, true
    for p = -60, 35, 0.5 do
        local y = tickPlane(p, R)
        if y and prev and y < prev - 1e-9 then monotonic = false end
        if y then prev = y end
    end
    print(("  R=%-4s monotonic on [-60,35]: %s"):format(R, tostring(monotonic)))
    if not monotonic then bad = bad + 1 end
end
print(bad == 0 and "  safe to bisect there" or "  NOT SAFE")

print("")
print("=== what the old range [-60,75] does for a level target at 183 ===")
local R = 183
-- emulate the old solver
local function oldSolve(R, dy)
    local lo, hi = -60.0, 75.0
    local yLo = tickPlane(lo, R)
    while lo > -85 and yLo == nil do lo = lo + 5; yLo = tickPlane(lo, R) end
    if yLo == nil then return nil end
    local yHi = tickPlane(hi, R)
    while hi < 85 and yHi == nil do hi = hi - 5; yHi = tickPlane(hi, R) end
    if yHi == nil then return nil end
    if dy < yLo then lo, hi = lo, lo end
    if dy > yHi then lo, hi = hi, hi end
    for _ = 1, 40 do
        local mid = (lo + hi) / 2
        local y = tickPlane(mid, R)
        if y == nil then hi = mid elseif y < dy then lo = mid else hi = mid end
    end
    return (lo + hi) / 2
end

for _, dy in ipairs({ -2, 0, 2, 20 }) do
    local p = oldSolve(R, dy)
    local y, t = tickPlane(p, R)
    print(("  dy=%-4s -> pitch=%.2f, height=%.2f, flight=%.1f ticks")
        :format(dy, p, y or -999, t or -1))
end
