-- Runs com_probe.lua against a mocked cc_sable API to prove it works
-- before the user spends time in-game.
local mock = dofile("_tools/ccmock.lua")
local fail = 0
local function ok(cond, msg, extra)
    if cond then io.write("PASS  " .. msg .. "\n")
    else fail = fail + 1; io.write("FAIL  " .. msg .. (extra and ("   [" .. tostring(extra) .. "]") or "") .. "\n") end
end

local srcF = assert(io.open("project/com_probe.lua", "r"))
local src = srcF:read("*a"); srcF:close()

local function install(opts)
    opts = opts or {}
    mock.install(_G, mock.newDisk(262144))

    -- vector API used by the probe's fmtVec / aero calls
    vector = {
        new = function(x, y, z) return { x = x or 0, y = y or 0, z = z or 0 } end,
    }

    if opts.noSublevel then sublevel = nil else
        sublevel = {
            isInPlotGrid = function() return opts.inPlot ~= false end,
            getMass = function() return opts.mass or 123.0 end,
            getCenterOfMass = function()
                return { x = opts.comX or 0.5, y = opts.comY or 18.25, z = opts.comZ or -0.5 }
            end,
            getInverseMass = function() return 1 / (opts.mass or 123.0) end,
            getLogicalPose = function()
                return {
                    position = { x = 100, y = 70, z = -200 },
                    scale = { x = 1, y = 1, z = 1 },
                    rotationPoint = { x = 0, y = 0, z = 0 },
                    orientation = { x = 0, y = 0, z = 0, w = 1 },
                }
            end,
            getName = function() return "Missile" end,
            getVelocity = function() return { x = 0, y = 0, z = 0 } end,
            getLinearVelocity = function() return { x = 0, y = 0, z = 0 } end,
            getAngularVelocity = function()
                return { x = opts.spinX or 0, y = 0, z = opts.spinZ or 0 }
            end,
        }
    end

    if opts.noAero then aero = nil else
        aero = {
            getGravity = function() return { x = 0, y = -9.81, z = 0 } end,
            getUniversalDrag = function() return 0.02 end,
            getMagneticNorth = function() return { x = 0, y = 0, z = -1 } end,
            getAirPressure = function() return 1.0 end,
        }
    end

    -- one thruster so the loop has something to print
    peripheral.getNames = function() return { "back", "front", "left", "right", "bottom" } end
    peripheral.getType = function(side)
        if side == "bottom" then return "modem" end
        return "thruster"
    end
    peripheral.wrap = function(side)
        if side == "bottom" then return {} end
        return { getCurrentThrustKN = function() return 0 end }
    end
end

local function run()
    local chunk, err = load(src, "com_probe")
    if not chunk then return nil, err end
    local okk, rerr = pcall(chunk)
    return okk, rerr
end

local function readOut()
    local h = fs.open("com.txt", "r")
    if not h then return nil end
    local s = h.readAll(); h.close(); return s
end

io.write("=== NORMAL CASE ===\n")
do
    install()
    local okk, rerr = run()
    ok(okk, "probe runs without error", rerr)
    local out = readOut() or ""
    ok(out:find("on sub%-level: true") ~= nil, "detects sub-level")
    ok(out:find("mass%s+: 123") ~= nil, "reports mass", out:match("mass[^\n]*"))
    ok(out:find("CoM%.y = 18.25") ~= nil, "reports CoM components")
    ok(out:find("gravity magnitude: 9.810") ~= nil, "computes gravity magnitude")
    ok(out:find("weight%s+: 1206") ~= nil, "computes weight from mass x g",
        out:match("weight[^\n]*"))
    ok(out:find("center of mass") ~= nil, "CoM section present")
    ok(out:find("spin magnitude") ~= nil, "reports spin magnitude")
    ok(out:find("=== END ===") ~= nil, "writes END marker")
end

io.write("\n=== NO CC_SABLE (sublevel missing) ===\n")
do
    install({ noSublevel = true })
    local okk, rerr = run()
    ok(okk, "does not crash without sublevel", rerr)
    local out = readOut() or ""
    ok(out:find("sublevel") ~= nil and out:find("missing") ~= nil,
        "explains the missing API", out:match("ERROR[^\n]*"))
end

io.write("\n=== COMPUTER NOT ON A SUB-LEVEL ===\n")
do
    install({ inPlot = false })
    local okk, rerr = run()
    ok(okk, "does not crash when not on a craft", rerr)
    local out = readOut() or ""
    ok(out:find("NOT on a moving sub%-level") ~= nil, "tells the user why")
end

io.write("\n=== AERO MISSING ===\n")
do
    install({ noAero = true })
    local okk, rerr = run()
    ok(okk, "does not crash without aero", rerr)
    local out = readOut() or ""
    ok(out:find("aero API missing") ~= nil, "notes missing aero")
    ok(out:find("mass%s+: 123") ~= nil, "still reports mass")
end

io.write("\n=== SPINNING CRAFT ===\n")
do
    install({ spinX = 0.3, spinZ = 0.4 })
    local okk = run()
    ok(okk, "runs with angular velocity")
    local out = readOut() or ""
    ok(out:find("spin magnitude%s+: 0.5000") ~= nil, "computes spin magnitude",
        out:match("spin magnitude[^\n]*"))
end

io.write("\n=== LARGE MASS ===\n")
do
    install({ mass = 5400.0 })
    local okk = run()
    ok(okk, "runs with heavy craft")
    local out = readOut() or ""
    ok(out:find("mass%s+: 5400") ~= nil, "reports heavy mass")
    ok(out:find("52974") ~= nil, "weight scales correctly", out:match("weight[^\n]*"))
end

io.write("\n")
io.write(fail == 0 and "ALL COM PROBE TESTS PASSED\n" or (fail .. " TEST(S) FAILED\n"))
if fail > 0 then error("tests failed", 0) end
