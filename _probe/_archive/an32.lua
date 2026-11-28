-- an32.lua — анализ t32_track results
local file = assert(io.open("test_results.txt", "r"))
local lines = {}
for l in file:lines() do lines[#lines+1] = l end
file:close()

-- Парсеры по имени поля
function num(line, key)
  local p = line:find(key .. "=")
  if not p then return nil end
  local rest = line:sub(p + #key + 1)
  local v = rest:match("^([%d%.%-]+)")
  if v then return tonumber(v) end
  return nil
end

function str(line, key)
  local p = line:find(key .. "=")
  if not p then return nil end
  local rest = line:sub(p + #key + 1)
  local v = rest:match("^([^%s,]+)")
  return v
end

local scores = {}
local collapse_count = 0
local collapse_errs = {}
local normal_errs = {}
local cd_dist = {}
local v_fast_count = 0
local shots_with_v_gt_040 = 0
local ranges = {}
local err_by_range = {}

for i, l in ipairs(lines) do
  if l:find("T32 score") then
    local le = num(l, "lead_err")
    local h = num(l, "horiz")
    local v = num(l, "vert")
    local r = num(l, "range")
    local c = str(l, "collapse")
    local cd = num(lines[i-1] or "", "cd")
    
    if c == "true" then
      collapse_count = collapse_count + 1
      collapse_errs[#collapse_errs+1] = le
    else
      normal_errs[#normal_errs+1] = le
    end
    
    if cd then
      cd_dist[cd] = (cd_dist[cd] or 0) + 1
    end
    
    scores[#scores+1] = le
    ranges[#ranges+1] = r
  end
  
  if l:find("T32 shot") then
    local v = num(l, "v")
    if v and v > 0.40 then
      shots_with_v_gt_040 = shots_with_v_gt_040 + 1
    end
  end
end

-- Сортировка для медианы
table.sort(scores)
table.sort(normal_errs)
table.sort(collapse_errs)

function median(t)
  if #t == 0 then return 0 end
  local n = #t
  if n % 2 == 1 then return t[(n+1)/2] end
  return (t[n/2] + t[n/2+1]) / 2
end

function mean(t)
  if #t == 0 then return 0 end
  local s = 0
  for _, v in ipairs(t) do s = s + v end
  return s / #t
end

function in_hitbox(t, radius)
  local c = 0
  for _, v in ipairs(t) do
    if v <= radius then c = c + 1 end
  end
  return c
end

-- Распределение cd
print("=== ОБЩИЕ МЕTRИКИ ===")
print(string.format("Всего score: %d", #scores))
print(string.format("lead_err med: %.2f", median(scores)))
print(string.format("lead_err mean: %.2f", mean(scores)))
print(string.format("in_hitbox(0.30): %d/%d (%.0f%%)", in_hitbox(scores, 0.30), #scores, 100*in_hitbox(scores,0.30)/#scores))

print("\n=== COLLAPSE vs NORMAL ===")
print(string.format("collapse=true: %d", collapse_count))
if #collapse_errs > 0 then
  print(string.format("  lead_err med: %.2f, mean: %.2f", median(collapse_errs), mean(collapse_errs)))
end
print(string.format("collapse=false: %d", #normal_errs))
if #normal_errs > 0 then
  print(string.format("  lead_err med: %.2f, mean: %.2f", median(normal_errs), mean(normal_errs)))
  print(string.format("  in_hitbox(0.30): %d/%d (%.0f%%)", in_hitbox(normal_errs, 0.30), #normal_errs, 100*in_hitbox(normal_errs,0.30)/#normal_errs))
end

print("\n=== РАСПРЕДЕЛЕНИЕ cd ===")
local cd_keys = {}
for k in pairs(cd_dist) do cd_keys[#cd_keys+1] = k end
table.sort(cd_keys)
for _, k in ipairs(cd_keys) do
  print(string.format("  cd=%.1f: %d", k, cd_dist[k]))
end

print("\n=== ВЫСТРЕЛЫ С v > 0.40 ===")
print(string.format("Всего: %d", shots_with_v_gt_040))

print("\n=== ДИАПАЗОНЫ ДАЛЬНОСТИ (нормальные) ===")
local buckets = {
  {name="0-20", lo=0, hi=20},
  {name="20-30", lo=20, hi=30},
  {name="30-40", lo=30, hi=40},
  {name="40-50", lo=50, hi=50},
  {name="50+", lo=50, hi=9999}
}
-- Исправить 40-50
buckets[4] = {name="40-50", lo=40, hi=50}
for _, b in ipairs(buckets) do
  local errs = {}
  for i, r in ipairs(ranges) do
    -- нужен соответствующий score index... упрощение: используем scores[i]
    -- но ranges и scores идут параллельно
  end
  -- пересчитаем параллельно
end

-- Перебираем параллельно
local range_errs = {}
for i, r in ipairs(ranges) do
  local le = scores[i]
  if not range_errs[r] then range_errs[r] = {} end
  range_errs[r][#range_errs[r]+1] = le
end

for _, b in ipairs(buckets) do
  local errs = {}
  for i, r in ipairs(ranges) do
    if r >= b.lo and r < b.hi then
      errs[#errs+1] = scores[i]
    end
  end
  if #errs > 0 then
    table.sort(errs)
    print(string.format("  %s: n=%d med=%.2f mean=%.2f hitbox(0.30)=%d/%d (%.0f%%)",
      b.name, #errs, median(errs), mean(errs),
      in_hitbox(errs, 0.30), #errs, 100*in_hitbox(errs,0.30)/#errs))
  end
end

-- Сравнение с t31
print("\n=== СРАВНЕНИЕ С T31 ===")
print("  T31: med=2.82, mean=3.60, inHit=5% (11/215)")
print("  T32: med=" .. string.format("%.2f", median(scores)) .. ", mean=" .. string.format("%.2f", mean(scores)) .. ", inHit=" .. string.format("%.0f%%", 100*in_hitbox(scores,0.30)/#scores))
