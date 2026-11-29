-- ====================================================================
--   CoM CALIBRATION  (read-only, never fires engines)
--
--   Sable reports the centre of mass in plot-space coordinates, which are
--   not the craft's local block coordinates. Instead of guessing the
--   transform, we measure it: add one block of known position, take a
--   second reading, and solve for where that block sits.
--
--   Two runs, because re-assembling the sub-level may restart the computer:
--     run 1  ->  "STEP 1: measure bare craft"
--     run 2  ->  "STEP 2: measure with the marker block"
--
--   Results are appended to com_cal.txt so nothing is lost on reboot.
-- ====================================================================

local OUT = "com_cal.txt"

local function append(s)
    local f = fs.open(OUT, "a")
    if f then f.write(s .. "\n"); f.close() end
end

local function readAll()
    if not fs.exists(OUT) then return nil end
    local f = fs.open(OUT, "r")
    if not f then return nil end
    local s = f.readAll(); f.close()
    return s
end

local function try(fn, ...)
    local ok, res = pcall(fn, ...)
    if ok then return res end
    return nil, tostring(res)
end

-- Pull the numbers of a previously recorded step out of the log file.
local function parseStep(txt, tag)
    if not txt then return nil end
    local mass, cx, cy, cz
    for line in txt:gmatch("[^\n]+") do
        if line:find(tag, 1, true) then
            mass = tonumber(line:match("mass=([%-%d%.]+)"))
            cx   = tonumber(line:match("x=([%-%d%.]+)"))
            cy   = tonumber(line:match("y=([%-%d%.]+)"))
            cz   = tonumber(line:match("z=([%-%d%.]+)"))
        end
    end
    if mass and cy then return { mass = mass, x = cx, y = cy, z = cz } end
    return nil
end

local function measure(tag)
    if not sublevel then
        print("ERROR: sublevel API missing (cc_sable?)")
        return nil
    end
    local inPlot = try(sublevel.isInPlotGrid)
    if not inPlot then
        print("ERROR: computer is not on a sub-level craft")
        return nil
    end

    local mass, err = try(sublevel.getMass)
    if not mass then print("mass error: " .. tostring(err)); return nil end

    local com, cerr = try(sublevel.getCenterOfMass)
    if not com then print("CoM error: " .. tostring(cerr)); return nil end

    local rec = { mass = mass, x = com.x, y = com.y, z = com.z }

    local line = string.format("%s mass=%.6f x=%.6f y=%.6f z=%.6f",
        tag, rec.mass, rec.x, rec.y, rec.z)
    append(line)

    print(string.format("mass = %.3f", rec.mass))
    print(string.format("CoM  = (%.4f, %.4f, %.4f)", rec.x, rec.y, rec.z))
    return rec
end

local function step1()
    term.clear(); term.setCursorPos(1, 1)
    term.setTextColor(colors.yellow)
    print("=== STEP 1: BARE CRAFT ===")
    term.setTextColor(colors.white)
    print("")
    print("Craft must be assembled and empty")
    print("of any marker blocks.")
    print("")
    print("[ENTER] measure   [B] cancel")
    local _, k = os.pullEvent("key")
    if k ~= keys.enter then return end

    local rec = measure("STEP1")
    if rec then
        append("")
        term.setTextColor(colors.green)
        print("")
        print("recorded. Now:")
        print(" 1. place ONE block on the very top")
        print("    of the craft, centred on the axis")
        print(" 2. re-assemble the craft if needed")
        print(" 3. run this program again")
        print(" 4. choose STEP 2")
    end
    term.setTextColor(colors.white)
    print("")
    print("press any key")
    os.pullEvent("key")
end

