-- Verifies the CoM calibration maths: solve for the marker block position
-- from two mass/CoM readings, then convert to height above the nozzle.
local fail = 0
local function ok(cond, msg, extra)
    if cond then io.write("PASS  " .. msg .. "\n")
    else fail = fail + 1; io.write("FAIL  " .. msg .. (extra and ("   [" .. tostring(extra) .. "]") or "") .. "\n") end
end

-- The solver used in com_cal.lua
local function solvePos(c2, c1, m2, m1)
    local dm = m2 - m1
    if dm <= 0.0001 then return nil end
    return (c2 * m2 - c1 * m1) / dm
end

io.write("=== SOLVER: RECOVERS A KNOWN MARKER POSITION ===\n")
do
    -- Ground truth: craft of 123 kg whose CoM sits at y=131.37 in plot space.
    -- A marker of 0.5 kg is placed at y=200 (the top of the craft).
    local m1, y1 = 123.0, 131.37
    local mBlock, yBlock = 0.5, 200.0

    local m2 = m1 + mBlock
    local y2 = (y1 * m1 + yBlock * mBlock) / m2   -- what Sable would report

    local solved = solvePos(y2, y1, m2, m1)
    ok(solved ~= nil, "solver returns a value")
    ok(math.abs(solved - yBlock) < 1e-6, "recovers marker y exactly",
        string.format("%.6f vs %.6f", solved or -1, yBlock))
    ok(math.abs(m2 - m1 - mBlock) < 1e-9, "mass delta equals block mass")
end

io.write("\n=== SOLVER: HEAVIER MARKER ===\n")
do
    -- A dense block, e.g. 8 kg.
    local m1, y1 = 123.0, 131.37
    local mBlock, yBlock = 8.0, 200.0
    local m2 = m1 + mBlock
    local y2 = (y1 * m1 + yBlock * mBlock) / m2

    local solved = solvePos(y2, y1, m2, m1)
    ok(math.abs(solved - yBlock) < 1e-6, "recovers heavy marker y",
        string.format("%.6f", solved or -1))
end

io.write("\n=== SOLVER: MARKER OFF-CENTRE (x/z) ===\n")
do
    local m1 = 123.0
    local x1, z1 = 20481031.49, 20491272.51
    local mBlock = 0.5
    local bx, bz = 20481031.49, 20491275.51   -- +3 blocks along z

    local m2 = m1 + mBlock
    local x2 = (x1 * m1 + bx * mBlock) / m2
    local z2 = (z1 * m1 + bz * mBlock) / m2

    local sx = solvePos(x2, x1, m2, m1)
    local sz = solvePos(z2, z1, m2, m1)
    ok(math.abs(sx - bx) < 1e-4, "recovers marker x", string.format("%.4f", sx or -1))
    ok(math.abs(sz - bz) < 1e-4, "recovers marker z", string.format("%.4f", sz or -1))
    ok(math.abs(sz - z1 - 3.0) < 1e-4, "offset is exactly +3 blocks",
        string.format("%.4f", (sz or 0) - z1))
end

io.write("\n=== SOLVER: REJECTS ZERO MASS CHANGE ===\n")
do
    ok(solvePos(131.37, 131.37, 123.0, 123.0) == nil, "returns nil when mass unchanged")
    ok(solvePos(131.37, 131.37, 123.00005, 123.0) == nil, "returns nil for negligible change")
end

io.write("\n=== HEIGHT ABOVE NOZZLE FROM MARKER POSITION ===\n")
do
    -- Marker sits on top of a 16-block craft -> its y is the top.
    -- bottom_y = marker_y - (craftHeight - 1)  [block at top is the 16th]
    local markerY = 200.0
    local craftHeight = 16
    local bottomY = markerY - (craftHeight - 1)
    local comY = 131.37
    local comAboveBottom = comY - bottomY

    ok(bottomY == 185.0, "bottom of craft computed", tostring(bottomY))
    ok(comAboveBottom < 0, "in this mock CoM is BELOW the craft bottom",
        string.format("%.2f", comAboveBottom))

    -- Realistic case: CoM somewhere inside the hull.
    local markerY2 = 200.0
    local comY2 = 190.0
    local bottomY2 = markerY2 - (craftHeight - 1)
    local comAbove2 = comY2 - bottomY2
    ok(comAbove2 > 0 and comAbove2 <= craftHeight, "CoM lands inside the hull",
        string.format("%.2f of %d", comAbove2, craftHeight))
    ok(math.abs(comAbove2 - 5.0) < 1e-9, "5 blocks above the nozzle", string.format("%.2f", comAbove2))
end

io.write("\n=== STABILITY RULE ===\n")
do
    -- Thrust acts at the nozzle cluster; CoM above it is what tips a rocket.
    local function verdict(comAboveNozzle, thrusterHeight)
        local lever = comAboveNozzle - thrusterHeight
        if lever <= 0 then return "neutral-or-stable" end
        if lever < 3 then return "marginal" end
        return "tip-prone"
    end
    ok(verdict(5, 1) == "tip-prone", "CoM well above thrust = tip prone")
    ok(verdict(3, 1) == "marginal", "small lever = marginal")
    ok(verdict(1, 1) == "neutral-or-stable", "CoM at thrust height = stable")
end

io.write("\n")
io.write(fail == 0 and "ALL COM CAL TESTS PASSED\n" or (fail .. " TEST(S) FAILED\n"))
if fail > 0 then error("tests failed", 0) end
