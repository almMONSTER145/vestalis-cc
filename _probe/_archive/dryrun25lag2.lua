-- t25 must measure lag from the scan read, so making setYaw/setPitch or
-- fire() cost ticks must show up in the lag figure.
local SRC = arg[1] or "../temp_tests/t25_track.lua"
local COST = tonumber(arg[2]) or 0
local TICK = 0
os = os or {}
os.clock = function() return TICK / 20 end
os.date = function() return "2026-01-01 00:00:00" end
local LOG = {}
fs = { open = function() return { writeLine=function(l) LOG[#LOG+1]=tostring(l) end, close=function() end } end }
local out, realPrint = {}, print
function print(...) local p={} for i=1,select("#",...) do p[i]=tostring((select(i,...))) end out[#out+1]=table.concat(p,"\t") end
function write(...) print(...) end
function read() return "1" end
function sleep(n) TICK = TICK + math.max(1, math.floor((n or 0)*20)) end
local WALK = 0.21
local tgt = { x=60, y=173, z=130 }
local sample = { x=tgt.x, z=tgt.z, scanned=0 }
local function stepTarget() tgt.x = tgt.x + WALK
  if TICK % 5 == 0 then sample.x, sample.z, sample.scanned = tgt.x, tgt.z, TICK end end
local function makeTrack(sc,x,y,z)
  return { id=tostring(math.random(1,1e6)), entityType="minecraft:player", category="PLAYER",
           position={x=x,y=y,z=z}, velocity={x=0.08,y=-0.078,z=0.08}, scannedTime=sc } end
local RADARS = { { name="radar_bearing_0", pos={x=0,y=170,z=-20} } }
local function radarDev(self) local d={}
  d.getTracks=function() TICK=TICK+1; stepTarget()
    return { makeTrack(sample.scanned, sample.x, tgt.y, sample.z) } end
  d.getPosition=function() return self.pos end
  return d end
local mountDev = {}
mountDev.getX=function() return 36 end
mountDev.getY=function() return 173 end
mountDev.getZ=function() return 38 end
mountDev.getDirection=function() return "south" end
mountDev.isRunning=function() return true end
mountDev.setYaw=function() TICK=TICK+COST; return true end
mountDev.setPitch=function() TICK=TICK+COST; return true end
mountDev.getYaw=function() return 0 end
mountDev.getPitch=function() return 0 end
mountDev.fire=function() TICK=TICK+1+COST; return true end
mountDev.assemble=function() return true end
peripheral={}
peripheral.getNames=function() return {"radar_bearing_0"} end
peripheral.getMethods=function() return {"getTracks","getPosition"} end
peripheral.wrap=function() return radarDev(RADARS[1]) end
peripheral.find=function() return mountDev end
local chunk, err = loadfile(SRC)
if not chunk then realPrint("LOAD ERROR: "..tostring(err)); os.exit(1) end
local ok, e = pcall(chunk)
realPrint("ok="..tostring(ok)..(ok and "" or (" ERR "..tostring(e))))
local lags = {}
for _, l in ipairs(LOG) do
  local v = tonumber(l:match("lag=([%d%.]+)"))
  if v then lags[#lags+1]=v end
end
local s=0 for _,v in ipairs(lags) do s=s+v end
realPrint(("cost=%d  mean lag=%.2f  n=%d"):format(COST, #lags>0 and s/#lags or 0, #lags))
-- how many of the logged lags were rejected by the 8 tick guard
local all, kept = 0, 0
for _, l in ipairs(LOG) do
  if l:find("T25 shot") then all = all + 1 end
  if l:find("lag=") then kept = kept + 1 end
end
realPrint(("shots logged: %d"):format(all))
