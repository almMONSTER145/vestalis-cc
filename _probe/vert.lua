-- vert.lua — систематика вертикальной ошибки по группам, из логов как есть.
-- solveShot: ay = pos.y + up + (vy*lead - 0.04*lead^2)*k, но член добавляется
-- только `if vel.vy`, а при коллапсе useVel={x=0,y=0,z=0} поля y не содержит.
local function num(l, k) local v = l:match(k .. "=([%d%.%-]+)") return v and tonumber(v) end

local function stats(t)
  table.sort(t)
  local n = #t
  if n == 0 then return "n=0" end
  local s = 0
  for _, v in ipairs(t) do s = s + v end
  local med = n % 2 == 1 and t[(n + 1) / 2] or (t[n / 2] + t[n / 2 + 1]) / 2
  return ("n=%d med=%+.2f mean=%+.2f"):format(n, med, s / n)
end

for _, spec in ipairs { {"t31_log.txt", "T31", 1.0}, {"t32_log.txt", "T32", 0.5} } do
  local file, tag, k = spec[1], spec[2], spec[3]
  local shots = {}
  local collapsed, moving = {}, {}
  local f = assert(io.open(file, "r"))
  for l in f:lines() do
    l = l:gsub("%s+$", "")
    local n = l:match(tag .. " shot (%d+)")
    if n then
      local vx, vy, vz = l:match("vmeas=%(([%d%.%-]+),([%d%.%-]+),([%d%.%-]+)")
      shots[tonumber(n)] = { collapse = l:match("collapse=(%w+)"),
                             vy = tonumber(vy), t = num(l, "t"), age = num(l, "age"),
                             lag = num(l, "lag"),
                             vx = tonumber(vx), vz = tonumber(vz) }
    end
    n = l:match(tag .. " score (%d+)")
    if n and not l:match("extrapolated") then
      local sh = shots[tonumber(n)]
      local v = num(l, "vert")
      if sh and v then
        local sp = math.sqrt(sh.vx ^ 2 + sh.vz ^ 2)
        local dst = sp < 0.10 and collapsed or moving
        dst[#dst + 1] = v
      end
    end
  end
  f:close()
  print(tag .. "  (fired with k=" .. k .. ")")
  print("  vmeas<0.10, no vertical term applied : " .. stats(collapsed))
  print("  vmeas>=0.10, term applied            : " .. stats(moving))
  -- насколько член уводит прицел вниз
  local f2 = assert(io.open(file, "r"))
  local droop = {}
  for l in f2:lines() do
    l = l:gsub("%s+$", "")
    if l:match(tag .. " shot") and l:match("collapse=false") then
      local t, age, lag = num(l, "t"), num(l, "age"), num(l, "lag")
      local L = (t + age + lag) * k
      droop[#droop + 1] = 0.04 * L * L * k
    end
  end
  f2:close()
  table.sort(droop)
  local n = #droop
  if n > 0 then
    local med = n % 2 == 1 and droop[(n + 1) / 2] or (droop[n / 2] + droop[n / 2 + 1]) / 2
    print(("  how far that term pushes the aim down  : med %.2f  min %.2f  max %.2f (n=%d)")
      :format(med, droop[1], droop[n], n))
  end
  print("")
end
