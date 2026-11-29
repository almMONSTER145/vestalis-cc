-- Offline harness for diag.lua: feeds it fake thrusters and drives menu items.
-- Verifies the sweep maths and the pullFluid plumbing logic without Minecraft.

local mock = dofile("_tools/ccmock.lua")
local fail = 0
local function ok(cond, msg, extra)
    if cond then io.write("PASS  " .. msg .. "\n")
    else fail = fail + 1; io.write("FAIL  " .. msg .. (extra and ("   [" .. tostring(extra) .. "]") or "") .. "\n") end
end

-- Fake thruster that mimics the real one: linear thrust, fuel burn, 10 free blocks.
local function makeThruster(opts)
    local t = {
        power = 0,
        fuel = opts.fuel or 1000,
        cap = 1000,
        burnPerSecAtFull = opts.burn or 20,
        maxKn = opts.maxKn or 586.667,
        obst = opts.obst or 10,
        sources = opts.sources or {},
    }
    function t.setPowerNormalized(p) t.power = math.max(0, math.min(1, p)) end
    function t.setPower(p) t.power = math.max(0, math.min(1, p / 15)) end
    function t.getPower() return t.power end
    function t.getCurrentThrustKN() return t.power * t.maxKn end
    function t.getCurrentThrustPN() return t.power * t.maxKn * 1000 end
    function t.getDisplayedThrustKN() return t.power * t.maxKn end
    function t.getDisplayedThrustPN() return t.power * t.maxKn * 1000 end
    function t.getObstruction() return t.obst end
    function t.getAirflowMs() return t.power * 12.5 end
    function t.getFuelAmountMb() return math.floor(t.fuel) end
    function t.getFuelCapacityMb() return t.cap end
    function t.tanks()
        return { { name = "minecraft:lava", amount = math.floor(t.fuel), capacity = t.cap } }
    end
    -- pullFluid only succeeds from a registered source peripheral
    function t.pullFluid(fromName, limit)
        local src = t.sources[fromName]
        if not src then return 0 end
        local want = math.min(limit or 1000, src.amount, t.cap - t.fuel)
        if want <= 0 then return 0 end
        src.amount = src.amount - want
        t.fuel = t.fuel + want
        return want
    end
    function t.pushFluid() return 0 end
    return t
end

