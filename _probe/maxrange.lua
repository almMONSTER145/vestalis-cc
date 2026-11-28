-- maxrange.lua — что даёт ограничение дальности, по обоим прогонам
local function num(l, k) local v = l:match(k .. "=([%d%.%-]+)") return v and tonumber(v) end

local function load(tag)
  local scores = {}
  for l in io.lines("run_t32_t33.txt") do
    l = l:gsub("%s+$", "")
    local n = l:match(tag .. " score (%d+)")
    if n and not l:match("extrapolated") then
      scores[#scores + 1] = { err = num(l, "lead_err"), range = num(l, "range"),
                              half = num(l, "half") }
    end
  end
  return scores
end

print(("%-6s %-8s %-6s %-6s %-8s %-10s"):format("run", "limit", "shots", "hits", "hit%", "med err"))
for _, tag in ipairs { "T32", "T33" } do
  local sc = load(tag)
  for _, lim in ipairs { 220, 90, 80, 70, 60, 50, 40 } do
    local kept, hits, errs = 0, 0, {}
    for _, s in ipairs(sc) do
      if s.range and s.range <= lim then
        kept = kept + 1
        if s.err <= 0.6 then hits = hits + 1 end
        errs[#errs + 1] = s.err
      end
    end
    table.sort(errs)
    local med = #errs > 0 and (errs[math.ceil(#errs / 2)] or 0) or 0
    print(("%-6s %-8d %-6d %-6d %-8.1f %-10.2f"):format(tag, lim, kept, hits,
      kept > 0 and 100 * hits / kept or 0, med))
  end
  print("")
end

-- сколько попаданий теряется при отсечении дальней дистанции
for _, tag in ipairs { "T32", "T33" } do
  local sc = load(tag)
  local totalHits, nearHits, farHits = 0, 0, 0
  local near, far = 0, 0
  for _, s in ipairs(sc) do
    if s.err <= 0.6 then
      totalHits = totalHits + 1
      if s.range <= 70 then nearHits = nearHits + 1 else farHits = farHits + 1 end
    end
    if s.range <= 70 then near = near + 1 else far = far + 1 end
  end
  print(("%s: hits %d = %d (<=70) + %d (>70); shots %d = %d + %d")
    :format(tag, totalHits, nearHits, farHits, near + far, near, far))
end
