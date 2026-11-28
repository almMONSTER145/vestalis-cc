-- bias.lua — систематическая ошибка вдоль/поперёк движения цели.
-- Если k=0.5 недостреливает ровно на половину лида, то проекция ошибки на
-- направление движения должна быть положительной и равной 0.5*v*t.
local function num(l, k) local v = l:match(k .. "=([%d%.%-]+)") return v and tonumber(v) end

local function load(tag, kf)
  local shots, scores, order = {}, {}, {}
  for l in io.lines("run_t32_t33.txt") do
    l = l:gsub("%s+$", "")
    local n = l:match(tag .. " shot (%d+)")
    if n then
      n = tonumber(n)
      local ax, _, az = l:match("aim=%(([%d%.%-]+),([%d%.%-]+),([%d%.%-]+)")
      local vx, _, vz = l:match("vmeas=%(([%d%.%-]+),([%d%.%-]+),([%d%.%-]+)")
      shots[n] = { ax = tonumber(ax), az = tonumber(az), vx = tonumber(vx), vz = tonumber(vz),
                   t = num(l, "t"), age = num(l, "age"), lag = num(l, "lag"),
                   range = num(l, "range"), collapse = l:match("collapse=(%w+)") }
      order[#order + 1] = n
    end
    n = l:match(tag .. " score (%d+)")
    if n and not l:match("extrapolated") then
      local px, _, pz = l:match("actual=%(([%d%.%-]+),([%d%.%-]+),([%d%.%-]+)")
      scores[tonumber(n)] = { err = num(l, "lead_err"), px = tonumber(px), pz = tonumber(pz) }
    end
  end
  return shots, scores, order, kf
end

local function stats(t)
  table.sort(t)
  local n = #t
  if n == 0 then return "n=0" end
  local s = 0
  for _, v in ipairs(t) do s = s + v end
  local med = n % 2 == 1 and t[(n + 1) / 2] or (t[n / 2] + t[n / 2 + 1]) / 2
  return ("n=%3d med=%+.2f mean=%+.2f sd=%.2f"):format(n, med, s / n, (function()
    local m = s / n
    local q = 0
    for _, v in ipairs(t) do q = q + (v - m) ^ 2 end
    return math.sqrt(q / n)
  end)())
end

for _, spec in ipairs { { "T32", 0.5, "40-60" }, { "T33", 1.0, "40-60" } } do
  local shots, scores, order, kf = load(spec[1], spec[2])
  local along, across, mag = {}, {}, {}
  local alongFrac = {}
  for _, n in ipairs(order) do
    local sh, sc = shots[n], scores[n]
    if sh and sc and sc.px and sh.range and sh.range >= 40 and sh.range < 60
       and sh.collapse ~= "true" and sh.collapse ~= "still" and sh.collapse ~= "fast" and sh.vx then
      -- точка, откуда стреляли: aim минус применённый лид
      local L = (sh.t + sh.age + sh.lag) * kf
      local px = sh.ax - sh.vx * L
      local pz = sh.az - sh.vz * L
      -- единичный вектор движения цели
      local sp = math.sqrt(sh.vx ^ 2 + sh.vz ^ 2)
      if sp > 0.10 then
        local ux, uz = sh.vx / sp, sh.vz / sp
        local ex, ez = sc.px - px, sc.pz - pz
        local a = ex * ux + ez * uz
        local c = -ex * uz + ez * ux
        along[#along + 1] = a
        across[#across + 1] = c
        mag[#mag + 1] = math.sqrt(ex * ex + ez * ez)
        -- сколько это в долях лида
        alongFrac[#alongFrac + 1] = a / (sp * L)
      end
    end
  end
  print(("%s (fired k=%.1f), range 40-60, no collapse"):format(spec[1], kf))
  print("   along  " .. stats(along))
  print("   across " .. stats(across))
  print("   |horiz|" .. stats(mag))
  print("   along as a fraction of the applied lead " .. stats(alongFrac))
  print("")
end
