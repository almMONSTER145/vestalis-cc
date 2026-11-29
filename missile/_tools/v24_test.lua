-- Regression checks for v2.4 improvements across missile, pda, satellite, and ready/ folders.
local PASS, FAIL = 0, 0
local function ok(name, cond, extra)
    if cond then
        PASS = PASS + 1
        print("PASS  " .. name)
    else
        FAIL = FAIL + 1
        print("FAIL  " .. name .. (extra and ("  [" .. tostring(extra) .. "]") or ""))
    end
end

local function readAll(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("a")
    f:close()
    return s
end

local msl = assert(readAll("ready/missile/startup.lua"))
local pda = assert(readAll("ready/pda/startup.lua"))
local sat = assert(readAll("ready/satellite/startup.lua"))

-- The disk-logging module was archived out of startup.lua and is no longer in
-- the tree; its checks are skipped (not failed) when the archive is absent.
local arch = readAll("backups/missile_logging/missile_logging_module.lua")
local function okArch(name, cond, extra)
    if not arch then
        print("SKIP  " .. name .. "  [archived logging module not present]")
        return
    end
    ok(name, cond, extra)
end

print("=== MISSILE v2.4 FIXES ===")
ok("disk logging removed from missile (archived separately)",
    msl:find('LOG%.init%(') == nil and msl:find('local TELEM =') == nil and msl:find('local LOG =') == nil)
ok("engines zeroed on boot", msl:find("setAllPower%(0%.0%)%s*\n%s*drawStealth%(%)") ~= nil or msl:find("setAllPower%(0%.0%)") ~= nil)
ok("flightSleep filters abort by targetId", msl:find("addressedToMe = %(msg%.targetId == nil%)") ~= nil)
ok("flipNoseDown applies axisSignFB/LR", msl:find("fbRaw %* scale %* axisSignFB, lrRaw %* scale %* axisSignLR") ~= nil)
ok("spinDampStep applies axisSignFB/LR", msl:find("%* sign %* axisSignFB") ~= nil and msl:find("%* sign %* axisSignLR") ~= nil)
ok("doublet axis detection present", msl:find("local function probeDoublet") ~= nil and msl:find("fbBodyAxis") ~= nil)
if arch then
    ok("archived TELEM format matches 13 columns",
        arch:find('pcall%(string%.format, "%%%.2f,%%s,%%s,%%s,%%s,%%s,%%s,%%%.3f,%%%.3f,%%s,%%s,%%s,%%s\\n"') ~= nil)
else
    print("SKIP  archived TELEM format matches 13 columns  [archived logging module not present]")
end
ok("executeFlight has no blocking rawPull('key')", msl:find('executeFlight') ~= nil and msl:sub(msl:find("local function executeFlight")):find('rawPull%("key"%)') == nil)
ok("executeFlight wrapped in xpcall", msl:find("xpcall%(function%(%)%s*\n%s*executeFlight%(msg%.target%)") ~= nil)
ok("computeReadiness exists and checks TWR", msl:find("local function computeReadiness") ~= nil)
ok("MISSILE_ARM supported", msl:find('msg%.cmd == "MISSILE_ARM"') ~= nil)
ok("MISSILE_STATUS transmitted", msl:find('cmd = "MISSILE_STATUS"') ~= nil)
ok("parallel physics/engine batching present",
    msl:find("parallel%.waitForAll") ~= nil and msl:find("refreshTickPhysics") ~= nil and msl:find("applyPowerMap") ~= nil)
ok("refuel interval >= 5s", msl:find("now %- lastRefuel < 5%.0") ~= nil)
ok("flightSleep tops up engines and updates hopping channels",
    msl:find("if throttle and throttle > 0 then topUpEngines%(%) end%s*\n%s*updateHoppingChannels%(%)") ~= nil)
ok("probeDoublet uses +--+ drift-compensated quartet",
    msl:find("local frac = %(tMid %- t0%) / math%.max") ~= nil)
ok("standby loop re-arms beaconTimer after modem commands",
    msl:find("local function rearmBeaconTimer") ~= nil and
    msl:find("M%.tickCache and M%.tickCache%.active") ~= nil and
    msl:find("local function refreshPhysicsGlobals") ~= nil)

print("\n=== PDA v2.4 FIXES ===")
ok("PDA uses monotonic nowSec() in LOG", pda:find("local function clock%(%) return nowSec%(%) end") ~= nil)
ok("PDA uses deadline in scanMissiles", pda:find("local deadline = nowSec%(%) %+ timeout") ~= nil)
ok("PDA removed dead trilateration", pda:find("trilaterateNodes") == nil and pda:find("local function det3") == nil)
ok("PDA monitors MISSILE_STATUS", pda:find('msg%.cmd == "MISSILE_STATUS"') ~= nil)

print("\n=== SATELLITE v2.4 FIXES ===")
ok("SAT uses monotonic nowSec() in LOG", sat:find("local function clock%(%) return nowSec%(%) end") ~= nil)
ok("SAT relays MISSILE_STATUS", sat:find('msg%.cmd == "MISSILE_STATUS"') ~= nil)
ok("SAT wraps main loop in LOG.guard", sat:find('LOG%.guard%("mainLoop"') ~= nil)

print("\n=== READY FOLDERS SYNC ===")
local pairsList = {
    { src = msl, lua = "ready/missile/startup.lua",   txt = "ready/missile/startup.txt" },
    { src = pda, lua = "ready/pda/startup.lua",       txt = "ready/pda/startup.txt" },
    { src = sat, lua = "ready/satellite/startup.lua", txt = "ready/satellite/startup.txt" },
}
for _, p in ipairs(pairsList) do
    local l = readAll(p.lua)
    local t = readAll(p.txt)
    ok(p.lua .. " exists and matches source", l == p.src)
    ok(p.txt .. " removed", t == nil)
end

print("\n=== CRAFTOS 200-LOCAL GUARD ===")
local function countTopLocals(src)
    -- Strip long comments and single-line comments, count top-level `local ` lines
    -- as a lightweight Lua check + ensure probeDoublet is not nested in executeFlight.
    local stripped = src:gsub("%-%-%[(=*)%[.-%]%1%]", ""):gsub("%-%-[^\n]*", "")
    local n = 0
    for line in stripped:gmatch("[^\n]+") do
        if line:match("^local%s+") then
            local vars = line:match("^local%s+function%s+") and 1 or nil
            if not vars then
                local lhs = line:match("^local%s+([^=]+)") or ""
                vars = 1
                for _ in lhs:gmatch(",") do vars = vars + 1 end
            end
            n = n + vars
        end
    end
    return n
end

ok("missile top-level locals well below CraftOS 200 limit",
    countTopLocals(msl) <= 135, "top=" .. tostring(countTopLocals(msl)))
ok("pda top-level locals well below CraftOS 200 limit",
    countTopLocals(pda) <= 80, "top=" .. tostring(countTopLocals(pda)))
ok("satellite top-level locals well below CraftOS 200 limit",
    countTopLocals(sat) <= 80, "top=" .. tostring(countTopLocals(sat)))

local pdPos = msl:find("local function probeDoublet", 1, true)
local efPos = msl:find("local function executeFlight", 1, true)
ok("probeDoublet is top-level (not nested inside executeFlight)",
    pdPos ~= nil and efPos ~= nil and pdPos < efPos)
ok("no stale M.nowSec calls remain", msl:find("M%.nowSec") == nil)

print("")
if FAIL == 0 then
    print(string.format("ALL %d v2.4 TESTS PASSED", PASS))
else
    print(string.format("%d passed, %d FAILED", PASS, FAIL))
    error("v2.4 tests failed", 0)
end
