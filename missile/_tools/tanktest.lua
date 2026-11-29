-- Tests the main-tank logic added to diag.lua: findMainTank, tankAmount,
-- refuelFromMainTank. Mirrors the real peripherals seen in the user's report.
local mock = dofile("_tools/ccmock.lua")
local fail = 0
local function ok(cond, msg, extra)
    if cond then io.write("PASS  " .. msg .. "\n")
    else fail = fail + 1; io.write("FAIL  " .. msg .. (extra and ("   [" .. tostring(extra) .. "]") or "") .. "\n") end
end

local function has(obj, m) return type(obj[m]) == "function" end
local function pcallNum(obj, m)
    if not has(obj, m) then return nil end
    local okk, v = pcall(obj[m])
    if okk and type(v) == "number" then return v end
    return nil
end

-- --- copies of the functions under test -------------------------------
local function findMainTank()
    for _, side in ipairs(peripheral.getNames()) do
        local typ = peripheral.getType(side) or ""
        if typ:find("fluid_tank") or typ:find("tank") then
            local p = peripheral.wrap(side)
            if p and has(p, "tanks") then return side, p end
        end
    end
    return nil, nil
end

local function tankAmount(p)
    if not p or not has(p, "tanks") then return nil end
    local okk, t = pcall(p.tanks)
    if not okk or type(t) ~= "table" or #t == 0 then return nil end
    local sum = 0
    for _, tank in ipairs(t) do
        if type(tank) == "table" then sum = sum + (tonumber(tank.amount) or 0) end
    end
    return sum
end

local function refuelFromMainTank(list)
    local tankSide = findMainTank()
    if not tankSide then return 0 end
    local moved = 0
    for _, t in ipairs(list) do
        local before = pcallNum(t.p, "getFuelAmountMb") or 0
        local cap = pcallNum(t.p, "getFuelCapacityMb") or 1000
        local need = cap - before
        if need > 0 and has(t.p, "pullFluid") then
            pcall(t.p.pullFluid, tankSide, need)
            local after = pcallNum(t.p, "getFuelAmountMb") or 0
            moved = moved + (after - before)
        end
    end
    return moved
end

-- --- fake world -------------------------------------------------------
local function makeThruster(fuel)
    local t = { fuel = fuel or 0, cap = 1000 }
    function t.getFuelAmountMb() return t.fuel end
    function t.getFuelCapacityMb() return t.cap end
    function t.setPowerNormalized() end
    function t.pullFluid(fromName, limit)
        local src = t.__sources and t.__sources[fromName]
        if not src then return 0 end
        local want = math.min(limit or 1000, src.amount, t.cap - t.fuel)
        if want <= 0 then return 0 end
        src.amount = src.amount - want
        t.fuel = t.fuel + want
        return want
    end
    function t.tanks() return { { name = "tfmg:diesel", amount = t.fuel, capacity = t.cap } } end
    return t
end

