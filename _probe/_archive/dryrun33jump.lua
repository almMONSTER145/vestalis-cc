-- t26 against a target that walks in a short lane and jumps in a real arc.
--
-- A jump is 0.42 blocks a tick up, decaying by 0.08, back on the ground after
-- 11 ticks, then standing still for the rest of a 24 tick cycle. That is the
-- shape t25 got wrong: it extrapolated the sampled vertical velocity over a
-- five tick flight and aimed 1.7 blocks over the head.
--
-- What is checked: no shot may aim more than half a hitbox above the body.

local SRC = arg[1] or "../temp_tests/t31_track.lua"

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

local WALK = 0.21
local GROUND = 173
local tgt = { x = 60, y = GROUND, z = 130, vy = 0, dir = 1 }
local sample = { x = tgt.x, z = tgt.z, y = tgt.y, scanned = 0 }

local function stepTarget()
    -- walk back and forth in a short lane so the range stays in bounds
    tgt.x = tgt.x + WALK * tgt.dir
    if tgt.x > 70 then tgt.dir = -1 end
    if tgt.x < 50 then tgt.dir = 1 end

    local ph = TICK % 24
    if ph < 11 then
        tgt.vy = 0.42 - 0.08 * ph
        tgt.y = tgt.y + tgt.vy
        if tgt.y < GROUND then tgt.y = GROUND; tgt.vy = 0 end
    else
        tgt.vy = 0
        tgt.y = GROUND
    end

    if TICK % 5 == 0 then
        sample.x, sample.z, sample.scanned, sample.y = tgt.x, tgt.z, TICK, tgt.y
    end
end

local function makeTrack(sc, x, y, z)
    return {
        id = tostring(math.random(1, 1e6)),
        entityType = "minecraft:player",
        category = "PLAYER",
        position = { x = x, y = y, z = z },
        velocity = { x = 0.08 * tgt.dir, y = tgt.vy, z = 0.08 },
        scannedTime = sc,
    }
end

local RADARS = { { name = "radar_bearing_0", pos = { x = 0, y = 170, z = -20 } } }

local function radarDev(self)
    local d = {}
    d.getTracks = function()
        TICK = TICK + 1
        stepTarget()
        return { makeTrack(sample.scanned, sample.x, sample.y, sample.z) }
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

local n, above, worstOver, worstUnder = 0, 0, 0, 0
local levelShots, jumpShots = 0, 0
for _, l in ipairs(LOG) do
    local ay = tonumber(l:match("aim=%([%-%d%.]+,([%-%d%.]+),"))
    local py = tonumber(l:match("actual=%([%-%d%.]+,([%-%d%.]+),"))
    if ay and py then
        n = n + 1
        local over = ay - py
        if over > 0.9 then above = above + 1 end
        if over > worstOver then worstOver = over end
        if over < worstUnder then worstUnder = over end
    end
    if l:find("T33 shot") then
        local vy = tonumber(l:match("vmeas=%([%-%d%.]+,([%-%d%.]+),"))
        if vy then
            if math.abs(vy) <= 0.05 then levelShots = levelShots + 1
            else jumpShots = jumpShots + 1 end
        end
    end
end

realPrint(("scored=%d  shots on level target=%d  on jumping target=%d")
    :format(n, levelShots, jumpShots))
realPrint(("aimed over 0.9 (hitbox) above body: %d  worst over %+.2f  worst under %+.2f")
    :format(above, worstOver, worstUnder))

if n > 0 and above == 0 then
    realPrint("PASS: never aims far above the body")
elseif n == 0 then
    realPrint("INCONCLUSIVE: no scored shots")
else
    realPrint("FAIL: aimed above the body")
end

for _, l in ipairs(LOG) do
    if l:find("T33 done") or l:find("Held fire") then realPrint(l) end
end

realPrint("--- shots that aimed high ---")
local c = 0
for _, l in ipairs(LOG) do
  local ay = tonumber(l:match("aim=%([%-%d%.]+,([%-%d%.]+),"))
  local py = tonumber(l:match("actual=%([%-%d%.]+,([%-%d%.]+),"))
  if ay and py and (ay - py) > 0.5 and c < 6 then
    realPrint(l); c = c + 1
  end
end

realPrint("--- the one bad shot ---")
for _, l in ipairs(LOG) do
  local ay = tonumber(l:match("aim=%([%-%d%.]+,([%-%d%.]+),"))
  local py = tonumber(l:match("actual=%([%-%d%.]+,([%-%d%.]+),"))
  if ay and py and (ay - py) > 0.9 then realPrint(l) end
end

local vs = {}
for _, l in ipairs(LOG) do
  local v = tonumber(l:match("vert=([%-%d%.]+)"))
  if v then vs[#vs+1] = v end
end
table.sort(vs)
local s=0 for _,v in ipairs(vs) do s=s+v end
realPrint(("vert errors n=%d mean=%+.2f median=%+.2f min=%+.2f max=%+.2f")
  :format(#vs, #vs>0 and s/#vs or 0, vs[math.ceil(#vs/2)] or 0, vs[1] or 0, vs[#vs] or 0))
local inside=0
for _,v in ipairs(vs) do if math.abs(v) <= 0.9 then inside=inside+1 end end
realPrint(("inside the 1.8 hitbox: %d of %d (%.0f%%)"):format(inside, #vs, #vs>0 and inside/#vs*100 or 0))

local qs = {}
for _, l in ipairs(LOG) do
  local q = tonumber(l:match("q=([%d%.]+)"))
  if q then qs[#qs+1] = q end
end
table.sort(qs)
if #qs > 0 then
  realPrint(("quality n=%d min=%.2f med=%.2f max=%.2f"):format(#qs, qs[1], qs[math.ceil(#qs/2)], qs[#qs]))
end

local f, n2, h = {}, {}, {}
for _, l in ipairs(LOG) do
  local a = tonumber(l:match("lead_err=([%d%.]+)"))
  local b = tonumber(l:match("api=([%d%.]+)"))
  local c = tonumber(l:match("none=([%d%.]+)"))
  if a and b and c then f[#f+1]=b; n2[#n2+1]=c; h[#h+1]=a end
end
local function avg(t) local s=0 for _,v in ipairs(t) do s=s+v end return #t>0 and s/#t or 0 end
realPrint(("mean miss: applied=%.2f api=%.2f none=%.2f  n=%d"):format(avg(h), avg(f), avg(n2), #h))

-- The jump parabola is scored, not assumed. Compare it with the applied aim
-- only on the shots where a vertical lead was actually tried, otherwise the
-- average is diluted by the many shots on a target that stands.
local pair = {}
for _, l in ipairs(LOG) do
  local applied = tonumber(l:match("lead_err=([%d%.]+)"))
  local vlead = tonumber(l:match("vlead=([%d%.]+)"))
  local vert = tonumber(l:match("vert=([%-%d%.]+)"))
  if applied and vlead and vlead >= 0 then
    pair[#pair + 1] = { a = applied, v = vlead, e = vert }
  end
end
if #pair > 0 then
  local sa, sv, won = 0, 0, 0
  for _, p in ipairs(pair) do
    sa = sa + p.a; sv = sv + p.v
    if p.v < p.a then won = won + 1 end
  end
  realPrint(("vlead tried on %d shots: applied %.2f vs parabola %.2f, parabola better on %d")
    :format(#pair, sa / #pair, sv / #pair, won))
else
  realPrint("vlead never tried (no shot had |vy| over the gate)")
end
