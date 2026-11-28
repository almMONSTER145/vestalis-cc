-- сколько попаданий даёт разный темп
local f = io.open("t29_sample.log","r")
local first, last = nil, nil
local n, hits = 0, 0
for line in f:lines() do
  local ts = line:match("^%[(.-)%]")
  if ts and not first then first = ts end
  if ts then last = ts end
  local e = line:match("lead_err=([%d%.]+)")
  if e then n=n+1; if tonumber(e) <= 0.30 then hits=hits+1 end end
end
f:close()
print(("run: %s .. %s"):format(first or "?", last or "?"))
print(("shots=%d  hits(err<=0.30)=%d  rate=%.1f%%"):format(n, hits, hits*100/math.max(n,1)))

-- сек/выстрел при разных cd, с учётом 64 патронов и 2 с замены
local function perSecond(cdTicks, containerSeconds)
  local cycle = 64 * cdTicks/20 + 2
  return 64 / cycle
end
print("")
print("cd  shots/s  hits/s at the same hit rate")
for _, cd in ipairs({2, 4, 8, 12, 20}) do
  local r = perSecond(cd)
  print(("%2d   %5.2f    %5.3f"):format(cd, r, r * hits/math.max(n,1)))
end
