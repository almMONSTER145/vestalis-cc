-- Dry run of t18_track.lua against stubbed CC peripherals.
-- Three radars, each reporting itself and the other two as stationary
-- CONTRAPTION tracks, plus a moving player. Checks the radar-track filter and
-- the loss / stale branches without the game.

local SRC = arg[1] or "t18_track.lua"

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

local ANSWER = "1"
function read() return ANSWER end
function sleep(n) advance(1) end

local target = { x = 60, y = 176, z = 130, vx = -0.3, vy = 0, vz = 0.1 }
local phase = 0

local RADARS = {
    { name = "radar_bearing_0", pos = { x = 0, y = 170, z = -20 } },
    { name = "radar_bearing_1", pos = { x = 40, y = 170, z = -20 } },
    { name = "radar_bearing_2", pos = { x = 40, y = 170, z = 40 } },
}

local function makeTrack(scanned, x, y, z, vx, vy, vz, etype, cat)
    return {
        id = tostring(math.random(1, 1e6)),
        entityType = etype or "minecraft:player",
        category = cat or "PLAYER",
        position = { x = x, y = y, z = z },
        velocity = { x = vx or 0, y = vy or 0, z = vz or 0 },
        scannedTime = scanned,
    }
end

-- every radar sees itself and every other radar as scenery
local function scenery(scanned)
    local t = {}
    for _, r in ipairs(RADARS) do
        t[#t + 1] = makeTrack(scanned, r.pos.x, r.pos.y + 0.5, r.pos.z,
            0, 0, 0, "entity.create.stationary_contraction", "CONTRAPTION")
    end
    return t
end

local function radarDev(self)
    local dev = {}
    dev.getTracks = function()
        advance(1)
        phase = phase + 1
        if phase % 200 == 0 then
            target.vx = -target.vx
            target.vz = -target.vz
        end
        target.x = target.x + target.vx
        target.z = target.z + target.vz

        local scanned = TICK - (TICK % 5)
        local tracks = scenery(scanned)

        local ph = phase % 97
        if ph >= 80 and ph < 90 then return tracks end     -- target out of view
        if ph >= 90 then                                    -- radar repeats an old scan
            tracks[#tracks + 1] = makeTrack(TICK - 40, target.x, target.y, target.z,
                target.vx, target.vy, target.vz)
            return tracks
        end
        tracks[#tracks + 1] = makeTrack(scanned, target.x, target.y, target.z,
            target.vx, target.vy, target.vz)
        return tracks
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
mountDev.fire = function() return true end
mountDev.assemble = function() return true end

peripheral = {}
peripheral.getNames = function()
    local n = {}
    for i, r in ipairs(RADARS) do n[i] = r.name end
    return n
end
peripheral.getMethods = function()
    return { "getTracks", "getPosition", "getDishCount" }
end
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
local ok, runErr = pcall(chunk)
realPrint("--- run finished, ok=" .. tostring(ok))
if not ok then realPrint("RUNTIME ERROR: " .. tostring(runErr)) end

realPrint("--- screen ---")
for i = 1, math.min(#out, 18) do realPrint(out[i]) end

local nShot, nScore, nExtra = 0, 0, 0
local errs = {}
for _, l in ipairs(LOG) do
    if l:find("T18 shot") then nShot = nShot + 1 end
    if l:find("T18 score") and l:find("lead_err") then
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
