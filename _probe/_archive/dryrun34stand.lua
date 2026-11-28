-- Dry run of t31_track.lua against stubbed CC peripherals.
--
-- The stub stands still: this is the t32 regression case (collapse on a still target) the way the real mod does: the reported velocity
-- is getDeltaMovement(), which for a walking player is 0.08 with a downward
-- vertical part, while the player actually moves 0.21 blocks/tick. If the
-- program uses the reported velocity the lead will be wrong by a factor of
-- 2.6; if it measures the speed from consecutive scans the lead will be right.

local SRC = arg[1] or "t31_track.lua"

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

-- the target walks at 0.21 blocks/tick, but reports getDeltaMovement()
local WALK = 0.0
local target = { x = 60, y = 173, z = 130, dir = 1 }
local phase = 0

local RADARS = {
    { name = "radar_bearing_0", pos = { x = 0, y = 170, z = -20 } },
    { name = "radar_bearing_1", pos = { x = 40, y = 170, z = -20 } },
}

local function makeTrack(scanned, x, y, z, etype, cat)
    -- what the mod reports: getDeltaMovement(), not the real travel
    return {
        id = tostring(math.random(1, 1e6)),
        entityType = etype or "minecraft:player",
        category = cat or "PLAYER",
        position = { x = x, y = y, z = z },
        velocity = { x = 0.08, y = -0.078, z = 0.08 },
        scannedTime = scanned,
    }
end

local function scenery(scanned)
    local t = {}
    for _, r in ipairs(RADARS) do
        t[#t + 1] = {
            id = tostring(math.random(1, 1e6)),
            entityType = "entity.create.stationary_contraction",
            category = "CONTRAPTION",
            position = { x = r.pos.x, y = r.pos.y + 0.5, z = r.pos.z },
            velocity = { x = 0, y = 0, z = 0 },
            scannedTime = scanned,
        }
    end
    return t
end

-- the target walks every tick, but the radar only samples it every 5 ticks,
-- which is exactly the situation in game
local sample = { x = target.x, z = target.z, scanned = 0 }
local function stepTarget()
    phase = phase + 1
    -- no reversals: pure straight-line walk
    target.x = target.x + WALK * target.dir
    if TICK % 5 == 0 then
        sample.x, sample.z, sample.scanned = target.x, target.z, TICK
    end
end

local function radarDev(self)
    local dev = {}
    dev.getTracks = function()
        advance(1)
        stepTarget()
        local scanned = sample.scanned
        local tracks = scenery(scanned)
        local ph = phase % 97
        if ph >= 80 and ph < 90 then return tracks end
        if ph >= 90 then
            tracks[#tracks + 1] = makeTrack(TICK - 40, sample.x, target.y, sample.z)
            return tracks
        end
        tracks[#tracks + 1] = makeTrack(scanned, sample.x, target.y, sample.z)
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
for i = 1, math.min(#out, 14) do realPrint(out[i]) end

local nShot, nScore, nExtra = 0, 0, 0
local errs, vmeas, vapi = {}, {}, {}
for _, l in ipairs(LOG) do
    if l:find("T34 shot") then
        nShot = nShot + 1
        local vx, vy, vz = l:match("vmeas=%(([%-%d%.]+),([%-%d%.]+),([%-%d%.]+)%)")
        if vx then
            vmeas[#vmeas + 1] = math.sqrt(tonumber(vx) ^ 2 + tonumber(vy) ^ 2 + tonumber(vz) ^ 2)
        end
        local ax, ay, az = l:match("vapi=%(([%-%d%.]+),([%-%d%.]+),([%-%d%.]+)%)")
        if ax then
            vapi[#vapi + 1] = math.sqrt(tonumber(ax) ^ 2 + tonumber(ay) ^ 2 + tonumber(az) ^ 2)
        end
    end
    if l:find("T34 score") and l:find("lead_err") then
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
if #vmeas > 0 then
    local s = 0
    for _, v in ipairs(vmeas) do s = s + v end
    realPrint(("--- measured speed %.3f blocks/tick (real %.3f)")
        :format(s / #vmeas, WALK))
end
if #vapi > 0 then
    local s = 0
    for _, v in ipairs(vapi) do s = s + v end
    realPrint(("--- reported speed %.3f blocks/tick (getDeltaMovement)")
        :format(s / #vapi))
end


local ex, ey, ez = {}, {}, {}
for _, l in ipairs(LOG) do
    if l:find("T34 score") and l:find("lead_err") then
        local ax, ay, az = l:match("aim=%(([%-%d%.]+),([%-%d%.]+),([%-%d%.]+)%)")
        local px, py, pz = l:match("actual=%(([%-%d%.]+),([%-%d%.]+),([%-%d%.]+)%)")
        if ax then
            ex[#ex+1] = tonumber(px) - tonumber(ax)
            ey[#ey+1] = tonumber(py) - tonumber(ay)
            ez[#ez+1] = tonumber(pz) - tonumber(az)
        end
    end
end
local function avg(t) if #t==0 then return 0 end local s=0 for _,v in ipairs(t) do s=s+v end return s/#t end
realPrint(("--- mean residual dx %.3f dy %.3f dz %.3f (n=%d)"):format(avg(ex),avg(ey),avg(ez),#ex))

-- the aim point must sit exactly `up` above the reported feet
local bad = 0
for _, l in ipairs(LOG) do
    if l:find("T34 shot") then
        local ay = tonumber(l:match("aim=%([%-%d%.]+,([%-%d%.]+),"))
        if ay and math.abs(ay - (173 + 0.9)) > 0.9 then bad = bad + 1 end
    end
end
realPrint(("--- shots whose aim.y is not feet+0.9: %d"):format(bad))

realPrint("--- shot lines ---")
local shown = 0
for _, l in ipairs(LOG) do
    if l:find("T34 shot") and shown < 6 then
        realPrint(l); shown = shown + 1
    end
end
realPrint("--- end lines ---")
for _, l in ipairs(LOG) do
    if l:find("T34 done") then realPrint(l) end
end

realPrint("--- three lead variants ---")
local c = 0
for _, l in ipairs(LOG) do
  if l:find("T34 score") and l:find("api=") and c < 5 then
    realPrint(l); c = c + 1
  end
end

local cds = {}
for _, l in ipairs(LOG) do
  local c = tonumber(l:match("cd=([%d%.]+)"))
  if c then cds[#cds+1] = c end
end
if #cds > 0 then
  local s, mn, mx = 0, cds[1], cds[1]
  for _,v in ipairs(cds) do s=s+v; if v<mn then mn=v end; if v>mx then mx=v end end
  table.sort(cds)
  realPrint(("--- cd: n=%d mean=%.1f median=%.0f min=%.0f max=%.0f")
    :format(#cds, s/#cds, cds[math.ceil(#cds/2)], mn, mx))
  realPrint(("--- implied rate at mean cd: %.1f shots/s"):format(20/(s/#cds)))
end