local function step2()
    term.clear(); term.setCursorPos(1, 1)
    term.setTextColor(colors.yellow)
    print("=== STEP 2: WITH MARKER BLOCK ===")
    term.setTextColor(colors.white)
    print("")

    local txt = readAll()
    local s1 = parseStep(txt, "STEP1")
    if not s1 then
        term.setTextColor(colors.red)
        print("No STEP 1 record in " .. OUT)
        print("Run STEP 1 first.")
        term.setTextColor(colors.white)
        print("")
        print("press any key")
        os.pullEvent("key")
        return
    end

    print(string.format("STEP1 baseline: mass=%.3f", s1.mass))
    print("")
    print("Craft must now have exactly ONE extra")
    print("block on top, centred on the axis.")
    print("")
    print("[ENTER] measure   [B] cancel")
    local _, k = os.pullEvent("key")
    if k ~= keys.enter then return end

    local s2 = measure("STEP2")
    if not s2 then
        print("")
        print("press any key")
        os.pullEvent("key")
        return
    end

    -- Solve for the marker block's position along each axis.
    --   CoM_total * m_total = CoM_base * m_base + p_block * m_block
    local dm = s2.mass - s1.mass
    term.setCursorPos(1, 14)
    term.setTextColor(colors.white)

    if dm <= 0.0001 then
        term.setTextColor(colors.red)
        print("")
        print("mass did not increase!")
        print("The marker block is not part of the")
        print("craft, or the craft was not re-assembled.")
        print("")
        print("press any key")
        os.pullEvent("key")
        return
    end

    local function solve(c2, c1)
        return (c2 * s2.mass - c1 * s1.mass) / dm
    end
    local bx, by, bz = solve(s2.x, s1.x), solve(s2.y, s1.y), solve(s2.z, s1.z)

    append(string.format("MARKER mass=%.6f x=%.6f y=%.6f z=%.6f", dm, bx, by, bz))

    term.clear(); term.setCursorPos(1, 1)
    term.setTextColor(colors.green)
    print("=== RESULT ===")
    term.setTextColor(colors.white)
    print(string.format("marker block mass : %.3f", dm))
    print(string.format("marker position   : (%.3f, %.3f, %.3f)", bx, by, bz))
    print("")
    print("This position is the TOP of the craft")
    print("(where you placed the block).")
    print("")
    print("Send me com_cal.txt and tell me:")
    print(" - how many blocks tall the craft is")
    print(" - which block (from the bottom) the")
    print("   marker was placed on")
    print("")
    print("Then I can convert CoM to blocks above")
    print("the nozzle, and size the ballast.")
    print("")
    print("press any key")
    os.pullEvent("key")
end

-- ------------------------------------------------------------------ menu
while true do
    term.clear(); term.setCursorPos(1, 1)
    term.setTextColor(colors.yellow)
    print("=== CoM CALIBRATION ===")
    term.setTextColor(colors.white)
    print("")
    local txt = readAll()
    local s1 = parseStep(txt, "STEP1")
    if s1 then
        term.setTextColor(colors.lime or colors.green)
        print(string.format("baseline: mass=%.3f", s1.mass))
    else
        term.setTextColor(colors.gray)
        print("baseline: not measured yet")
    end
    term.setTextColor(colors.white)
    print("")
    print("[1] STEP 1  measure bare craft")
    print("[2] STEP 2  measure with marker")
    print("[3] show " .. OUT)
    print("[4] reset (delete " .. OUT .. ")")
    print("[5] exit")
    local _, k = os.pullEvent("key")
    if k == keys.one or k == keys.numPad1 then step1()
    elseif k == keys.two or k == keys.numPad2 then step2()
    elseif k == keys.three or k == keys.numPad3 then
        term.clear(); term.setCursorPos(1, 1)
        print(txt or "(empty)")
        print("")
        print("press any key")
        os.pullEvent("key")
    elseif k == keys.four or k == keys.numPad4 then
        if fs.exists(OUT) then fs.delete(OUT) end
    elseif k == keys.five or k == keys.numPad5 or k == keys.b then
        term.clear(); term.setCursorPos(1, 1); return
    end
end
