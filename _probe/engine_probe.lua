-- ====================================================================
--   THRUSTER LINK PROBE (CC:TWEAKED) - v1.0
--
--   The question this answers: can a computer drive a Create: Propulsion
--   thruster that is NOT physically attached to it - over a wireless modem,
--   or over an ender modem?
--
--   The answer from the API, before a single block is placed: NO, not by
--   calling the thruster. Remote peripheral access (getNamesRemote,
--   getTypeRemote, getMethodsRemote, callRemote) exists ONLY on wired
--   modems - tweaked.cc states "this function only appears on wired modems" -
--   and an ender modem is still a wireless modem to isWireless(): it merely
--   has no range limit. A radio link carries modem_message payloads, not
--   method calls, so there is nothing on the far side to invoke.
--
--   What DOES work is a two-computer bridge:
--
--     [pad computer] --wireless/ender--> [craft computer] --wire--> thruster
--
--   The craft computer is wired to the thruster and calls it locally; the
--   radio only carries numbers. This program is the diagnostics that prove
--   which half you own, plus both halves of that bridge, so the answer is
--   measured on the hardware instead of taken on trust.
--
--   Sections:
--     1. helpers
--     2. report sink (screen + probe.txt)
--     3. peripheral types, thruster scan, telemetry, power
--     4. modem survey      - which modems exist, do they expose remote calls
--     5. local peripheral survey
--     6. thruster survey   - the engines, their methods and their readings
--     7. verdict           - direct=YES/NO, bridge=REQUIRED/OPTIONAL
--     8. bench             - short local pulses on this computer
--     9. bridge            - the craft half of the radio link
--    10. remote            - the pad half of the radio link
--    11. main menu
-- ====================================================================

local PROBE_FILE = "probe.txt"
local PROBE_MAX_BYTES = 12288
local PROBE_CHANNEL = 48830
local BENCH_PULSE_S = 2.0

-- 1. HELPERS
local function num(v)
    if type(v) == "number" then return v end
    return tonumber(v)
end