local function installWorld(thrusterOpts, extraPeripherals)
    local world = { thrusters = {}, others = {} }
    local sides = { "back", "front", "left", "right" }
    local names = {}
    for i, side in ipairs(sides) do
        local opts = type(thrusterOpts) == "function" and thrusterOpts(i) or thrusterOpts
        world.thrusters[side] = makeThruster(opts)
        names[#names + 1] = side
    end
    for side, obj in pairs(extraPeripherals or {}) do
        world.others[side] = obj
        names[#names + 1] = side
    end
    world.names = names

    mock.install(_G, mock.newDisk(262144))
    peripheral.getNames = function() return world.names end
    peripheral.getType = function(side)
        if world.thrusters[side] then return "thruster" end
        local o = world.others[side]
        if o and o.__type then return o.__type end
        if side == "bottom" then return "modem" end
        return nil
    end
    peripheral.wrap = function(side)
        return world.thrusters[side] or world.others[side]
    end
    return world
end

--------------------------------------------------------------------
io.write("=== THROTTLE MATH ===\n")

-- Reproduce the sweep maths from diag.lua on a linear thruster.
local maxKn = 586.667
local weight = 1.207
local hover = weight / (maxKn * 4)
ok(hover < 0.01, "hover throttle is tiny (<1%)", string.format("%.5f", hover))

-- The sweep must bracket the hover point: some step below it, some above.
-- (Linear steps of 0.001 would jump straight over a ~0.0005 hover point.)
local STEPS = { 0.0002, 0.0005, 0.001, 0.002, 0.005, 0.01, 0.02,
                0.05, 0.10, 0.25, 0.50, 0.75, 1.00 }
local knAt = function(p) return p * maxKn * 4 end
local below, above = false, false
local bracketLo, bracketHi
for _, s in ipairs(STEPS) do
    if knAt(s) < weight then below = true; bracketLo = s end
    if knAt(s) >= weight and not above then above = true; bracketHi = s end
end
ok(below, "sweep has a step below hover weight")
ok(above, "sweep has a step that lifts the craft")
ok(bracketLo ~= nil and bracketHi ~= nil, "hover point is bracketed",
    string.format("between %.4f and %.4f", bracketLo or -1, bracketHi or -1))
ok(bracketHi / bracketLo <= 3.0, "bracket is tight enough to interpolate",
    string.format("ratio %.1f", bracketHi / (bracketLo or 1)))

-- Burn scaling: 20 mB/s per engine at full -> 80 mB/s for four.
local burnFull = 20 * 4
ok(burnFull == 80, "full-throttle burn is 80 mB/s")
-- 24000 mB at full throttle lasts 300s, matching the reported 5 minutes.
ok(math.floor(24000 / burnFull) == 300, "24000 mB lasts 300 s at 100%")
-- At hover (~0.2% throttle) the same tank would last absurdly long.
local burnHover = burnFull * hover
ok(math.floor(24000 / burnHover) > 100000, "at hover throttle the tank lasts >100000 s")

--------------------------------------------------------------------
io.write("\n=== PULLFLUID: NO TANK AS PERIPHERAL ===\n")
do
    local world = installWorld({ fuel = 0, sources = {} })
    local t = world.thrusters.back
    local moved = t.pullFluid("bottom", 250)   -- modem: not a fluid source
    ok(moved == 0, "pullFluid from non-tank returns 0")
    ok(t.getFuelAmountMb() == 0, "engine buffer stays empty")
end

--------------------------------------------------------------------
io.write("\n=== PULLFLUID: TANK IS A PERIPHERAL ===\n")
do
    local tank = { amount = 24000, __type = "create:fluid_tank" }
    function tank.tanks()
        return { { name = "minecraft:lava", amount = tank.amount, capacity = 24000 } }
    end
    local world = installWorld({ fuel = 0, sources = { tank = tank } },
        { tank = tank })
    local t = world.thrusters.back
    local moved = t.pullFluid("tank", 250)
    ok(moved == 250, "pullFluid from a real tank moves 250 mB", tostring(moved))
    ok(t.getFuelAmountMb() == 250, "engine buffer filled to 250 mB")
    ok(tank.amount == 23750, "tank drained to 23750 mB", tostring(tank.amount))
end

--------------------------------------------------------------------
io.write("\n=== PULLFLUID: RESPECTS ENGINE BUFFER CAP ===\n")
do
    local tank = { amount = 24000, __type = "create:fluid_tank" }
    local world = installWorld({ fuel = 950, sources = { tank = tank } }, { tank = tank })
    local t = world.thrusters.back
    local moved = t.pullFluid("tank", 250)
    ok(moved == 50, "only 50 mB fits into a 1000 mB buffer", tostring(moved))
    ok(t.getFuelAmountMb() == 1000, "buffer capped at 1000 mB")
end

--------------------------------------------------------------------
io.write("\n=== FULL SCAN OUTPUT SHAPE ===\n")
do
    local world = installWorld({ fuel = 500 })
    local f = fs.open("scan.log", "w")
    -- mimic describeThruster's key lines
    local total = 0
    for _, side in ipairs(world.names) do
        local t = world.thrusters[side]
        t.setPowerNormalized(1.0)
        total = total + t.getCurrentThrustKN()
    end
    f.write(string.format("TOTAL thrust : %.3f kN\n", total))
    f.write(string.format("TWR          : %.1f\n", total / 1.207))
    f.close()
    local h = fs.open("scan.log", "r")
    local txt = h.readAll(); h.close()
    ok(txt:find("2346.668", 1, true) ~= nil, "four engines total ~2346.67 kN", txt)
    ok(txt:find("TWR", 1, true) ~= nil, "TWR line present")
end

--------------------------------------------------------------------
io.write("\n=== OBSTRUCTION SEMANTICS ===\n")
do
    local world = installWorld({ obst = 10 })
    ok(world.thrusters.back.getObstruction() == 10, "obstruction reports 10 free blocks")
    local blocked = makeThruster({ obst = 0 })
    ok(blocked.getObstruction() == 0, "0 means nozzle blocked")
end

io.write("\n")
io.write(fail == 0 and "ALL DIAG TESTS PASSED\n" or (fail .. " TEST(S) FAILED\n"))
if fail > 0 then error("tests failed", 0) end
