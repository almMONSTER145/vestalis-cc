-- ====================================================================
--   MISSILE CoM PROBE  (read-only, never fires engines)
--   Reads the real physics data of the Sable sub-level the computer sits on.
--   Requires the cc_sable mod (sublevel / aero APIs).
--   Run it ON the missile computer, then send me com.txt.
-- ====================================================================

local OUT = "com.txt"

local function say(f, s)
    print(s)
    if f then f.write(s .. "\n") end
end

local function fmtVec(v)
    if type(v) ~= "table" then return tostring(v) end
    return string.format("(%.2f, %.2f, %.2f)", v.x or 0, v.y or 0, v.z or 0)
end

local function try(fn, ...)
    local ok, res = pcall(fn, ...)
    if ok then return res end
    return nil, tostring(res)
end

local f = fs.open(OUT, "w")
if not f then
    print("cannot write " .. OUT .. " (disk full?)")
    return
end

say(f, "=== MISSILE CoM PROBE ===")
say(f, string.format("cc id=%s version=%s",
    tostring(os.getComputerID and os.getComputerID() or "?"),
    tostring(os.version and os.version() or "?")))

-- ------------------------------------------------------------------
-- 0. Is the computer actually on a sub-level?
-- ------------------------------------------------------------------
if not sublevel then
    say(f, "ERROR: 'sublevel' API missing. Is cc_sable installed?")
    f.close()
    print("")
    print("press any key")
    os.pullEvent("key")
    return
end

local inPlot, plotErr = try(sublevel.isInPlotGrid)
say(f, "on sub-level: " .. tostring(inPlot) .. (plotErr and ("  (" .. plotErr .. ")") or ""))

if not inPlot then
    say(f, "The computer is NOT on a moving sub-level.")
    say(f, "It must be part of the assembled missile craft.")
    f.close()
    print("")
    print("press any key")
    os.pullEvent("key")
    return
end

-- ------------------------------------------------------------------
-- 1. Mass and centre of mass -- the two numbers the design needs
-- ------------------------------------------------------------------
say(f, "")
say(f, "--- MASS / CENTRE OF MASS ---")

local mass, massErr = try(sublevel.getMass)
if mass then
    say(f, string.format("mass            : %.3f", mass))
else
    say(f, "mass            : ERROR " .. tostring(massErr))
end

local com, comErr = try(sublevel.getCenterOfMass)
if com then
    say(f, string.format("center of mass  : %s", fmtVec(com)))
    say(f, string.format("  CoM.x = %.3f   CoM.y = %.3f   CoM.z = %.3f",
        com.x or 0, com.y or 0, com.z or 0))
else
    say(f, "center of mass  : ERROR " .. tostring(comErr))
end

local invMass, imErr = try(sublevel.getInverseMass)
if invMass and invMass > 0 then
    say(f, string.format("mass (1/inv)    : %.3f  (cross-check)", 1 / invMass))
end

-- ------------------------------------------------------------------
-- 2. Pose: where the sub-level is and how big it is
-- ------------------------------------------------------------------
say(f, "")
say(f, "--- POSE ---")

local pose, poseErr = try(sublevel.getLogicalPose)
if pose then
    say(f, "position        : " .. fmtVec(pose.position))
    say(f, "scale           : " .. fmtVec(pose.scale))
    say(f, "rotation point  : " .. fmtVec(pose.rotationPoint))
    if type(pose.orientation) == "table" then
        local o = pose.orientation
        say(f, string.format("orientation     : (%.3f, %.3f, %.3f, %.3f)",
            o.x or 0, o.y or 0, o.z or 0, o.w or 0))
    end
else
    say(f, "pose            : ERROR " .. tostring(poseErr))
end

local name = try(sublevel.getName)
if name then say(f, "sub-level name  : " .. tostring(name)) end

-- ------------------------------------------------------------------
-- 3. Gravity and drag -- answers "what is g here" definitively
-- ------------------------------------------------------------------
say(f, "")
say(f, "--- WORLD PHYSICS ---")

if aero then
    local g, gErr = try(aero.getGravity)
    if g then
        say(f, "gravity vector  : " .. fmtVec(g))
        local gm = math.sqrt((g.x or 0) ^ 2 + (g.y or 0) ^ 2 + (g.z or 0) ^ 2)
        say(f, string.format("gravity magnitude: %.3f", gm))
        if mass then
            say(f, string.format("weight          : %.3f  (mass x g)", mass * gm))
        end
    else
        say(f, "gravity         : ERROR " .. tostring(gErr))
    end

    local drag = try(aero.getUniversalDrag)
    if drag then say(f, string.format("universal drag  : %.4f", drag)) end

    local north = try(aero.getMagneticNorth)
    if north then say(f, "magnetic north  : " .. fmtVec(north)) end

    if com and pose and pose.position then
        local pressure = try(aero.getAirPressure, vector.new(
            pose.position.x + (com.x or 0),
            pose.position.y + (com.y or 0),
            pose.position.z + (com.z or 0)))
        if pressure then
            say(f, string.format("air pressure@CoM: %.4f", pressure))
        end
    end
else
    say(f, "aero API missing (cc_sable not loaded?)")
end

-- ------------------------------------------------------------------
-- 4. Where are the thrusters relative to the CoM?
--     This is what decides stability, so measure it, do not guess.
-- ------------------------------------------------------------------
say(f, "")
say(f, "--- THRUSTERS vs CoM ---")

local names = peripheral.getNames()
table.sort(names)

for _, side in ipairs(names) do
    local typ = peripheral.getType(side) or ""
    if typ:find("thruster") or typ:find("vector") then
        local p = peripheral.wrap(side)
        local kn = 0
        if p and type(p.getCurrentThrustKN) == "function" then
            local okk, v = pcall(p.getCurrentThrustKN)
            if okk and type(v) == "number" then kn = v end
        end
        say(f, string.format("  [%s] %-18s thrust now %.3f kN", side, typ, kn))
    end
end

say(f, "")
say(f, "NOTE: thruster positions are not exposed by the API.")
say(f, "Read them off the craft and tell me the block offsets")
say(f, "from the computer, plus how many blocks tall the craft is.")

-- ------------------------------------------------------------------
-- 5. Live motion, if the craft is already moving
-- ------------------------------------------------------------------
say(f, "")
say(f, "--- MOTION (current) ---")

local v = try(sublevel.getVelocity)
if v then say(f, "velocity        : " .. fmtVec(v)) end

local lv = try(sublevel.getLinearVelocity)
if lv then say(f, "linear velocity : " .. fmtVec(lv)) end

local av = try(sublevel.getAngularVelocity)
if av then
    say(f, "angular velocity: " .. fmtVec(av))
    local am = math.sqrt((av.x or 0) ^ 2 + (av.y or 0) ^ 2 + (av.z or 0) ^ 2)
    say(f, string.format("spin magnitude  : %.4f  (should be ~0 when idle)", am))
end

say(f, "")
say(f, "=== END ===")

f.close()

term.clear()
term.setCursorPos(1, 1)
term.setTextColor(colors.green)
print("saved to " .. OUT)
term.setTextColor(colors.white)
print("")
print("Send the contents of com.txt")
print("")
print("press any key")
os.pullEvent("key")
