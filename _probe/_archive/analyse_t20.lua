-- analyse_t20.lua -- breakdown of the t20 lead errors
-- run: lua analyse_t20.lua test_results.txt

local function splitNums(s)
    local out = {}
    if not s then return out end
    for p in string.gmatch(s, "[%-+]?[%d%.eE]+") do
        out[#out + 1] = tonumber(p)
    end
    return out
end

local path = arg[1] or "test_results.txt"
local f = io.open(path, "r")
if not f then print("no file: " .. path); os.exit(1) end

local shots = {}
for line in f:lines() do
    local n = line:match("T20 shot (%d+)")
    if n then
        n = tonumber(n)
        local v = splitNums(line:match("vmeas=%(([^%)%)]-)%)"))
        local a = splitNums(line:match("aim=%(([^%)%)]-)%)"))
        shots[n] = {
            n = n,
            range = tonumber(line:match("range=([%d%.%-]+)")),
            age = tonumber(line:match("age=([%d%.%-]+)")),
            lag = tonumber(line:match("lag=([%d%.%-]+)")),
            t1 = tonumber(line:match(" t=([%d%.%-]+)")),
            vx = v[1], vy = v[2], vz = v[3],
            ax = a[1], ay = a[2], az = a[3],
        }
    else
        n = line:match("T20 score (%d+)")
        if n then
            n = tonumber(n)
            local s = shots[n]
            local err = tonumber(line:match("lead_err=([%d%.%-]+)"))
            if s and err then
                local a = splitNums(line:match("actual=%(([^%)%)]-)%)"))
                s.err = err
                s.late = tonumber(line:match("late=([%d%.%-]+)"))
                s.px, s.py, s.pz = a[1], a[2], a[3]
            end
        end
    end
end
f:close()

-- error vector split into the part along the measured velocity and the part
-- across it. along < 0 means the shot fell short of the target, i.e. the lead
-- was too small; along > 0 means over-lead.
local rows = {}
for n = 1, 400 do
    local s = shots[n]
    if s and s.err and s.vx then
        local sp = math.sqrt(s.vx * s.vx + s.vz * s.vz)
        local ex, ey, ez = s.px - s.ax, s.py - s.ay, s.pz - s.az
        local along = nil
        if sp > 0.08 then
            along = (ex * s.vx + ez * s.vz) / sp
        end
        local cross = math.abs(ex * s.vz - ez * s.vx)
        rows[#rows + 1] = {
            s = s, sp = sp, along = along, cross = cross, ey = ey,
        }
    end
end

local function stats(list, key)
    local n, sum, mn, mx = 0, 0, nil, nil
    for _, r in ipairs(list) do
        local v = r[key]
        if v then n = n + 1; sum = sum + v
            if not mn or v < mn then mn = v end
            if not mx or v > mx then mx = v end
        end
    end
    if n == 0 then return "n=0" end
    return ("n=%3d  mean=%7.3f  min=%7.3f  max=%7.3f"):format(n, sum / n, mn, mx)
end

-- buckets by measured speed
local slow, mid, fast = {}, {}, {}
for _, r in ipairs(rows) do
    if r.sp < 0.15 then slow[#slow + 1] = r
    elseif r.sp < 0.35 then mid[#mid + 1] = r
    else fast[#fast + 1] = r end
end

print("=== error along the velocity (negative = shot fell short) ===")
print("slow  (<0.15 b/t) along: " .. stats(slow, "along"))
print("mid   (0.15-0.35) along: " .. stats(mid, "along"))
print("fast  (>0.35)     along: " .. stats(fast, "along"))
print("")
print("=== error across the velocity ===")
print("slow : " .. stats(slow, "cross"))
print("mid  : " .. stats(mid, "cross"))
print("fast : " .. stats(fast, "cross"))
print("")
print("=== vertical error (aim.y vs actual body centre) ===")
print("all  : " .. stats(rows, "ey"))
print("")

-- missing lead time: along deficit divided by the speed
local def = {}
for _, r in ipairs(rows) do
    if r.along and r.along < 0 and r.sp > 0.15 then
        def[#def + 1] = { ticks = -r.along / r.sp }
    end
end
print("=== implied missing lead, ticks (shots that fell short) ===")
print(stats(def, "ticks"))

-- worst offenders
table.sort(rows, function(a, b) return a.s.err > b.s.err end)
print("")
print("=== 15 worst shots ===")
for i = 1, math.min(15, #rows) do
    local r = rows[i].s
    print(("shot %3d err=%5.2f along=%7.2f cross=%5.2f ey=%6.2f sp=%5.3f age=%s t=%s range=%s late=%s")
        :format(r.n, r.err, rows[i].along or 0 / 0, rows[i].cross, rows[i].ey,
            r.sp or 0, tostring(r.age), tostring(r.t1), tostring(r.range), tostring(r.late)))
end

-- clean straight-line shots: how good can it get?
local clean = {}
for _, r in ipairs(rows) do
    if r.s.err < 0.8 and r.sp > 0.15 then clean[#clean + 1] = r end
end
print("")
print(("=== shots under 0.8: n=%d, mean along %s ===")
    :format(#clean, stats(clean, "along")))
