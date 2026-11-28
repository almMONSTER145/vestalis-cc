-- prevvel.lua — что делать при коллапсе на большой дальности.
-- При collapse useVel={x=0,y=0,z=0}, поля y нет, поэтому вертикальный член не
-- применяется и aim.y = pos.y + up. Горизонтально aim = pos. Значит pos
-- восстанавливается точно, и можно посчитать любой кандидат.
local function num(l, k) local v = l:match(k .. "=([%d%.%-]+)") return v and tonumber(v) end

local shots, scores, order = {}, {}, {}
for l in io.lines("run_t32_t33.txt") do
  l = l:gsub("%s+$", "")
  local n = l:match("T33 shot (%d+)")
  if n then
    n = tonumber(n)
    local ax, ay, az = l:match("aim=%(([%d%.%-]+),([%d%.%-]+),([%d%.%-]+)")
    local vx, vy, vz = l:match("vmeas=%(([%d%.%-]+),([%d%.%-]+),([%d%.%-]+)")
    shots[n] = { ax = tonumber(ax), ay = tonumber(ay), az = tonumber(az),
                 vx = tonumber(vx), vy = tonumber(vy), vz = tonumber(vz),
                 t = num(l, "t"), age = num(l, "age"), lag = num(l, "lag"),
                 range = num(l, "range"), collapse = l:match("collapse=(%w+)") }
    order[#order + 1] = n
  end
  n = l:match("T33 score (%d+)")
  if n and not l:match("extrapolated") then
    local px, py, pz = l:match("actual=%(([%d%.%-]+),([%d%.%-]+),([%d%.%-]+)")
    scores[tonumber(n)] = { err = num(l, "lead_err"), horiz = num(l, "horiz"),
                            px = tonumber(px), py = tonumber(py), pz = tonumber(pz) }
  end
end
table.sort(order)

local function stats(t)
  table.sort(t)
  local n = #t
  if n == 0 then return "n=0" end
  local s = 0
  for _, v in ipairs(t) do s = s + v end
  local med = n % 2 == 1 and t[(n + 1) / 2] or (t[n / 2] + t[n / 2 + 1]) / 2
  local h = 0
  for _, v in ipairs(t) do if v <= 0.6 then h = h + 1 end end
  return ("n=%2d med=%.2f mean=%.2f <=0.6:%d"):format(n, med, s / n, h)
end

-- какая была предыдущая НЕколлапсная скорость
local prevGood = {}
local lastGood = nil
for _, n in ipairs(order) do
  prevGood[n] = lastGood
  local sh = shots[n]
  if sh and sh.collapse == "none" and sh.vx then
    lastGood = { x = sh.vx, z = sh.vz }
  end
end

local KF = 1.0
local buckets = {
  { name = "range < 45", lo = 0, hi = 45 },
  { name = "45-70",       lo = 45, hi = 70 },
  { name = "70+",         lo = 70, hi = 9999 },
}
for _, b in ipairs(buckets) do
  local zero, prev, half_ = {}, {}, {}
  local nZero, nPrev = 0, 0
  for _, n in ipairs(order) do
    local sh, sc = shots[n], scores[n]
    if sh and sc and sc.px and sh.range >= b.lo and sh.range < b.hi then
      local collapsed = (sh.collapse == "still" or sh.collapse == "fast")
      if collapsed then
        -- при коллапсе aim == pos (горизонтально), kf не нужен
        local px, pz = sh.ax, sh.az
        local L = (sh.t + sh.age + sh.lag) * KF
        local function h(ax, az)
          return math.sqrt((sc.px - ax) ^ 2 + (sc.pz - az) ^ 2)
        end
        zero[#zero + 1] = h(px, pz)
        nZero = nZero + 1
        local pg = prevGood[n]
        if pg then
          prev[#prev + 1] = h(px + pg.x * L, pz + pg.z * L)
          half_[#half_ + 1] = h(px + pg.x * L * 0.5, pz + pg.z * L * 0.5)
          nPrev = nPrev + 1
        end
      end
    end
  end
  print(b.name)
  print("   drop lead (as fired) " .. stats(zero))
  print("   previous velocity    " .. stats(prev))
  print("   half of previous     " .. stats(half_))
end
