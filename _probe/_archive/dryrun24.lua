-- Dry run of t24_firerate.lua against stubbed CC peripherals.
--
-- Modelling note. In real CC the wall clock runs on its own: a loop pass
-- costs whatever the Lua code and the peripheral calls cost, and os.clock()
-- itself is free. A stub cannot reproduce that, so time is advanced per pass
-- by a configurable amount instead:
--
--     arg[2]  interval the stub launches shells at
--     arg[3]  shots the stub launches
--     arg[4]  ticks one loop pass costs (default 1)
--
-- With a cheap pass the program should reproduce the launch interval; with an
-- expensive pass it should report the honest lower rate instead of lying.

local SRC = arg[1] or "t24_firerate.lua"
local STUB_INTERVAL = tonumber(arg[2]) or 2
local STUB_SHOTS = tonumber(arg[3]) or 64
local PASS_COST = tonumber(arg[4]) or 1

local TICK = 0
local calls = 0

local V0, DRAG, GRAV = 7.520, 0.01, 0.025
local PITCH_DEG = 15
local MUZ = { x = 36, y = 173 + 2.5, z = 38 }

local shells = {}
local firedCount = 0
local lastFireTick = -1000

local function launch()
    firedCount = firedCount + 1
    local rp = math.rad(PITCH_DEG)
    shells[#shells + 1] = {
        x = MUZ.x, y = MUZ.y, z = MUZ.z,
        vx = 0, vy = V0 * math.sin(rp), vz = V0 * math.cos(rp),
    }
end

local function stepShells()
    local keep = {}
    for _, s in ipairs(shells) do
        s.x = s.x + s.vx * (1 - 0.5 * DRAG)
        s.y = s.y + s.vy - 0.5 * GRAV
        s.z = s.z + s.vz * (1 - 0.5 * DRAG)
        s.vx = s.vx * (1 - DRAG)
        s.vy = s.vy * (1 - DRAG) - GRAV
        s.vz = s.vz * (1 - DRAG)
        if s.z - MUZ.z < 90 then keep[#keep + 1] = s end
    end
    shells = keep
end

-- advance the world; the shell launcher keeps its own schedule
local function advance(n)
    for _ = 1, (n or 1) do
        TICK = TICK + 1
        if TICK - lastFireTick >= STUB_INTERVAL and firedCount < STUB_SHOTS then
            lastFireTick = TICK
            launch()
        end
        stepShells()
    end
end

os = os or {}
-- one loop pass costs PASS_COST ticks; every few clock reads stands for a pass
os.clock = function()
    calls = calls + 1
    if calls % 4 == 0 then advance(PASS_COST) end
    return TICK / 20
end
os.date = function() return "2026-01-01 00:00:00" end

local LOG = {}
fs = {
    open = function()
        return { writeLine = function(l) LOG[#LOG + 1] = tostring(l) end,
                 close = function() end }
    end,
}

local out = {}
local realPrint = print
function print(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
    out[#out + 1] = table.concat(parts, "\t")
end
function write(...) print(...) end
function read() return "y" end
function sleep(n) advance(math.max(1, math.floor((n or 0) * 20))) end

local lastScan = -100
local scanCache = nil
local function radarTracks()
    if TICK - lastScan >= 5 then
        lastScan = TICK
        local t = {}
        for i, s in ipairs(shells) do
            t[#t + 1] = {
                id = "shell" .. i .. "_" .. TICK,
                entityType = "entity.createbigcannons.autocannon_projectile",
                category = "PROJECTILE",
                position = { x = s.x, y = s.y, z = s.z },
                velocity = { x = s.vx, y = s.vy, z = s.vz },
                scannedTime = TICK,
            }
        end
        scanCache = t
    end
    return scanCache or {}
end

local RADARS = { { name = "radar_bearing_0" }, { name = "radar_bearing_1" } }

local function radarDev(self)
    local dev = {}
    dev.getTracks = function() return radarTracks() end
    dev.getPosition = function() return { x = 0, y = 170, z = -20 } end
    return dev
end

local mountDev = {}
mountDev.getX = function() return MUZ.x end
mountDev.getY = function() return 173 end
mountDev.getZ = function() return MUZ.z end
mountDev.getDirection = function() return "south" end
mountDev.isRunning = function() return true end
mountDev.setYaw = function() return true end
mountDev.setPitch = function() return true end
mountDev.getYaw = function() return 0 end
mountDev.getPitch = function() return PITCH_DEG end
mountDev.fire = function() return true end
mountDev.assemble = function() return true end

peripheral = {}
peripheral.getNames = function()
    local n = {}
    for i, r in ipairs(RADARS) do n[i] = r.name end
    return n
end
peripheral.getMethods = function() return { "getTracks", "getPosition" } end
peripheral.wrap = function(name)
    for _, r in ipairs(RADARS) do
        if r.name == name then return radarDev(r) end
    end
end
peripheral.find = function(t) return mountDev end

local chunk, err = loadfile(SRC)
if not chunk then
    realPrint("LOAD ERROR: " .. tostring(err))
    os.exit(1)
end

local ok, runErr
local co = coroutine.create(chunk)
local steps = 0
while coroutine.status(co) ~= "dead" and steps < 2000000 and TICK < 100000 do
    local ok2, e = coroutine.resume(co)
    if not ok2 then ok, runErr = false, e break end
    steps = steps + 1
end
if ok == nil then ok = coroutine.status(co) == "dead" end

realPrint(("--- run finished, ok=%s tick=%d passCost=%d")
    :format(tostring(ok), TICK, PASS_COST))
if runErr then realPrint("RUNTIME ERROR: " .. tostring(runErr)) end

realPrint("--- screen ---")
for i = 1, math.min(#out, 60) do realPrint(out[i]) end

realPrint("--- checks ---")
local implied, gapRate = nil, nil
for _, l in ipairs(LOG) do
    local v = l:match("implied_interval=([%d%.]+)")
    if v then implied = tonumber(v) end
    local g = l:match("rate=([%d%.]+)")
    if g then gapRate = tonumber(g) end
end

if implied then
    local errTicks = math.abs(implied - STUB_INTERVAL)
    realPrint(("stub interval %d, measured %s ticks, error %.2f")
        :format(STUB_INTERVAL, tostring(implied), errTicks))
    if errTicks > 0.6 then
        realPrint("FAIL: measured interval off by more than half a tick")
    else
        realPrint("PASS: the spacing measurement recovers the interval")
    end
else
    realPrint("FAIL: no implied_interval in the log")
end

-- with an expensive pass the program cannot keep up; it must not pretend
local achieved = gapRate or 0
local want = 20 / STUB_INTERVAL
realPrint(("achieved %s/s against a wanted %s/s with a %d-tick pass")
    :format(tostring(achieved), tostring(want), PASS_COST))
realPrint(("stub launched %d shells"):format(firedCount))

realPrint("--- log lines ---")
for _, l in ipairs(LOG) do realPrint(l) end
