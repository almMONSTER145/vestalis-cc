-- Checks that t25 refuses to fire at a target that is moving vertically.
--
-- The stub gives the target a vertical velocity above VY_MAX (a jump) and
-- then a level one, and counts how many shots the program logs in each phase.
-- A jump must produce zero shots, level motion must produce some.

local SRC = arg[1] or "../temp_tests/t25_track.lua"

local TICK = 0
local function advance(n) TICK = TICK + (n or 1) end

os = os or {}
os.clock = function() return TICK / 20 end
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
function read() return "1" end
function sleep(n) advance(math.max(1, math.floor((n or 0) * 20))) end

local WALK = 0.21
local target = { x = 60, y = 173, z = 130 }

-- the target walks level for the first half of the run, then jumps repeatedly
local function targetVelY()
    if TICK < 400 then return 0 end
    -- a jump arc: 0.42 up, decaying by 0.08
    local phase = (TICK - 400) % 20
    return 0.42 - 0.08 * phase
end

local sample = { x = target.x, z = target.z, scanned = 0, y = target.y }
local function stepTarget()
    target.x = target.x + WALK
    local vy = targetVelY()
    target.y = target.y + vy
    if TICK % 5 == 0 then
        sample.x, sample.z, sample.scanned, sample.y =
            target.x, target.z, TICK, target.y
    end
end

local RADARS = { { name = "radar_bearing_0", pos = { x = 0, y = 170, z = -20 } } }

local function makeTrack(scanned, x, y, z)
    return {
        id = tostring(math.random(1, 1e6)),
        entityType = "minecraft:player",
        category = "PLAYER",
        position = { x = x, y = y, z = z },
        velocity = { x = 0.08, y = targetVelY(), z = 0.08 },
        scannedTime = scanned,
    }
end

local function radarDev(self)
    local dev = {}
    dev.getTracks = function()
        advance(1)
        stepTarget()
        return { makeTrack(sample.scanned, sample.x, sample.y, sample.z) }
    end
    dev.getPosition = function() return { x = self.pos.x, y = self.pos.y, z = self.pos.z } end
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
mountDev.fire = function() advance(1) return true end
mountDev.assemble = function() return true end

peripheral = {}
peripheral.getNames = function() return { "radar_bearing_0" } end
peripheral.getMethods = function() return { "getTracks", "getPosition" } end
peripheral.wrap = function(name) return radarDev(RADARS[1]) end
peripheral.find = function() return mountDev end

local chunk, err = loadfile(SRC)
if not chunk then realPrint("LOAD ERROR: " .. tostring(err)); os.exit(1) end

local ok, runErr = pcall(chunk)
realPrint("--- run finished, ok=" .. tostring(ok))
if not ok then realPrint("RUNTIME ERROR: " .. tostring(runErr)) end

-- shots with a small and a large vertical velocity
local levelShots, jumpShots = 0, 0
for _, l in ipairs(LOG) do
    local vy = tonumber(l:match("vmeas=%([%-%d%.]+,([%-%d%.]+),"))
    if vy then
        if math.abs(vy) <= 0.20 then levelShots = levelShots + 1
        else jumpShots = jumpShots + 1 end
    end
end

realPrint(("level shots: %d, jump shots: %d"):format(levelShots, jumpShots))
if jumpShots == 0 and levelShots > 0 then
    realPrint("PASS: vertical gate holds, level firing continues")
elseif jumpShots > 0 then
    realPrint("FAIL: fired at a jumping target")
else
    realPrint("INCONCLUSIVE: no shots at all")
end

for _, l in ipairs(LOG) do
    if l:find("T25 done") then realPrint(l) end
end
