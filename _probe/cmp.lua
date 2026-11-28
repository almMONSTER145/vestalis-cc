-- cmp.lua — сравнение прогонов в одном файле: t32 (04:57) и t33 (04:59)
local function num(l, k) local v = l:match(k .. "=([%d%.%-]+)") return v and tonumber(v) end

local function stats(t)
  table.sort(t)
  local n = #t
  if n == 0 then return "n=0" end
  local s = 0
  for _, v in ipairs(t) do s = s + v end
  local med = n % 2 == 1 and t[(n + 1) / 2] or (t[n / 2] + t[n / 2 + 1]) / 2
  local h06, h03 = 0, 0
  for _, v in ipairs(t) do
    if v <= 0.6 then h06 = h06 + 1 end
    if v <= 0.3 then h03 = h03 + 1 end
  end
  return ("n=%3d med=%.2f mean=%.2f  <=0.3: %2d (%2.0f%%)  <=0.6: %2d (%2.0f%%)")
    :format(n, med, s / n, h03, 100 * h03 / n, h06, 100 * h06 / n)
end

local function load(tag)
  local shots, scores = {}, {}
  for l in io.lines("run_t32_t33.txt") do
    l = l:gsub("%s+$", "")
    local n = l:match(tag .. " shot (%d+)")
    if n then
      local vx, _, vz = l:match("vmeas=%(([%d%.%-]+),([%d%.%-]+),([%d%.%-]+)")
      shots[tonumber(n)] = { cd = num(l, "cd"), range = num(l, "range"), v = num(l, "v"),
                             collapse = l:match("collapse=(%w+)"),
                             vx = tonumber(vx), vz = tonumber(vz), t = num(l, "t") }
    end
    n = l:match(tag .. " score (%d+)")
    if n and not l:match("extrapolated") then
      scores[tonumber(n)] = { err = num(l, "lead_err"), horiz = num(l, "horiz"),
                              vert = num(l, "vert"), none = num(l, "none"),
                              half = num(l, "half"), api = num(l, "api"),
                              range = num(l, "range") }
    end
  end
  return shots, scores
end

local function report(tag)
  local shots, scores = load(tag)
  local all, none, half, api = {}, {}, {}, {}
  local still, fast, norm = {}, {}, {}
  local cdcount = {}
  local nStill, nFast, nNorm = 0, 0, 0
  local wLead, wNone, wHalf = 0, 0, 0
  local byRange = { {0,20}, {20,40}, {40,60}, {60,200} }
  local rangeErr, rangeNone = {}, {}
  for i = 1, #byRange do rangeErr[i], rangeNone[i] = {}, {} end

  local nshot, nscore = 0, 0
  for _ in pairs(shots) do nshot = nshot + 1 end
  for n, sc in pairs(scores) do
    nscore = nscore + 1
    all[#all + 1] = sc.err
    if sc.none and sc.none > 0 then
      none[#none + 1] = sc.none
      if sc.err < sc.none - 0.01 then wLead = wLead + 1
      elseif sc.err > sc.none + 0.01 then wNone = wNone + 1 end
    end
    if sc.half and sc.half > 0 then
      half[#half + 1] = sc.half
      if sc.err <= sc.half then wHalf = wHalf + 1 end
    end
    if sc.api and sc.api > 0 then api[#api + 1] = sc.api end

    local sh = shots[n]
    if sh then
      cdcount[("%.1f"):format(sh.cd)] = (cdcount[("%.1f"):format(sh.cd)] or 0) + 1
      local sp = math.sqrt((sh.vx or 0) ^ 2 + (sh.vz or 0) ^ 2)
      if sp < 0.10 then still[#still + 1] = sc.err; nStill = nStill + 1
      elseif sp > 0.40 then fast[#fast + 1] = sc.err; nFast = nFast + 1
      else norm[#norm + 1] = sc.err; nNorm = nNorm + 1 end
    end

    for i, b in ipairs(byRange) do
      if sc.range and sc.range >= b[1] and sc.range < b[2] then
        rangeErr[i][#rangeErr[i] + 1] = sc.err
        if sc.none and sc.none > 0 then rangeNone[i][#rangeNone[i] + 1] = sc.none end
      end
    end
  end

  print("=== " .. tag .. " ===")
  print("shots logged " .. nshot .. ", scored " .. nscore)
  print("ALL     " .. stats(all))
  print("still   " .. stats(still) .. "   (" .. nStill .. " shots, cd=2 expected)")
  print("fast    " .. stats(fast) .. "   (" .. nFast .. ")")
  print("normal  " .. stats(norm) .. "   (" .. nNorm .. ")")
  print("applied " .. stats(all) .. "")
  print("none    " .. stats(none))
  print("half    " .. stats(half))
  print("api     " .. stats(api))
  print(("lead beats none: %d, none beats lead: %d; lead <= half: %d/%d")
    :format(wLead, wNone, wHalf, #all))
  print("-- by range: applied / none --")
  for i, b in ipairs(byRange) do
    print(("  %3d-%3d  applied %s"):format(b[1], b[2], stats(rangeErr[i])))
    print(("           none    %s"):format(stats(rangeNone[i])))
  end
  print("-- cd --")
  local ks = {}
  for k in pairs(cdcount) do ks[#ks + 1] = k end
  table.sort(ks)
  local line = ""
  for _, k in ipairs(ks) do line = line .. ("%s:%d "):format(k, cdcount[k]) end
  print("  " .. line)
  print("")
end

report("T32")
report("T33")
