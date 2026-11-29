-- ====================================================================
--   MISSILE DIAGNOSTICS v2
--   [1] Full scan         safe, no engines
--   [2] Gravity / world   safe
--   [3] Thrust test 100%  FIRES ENGINES
--   [4] Show saved report
--   [5] Exit
--   [6] Throttle sweep    FIRES ENGINES - thrust curve + burn rate
--   [7] Fluid plumbing    safe - tests pullFluid between peripherals
-- ====================================================================

local REPORT = "diag.txt"

local function say(f, s)
    if s ~= nil then print(s) end
    if f and s ~= nil then f.write(s .. "\n") end
end

local function has(obj, m) return type(obj[m]) == "function" end

local function pcallNum(obj, m)
    if not has(obj, m) then return nil end
    local ok, v = pcall(obj[m])
    if ok and type(v) == "number" then return v end
    return nil
end

local function collectThrusters()
    local list = {}
    local names = peripheral.getNames()
    table.sort(names)
    for _, side in ipairs(names) do
        local typ = peripheral.getType(side) or ""
        if typ:find("thruster") or typ:find("vector") then
            list[#list + 1] = { side = side, p = peripheral.wrap(side), typ = typ }
        end
    end
    return list
end

-- Throttle command that works across the different thruster flavours.
local function setOne(t, pwr)
    pwr = math.max(0, math.min(1, pwr))
    if has(t.p, "setPowerNormalized") then pcall(t.p.setPowerNormalized, pwr)
    elseif has(t.p, "setThrustNormalized") then pcall(t.p.setThrustNormalized, pwr)
    elseif has(t.p, "setPower") then pcall(t.p.setPower, math.floor(pwr * 15 + 0.5)) end
end

local function setAll(list, pwr)
    for _, t in ipairs(list) do setOne(t, pwr) end
end

local function totalThrust(list)
    local sum = 0
    for _, t in ipairs(list) do sum = sum + (pcallNum(t.p, "getCurrentThrustKN") or 0) end
    return sum
end

local function totalFuel(list)
    local sum, cap = 0, 0
    for _, t in ipairs(list) do
        sum = sum + (pcallNum(t.p, "getFuelAmountMb") or 0)
        cap = cap + (pcallNum(t.p, "getFuelCapacityMb") or 0)
    end
    return sum, cap
end

-- Tank contents of every peripheral that exposes tanks().
local function drainTankInfo(f)
    local found = 0
    for _, side in ipairs(peripheral.getNames()) do
        local p = peripheral.wrap(side)
        if p and has(p, "tanks") then
            local ok, t = pcall(p.tanks)
            if ok and type(t) == "table" and #t > 0 then
                found = found + 1
                for i, tank in ipairs(t) do
                    if type(tank) == "table" then
                        say(f, string.format("  [%s] tank%d %s %s/%s mB", side, i,
                            tostring(tank.name or tank.fluid or "?"),
                            tostring(tank.amount or "?"),
                            tostring(tank.capacity or "?")))
                    end
                end
            end
        end
    end
    if found == 0 then say(f, "  no fluid tanks visible as peripherals") end
    return found
end

-- The main tank is whatever peripheral is a create:fluid_tank. Thrusters also
-- expose tanks() (their own 1000 mB buffer), so filter by block type.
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
    local ok, t = pcall(p.tanks)
    if not ok or type(t) ~= "table" or #t == 0 then return nil end
    local sum = 0
    for _, tank in ipairs(t) do
        if type(tank) == "table" then sum = sum + (tonumber(tank.amount) or 0) end
    end
    return sum
end

-- Top every engine buffer up from the main tank. Returns mB actually moved.
local function refuelFromMainTank(list)
    local tankSide = findMainTank()
    if not tankSide then return 0 end
    local moved = 0
    for _, t in ipairs(list) do
        local before = pcallNum(t.p, "getFuelAmountMb") or 0
        local cap = pcallNum(t.p, "getFuelCapacityMb") or 1000
        local need = cap - before
        if need > 0 and has(t.p, "pullFluid") then
            local ok, res = pcall(t.p.pullFluid, tankSide, need)
            local after = pcallNum(t.p, "getFuelAmountMb") or 0
            moved = moved + (after - before)
        end
    end
    return moved
end

------------------------------------------------------------------ [1]
local function describeThruster(f, t)
    say(f, string.format("  [%s] type=%s", t.side, t.typ))

    local caps = {}
    for _, m in ipairs({ "setPowerNormalized", "setPower", "setThrustNormalized", "setThrust",
                         "setVector", "setVectorX", "setVectorY", "pullFluid", "pushFluid",
                         "tanks", "setThrustOutput", "getCurrentThrustKN", "getCurrentThrustPN",
                         "getDisplayedThrustKN", "getDisplayedThrustPN", "getObstruction",
                         "getAirflowMs", "getFuelAmountMb", "getFuelCapacityMb",
                         "getEnergyAmountFe", "getEnergyCapacityFe" }) do
        if has(t.p, m) then caps[#caps + 1] = m end
    end
    say(f, "  methods: " .. table.concat(caps, ", "))

    -- Docs: getObstruction() counts UNOBSTRUCTED blocks. 0 = nozzle blocked.
    local obs = pcallNum(t.p, "getObstruction")
    say(f, string.format("  exhaust free : %s   (0 = blocked, higher = better)",
        obs and tostring(obs) or "n/a"))

    local airflow = pcallNum(t.p, "getAirflowMs")
    if airflow then say(f, string.format("  airflow      : %.2f m/s", airflow)) end

    local kn = pcallNum(t.p, "getCurrentThrustKN")
    local pn = pcallNum(t.p, "getCurrentThrustPN")
    say(f, string.format("  thrust       : %s kN (pn %s)",
        kn and string.format("%.3f", kn) or "n/a",
        pn and string.format("%.1f", pn) or "n/a"))

    local fuel, cap = pcallNum(t.p, "getFuelAmountMb"), pcallNum(t.p, "getFuelCapacityMb")
    if fuel then say(f, string.format("  engine fuel  : %d / %s mB", fuel, cap or 0)) end
end

local function fullScan()
    term.clear(); term.setCursorPos(1, 1)
    local f = fs.open(REPORT, "w")
    say(f, string.format("=== MISSILE DIAGNOSTICS id=%s cc=%s clock=%.1f ===",
        tostring(os.getComputerID and os.getComputerID() or "?"),
        tostring(os.version and os.version() or "?"),
        (os.clock and os.clock()) or 0))

    local names = peripheral.getNames()
    table.sort(names)
    say(f, string.format("peripherals found: %d  (%s)", #names, table.concat(names, ", ")))

    local thrusters, others = collectThrusters(), {}
    for _, side in ipairs(names) do
        local typ = peripheral.getType(side) or "?"
        if not (typ:find("thruster") or typ:find("vector")) then
            others[#others + 1] = { side = side, typ = typ }
        end
    end

    say(f, ""); say(f, "--- THRUSTERS ---")
    if #thrusters == 0 then say(f, "  none!") end
    for _, t in ipairs(thrusters) do describeThruster(f, t); say(f, "") end

    say(f, "--- OTHER PERIPHERALS ---")
    for _, o in ipairs(others) do say(f, string.format("  [%s] %s", o.side, o.typ)) end

    say(f, "")
    say(f, "--- FLUID TANKS VISIBLE TO CC ---")
    drainTankInfo(f)

    local total = totalThrust(thrusters)
    local fuel, cap = totalFuel(thrusters)
    say(f, "")
    say(f, string.format("TOTAL thrust : %.3f kN over %d thrusters", total, #thrusters))
    say(f, string.format("ENGINE fuel  : %d / %d mB (buffers only, not the main tanks)", fuel, cap))
    say(f, "craft mass   : 123 kg -> weight 1.207 kN at g=9.81")
    if total > 0 then
        say(f, string.format("TWR          : %.1f", total / 1.207))
        say(f, string.format("hover throttle ~ %.4f (if thrust scales linearly)", 1.207 / total))
    end

    if f then f.close() end
    print(""); print("saved to " .. REPORT .. " - press any key")
    os.pullEvent("key")
end

------------------------------------------------------------------ [2]
local function gravityInfo()
    term.clear(); term.setCursorPos(1, 1)
    print("=== GRAVITY / WORLD ===")
    print("os.day()      : " .. tostring(os.day and os.day() or "?"))
    print("os.time()     : " .. tostring(os.time and os.time() or "?"))
    print("os.epoch(utc) : " .. tostring(os.epoch and os.epoch("utc") or "?"))
    print("")
    print("sable-common/server/client.toml contain")
    print("no gravity key -> Sable uses vanilla gravity.")
    print("sub_level_substeps_per_tick = 2")
    print("")
    print("press any key")
    os.pullEvent("key")
end

------------------------------------------------------------------ [3]
local function thrustTest()
    term.clear(); term.setCursorPos(1, 1)
    print("=== THRUST TEST @100% (ENGINES WILL FIRE) ===")
    print("Craft must be restrained or free to rise.")
    print("")
    print("[ENTER] run   [B] cancel")
    local _, k = os.pullEvent("key")
    if k ~= keys.enter then return end

    local list = collectThrusters()
    if #list == 0 then print("no thrusters"); os.sleep(1.5); return end

    term.clear(); term.setCursorPos(1, 1)
    print("spooling up...")
    setAll(list, 1.0)
    os.sleep(2.0)

    local f = fs.open(REPORT, "a")
    say(f, "\n--- THRUST TEST @100% ---")
    local total = 0
    for _, t in ipairs(list) do
        local kn = pcallNum(t.p, "getCurrentThrustKN") or 0
        local obs = pcallNum(t.p, "getObstruction")
        total = total + kn
        say(f, string.format("  [%s] %.3f kN  exhaust_free=%s",
            t.side, kn, obs and tostring(obs) or "n/a"))
    end
    setAll(list, 0.0)
    say(f, string.format("TOTAL @100%%: %.3f kN  TWR=%.1f  hover_throttle~%.4f",
        total, total / 1.207, total > 0 and 1.207 / total or 0))
    if f then f.close() end
    print(""); print("engines cut. press any key")
    os.pullEvent("key")
end

------------------------------------------------------------------ [6]
-- The useful data (hover point + burn rate) lives in the tiny low-throttle
-- band. A craft that is not restrained leaves the pad long before 100%, so
-- the default mode never exceeds the weight of the craft.
-- Measure burn rate at ONE throttle, with an adaptive window.
-- Fuel is reported in whole mB. Two effects have to be handled:
--   1. A low burn (fractions of mB/s) rounds to zero in a short window.
--   2. Stopping at the first whole-mB threshold biases the result upward,
--      because the fractional remainder is truncated. So a minimum window
--      is enforced as well as a minimum delta.
local function measureBurn(list, step, tankP, f)
    local MIN_DELTA, MIN_TIME, MAX_WAIT, SAMPLE = 4, 4.0, 45.0, 0.5
    setAll(list, step)
    os.sleep(1.2)
    refuelFromMainTank(list)
    local aTank = tankP and tankAmount(tankP) or nil
    local aBuf = totalFuel(list)
    local t0 = os.clock()
    local delta, elapsed = 0, 0
    while true do
        os.sleep(SAMPLE)
        refuelFromMainTank(list)
        local bTank = tankP and tankAmount(tankP) or nil
        local bBuf = totalFuel(list)
        elapsed = os.clock() - t0
        delta = aTank and bTank and (aTank - bTank) or (aBuf - bBuf)
        if (delta >= MIN_DELTA and elapsed >= MIN_TIME) or elapsed >= MAX_WAIT then break end
        term.setCursorPos(1, 3)
        term.clearLine()
        print(string.format("measuring burn: %d mB / %.0fs", delta, elapsed))
    end
    setAll(list, 0.0)
    return delta / math.max(elapsed, 0.001), elapsed, delta
end

local function runSweep(list, steps, title, f)
    local rows = {}
    local tankSide, tankP = findMainTank()
    say(f, "\n--- " .. title .. " ---")
    if tankSide then
        say(f, string.format("main tank on '%s', amount %s mB", tankSide,
            tostring(tankAmount(tankP))))
    else
        say(f, "main tank: NOT VISIBLE - burn measured from engine buffers only")
    end
    say(f, "  throttle   thrust_kN   TWR    airflow")
    say(f, "  (thrust only - burn is measured separately at 2 points)")

    for i, step in ipairs(steps) do
        setAll(list, step)
        os.sleep(1.2)                       -- let physics settle
        local kn = totalThrust(list)
        local airflow = 0
        for _, t in ipairs(list) do airflow = airflow + (pcallNum(t.p, "getAirflowMs") or 0) end

        local row = { step = step, kn = kn, airflow = airflow,
                      twr = kn / 1.207, burn = nil }
        rows[#rows + 1] = row

        local line = string.format("  %8.4f  %10.3f  %7.2f  %7.2f",
            step, kn, row.twr, airflow)
        say(f, line)
        term.clear(); term.setCursorPos(1, 1)
        print("=== " .. title .. " ===")
        print(string.format("thrust step %d/%d  throttle %.4f", i, #steps, step))
        print(line)
        print("")
        print("Q = abort")
        local ev, p1 = os.pullEvent()
        if ev == "key" and (p1 == keys.q or p1 == keys.b) then
            say(f, "  aborted by user")
            setAll(list, 0.0)
            return rows
        end
    end
    setAll(list, 0.0)

    -- Burn is measured at just two points: the lowest and the highest step.
    -- That is all the data needed to tell constant burn from proportional.
    local lo = steps[1]
    local hi = steps[#steps]
    say(f, "")
    say(f, "--- BURN MEASUREMENT ---")
    term.clear(); term.setCursorPos(1, 1)
    print("=== BURN MEASUREMENT ===")
    print("")

    print(string.format("point 1/2: throttle %.4f", lo))
    local burnLo, winLo, dLo = measureBurn(list, lo, tankP, f)
    say(f, string.format("  %.4f -> %.4f mB/s  (%d mB over %.1fs)", lo, burnLo, dLo, winLo))

    if hi ~= lo then
        print(string.format("point 2/2: throttle %.4f", hi))
        local burnHi, winHi, dHi = measureBurn(list, hi, tankP, f)
        say(f, string.format("  %.4f -> %.4f mB/s  (%d mB over %.1fs)", hi, burnHi, dHi, winHi))

        for _, r in ipairs(rows) do
            if r.step == lo then r.burn = burnLo; r.window = winLo; r.delta = dLo end
            if r.step == hi then r.burn = burnHi; r.window = winHi; r.delta = dHi end
        end
    else
        for _, r in ipairs(rows) do
            if r.step == lo then r.burn = burnLo; r.window = winLo; r.delta = dLo end
        end
    end

    return rows
end

local function reportHover(rows, f)
    local hover, prev = nil, nil
    for _, r in ipairs(rows) do
        if r.kn >= 1.207 then hover = r; break end
        prev = r
    end
    say(f, "")
    if hover then
        say(f, string.format("hover throttle: %.4f  (weight 1.207 kN)", hover.step))
        if prev and hover.kn > prev.kn then
            local t = prev.step + (hover.step - prev.step) *
                      ((1.207 - prev.kn) / (hover.kn - prev.kn))
            say(f, string.format("interpolated  : %.5f", t))
        end
    else
        say(f, "hover throttle: not reached (craft never lifted in this range)")
    end

    -- Burn is only sampled at the two ends of the sweep, so the hover point
    -- usually has no measurement of its own. Interpolate when possible.
    local bLo, bHi, sLo, sHi
    for _, r in ipairs(rows) do
        if r.burn and r.burn > 0 then
            if not bLo then bLo, sLo = r.burn, r.step end
            bHi, sHi = r.burn, r.step
        end
    end
    if bLo and hover then
        local hb = bLo
        if bHi and sHi > sLo and hover.step > sLo then
            hb = bLo + (bHi - bLo) * ((hover.step - sLo) / (sHi - sLo))
            say(f, string.format("burn at hover : %.4f mB/s (interpolated)", hb))
        else
            say(f, string.format("burn at hover : %.4f mB/s (from nearest sample)", hb))
        end
        if hb > 0 then
            say(f, string.format("24000 mB lasts: %.0f s (%.1f min)", 24000 / hb, 24000 / hb / 60))
        end
    elseif bLo then
        say(f, string.format("burn (lowest step) : %.4f mB/s", bLo))
    else
        say(f, "burn: no measurement taken")
    end

    -- The decisive question for the flight profile: does fuel burn scale with
    -- throttle, or is there a fixed cost per second regardless of power?
    say(f, "")
    say(f, "--- BURN vs THROTTLE ---")
    local first, last
    for _, r in ipairs(rows) do
        if r.burn and r.burn > 0 then
            if not first then first = r end
            last = r
        end
    end
    if first and last and last.step > first.step then
        local burnRatio = last.burn / first.burn
        local powRatio = last.step / first.step
        say(f, string.format("throttle x%.0f  ->  burn x%.2f",
            powRatio, burnRatio))
        if burnRatio < 1.3 then
            say(f, "VERDICT: burn is ~CONSTANT per second, independent of throttle.")
            say(f, "  -> throttling down saves no fuel. 24000 mB is a hard")
            say(f, "     time limit no matter how gently you fly.")
        elseif burnRatio > powRatio * 0.7 then
            say(f, "VERDICT: burn scales ~LINEARLY with throttle.")
            say(f, "  -> flying at low throttle massively extends range.")
        else
            say(f, "VERDICT: burn scales PARTIALLY (fixed cost + variable part).")
        end
    else
        say(f, "not enough non-zero burn samples to judge scaling")
    end
    return hover
end

local function throttleSweep()
    local list = collectThrusters()
    if #list == 0 then return end

    term.clear(); term.setCursorPos(1, 1)
    print("=== THROTTLE SWEEP ===")
    print("")
    print("[S] SAFE low sweep (recommended)")
    print("    steps up to 0.02 only - craft should")
    print("    barely leave the ground.")
    print("")
    print("[F] FULL sweep (craft WILL fly)")
    print("    steps up to 1.00 - restraint required.")
    print("")
    print("[B] cancel")
    local _, k = os.pullEvent("key")

    local SAFE = { 0.0002, 0.0005, 0.001, 0.002, 0.005, 0.01, 0.02 }
    local FULL = { 0.0002, 0.0005, 0.001, 0.002, 0.005, 0.01, 0.02,
                   0.05, 0.10, 0.25, 0.50, 0.75, 1.00 }

    local steps, title
    if k == keys.s then
        steps, title = SAFE, "THROTTLE SWEEP (safe)"
    elseif k == keys.f then
        steps, title = FULL, "THROTTLE SWEEP (full)"
        term.clear(); term.setCursorPos(1, 1)
        print("FULL sweep goes to 100% thrust.")
        print("")
        print("The craft MUST be unable to leave.")
        print("Any of these works:")
        print(" - build it inside a 1-wide shaft")
        print(" - blocks directly ABOVE the nose")
        print(" - tether the top under a ceiling")
        print("")
        print("But you probably do not need [F]:")
        print("[S] already gives the hover point and")
        print("burn rate, which is the useful data.")
        print("")
        print("[ENTER] I understand   [B] cancel")
        local _, k2 = os.pullEvent("key")
        if k2 ~= keys.enter then return end
    else
        return
    end

    local fuel0 = totalFuel(list)
    local f = fs.open(REPORT, "a")
    say(f, "")
    say(f, string.format("engine fuel before sweep: %d mB", fuel0))
    if fuel0 == 0 then
        say(f, "WARNING: engine buffers empty - thrust may read 0 or be unfuelled")
    end

    local rows = runSweep(list, steps, title, f)
    local hover = reportHover(rows, f)
    say(f, "engines cut to 0")
    if f then f.close() end

    term.clear(); term.setCursorPos(1, 1)
    print("=== SWEEP DONE ===")
    print(hover and string.format("hover throttle: %.4f", hover.step) or "hover: n/a")
    print("")
    print("saved to " .. REPORT)
    print("press any key")
    os.pullEvent("key")
end

------------------------------------------------------------------ [7]
local function fluidPlumbing()
    term.clear(); term.setCursorPos(1, 1)
    print("=== FLUID PLUMBING TEST ===")
    print("")
    print("pullFluid(fromName) only works when")
    print("fromName is a peripheral THIS computer sees.")
    print("")
    print("[ENTER] run   [B] cancel")
    local _, k = os.pullEvent("key")
    if k ~= keys.enter then return end

    local f = fs.open(REPORT, "a")
    say(f, "\n=== FLUID PLUMBING TEST ===")

    local names = peripheral.getNames()
    table.sort(names)
    say(f, string.format("peripherals: %d (%s)", #names, table.concat(names, ", ")))

    -- getNames() only lists blocks that register a Lua API. A Create pipe or a
    -- plain fluid tank does NOT appear here, which is why the computer cannot
    -- pull from it. Probe every side anyway so the user can see the truth.
    say(f, "")
    say(f, "side probe (getType on all 6 sides):")
    local SIDES = { "top", "bottom", "left", "right", "front", "back" }
    local known = {}
    for _, n in ipairs(names) do known[n] = true end
    for _, side in ipairs(SIDES) do
        local typ = peripheral.getType(side)
        local mark = known[side] and "" or "   <- not a peripheral"
        say(f, string.format("  %-7s %s%s", side,
            typ and tostring(typ) or "nothing", mark))
    end

    -- Who speaks fluid?
    local fluidCaps = {}
    for _, side in ipairs(names) do
        local p = peripheral.wrap(side)
        local typ = peripheral.getType(side) or "?"
        local caps = {}
        if has(p, "tanks") then caps[#caps + 1] = "tanks" end
        if has(p, "pullFluid") then caps[#caps + 1] = "pullFluid" end
        if has(p, "pushFluid") then caps[#caps + 1] = "pushFluid" end
        say(f, string.format("  [%s] %-24s %s", side, typ,
            #caps > 0 and table.concat(caps, ",") or "no fluid API"))
        if has(p, "tanks") then fluidCaps[#fluidCaps + 1] = side end
    end

    say(f, "")
    say(f, "tank contents:")
    drainTankInfo(f)

    -- Try every thruster pulling from every other peripheral.
    say(f, "")
    say(f, "pull attempts (limit 250 mB):")
    local list = collectThrusters()
    local moved = 0
    for _, t in ipairs(list) do
        local before = pcallNum(t.p, "getFuelAmountMb") or 0
        for _, src in ipairs(names) do
            if src ~= t.side then
                local ok, res = pcall(t.p.pullFluid, src, 250)
                local after = pcallNum(t.p, "getFuelAmountMb") or 0
                local delta = after - before
                if ok and (delta > 0 or (type(res) == "number" and res > 0)) then
                    say(f, string.format("  [%s].pullFluid(%s) -> +%d mB  (ret=%s)",
                        t.side, src, delta, tostring(res)))
                    moved = moved + delta
                    before = after
                end
            end
        end
        if before == 0 then
            say(f, string.format("  [%s] still empty", t.side))
        end
    end

    say(f, "")
    if moved > 0 then
        say(f, string.format("RESULT: pullFluid works, moved %d mB total.", moved))
        say(f, "You can drop the pump: make the tank a peripheral and pull from it.")
    else
        say(f, "RESULT: nothing moved.")
        say(f, "No fluid tank is registered as a peripheral for this computer,")
        say(f, "so pullFluid has no valid source. Keep the Create pump,")
        say(f, "or bring a Fluid Tank adjacent / onto a wired network.")
    end

    if f then f.close() end
    print(""); print("saved to " .. REPORT .. " - press any key")
    os.pullEvent("key")
end

------------------------------------------------------------------ [4]
local function showReport()
    term.clear(); term.setCursorPos(1, 1)
    if not fs.exists(REPORT) then print("no report yet"); os.sleep(1.5); return end
    local f = fs.open(REPORT, "r")
    local txt = f.readAll(); f.close()
    local n = 0
    for ln in txt:gmatch("[^\n]*") do
        print(ln); n = n + 1
        if n % 17 == 0 then
            print("-- more --")
            os.pullEvent("key")
        end
    end
    print("\npress any key")
    os.pullEvent("key")
end

------------------------------------------------------------------ main
while true do
    term.clear(); term.setCursorPos(1, 1)
    term.setTextColor(colors.yellow)
    print("=== MISSILE DIAGNOSTICS v2 ===")
    term.setTextColor(colors.white)
    print("[1] Full scan (safe)")
    print("[2] Gravity / world")
    print("[3] Thrust test 100% (FIRES)")
    print("[4] Show saved report")
    print("[6] Throttle sweep (FIRES)")
    print("[7] Fluid plumbing test")
    print("[5] Exit")
    local _, k = os.pullEvent("key")
    if k == keys.one or k == keys.numPad1 then fullScan()
    elseif k == keys.two or k == keys.numPad2 then gravityInfo()
    elseif k == keys.three or k == keys.numPad3 then thrustTest()
    elseif k == keys.four or k == keys.numPad4 then showReport()
    elseif k == keys.six or k == keys.numPad6 then throttleSweep()
    elseif k == keys.seven or k == keys.numPad7 then fluidPlumbing()
    elseif k == keys.five or k == keys.numPad5 or k == keys.b then
        term.clear(); term.setCursorPos(1, 1); return
    end
end
