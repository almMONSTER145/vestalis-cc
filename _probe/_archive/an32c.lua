-- an32c.lua — пересчёт вариантов прицела по существующим логам.
-- aim записан, vmeas записан, t/age/lag записаны -> recover pos, then rebuild.
--   lead(k, droop) = (t + age + lag) * k
--   aim.x = pos.x + vx*lead                     (horizontal, unaffected by droop)
--   aim.y = pos.y + up - DROOP*lead^2 * k       (the term under test)
-- so:  pos.x = aim.x - vx*lead_fired,  pos.y = aim.y - up + DROOP*lead_fired^2*k_fired
local DROOP = 0.04
local UP    = 0.9
local FILE  = ... or "t32_log.txt"
local TAG   = ... and select(2, ...) or "T32"
-- The scale the run actually fired with, so pos is recovered with the same
-- droop that was taken out of it. Getting this wrong shifts every recovered
-- pos.y by DROOP*(L^2*k) - up to 2.4 blocks at a 9 tick flight - and quietly
-- contaminates all variants except the one that matches it.
local KFIRED = tonumber(... and select(3, ...)) or 0.5

local function num(l, k)
  local v = l:match(k .. "=([%d%.%-]+)")
  return v and tonumber(v)
end

local shots, scores = {}, {}
local f = assert(io.open(FILE, "r"))
for l in f:lines() do
  l = l:gsub("%s+$", "")
  local n = l:match(TAG .. " shot (%d+)")
  if n then
    local ax, ay, az = l:match("aim=%(([%d%.%-]+),([%d%.%-]+),([%d%.%-]+)")
    local vx, vy, vz = l:match("vmeas=%(([%d%.%-]+),([%d%.%-]+),([%d%.%-]+)")
    shots[tonumber(n)] = {
      ax = tonumber(ax), ay = tonumber(ay), az = tonumber(az),
      vx = tonumber(vx), vy = tonumber(vy), vz = tonumber(vz),
      t = num(l, "t"), age = num(l, "age"), lag = num(l, "lag"),
      collapse = l:match("collapse=(%w+)"),
    }
  end
  n = l:match(TAG .. " score (%d+)")
  if n and not l:match("extrapolated") then
    local px, py, pz = l:match("actual=%(([%d%.%-]+),([%d%.%-]+),([%d%.%-]+)")
    scores[tonumber(n)] = { err = num(l, "lead_err"),
                            px = tonumber(px), py = tonumber(py), pz = tonumber(pz) }
  end
end
f:close()

local function stats(t)
  table.sort(t)
  local n = #t
  if n == 0 then return "n=0" end
  local s = 0
  for _, v in ipairs(t) do s = s + v end
  local med = n % 2 == 1 and t[(n + 1) / 2] or (t[n / 2] + t[n / 2 + 1]) / 2
  local h06 = 0
  for _, v in ipairs(t) do if v <= 0.6 then h06 = h06 + 1 end end
  return ("n=%d med=%.2f mean=%.2f <=0.60: %d (%.0f%%)"):format(n, med, s / n, h06, 100 * h06 / n)
end

local variants = {
  { k = 0.5, droop = true,  name = "A k=0.50 +droop (as fired)" },
  { k = 0.5, droop = false, name = "B k=0.50 no droop" },
  { k = 1.0, droop = false, name = "C k=1.00 no droop" },
  { k = 1.0, droop = true,  name = "D k=1.00 +droop" },
  { k = 0.75, droop = false, name = "E k=0.75 no droop" },
  { k = 0.0, droop = false, name = "F no lead at all" },
}
local res = {}
for i = 1, #variants do res[i] = {} end
local resStill, resMove = {}, {}
for i = 1, #variants do resStill[i], resMove[i] = {}, {} end
local maxDelta = 0

for n, sc in pairs(scores) do
  local sh = shots[n]
  if sh and sh.ax and sc.px then
    local Lf = (sh.t + sh.age + sh.lag) * KFIRED
    local px = sh.ax - sh.vx * Lf
    local pz = sh.az - sh.vz * Lf
    local py = sh.ay - UP + DROOP * Lf * Lf * KFIRED
    for i, v in ipairs(variants) do
      local L = (sh.t + sh.age + sh.lag) * v.k
      local ax = px + sh.vx * L
      local az = pz + sh.vz * L
      local ay = py + UP - (v.droop and DROOP * L * L * v.k or 0)
      local e = math.sqrt((sc.px - ax) ^ 2 + (sc.py - ay) ^ 2 + (sc.pz - az) ^ 2)
      res[i][#res[i] + 1] = e
      local sp = math.sqrt(sh.vx ^ 2 + sh.vz ^ 2)
      local bucket = sp < 0.10 and resStill or resMove
      bucket[i][#bucket[i] + 1] = e
    end
    -- validation of the reconstruction against the logged error
    local L = (sh.t + sh.age + sh.lag) * KFIRED
    local ay = py + UP - DROOP * L * L * KFIRED
    local eA = math.sqrt((sc.px - sh.ax) ^ 2 + (sc.py - sh.ay) ^ 2 + (sc.pz - sh.az) ^ 2)
    local d = math.abs(eA - sc.err)
    if d > maxDelta then maxDelta = d end
  end
end

print(FILE .. "  reconstruction error vs logged lead_err: max " .. ("%.3f"):format(maxDelta))
print("\nALL SCORED SHOTS")
for i, v in ipairs(variants) do print(("  %-30s %s"):format(v.name, stats(res[i]))) end
print("\nTARGET STANDING (sp < 0.10)")
for i, v in ipairs(variants) do print(("  %-30s %s"):format(v.name, stats(resStill[i]))) end
print("\nTARGET MOVING (sp >= 0.10)")
for i, v in ipairs(variants) do print(("  %-30s %s"):format(v.name, stats(resMove[i]))) end