local function install(tankAmountMb, tankOnSide, engineFuel)
    local world = { thrusters = {}, types = {}, objs = {} }
    local tank = { amount = tankAmountMb or 0 }
    function tank.tanks() return { { name = "tfmg:diesel", amount = tank.amount, capacity = 25000 } } end
    function tank.pullFluid() return 0 end
    function tank.pushFluid() return 0 end

    local names = {}
    for _, side in ipairs({ "back", "front", "left", "right" }) do
        local t = makeThruster(engineFuel or 0)
        t.__sources = tankOnSide and { [tankOnSide] = tank } or {}
        world.thrusters[side] = t
        world.types[side] = "thruster"
        world.objs[side] = t
        names[#names + 1] = side
    end
    if tankOnSide then
        world.types[tankOnSide] = "create:fluid_tank"
        world.objs[tankOnSide] = tank
        names[#names + 1] = tankOnSide
    end
    world.types.bottom = "modem"
    names[#names + 1] = "bottom"
    world.tank = tank
    world.names = names

    mock.install(_G, mock.newDisk(262144))
    peripheral.getNames = function() return world.names end
    peripheral.getType = function(side) return world.types[side] end
    peripheral.wrap = function(side) return world.objs[side] end
    return world
end

local function collect(list)
    local out = {}
    for _, side in ipairs(peripheral.getNames()) do
        local typ = peripheral.getType(side) or ""
        if typ:find("thruster") or typ:find("vector") then
            out[#out + 1] = { side = side, p = peripheral.wrap(side), typ = typ }
        end
    end
    return out
end

--------------------------------------------------------------------
io.write("=== MAIN TANK DETECTION ===\n")
do
    local world = install(25000, "top", 1000)
    local side, p = findMainTank()
    ok(side == "top", "finds tank on 'top'", tostring(side))
    ok(p ~= nil, "returns wrapped peripheral")
    ok(tankAmount(p) == 25000, "reads 25000 mB", tostring(tankAmount(p)))
end

io.write("\n=== NO TANK PRESENT ===\n")
do
    install(0, nil, 1000)
    local side = findMainTank()
    ok(side == nil, "returns nil when no tank peripheral", tostring(side))
    ok(refuelFromMainTank(collect()) == 0, "refuel is a no-op without a tank")
end

io.write("\n=== THRUSTER BUFFERS ARE NOT MISTAKEN FOR THE TANK ===\n")
do
    -- Thrusters also expose tanks(); type filtering must exclude them.
    local world = install(0, nil, 1000)
    local side = findMainTank()
    ok(side == nil, "thruster tanks() ignored, only fluid_tank counts", tostring(side))
end

io.write("\n=== REFUEL FROM MAIN TANK ===\n")
do
    local world = install(25000, "top", 0)
    local list = collect()
    local moved = refuelFromMainTank(list)
    ok(moved == 4000, "moved 4000 mB into four empty buffers", tostring(moved))
    ok(world.tank.amount == 21000, "tank drained to 21000", tostring(world.tank.amount))
    for _, t in ipairs(list) do
        ok(t.p.getFuelAmountMb() == 1000, t.side .. " buffer full")
    end
end

io.write("\n=== REFUEL RESPECTS PARTIAL BUFFERS ===\n")
do
    local world = install(25000, "top", 750)
    local list = collect()
    local moved = refuelFromMainTank(list)
    ok(moved == 1000, "only 1000 mB needed for four 750 mB buffers", tostring(moved))
    ok(world.tank.amount == 24000, "tank drained by exactly 1000", tostring(world.tank.amount))
end

io.write("\n=== TANK RUNS DRY MID-REFUEL ===\n")
do
    local world = install(500, "top", 0)
    local list = collect()
    local moved = refuelFromMainTank(list)
    ok(moved == 500, "only 500 mB available, moved 500", tostring(moved))
    ok(world.tank.amount == 0, "tank empty")
    local total = 0
    for _, t in ipairs(list) do total = total + t.p.getFuelAmountMb() end
    ok(total == 500, "buffers hold exactly what the tank had", tostring(total))
end

io.write("\n=== BURN MEASURED FROM TANK, NOT BUFFERS ===\n")
do
    -- Reproduce one sweep step: buffers are topped up so buffer delta is 0,
    -- but the tank drains. The tank reading must be the one used.
    local world = install(24000, "top", 0)
    local list = collect()
    refuelFromMainTank(list)              -- fill buffers
    local aTank = tankAmount(world.tank)
    local aBuf = 0
    for _, t in ipairs(list) do aBuf = aBuf + t.p.getFuelAmountMb() end

    world.tank.amount = world.tank.amount - 160   -- 2 s at 80 mB/s

    local bTank = tankAmount(world.tank)
    local bBuf = 0
    for _, t in ipairs(list) do bBuf = bBuf + t.p.getFuelAmountMb() end

    local burnTank = (aTank - bTank) / 2.0
    local burnBuf = (aBuf - bBuf) / 2.0
    ok(burnTank == 80, "tank-derived burn is 80 mB/s", tostring(burnTank))
    ok(burnBuf == 0, "buffer-derived burn would read 0 (why tank matters)", tostring(burnBuf))
    ok(math.floor(24000 / burnTank) == 300, "24000 mB at 80 mB/s = 300 s")
end

io.write("\n")
io.write(fail == 0 and "ALL TANK TESTS PASSED\n" or (fail .. " TEST(S) FAILED\n"))
if fail > 0 then error("tests failed", 0) end
