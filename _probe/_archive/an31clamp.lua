-- Nine per cent of the t31 shots carry a measured speed above anything a
-- player can do: 0.46 to 1.40 against a ceiling of 0.40 for Speed II sprint.
-- Those are bad samples, not fast targets, and a lead built on them throws the
-- aim many blocks out.
--
-- The log carries the aim point, the velocity the lead was built from, the
-- lead time and where the target really was, so every repair can be scored
-- without a new run:
--
--   drop    - lead 0, aim at the reported position
--   clamp   - keep the heading, cap the speed at C
--   half    - the fraction that won overall
--
-- Compare the three on the bad shots and on the run as a whole.

local PATH = [[C:\Users\sabir\AppData\Roaming\Vestalis\game data\CreateYans6\saves\Lua test\computercraft\computer\0\test_results.txt]]

local function num(line, key)
    local s = line:match(key .. "=(%-?%d+%.?%d*)")
    return s and tonumber(s) or nil
end

local function vec(line, key)
    local a, b, c = line:match(key .. "=%((%-?%d+%.?%d*),(%-?%d+%.?%d*),(%-?%d+%.?%d*)%)")
    if not a then return nil end
    return { x = tonumber(a), y = tonumber(b), z = tonumber(c) }
end

local shots, rows = {}, {}
for line in io.lines(PATH) do
    local n = line:match("T31 shot (%d+)")
    if n then
        local s = {
            r = num(line, "range"), age = num(line, "age"), lag = num(line, "lag"),
            v = num(line, "v"), t1 = num(line, "t"),
            coll = line:match("collapse=(%a+)") == "true",
        }
        s.vm = vec(line, "vmeas")
        s.aim = vec(line, "aim")
        if s.vm and s.aim then shots[tonumber(n)] = s end
    else
        local sn = line:match("T31 score (%d+)")
        if sn then
            local s = shots[tonumber(sn)]
            local p = vec(line, "actual")
            if s and p then rows[#rows + 1] = { s = s, p = p, e = num(line, "lead_err") } end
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

local function leadOf(s) return (s.t1 or 0) + (s.age or 0) + (s.lag or 0) end

-- aim point under one repair rule; scale is the fraction of the lead to keep
local function aimUnder(s, rule, arg)
    local L = leadOf(s)
    local vx, vz = s.vm.x, s.vm.z
    local sp = math.sqrt(vx * vx + vz * vz)

    if rule == "drop" then
        vx, vz = 0, 0
    elseif rule == "clamp" then
        if sp > arg and sp > 0 then vx, vz = vx / sp * arg, vz / sp * arg end
    elseif rule == "scale" then
        vx, vz = vx * arg, vz * arg
    end

    return { x = s.aim.x + (vx - s.vm.x) * L, y = s.aim.y, z = s.aim.z + (vz - s.vm.z) * L }
end

local function score(sel, rule, arg)
    local e = {}
    for _, r in ipairs(rows) do
        if sel(r.s) then
            local a = aimUnder(r.s, rule, arg)
            e[#e + 1] = math.sqrt((r.p.x - a.x) ^ 2 + (r.p.y - a.y) ^ 2 + (r.p.z - a.z) ^ 2)
        end
    end
    return e
end

local function report(label, e)
    if #e == 0 then return end
    print(("%-28s n=%3d med=%5.2f mean=%5.2f inHit=%3d (%2.0f%%)")
        :format(label, #e, median(e), mean(e), inHit(e), 100 * inHit(e) / #e))
end

local BAD = function(s) return s.v > 0.40 end
local MOVING = function(s) return s.v >= 0.10 end

print("=== the 19 impossible-speed shots ===")
report("as fired (s=1)", score(BAD, "scale", 1.0))
report("drop the lead", score(BAD, "drop"))
report("clamp to 0.40", score(BAD, "clamp", 0.40))
report("clamp to 0.30", score(BAD, "clamp", 0.30))
report("clamp to 0.21 (walk)", score(BAD, "clamp", 0.21))
report("half", score(BAD, "scale", 0.5))

print("\n=== whole run, moving shots ===")
report("as fired (s=1)", score(MOVING, "scale", 1.0))
report("half (s=0.5)", score(MOVING, "scale", 0.5))
report("half + clamp 0.40", (function()
    local e = {}
    for _, r in ipairs(rows) do
        local s = r.s
        if s.v >= 0.10 then
            local L = leadOf(s)
            local vx, vz = s.vm.x, s.vm.z
            local sp = math.sqrt(vx * vx + vz * vz)
            if sp > 0.40 then vx, vz = vx / sp * 0.40, vz / sp * 0.40 end
            vx, vz = vx * 0.5, vz * 0.5
            local ax = s.aim.x + (vx - s.vm.x) * L
            local az = s.aim.z + (vz - s.vm.z) * L
            e[#e + 1] = math.sqrt((r.p.x - ax) ^ 2 + (r.p.y - s.aim.y) ^ 2 + (r.p.z - az) ^ 2)
        end
    end
    return e
end)())
report("half + drop > 0.40", (function()
    local e = {}
    for _, r in ipairs(rows) do
        local s = r.s
        if s.v >= 0.10 then
            local L = leadOf(s)
            local vx, vz = s.vm.x, s.vm.z
            if s.v > 0.40 then vx, vz = 0, 0 end
            vx, vz = vx * 0.5, vz * 0.5
            local ax = s.aim.x + (vx - s.vm.x) * L
            local az = s.aim.z + (vz - s.vm.z) * L
            e[#e + 1] = math.sqrt((r.p.x - ax) ^ 2 + (r.p.y - s.aim.y) ^ 2 + (r.p.z - az) ^ 2)
        end
    end
    return e
end)())

print("\n=== best fraction after clamping at 0.40 ===")
for _, sc in ipairs({ 0.0, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 1.0 }) do
    local e = {}
    for _, r in ipairs(rows) do
        local s = r.s
        if s.v >= 0.10 then
            local L = leadOf(s)
            local vx, vz = s.vm.x, s.vm.z
            local sp = math.sqrt(vx * vx + vz * vz)
            if sp > 0.40 then vx, vz = vx / sp * 0.40, vz / sp * 0.40 end
            vx, vz = vx * sc, vz * sc
            local ax = s.aim.x + (vx - s.vm.x) * L
            local az = s.aim.z + (vz - s.vm.z) * L
            e[#e + 1] = math.sqrt((r.p.x - ax) ^ 2 + (r.p.y - s.aim.y) ^ 2 + (r.p.z - az) ^ 2)
        end
    end
    report(("s=%.1f"):format(sc), e)
end

print("\n=== distribution of the bad samples ===")
local bad = 0
for _, r in ipairs(rows) do
    if r.s.v > 0.40 then
        bad = bad + 1
        print(("  shot v=%.2f range=%4.1f flight=%4.1f |vmeas|=%5.2f err=%5.2f")
            :format(r.s.v, r.s.r, r.s.t1 or 0,
                math.sqrt(r.s.vm.x ^ 2 + r.s.vm.y ^ 2 + r.s.vm.z ^ 2), r.e))
    end
end
print(("total %d of %d (%.0f%%)"):format(bad, #rows, 100 * bad / #rows))
