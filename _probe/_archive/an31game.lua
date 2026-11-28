-- t31 in game, first pass. The questions:
--
--  1. Does the collapse rule hold up? It should show as near-zero misses on
--     the shots it switched, and no loss on the rest.
--  2. What are the v > 0.5 shots? A player tops out at 0.40 with Speed II, so
--     anything above that is not a walk and must not be led along.
--  3. Is the api variant ever better? It is scored only on collapsed shots.

local PATH = [[C:\Users\sabir\AppData\Roaming\Vestalis\game data\CreateYans6\saves\Lua test\computercraft\computer\0\test_results.txt]]

local shots, rows = {}, {}
for line in io.lines(PATH) do
    local n, rng, v, t1, coll =
        line:match("T31 shot (%d+) range=(%d+%.?%d*) age=[%d%.]+ lag=[%d%.]+ v=(%d+%.?%d*) cd=[%d%.]+ yaw=.-pitch=.-t=(%d+%.?%d*) collapse=(%a+)")
    if n then
        shots[tonumber(n)] = { v = tonumber(v), r = tonumber(rng), t1 = tonumber(t1),
                               coll = (coll == "true") }
    else
        local sn, err, hz, rng2, api, none =
            line:match("T31 score (%d+) lead_err=(%d+%.?%d*) horiz=(%d+%.?%d*).-range=(%d+%.?%d*).-api=(%-?%d+%.?%d*) none=(%d+%.?%d*)")
        if sn then
            local s = shots[tonumber(sn)]
            if s then
                rows[#rows + 1] = { v = s.v, r = s.r, t1 = s.t1, coll = s.coll,
                                    e = tonumber(err), hz = math.abs(tonumber(hz)),
                                    api = tonumber(api), none = tonumber(none) }
            end
        end
    end
end

local function median(t)
    if #t == 0 then return 0 end
    local c = {}
    for i = 1, #t do c[i] = t[i] end
    table.sort(c)
    local m = math.floor(#c / 2)
    if #c % 2 == 1 then return c[m + 1] end
    return (c[m] + c[m + 1]) / 2
end

local function mean(t)
    if #t == 0 then return 0 end
    local s = 0
    for i = 1, #t do s = s + t[i] end
    return s / #t
end

local HIT = 0.30
local function inHit(t)
    local c = 0
    for i = 1, #t do if t[i] <= HIT then c = c + 1 end end
    return c
end

print(("shots %d, scored %d"):format(#shots, #rows))

print("\n=== overall ===")
local e = {}
for _, r in ipairs(rows) do e[#e + 1] = r.e end
print(("lead_err med=%5.2f mean=%5.2f  inHit=%d/%d (%d%%)")
    :format(median(e), mean(e), inHit(e), #e, math.floor(100 * inHit(e) / #e)))

print("\n=== collapse vs not (as actually fired) ===")
for _, flag in ipairs({ true, false }) do
    local g = {}
    for _, r in ipairs(rows) do if r.coll == flag then g[#g + 1] = r.e end end
    if #g > 0 then
        print(("collapse=%-5s n=%3d med=%5.2f mean=%5.2f inHit=%3d (%d%%)")
            :format(tostring(flag), #g, median(g), mean(g), inHit(g),
                math.floor(100 * inHit(g) / #g)))
    end
end

print("\n=== speed buckets: is there a bad band? ===")
for _, b in ipairs({ {0, 0.05}, {0.05, 0.10}, {0.10, 0.15}, {0.15, 0.20},
                     {0.20, 0.24}, {0.24, 0.30}, {0.30, 0.45}, {0.45, 99} }) do
    local g = {}
    for _, r in ipairs(rows) do
        if r.v >= b[1] and r.v < b[2] then g[#g + 1] = r.e end
    end
    if #g > 0 then
        print(("v %.2f-%.2f n=%3d med=%5.2f mean=%5.2f inHit=%3d (%d%%)")
            :format(b[1], math.min(b[2], 99), #g, median(g), mean(g), inHit(g),
                math.floor(100 * inHit(g) / #g)))
    end
end

print("\n=== the fast shots, v > 0.45 ===")
local fast = {}
for _, r in ipairs(rows) do
    if r.v > 0.45 then fast[#fast + 1] = r end
end
print(("n=%d"):format(#fast))
for _, r in ipairs(fast) do
    print(("  v=%.2f range=%4.1f flight=%4.1f err=%5.2f none=%5.2f")
        :format(r.v, r.r, r.t1 or -1, r.e, r.none))
end

print("\n=== what the fast shots cost the average ===")
local all, slowOnly = {}, {}
for _, r in ipairs(rows) do
    all[#all + 1] = r.e
    if r.v <= 0.45 then slowOnly[#slowOnly + 1] = r.e end
end
print(("all      n=%3d med=%5.2f mean=%5.2f"):format(#all, median(all), mean(all)))
print(("v<=0.45  n=%3d med=%5.2f mean=%5.2f"):format(#slowOnly, median(slowOnly), mean(slowOnly)))

print("\n=== api variant, where it was computed ===")
local cmp = {}
for _, r in ipairs(rows) do
    if r.api and r.api >= 0 then cmp[#cmp + 1] = r end
end
print(("n=%d"):format(#cmp))
for _, r in ipairs(cmp) do
    print(("  v=%.2f err=%5.2f api=%5.2f none=%5.2f"):format(r.v, r.e, r.api, r.none))
end

print("\n=== by range, v <= 0.45 ===")
for _, b in ipairs({ {0, 20}, {20, 35}, {35, 50}, {50, 65}, {65, 999} }) do
    local g = {}
    for _, r in ipairs(rows) do
        if r.v <= 0.45 and r.r >= b[1] and r.r < b[2] then g[#g + 1] = r.e end
    end
    if #g > 0 then
        print(("range %3d-%3d n=%3d med=%5.2f mean=%5.2f inHit=%3d (%d%%)")
            :format(b[1], math.min(b[2], 999), #g, median(g), mean(g), inHit(g),
                math.floor(100 * inHit(g) / #g)))
    end
end
