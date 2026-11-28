-- t28 against a target that reverses direction at random intervals.
--
-- The point of this stub is to answer one question with the log of a single
-- pass: when the target turns, is a half lead better than a full one? The
-- program scores the same shot against three aim points, so the stub only has
-- to make the target turn and then report which variant came closer.
--
-- A turn cannot be seen in the radar data before it happens: the scan is five
-- ticks apart and the shell is in the air for five to fifteen. So the only
-- thing that can be chosen in advance is the fraction of the lead.

local SRC = arg[1] or "../temp_tests/t28_track.lua"
local TURN_EVERY = tonumber(arg[2]) or 30   -- ticks between reversals

local TICK = 0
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
    local p = {}
    for i = 1, select("#", ...) do p[i] = tostring((select(i, ...))) end
    out[#out + 1] = table.concat(p, "\t")
end
function write(...) print(...) end
function read() return "1" end
function sleep(n) TICK = TICK + math.max(1, math.floor((n or 0) * 20)) end

-- the target runs along x, turning around every TURN_EVERY ticks
local WALK = 0.25
local tgt = { x = 60, y = 173, z = 130, dir = 1 }
local sample = { x = tgt.x, z = tgt.z, scanned = 0 }

local function stepTarget()
    if TICK > 0 and TICK % TURN_EVERY == 0 then tgt.dir = -tgt.dir end
    tgt.x = tgt.x + WALK * tgt.dir
    if tgt.x > 85 then tgt.dir = -1 end
    if tgt.x < 45 then tgt.dir = 1 end
    if TICK % 5 == 0 then
        sample.x, sample.z, sample.scanned = tgt.x, tgt.z, TICK
    end
end

local function makeTrack(sc, x, y, z)
    return {
        id = tostring(math.random(1, 1e6)),
        entityType = "minecraft:player",
        category = "PLAYER",
        position = { x = x, y = y, z = z },
        velocity = { x = 0.08 * tgt.dir, y = -0.078, z = 0 },
        scannedTime = sc,
    }
end

local RADARS = { { name = "radar_bearing_0", pos = { x = 0, y = 170, z = -20 } } }

local function radarDev(self)
    local d = {}
    d.getTracks = function()
        TICK = TICK + 1
        stepTarget()
        return { makeTrack(sample.scanned, sample.x, tgt.y, sample.z) }
    end
    d.getPosition = function() return self.pos end
    return d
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
mountDev.fire = function() TICK = TICK + 1; return true end
mountDev.assemble = function() return true end

peripheral = {}
peripheral.getNames = function() return { "radar_bearing_0" } end
peripheral.getMethods = function() return { "getTracks", "getPosition" } end
peripheral.wrap = function() return radarDev(RADARS[1]) end
peripheral.find = function() return mountDev end

local chunk, err = loadfile(SRC)
if not chunk then realPrint("LOAD ERROR: " .. tostring(err)); os.exit(1) end
local ok, e = pcall(chunk)
realPrint("ok=" .. tostring(ok) .. (ok and "" or (" ERR " .. tostring(e))))

-- average miss for each lead variant
local half, full, none = {}, {}, {}
for _, l in ipairs(LOG) do
    local a = tonumber(l:match("lead_err=([%d%.]+)"))
    local b = tonumber(l:match("full=([%d%.]+)"))
    local c = tonumber(l:match("none=([%d%.]+)"))
    if a and b and c then
        half[#half + 1] = a
        full[#full + 1] = b
        none[#none + 1] = c
    end
end

local function stats(t)
    if #t == 0 then return 0, 0, 0 end
    local s = 0
    for _, v in ipairs(t) do s = s + v end
    table.sort(t)
    return s / #t, t[math.ceil(#t / 2)], t[#t]
end

local function inside(t)
    local n = 0
    for _, v in ipairs(t) do if v <= 0.30 then n = n + 1 end end
    return n
end

if #half > 0 then
    local hm, hmed, hmax = stats(half)
    local fm, fmed, fmax = stats(full)
    local nm, nmed, nmax = stats(none)
    realPrint(("turn every %d ticks, %d scored shots"):format(TURN_EVERY, #half))
    realPrint(("  half lead: mean %.2f  median %.2f  worst %.2f  in hitbox %d%%")
        :format(hm, hmed, hmax, math.floor(inside(half) * 100 / #half)))
    realPrint(("  full lead: mean %.2f  median %.2f  worst %.2f  in hitbox %d%%")
        :format(fm, fmed, fmax, math.floor(inside(full) * 100 / #full)))
    realPrint(("  no lead  : mean %.2f  median %.2f  worst %.2f  in hitbox %d%%")
        :format(nm, nmed, nmax, math.floor(inside(none) * 100 / #none)))

    local best = "half"
    local bestScore = hm
    if fm < bestScore then best, bestScore = "full", fm end
    if nm < bestScore then best, bestScore = "none", nm end
    realPrint("best average miss: " .. best)
else
    realPrint("INCONCLUSIVE: no scored shots")
end

for _, l in ipairs(LOG) do
    if l:find("T28 done") then realPrint(l) end
end

local ls, tc = {}, {}
for _, l in ipairs(LOG) do
  local a = tonumber(l:match("lead=([%d%.]+)"))
  local b = tonumber(l:match("turns=(%d+)"))
  if a then ls[#ls+1]=a end
  if b then tc[#tc+1]=b end
end
if #ls > 0 then
  local mn, mx, s = ls[1], ls[1], 0
  for _,v in ipairs(ls) do s=s+v; if v<mn then mn=v end; if v>mx then mx=v end end
  realPrint(("lead scale: min=%.2f mean=%.2f max=%.2f  turns seen: max=%d")
    :format(mn, s/#ls, mx, tc[#tc] or 0))
end
