-- Checks that t25 measures the lag from before the ballistic solve.
-- The stub makes solveShot expensive by advancing the clock on every
-- os.clock() call, so a correct measurement must come out above the bare
-- cost of fire().
local SRC = arg[1] or "../temp_tests/t25_track.lua"
local SOLVE_COST = tonumber(arg[2]) or 0
local TICK = 0
os = os or {}
os.clock = function() return TICK / 20 end
os.date = function() return "2026-01-01 00:00:00" end
local LOG = {}
fs = { open = function() return { writeLine = function(l) LOG[#LOG+1]=tostring(l) end, close = function() end } end }
local out, realPrint = {}, print
function print(...) local p={} for i=1,select("#",...) do p[i]=tostring((select(i,...))) end out[#out+1]=table.concat(p,"\t") end
function write(...) print(...) end
function read() return "1" end
function sleep(n) TICK = TICK + math.max(1, math.floor((n or 0)*20)) end

local WALK = 0.21
local tgt = { x = 60, y = 173, z = 130 }
local sample = { x = tgt.x, z = tgt.z, scanned = 0 }
local function stepTarget()
    tgt.x = tgt.x + WALK
    if TICK % 5 == 0 then sample.x, sample.z, sample.scanned = tgt.x, tgt.z, TICK end
end
local function makeTrack(sc,x,y,z)
    return { id=tostring(math.random(1,1e6)), entityType="minecraft:player", category="PLAYER",
             position={x=x,y=y,z=z}, velocity={x=0.08,y=-0.078,z=0.08}, scannedTime=sc }
end
local RADARS = { { name="radar_bearing_0", pos={x=0,y=170,z=-20} } }
local function radarDev(self)
    local d = {}
    d.getTracks = function() TICK = TICK + 1; stepTarget()
        return { makeTrack(sample.scanned, sample.x, tgt.y, sample.z) } end
    d.getPosition = function() return self.pos end
    return d
end
local mountDev = {}
mountDev.getX=function() return 36 end
mountDev.getY=function() return 173 end
mountDev.getZ=function() return 38 end
mountDev.getDirection=function() return "south" end
mountDev.isRunning=function() return true end
mountDev.setYaw=function() TICK = TICK + (tonumber(arg[2]) or 0); return true end
mountDev.setPitch=function() TICK = TICK + (tonumber(arg[2]) or 0); return true end
mountDev.getYaw=function() return 0 end
mountDev.getPitch=function() return 0 end
mountDev.fire=function() TICK = TICK + 1; return true end
mountDev.assemble=function() return true end
peripheral = {}
peripheral.getNames=function() return {"radar_bearing_0"} end
peripheral.getMethods=function() return {"getTracks","getPosition"} end
peripheral.wrap=function() return radarDev(RADARS[1]) end
peripheral.find=function() return mountDev end

-- make every math call inside solveShot cost a tick
if SOLVE_COST > 0 then
    local realSqrt, realCos, realSin = math.sqrt, math.cos, math.sin
    math.sqrt = function(v) TICK = TICK + SOLVE_COST; return realSqrt(v) end
    math.cos = function(v) TICK = TICK + SOLVE_COST; return realCos(v) end
    math.sin = function(v) TICK = TICK + SOLVE_COST; return realSin(v) end
end

local chunk, err = loadfile(SRC)
if not chunk then realPrint("LOAD ERROR: "..tostring(err)); os.exit(1) end
local ok, runErr = pcall(chunk)
realPrint("--- ok="..tostring(ok))
if not ok then realPrint("ERR: "..tostring(runErr)) end

local lags, solves = {}, {}
for _, l in ipairs(LOG) do
    local lag = tonumber(l:match("lag=([%d%.]+)"))
    local solve = tonumber(l:match("solve=([%d%.]+)"))
    if lag then lags[#lags+1] = lag end
    if solve then solves[#solves+1] = solve end
end
local function avg(t) if #t==0 then return 0 end local s=0 for _,v in ipairs(t) do s=s+v end return s/#t end
realPrint(("solveCost=%d  mean solve=%.2f  mean lag=%.2f  n=%d")
    :format(SOLVE_COST, avg(solves), avg(lags), #lags))
if #lags > 0 then
    if avg(lags) >= 1.0 then realPrint("lag is measured from before the solve")
    else realPrint("FAIL: lag does not include the solve") end
end
for _, l in ipairs(LOG) do
    if l:find("T25 done") then realPrint(l) end
end
for _, l in ipairs(LOG) do
    if l:find("T25 scan offset") then realPrint(l) end
end
