-- detail.lua — T32 против T33 на равной дальности, с half и временем полёта
local function num(l, k) local v = l:match(k .. "=([%d%.%-]+)") return v and tonumber(v) end

local function load(tag)
  local shots, scores = {}, {}
  for l in io.lines("run_t32_t33.txt") do
    l = l:gsub("%s+$", "")
    local n = l:match(tag .. " shot (%d+)")
    if n then
      local vx, _, vz = l:match("vmeas=%(([%d%.%-]+),([%d%.%-]+),([%d%.%-]+)")
      shots[tonumber(n)] = { t = num(l, "t"), range = num(l, "range"),
                             collapse = l:match("collapse=(%w+)"),
                             vx = tonumber(vx), vz = tonumber(vz), v = num(l, "v") }
    end
    n = l:match(tag .. " score (%d+)")
    if n and not l:match("extrapolated") then
      scores[tonumber(n)] = { err = num(l, "lead_err"), none = num(l, "none"),
                              half = num(l, "half"), range = num(l, "range") }
    end
  end
  return shots, scores
end

local function stats(t)
  table.sort(t)
  local n = #t
  if n == 0 then return "n= 0" end
  local s = 0
  for _, v in ipairs(t) do s = s + v end
  local med = n % 2 == 1 and t[(n + 1) / 2] or (t[n / 2] + t[n / 2 + 1]) / 2
  local h = 0
  for _, v in ipairs(t) do if v <= 0.6 then h = h + 1 end end
  return ("n=%3d med=%.2f mean=%.2f <=0.6:%2d(%2.0f%%)"):format(n, med, s / n, h, 100 * h / n)
end

local bins = { {0,40}, {40,60}, {60,80}, {80,9999} }
for _, tag in ipairs { "T32", "T33" } do
  local shots, scores = load(tag)
  print("=== " .. tag .. " ===")
  for _, b in ipairs(bins) do
    local applied, half, none, vsum, tsum, nf = {}, {}, {}, 0, 0, 0
    for n, sc in pairs(scores) do
      local sh = shots[n]
      if sh and sc.range and sc.range >= b[1] and sc.range < b[2] then
        applied[#applied + 1] = sc.err
        if sc.half and sc.half > 0 then half[#half + 1] = sc.half end
        if sc.none and sc.none > 0 then none[#none + 1] = sc.none end
        vsum = vsum + (sh.v or 0)
        tsum = tsum + (sh.t or 0)
        if sh.collapse == "fast" then nf = nf + 1 end
      end
    end
    local n = #applied
    if n > 0 then
      print(("%3d-%4d  mean v=%.2f t=%.1f fast=%d"):format(b[1], b[2], vsum / n, tsum / n, nf))
      print("         applied " .. stats(applied))
      print("         half    " .. stats(half))
      print("         none    " .. stats(none))
    end
  end
  print("")
end

-- по времени полёта, объединив прогоны
print("=== by flight time, both runs ===")
for _, tag in ipairs { "T32", "T33" } do
  local shots, scores = load(tag)
  local tbins = { {0,6}, {6,9}, {9,12}, {12,99} }
  for _, b in ipairs(tbins) do
    local applied, none = {}, {}
    for n, sc in pairs(scores) do
      local sh = shots[n]
      if sh and sh.t and sh.t >= b[1] and sh.t < b[2] then
        applied[#applied + 1] = sc.err
        if sc.none and sc.none > 0 then none[#none + 1] = sc.none end
      end
    end
    if #applied > 0 then
      print(("%s  t %2d-%2d  applied %s"):format(tag, b[1], b[2], stats(applied)))
      print(("              none    %s"):format(stats(none)))
    end
  end
end
