-- Dry run of t17_track.lua against stubbed CC peripherals.
-- Catches nil indexing, wrong field names and control-flow errors without the
-- game. The stub pretends to be one radar seeing a moving player, plus a mount.

local SRC = arg[1] or "t17_track.lua"

-- ---- stubs -------------------------------------------------------------
local TICK = 0
local function advance(n) TICK = TICK + (n or 1) end

os = os or {}
os.clock = function() return TICK / 20 end
os.date = function() return "2026-01-01 00:00:00" end
os.epoch = function() return math.floor(TICK * 50) end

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

local ANSWER = "1"
function read() return ANSWER end
function sleep(n) advance(1) end

-- the target: a player running side to side inside the radar's view
local target = { x = 60, y = 176, z = 130, vx = -0.3, vy = 0, vz = 0.1 }
local phase = 0

local function makeTrack(scanned)
    return {
        id = tostring(math.random(1, 1e6)),
        entityType = "minecraft:player",
        category = "PLAYER",
        position = { x = target.x, y = target.y, z = target.z },
        velocity = { x = target.vx, y = target.vy, z = target.vz },
        scannedTime = scanned,
    }
end

local function radarDev()
    local dev = {}
    dev.getTracks = function()
        advance(1)
        -- bounce between two walls so it stays in range the whole run
        phase = phase + 1
        if phase % 200 == 0 then
            target.vx = -target.vx
            target.vz = -target.vz
        end
        target.x = target.x + target.vx
        target.z = target.z + target.vz
        -- rescan every 5 ticks, like the real one
        local scanned = TICK - (TICK % 5)
        return { makeTrack(scanned) }
    end
    dev.getPosition = function() return { x = 0, y = 170, z = -20 } end
    return dev
end

local mountDev = {}
mountDev.getX = function() return 36 end
mountDev.getY = function() return 173 end
mountDev.getZ = function() return 38 end
mountDev.getDirection = function() return "south" end
mountDev.isRunning = function() return true end
mountDev.setYaw = function() return true end
mountDev.setPitch = function() return true end
mountDev.getYaw = function() return 0 end
mountDev.getPitch = function() return 0 end
mountDev.fire = function() return true end
mountDev.assemble = function() return true end

peripheral = {}
peripheral.getNames = function() return { "radar_bearing_0" } end
peripheral.getMethods = function(n)
    return { "getTracks", "getPosition", "getDishCount" }
end
peripheral.wrap = function(n) return radarDev() end
peripheral.find = function(t) return mountDev end

-- ---- run ---------------------------------------------------------------
local chunk, err = loadfile(SRC)
if not chunk then
    realPrint("LOAD ERROR: " .. tostring(err))
    os.exit(1)
end
local ok, runErr = pcall(chunk)
realPrint("--- run finished, ok=" .. tostring(ok))
if not ok then realPrint("RUNTIME ERROR: " .. tostring(runErr)) end
realPrint("--- last screen lines ---")
for i = math.max(1, #out - 25), #out do realPrint(out[i]) end
local nShot, nScore, nExtra = 0, 0, 0
local errs = {}
for _, l in ipairs(LOG) do
    if l:find("T17 shot") then nShot = nShot + 1 end
    if l:find("T17 score") and l:find("lead_err") then
        nScore = nScore + 1
        local e = tonumber(l:match("lead_err=([%d%.]+)"))
        if e then errs[#errs + 1] = e end
    end
    if l:find("extrapolated") then nExtra = nExtra + 1 end
end
table.sort(errs)
realPrint(("--- log: %d lines, %d shots, %d scored, %d extrapolated")
    :format(#LOG, nShot, nScore, nExtra))
if #errs > 0 then
    local sum = 0
    for _, e in ipairs(errs) do sum = sum + e end
    realPrint(("--- lead error: median %.2f, mean %.2f, worst %.2f")
        :format(errs[math.ceil(#errs / 2)], sum / #errs, errs[#errs]))
end
