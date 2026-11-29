-- ==================================================================
--  READY/ COMPAT PROBE  (run on any computer in the Vestalis build)
--  Purpose: confirm this is the build the ready/ scripts were written
--  for, and report every external API they depend on as OK / MISSING.
--  Safe: every call is pcall-guarded, the script never crashes and
--  never needs thrusters, a modem or a craft to run.
--  Output is ASCII only.
-- ==================================================================

local out = {}
local function p(...) out[#out + 1] = string.format(...) end

-- ---- result collector -------------------------------------------------
local okN, missN = 0, 0
local function chk(label, present, detail)
    if present then okN = okN + 1 else missN = missN + 1 end
    p("  [%s] %-34s %s", present and "OK  " or "MISS", label, detail or "")
end

-- ---- safe helpers -----------------------------------------------------
local function call(f, ...)
    if type(f) ~= "function" then return false, nil end
    local r = table.pack(pcall(f, ...))
    if not r[1] then return false, tostring(r[2]) end
    return true, r[2], r[3], r[4], r[5], r[6]
end

-- ==================================================================
p("== READY/ COMPAT PROBE ==")
p("")

-- ---- 1. platform / version -------------------------------------------
p("-- 1. Platform")
local dev = nil
local ok, v = call(computer and computer.getDeviceInfo)
if ok and type(v) == "table" then dev = v end
if dev then
    p("  bios    : %s", tostring(dev.bios))
    p("  cpu     : %s", tostring(dev.cpu))
    p("  lua     : %s", tostring(dev.lua))
    p("  computer: %s", tostring(dev.computerCraft))
else
    p("  computer.getDeviceInfo: n/a")
end
chk("computer.getDeviceInfo", type(dev) == "table")
chk("os.version", type(os) == "table" and type(os.version) == "function",
    type(os.version) == "function" and tostring(select(1, call(os.version))) or "")

-- ---- 2. Lua / base library -------------------------------------------
p("")
p("-- 2. Lua base")
chk("bit (LuaJIT)", type(bit) == "table", "used by password hash")
chk("bit32", type(bit32) == "table", "fallback if bit missing")
chk("textutils.serialize", type(textutils) == "table" and type(textutils.serialize) == "function")
chk("textutils.unserialize", type(textutils) == "table" and type(textutils.unserialize) == "function")
chk("parallel.waitForAll", type(parallel) == "table" and type(parallel.waitForAll) == "function",
    "missile flight tick")
chk("debug.traceback", type(debug) == "table" and type(debug.traceback) == "function")
chk("table.pack/unpack", type(table.pack) == "function" and type(table.unpack) == "function")
chk("pcall returns ok flag", (function()
    local a, b = pcall(function() return 1 end)
    return a == true and b == 1
end)())

-- ---- 3. os / fs -------------------------------------------------------
p("")
p("-- 3. os / fs")
local eok, utc = call(os.epoch, "utc")
chk("os.epoch(utc)", eok and type(utc) == "number" and utc > 0, tostring(utc))
local eok2, ing = call(os.epoch, "ingame")
chk("os.epoch(ingame)", eok2 and type(ing) == "number", tostring(ing))
local dok, day = call(os.day)
chk("os.day", dok, tostring(day))
local tok, tm = call(os.time)
chk("os.time", tok, tostring(tm))
local fok, free = call(fs.getFreeSpace, "/")
chk("fs.getFreeSpace", fok and type(free) == "number", tostring(free) .. " B")
chk("fs.attributes", type(fs) == "table" and type(fs.attributes) == "function")
local wok, h = call(fs.open, "probe.tmp", "w")
if wok and h then pcall(h.write, "x"); pcall(h.close) end
local rok, rh = call(fs.open, "probe.tmp", "r")
local rd = rok and rh and pcall(rh.readAll)
if rh then pcall(rh.close) end
pcall(fs.delete, "probe.tmp")
chk("fs round-trip", rd == true)

-- ---- 4. term / colors -----------------------------------------------
p("")
p("-- 4. term / colors")
local sok, w, hh = call(term.getSize)
chk("term.getSize", sok and type(w) == "number", string.format("%sx%s", tostring(w), tostring(hh)))
chk("colors table", type(colors) == "table", type(colors.grey) == "number" and "grey present" or "no grey")
chk("keys table", type(keys) == "table")
for _, k in ipairs({ "space", "enter", "up", "down", "backspace" }) do
    chk("keys." .. k, type(keys) == "table" and type(keys[k]) == "number",
        type(keys) == "table" and tostring(keys[k]) or "")
end

-- ---- 5. peripheral core ---------------------------------------------
p("")
p("-- 5. peripheral core")
chk("peripheral.getNames", type(peripheral.getNames) == "function")
chk("peripheral.getType", type(peripheral.getType) == "function")
chk("peripheral.isPresent", type(peripheral.isPresent) == "function")
chk("peripheral.wrap", type(peripheral.wrap) == "function")
chk("peripheral.find", type(peripheral.find) == "function")

local names = {}
local nok, res = call(peripheral.getNames)
if nok and type(res) == "table" then names = res end
p("")
p("-- 6. Attached peripherals (%d)", #names)
if #names == 0 then p("  (none attached)") end
local typeCount = {}
for _, n in ipairs(names) do
    local tok2, t = call(peripheral.getType, n)
    local ts = tok2 and tostring(t) or "?"
    typeCount[ts] = (typeCount[ts] or 0) + 1
    p("  %-28s %s", n, ts)
end
p("")
p("-- 7. Type histogram")
local keysT = {}
for t in pairs(typeCount) do keysT[#keysT + 1] = t end
table.sort(keysT)
for _, t in ipairs(keysT) do p("  %-32s x%d", t, typeCount[t]) end

-- ---- 8. Sable physics globals (missile only) ------------------------
p("")
p("-- 8. Sable physics (global API, not peripherals)")
chk("sublevel global", type(sublevel) == "table", "pose / velocity / mass")
chk("aero global", type(aero) == "table", "getGravity")
for _, m in ipairs({ "getLogicalPose", "getLinearVelocity", "getAngularVelocity", "getMass" }) do
    chk("sublevel." .. m, type(sublevel) == "table" and type(sublevel[m]) == "function")
end
chk("aero.getGravity", type(aero) == "table" and type(aero.getGravity) == "function")
-- live call (returns nil off a craft, which is fine; we only need no crash)
local pok, pose = call(sublevel and sublevel.getLogicalPose)
p("  live sublevel.getLogicalPose: %s", pok and (type(pose) == "table" and "table" ..
    (pose.x and string.format(" x=%.1f y=%.1f z=%.1f", pose.x or 0, pose.y or 0, pose.z or 0)
     or "(empty table)")) or "nil (" .. tostring(pose) .. ")")
local gok, g = call(aero and aero.getGravity)
p("  live aero.getGravity        : %s", gok and tostring(g) or "nil (" .. tostring(g) .. ")")

-- ---- 9. modem (all three nodes) --------------------------------------
p("")
p("-- 9. Modem")
local mok, modem = call(peripheral.find, "modem")
chk("peripheral.find(modem)", type(modem) == "table")
if type(modem) == "table" then
    for _, m in ipairs({ "open", "close", "transmit", "isWireless" }) do
        chk("modem." .. m, type(modem[m]) == "function")
    end
    local ook, ow = call(modem.isWireless)
    p("  isWireless: %s", tostring(ow))
    local tok3, tmo = call(modem.transmit, 65534, 1, { probe = true })
    p("  transmit(65534,1,{}) : %s", tok3 and tostring(tmo) or "err " .. tostring(tmo))
end

-- ---- 10. thrusters (missile) ----------------------------------------
p("")
p("-- 10. Thrusters (create_propulsion / Sable)")
local thr = {}
for _, n in ipairs(names) do
    local tok2, t = call(peripheral.getType, n)
    local hit = false
    if t == "thruster" then hit = true end
    if type(t) == "table" then
        for _, v in ipairs(t) do if v == "thruster" then hit = true end end
    end
    if hit then thr[#thr + 1] = n end
end
p("  found: %d", #thr)
if #thr > 0 then
    local wok2, eng = call(peripheral.wrap, thr[1])
    if type(eng) == "table" then
        for _, m in ipairs({ "setPowerNormalized", "getFuelAmountMb",
                            "getFuelCapacityMb", "getObstruction", "pullFluid" }) do
            chk("thruster." .. m, type(eng[m]) == "function")
        end
    end
else
    p("  (no thruster attached - skip, not an error on a bench computer)")
end

-- ---- 11. password hash sanity ---------------------------------------
p("")
p("-- 11. FNV-1a hash (password gate)")
local function hashWith(b)
    if type(b) ~= "table" or type(b.bxor) ~= "function" or type(b.band) ~= "function" then
        return nil, "bit module missing"
    end
    local hash = 2166136261
    for i = 1, #("STRIKE") do
        hash = b.bxor(hash, string.byte("STRIKE", i))
        hash = b.band(hash * 16777619, 0xFFFFFFFF)
    end
    return string.format("%08x", hash)
end
local hv, herr = hashWith(bit)
if hv then
    p("  bit.bxor   -> %s", hv)
    chk("hash via bit", true)
else
    chk("hash via bit", false, herr)
    local hv2, herr2 = hashWith(bit32)
    if hv2 then p("  bit32.bxor -> %s  (USE THIS)", hv2) end
    chk("hash via bit32", hv2 ~= nil, herr2 or "")
end

-- ---- summary ---------------------------------------------------------
p("")
p("== SUMMARY: %d OK / %d MISSING ==", okN, missN)
p("If 'lua' above is not LuaJ and 'bit' is MISS, patch the three")
p("startup.lua files: replace bit. with bit32. (bxor/band/... exist in both).")
p("If sublevel/aero are MISS, the missile autopilot cannot fly - check that")
p("create_avionics + cc_sable are loaded and the computer is mounted on a craft.")

local text = table.concat(out, "\n")
print(text)
local f = fs.open("compat_probe.txt", "w")
if f then f.write(text .. "\n"); f.close(); print("\nsaved -> compat_probe.txt") end
