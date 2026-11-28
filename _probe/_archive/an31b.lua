-- an32b.lua — точная сводка по t31_log.txt (сопоставление shot<->score по номеру)
local f = assert(io.open("t31_log.txt", "r"))
local shots, scores = {}, {}
for l in f:lines() do
  l = l:gsub("%s+$", "")
  local n = l:match("T31 shot (%d+)")
  if n then
    local function num(k) local v = l:match(k .. "=([%d%.%-]+)") return v and tonumber(v) end
    local vx, vy, vz = l:match("vmeas=%(([%d%.%-]+),([%d%.%-]+),([%d%.%-]+)")
    shots[tonumber(n)] = {
      v = num("v"), cd = num("cd"), range = num("range"), age = num("age"),
      collapse = l:match("collapse=(%w+)"),
      vx = tonumber(vx), vy = tonumber(vy), vz = tonumber(vz),
    }
  end
  n = l:match("T31 score (%d+)")
  if n and not l:match("extrapolated") then
    local function num(k) local v = l:match(k .. "=([%d%.%-]+)") return v and tonumber(v) end
    scores[tonumber(n)] = { err = num("lead_err"), horiz = num("horiz"), vert = num("vert"),
                            none = num("none"), api = num("api"), range = num("range") }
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
  local hit = 0
  for _, v in ipairs(t) do if v <= 0.6 then hit = hit + 1 end end
  local h03 = 0
  for _, v in ipairs(t) do if v <= 0.30 then h03 = h03 + 1 end end
  return ("n=%d med=%.2f mean=%.2f  <=0.30: %d (%.0f%%)  <=0.60: %d (%.0f%%)")
    :format(n, med, s / n, h03, 100 * h03 / n, hit, 100 * hit / n)
end

local all, still, fast, mid = {}, {}, {}, {}
local cd = {}
local ns, nf, nm = 0, 0, 0
for n, sc in pairs(scores) do
  all[#all + 1] = sc.err
  local sh = shots[n]
  if sh then
    cd[("%.1f"):format(sh.cd)] = (cd[("%.1f"):format(sh.cd)] or 0) + 1
    local sp = math.sqrt((sh.vx or 0) ^ 2 + (sh.vz or 0) ^ 2)
    if sp < 0.10 then still[#still + 1] = sc.err; ns = ns + 1
    elseif sp > 0.40 then fast[#fast + 1] = sc.err; nf = nf + 1
    else mid[#mid + 1] = sc.err; nm = nm + 1 end
  end
end

print("=== t32, scored shots ===")
print("all     " .. stats(all))
print("still   " .. stats(still) .. "   (sp(vmeas) < 0.10)")
print("fast    " .. stats(fast) .. "   (sp(vmeas) > 0.40)")
print("normal  " .. stats(mid))
print("collapse=true in log: " .. (function() local c = 0 for _, s in pairs(shots) do if s.collapse == "true" then c = c + 1 end end return c end)())

print("\n=== cd distribution (scored) ===")
local ks = {}
for k in pairs(cd) do ks[#ks + 1] = k end
table.sort(ks)
for _, k in ipairs(ks) do io.write(("cd %s:%-4d "):format(k, cd[k])) end
print("")

-- участок, где цель стояла: 115..137
local stand = {}
for n = 115, 137 do if scores[n] then stand[#stand + 1] = scores[n].err end end
print("\n=== shots 115..137 (target standing) ===")
print(stats(stand))
local cds = {}
for n = 115, 137 do if shots[n] then cds[("%.1f"):format(shots[n].cd)] = (cds[("%.1f"):format(shots[n].cd)] or 0) + 1 end end
local parts = {}
for k, v in pairs(cds) do parts[#parts + 1] = "cd " .. k .. " x" .. v end
table.sort(parts)
print("cd: " .. table.concat(parts, ", "))

-- применяемый лид против «без лида»
local win, lose, eq = 0, 0, 0
local withL, noL = {}, {}
for n, sc in pairs(scores) do
  if sc.none and sc.none > 0 then
    withL[#withL + 1] = sc.err
    noL[#noL + 1] = sc.none
    if sc.err < sc.none - 0.01 then win = win + 1
    elseif sc.err > sc.none + 0.01 then lose = lose + 1
    else eq = eq + 1 end
  end
end
print("\n=== applied lead vs no lead (same shots) ===")
print("lead better: " .. win .. "   no lead better: " .. lose .. "   equal: " .. eq)
print("with lead " .. stats(withL))
print("no lead   " .. stats(noL))

-- только нормальные выстрелы: лид против нуля
local win2, lose2 = 0, 0
local w2, n2 = {}, {}
for n, sc in pairs(scores) do
  local sh = shots[n]
  if sh and sc.none and sc.none > 0 and sh.collapse == "false" then
    w2[#w2 + 1] = sc.err
    n2[#n2 + 1] = sc.none
    if sc.err < sc.none - 0.01 then win2 = win2 + 1 elseif sc.err > sc.none + 0.01 then lose2 = lose2 + 1 end
  end
end
print("\ncollapse=false only:")
print("lead better: " .. win2 .. "   no lead better: " .. lose2)
print("with lead " .. stats(w2))
print("no lead   " .. stats(n2))

-- темп: выстрелы в секунду по окнам
print("\n=== rate ===")
local tot = 0
for _ in pairs(shots) do tot = tot + 1 end
print("shots logged: " .. tot)
local scored = 0
for _ in pairs(scores) do scored = scored + 1 end
print("scored: " .. scored)