-- CC peripherals return bound functions, so the object is never passed as
-- self. A missing method is normal here - that is exactly what the probe is
-- looking for - so every call is wrapped and a failure reads as nil.
local function try(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a = pcall(fn, ...)
    if not ok then return nil end
    return a
end

local function remote_call(name, method, ...)
    return try(peripheral.call, name, method, ...)
end

-- 2. REPORT SINK
-- Everything printed also lands in probe.txt: the terminal scrolls away, and
-- the point of the probe is a file the operator can paste back.
local report = {}

local function say(fmt, ...)
    local line
    if select("#", ...) > 0 then line = string.format(fmt, ...) else line = fmt end
    print(line)
    report[#report + 1] = line
end

local function saveReport()
    local h = fs.open(PROBE_FILE, "w")
    if not h then return end
    local bytes = 0
    for _, line in ipairs(report) do
        if bytes + #line + 1 > PROBE_MAX_BYTES then
            h.write("... truncated ...\n")
            break
        end
        h.write(line .. "\n")
        bytes = bytes + #line + 1
    end
    h.close()
end

-- 3. PERIPHERAL TYPES, THRUSTER SCAN, TELEMETRY, POWER
-- getType returns every type a peripheral claims (1.99+), and a thruster
-- registers more than one. The missile firmware keeps isThrusterType() for
-- the same reason; the same care is taken here.
local function typesOf(name)
    local out = {}
    local ok, a, b, c = pcall(peripheral.getType, name)
    if not ok then return out end
    for _, v in ipairs({ a, b, c }) do
        if type(v) == "string" then
            out[#out + 1] = v
        elseif type(v) == "table" then
            for _, s in ipairs(v) do
                if type(s) == "string" then out[#out + 1] = s end
            end
        end
    end
    return out
end

local function hasType(name, wanted)
    for _, t in ipairs(typesOf(name)) do
        if t == wanted then return true end
    end
    return false
end

local function findThrusters()
    local out = {}
    for _, name in ipairs(peripheral.getNames()) do
        if hasType(name, "thruster") then out[#out + 1] = name end
    end
    return out
end

-- getCurrentThrustKN overstates by ~1000x on this pack (586.667 where the
-- measured thrust is 0.459 kN), so the number is reported as thrust_raw and
-- never fed into a calculation.
local function telemetry(list)
    local t = { n = #list, fuel = 0, cap = 0, thrustRaw = 0, obs = nil }
    for _, name in ipairs(list) do
        local a = num(remote_call(name, "getFuelAmountMb"))
        local c = num(remote_call(name, "getFuelCapacityMb"))
        local th = num(remote_call(name, "getCurrentThrustKN"))
        local o = num(remote_call(name, "getObstruction"))
        if a then t.fuel = t.fuel + a end
        if c then t.cap = t.cap + c end
        if th then t.thrustRaw = t.thrustRaw + th end
        if o and (t.obs == nil or o < t.obs) then t.obs = o end
    end
    return t
end

-- peripheral.call throws when the method is absent, so a successful pcall is
-- the only evidence that the throttle was actually written.
local function setPower(list, p)
    p = math.max(0, math.min(1, num(p) or 0))
    local applied = 0
    for _, name in ipairs(list) do
        if pcall(peripheral.call, name, "setPowerNormalized", p) then
            applied = applied + 1
        end
    end
    return applied
end

-- The bridge and the remote talk over the air, so they need the radio modem
-- specifically. A computer can carry both kinds at once - a wired modem for
-- the engine and a wireless one for the link - and taking whichever modem
-- comes first in getNames() would silently pick the cable and then never hear
-- a packet. isWireless() is the only reliable discriminator: an ender modem
-- answers true as well, it just has no range limit.
local function findRadioModem()
    local firstWired = nil
    for _, name in ipairs(peripheral.getNames()) do
        if hasType(name, "modem") then
            local m = peripheral.wrap(name)
            if try(m.isWireless) then return m, name, false end
            firstWired = firstWired or name
        end
    end
    return nil, firstWired, firstWired ~= nil
end

-- 4. MODEM SURVEY
-- The whole point: a wired modem answers for its network, a wireless or ender
-- modem has no remote methods at all. Printing have=0 of=7 is the proof.
local REMOTE_API = {
    "getNamesRemote", "isPresentRemote", "getTypeRemote",
    "hasTypeRemote", "getMethodsRemote", "callRemote", "getNameLocal",
}

local function surveyModems()
    say("== modems ==")
    local found = {}
    for _, name in ipairs(peripheral.getNames()) do
        if hasType(name, "modem") then
            local m = peripheral.wrap(name)
            local wireless = try(m.isWireless)
            local have = 0
            for _, method in ipairs(REMOTE_API) do
                if type(m[method]) == "function" then have = have + 1 end
            end
            local entry = {
                name = name,
                modem = m,
                wireless = wireless and true or false,
                remoteApi = have > 0,
                names = {},
            }
            say("modem %s wireless=%s remote_api=%s have=%d of=%d",
                name, tostring(entry.wireless),
                entry.remoteApi and "present" or "absent",
                have, #REMOTE_API)
            if entry.remoteApi then
                local localName = try(m.getNameLocal)
                if localName then say("modem %s net_name=%s", name, tostring(localName)) end
                local names = try(m.getNamesRemote) or {}
                say("modem %s remote_count=%d", name, #names)
                for _, rn in ipairs(names) do
                    local rt = try(m.getTypeRemote, rn)
                    local rm = try(m.getMethodsRemote, rn) or {}
                    say("remote %s type=%s methods=%d",
                        tostring(rn), tostring(rt or "?"), #rm)
                    entry.names[#entry.names + 1] = { name = rn, type = tostring(rt or "?") }
                end
            end
            found[#found + 1] = entry
        end
    end
    if #found == 0 then say("none - no modem on this computer") end
    return found
end

-- 5. LOCAL PERIPHERAL SURVEY
-- With a wired modem the network's peripherals appear HERE as well, wrapped
-- like local ones. Seeing the thruster in this list is the other half of the
-- proof that a cable reaches where radio cannot.
local function surveyPeripherals()
    say("== local peripherals ==")
    local names = peripheral.getNames()
    if #names == 0 then say("none") end
    for _, name in ipairs(names) do
        local ts = typesOf(name)
        local methods = peripheral.getMethods(name) or {}
        say("periph %s type=%s methods=%d",
            name, table.concat(ts, "+"), #methods)
    end
end

-- 6. THRUSTER SURVEY
local function surveyThrusters(list)
    say("== thrusters ==")
    if #list == 0 then
        say("none attached to this computer")
        return
    end
    for _, name in ipairs(list) do
        local methods = peripheral.getMethods(name) or {}
        say("thruster %s methods=%s", name, table.concat(methods, " "))
        local t = telemetry({ name })
        say("thruster %s fuel=%d/%d thrust_raw=%.1f obs=%s",
            name, t.fuel, t.cap, t.thrustRaw, tostring(t.obs))
    end
end

-- 7. VERDICT
local function verdict(modems, thrusters)
    say("== verdict ==")
    local wiredApi, wirelessApi, remoteThruster = false, false, false
    local wiredLocalThruster = false
    for _, m in ipairs(modems) do
        if m.remoteApi then
            if m.wireless then wirelessApi = true else wiredApi = true end
            for _, r in ipairs(m.names) do
                if r.type == "thruster" then
                    remoteThruster = true
                    if not m.wireless then wiredLocalThruster = true end
                end
            end
        end
    end
    say("wired_remote_api=%s", wiredApi and "present" or "absent")
    say("wireless_remote_api=%s", wirelessApi and "present" or "absent")
    say("remote_thruster_visible=%s", remoteThruster and "YES" or "NO")
    say("local_thrusters=%d", #thrusters)
    -- Three distinct answers, because "a cable reaches the engine" and "the
    -- engine is on this computer" are not the same thing:
    --   direct=YES      radio alone reached a thruster (unexpected - reported)
    --   wired=YES       a cable reached it; a radio still cannot, so the
    --                   bridge is required to drive it from somewhere else
    --   both absent     nothing was found
    if wirelessApi and remoteThruster then
        say("verdict direct=YES")
        say("verdict bridge=OPTIONAL")
    elseif remoteThruster or #thrusters > 0 then
        say("verdict direct=NO")
        say("verdict wired=YES")
        say("verdict bridge=REQUIRED")
    else
        say("verdict direct=NO")
        say("verdict bridge=REQUIRED")
    end
    if wiredLocalThruster then
        say("note cable reaches the thruster - this computer can drive it locally")
    end
    say("note ender modems report wireless=true and expose no remote calls")
    say("note next: run this file on the craft computer, pick [3] bridge,")
    say("note then run it on the pad computer, pick [4] remote")
    saveReport()
end

local function scan()
    report = {}
    local id = (os.getComputerID and os.getComputerID()) or -1
    local label = (os.getComputerLabel and os.getComputerLabel()) or nil
    say("== probe start ==")
    say("computer id=%d label=%s", id, label or "none")
    say("channel=%d", PROBE_CHANNEL)
    local modems = surveyModems()
    local thrusters = findThrusters()
    surveyPeripherals()
    surveyThrusters(thrusters)
    verdict(modems, thrusters)
    print("")
    print("report saved to " .. PROBE_FILE)
end

-- 8. BENCH
-- A pulse, not a hold. Holding a throttle while the operator walks away from
-- the keyboard is how engines end up burning unattended; a timed pulse still
-- proves the command reaches the engine, and the fuel counter proves it burned.
local function pulse(list, pct)
    local before = telemetry(list)
    setPower(list, pct / 100)
    local timer = os.startTimer(BENCH_PULSE_S)
    local killed = false
    while true do
        local ev, a = os.pullEventRaw()
        if ev == "terminate" then killed = true; break end
        if ev == "timer" and a == timer then break end
    end
    setPower(list, 0)
    local after = telemetry(list)
    print(string.format("p=%.2f burned=%d mB fuel=%d/%d thrust_raw=%.1f obs=%s",
        pct / 100, before.fuel - after.fuel, after.fuel, after.cap,
        after.thrustRaw, tostring(after.obs)))
    return killed
end

local function bench()
    local list = findThrusters()
    if #list == 0 then
        print("No thruster attached to this computer - nothing to test.")
        return
    end
    print("Thrusters: " .. table.concat(list, " "))
    print(string.format("Each pulse lasts %.1f s and always ends at power 0.",
        BENCH_PULSE_S))
    print("Keep the plume clear.")
    while true do
        write("pulse 5-100, [0] stop, [q] quit: ")
        local s = read()
        if not s then break end
        s = s:lower()
        if s == "q" then break end
        local pct = tonumber(s)
        if pct == 0 then
            setPower(list, 0)
            print("power 0")
        elseif pct then
            if pulse(list, math.max(5, math.min(100, pct))) then break end
        end
    end
    setPower(list, 0)
end

-- 9. BRIDGE
-- The craft half. It executes power commands for anyone on PROBE_CHANNEL,
-- because a radio has no notion of who is allowed; arming is a human decision
-- taken at the keyboard, and Ctrl+T drops the throttle to zero on the way out.
local function bridge()
    local modem, side, wiredOnly = findRadioModem()
    if not modem then
        if wiredOnly then
            print(string.format("Only a wired modem on %s - it cannot reach a radio.",
                tostring(side)))
            print("The bridge needs a wireless or ender modem for the link.")
        else
            print("No modem on this computer.")
        end
        return
    end
    local list = findThrusters()
    if #list == 0 then
        print("No thruster attached - this computer cannot be the bridge.")
        return
    end
    print(string.format("Bridge on %s, channel %d, thrusters %d",
        tostring(side), PROBE_CHANNEL, #list))
    print("Any computer on that channel can set power.")
    write("ENTER arms, Ctrl+T stops: ")
    read()
    modem.open(PROBE_CHANNEL)
    setPower(list, 0)
    print("armed, listening...")
    local raw = os.pullEventRaw
    while true do
        local ev, _, _, replyCh, msg = raw()
        if ev == "terminate" then break end
        if ev == "modem_message" and type(msg) == "table" then
            local kind = msg.k
            if kind == "set" then
                local p = math.max(0, math.min(1, num(msg.p) or 0))
                setPower(list, p)
                local t = telemetry(list)
                t.k, t.p = "ack", p
                pcall(modem.transmit, replyCh or PROBE_CHANNEL,
                    replyCh or PROBE_CHANNEL, t)
            elseif kind == "get" or kind == "ping" then
                local t = telemetry(list)
                t.k = "ack"
                pcall(modem.transmit, replyCh or PROBE_CHANNEL,
                    replyCh or PROBE_CHANNEL, t)
            end
        end
    end
    setPower(list, 0)
    print("bridge stopped, power 0")
end

-- 10. REMOTE
-- The pad half. Same file, same channel; only the modem differs. Quitting
-- sends a zero first, so leaving the menu cannot leave a burning engine.
local function remote()
    local modem, side, wiredOnly = findRadioModem()
    if not modem then
        if wiredOnly then
            print(string.format("Only a wired modem on %s - it cannot reach a radio.",
                tostring(side)))
            print("The remote needs a wireless or ender modem.")
        else
            print("No modem on this computer.")
        end
        return
    end
    modem.open(PROBE_CHANNEL)
    print(string.format("Remote on %s, channel %d", tostring(side), PROBE_CHANNEL))
    local raw = os.pullEventRaw

    local function send(tbl)
        pcall(modem.transmit, PROBE_CHANNEL, PROBE_CHANNEL, tbl)
    end

    local function waitAck(timeout)
        local timer = os.startTimer(timeout)
        while true do
            local ev, a, _, _, msg = raw()
            if ev == "terminate" then return "terminate" end
            if ev == "modem_message" and type(msg) == "table" and msg.k == "ack" then
                os.cancelTimer(timer)
                return msg
            elseif ev == "timer" and a == timer then
                return nil
            end
        end
    end

    while true do
        write("power 0-100 (q): ")
        local s = read()
        if not s then break end
        s = s:lower()
        if s == "q" then break end
        local pct = tonumber(s)
        if pct then
            pct = math.max(0, math.min(100, pct))
            send({ k = "set", p = pct / 100, from = os.getComputerID() })
            local ack = waitAck(3)
            if ack == "terminate" then
                send({ k = "set", p = 0 })
                return
            elseif ack then
                print(string.format("ack p=%.2f fuel=%d/%d thrust_raw=%.1f obs=%s",
                    ack.p or 0, ack.fuel or 0, ack.cap or 0,
                    ack.thrustRaw or 0, tostring(ack.obs)))
            else
                print("no ack - bridge not armed, wrong channel or out of range")
            end
        end
    end
    send({ k = "set", p = 0 })
    print("power 0 sent")
end

-- 11. MAIN MENU
local function main()
    scan()
    print("")
    while true do
        print("[1] scan  [2] bench  [3] bridge  [4] remote  [q] quit")
        write("> ")
        local s = read()
        if not s then break end
        s = s:lower()
        if s == "q" then break
        elseif s == "1" then scan()
        elseif s == "2" then bench()
        elseif s == "3" then bridge()
        elseif s == "4" then remote()
        end
    end
end

main()
