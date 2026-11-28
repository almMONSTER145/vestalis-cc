-- Reads a T29 log and reports how each lead variant would have scored.
--
-- Every score line carries the actual miss for the applied lead (`lead_err`),
-- the miss the full lead would have produced (`full`) and the miss with no
-- lead at all (`none`). That is enough to rank the variants without another
-- in-game run.

local path = arg[1] or "test_results.txt"
local f = io.open(path, "r")
if not f then print("no file: " .. path); os.exit(1) end

local shots = {}   -- n -> { lead = scale, age, q, err, full, none, vy, vert }

for line in f:lines() do
    local n = line:match("T29 shot (%d+)")
    if n then
        n = tonumber(n)
        local vmeas = line:match("vmeas=%(([^%)%)]-)%)")
        local vy
        if vmeas then
            local _, y = vmeas:match("([%-%d%.]+),([%-%d%.]+),")
            vy = tonumber(y)
        end
        shots[n] = {
            n = n,
            lead = tonumber(line:match("lead=([%d%.]+)")),
            age = tonumber(line:match("age=([%d%.]+)")),
            q = tonumber(line:match("q=([%d%.]+)")),
            vy = vy,
        }
    else
        n = line:match("T29 score (%d+)")
        if n then
            n = tonumber(n)
            local s = shots[n]
            if s then
                s.err = tonumber(line:match("lead_err=([%d%.]+)"))
                s.full = tonumber(line:match("full=([%d%.]+)"))
                s.none = tonumber(line:match("none=([%d%.]+)"))
                s.vert = tonumber(line:match("vert=([%-%d%.]+)"))
                s.horiz = tonumber(line:match("horiz=([%d%.]+)"))
            end
        end
    end
end
f:close()

local all = {}
for n = 1, 500 do
    local s = shots[n]
    if s and s.err and s.full and s.none then all[#all + 1] = s end
end

local function stats(list, key)
    if #list == 0 then return "n=0" end
    local sum, mx = 0, 0
    local vals = {}
    for _, s in ipairs(list) do
        vals[#vals + 1] = s[key]
        sum = sum + s[key]
        if s[key] > mx then mx = s[key] end
    end
    table.sort(vals)
    local med = vals[math.ceil(#vals / 2)]
    return ("n=%3d  mean=%5.2f  median=%5.2f  max=%5.2f"):format(#vals, sum / #vals, med, mx)
end

-- how many would land inside a player, 0.6 wide and 1.8 tall: the horizontal
-- part under 0.3 and the vertical under 0.9
local function hitRate(list, key)
    local n = 0
    for _, s in ipairs(list) do
        if s[key] <= 0.30 then n = n + 1 end
    end
    return #list > 0 and (n * 100 / #list) or 0
end

print(("scored shots: %d"):format(#all))
print("")
print("=== all shots ===")
print("applied   : " .. stats(all, "err"))
print("full lead : " .. stats(all, "full"))
print("no lead   : " .. stats(all, "none"))
print("")

-- split by the scale that was actually used, to see whether the adaptive
-- choice beat the full lead on the shots where it was applied
local cut, fullScale = {}, {}
for _, s in ipairs(all) do
    if s.lead and s.lead < 0.9 then cut[#cut + 1] = s
    else fullScale[#fullScale + 1] = s end
end

print(("=== shots where the lead was cut (%d) ==="):format(#cut))
print("applied   : " .. stats(cut, "err"))
print("full lead : " .. stats(cut, "full"))
print("no lead   : " .. stats(cut, "none"))
print(("full lead would have been closer: %d of %d")
    :format((function()
        local n = 0
        for _, s in ipairs(cut) do if s.full < s.err then n = n + 1 end end
        return n
    end)(), #cut))
print("")

print(("=== shots at full lead (%d) ==="):format(#fullScale))
print("applied   : " .. stats(fullScale, "err"))
print("no lead   : " .. stats(fullScale, "none"))
print("")

print("=== inside a player hitbox (horizontal under 0.30) ===")
print(("applied   : %.0f%%"):format(hitRate(all, "err")))
print(("full lead : %.0f%%"):format(hitRate(all, "full")))
print(("no lead   : %.0f%%"):format(hitRate(all, "none")))
print("")

-- vertical: we aim at the height the target has now, so a jumping target
-- leaves the aim point. Report how big that is.
local verts, vJump, vLevel = {}, {}, {}
for _, s in ipairs(all) do
    if s.vert then
        verts[#verts + 1] = s.vert
        if s.vy and math.abs(s.vy) > 0.05 then vJump[#vJump + 1] = s
        else vLevel[#vLevel + 1] = s end
    end
end
local function vstats(list)
    if #list == 0 then return "n=0" end
    local sum, mn, mx = 0, 0, 0
    for _, s in ipairs(list) do
        sum = sum + s.vert
        if s.vert < mn then mn = s.vert end
        if s.vert > mx then mx = s.vert end
    end
    return ("n=%3d  mean=%+5.2f  min=%+5.2f  max=%+5.2f")
        :format(#list, sum / #list, mn, mx)
end
print("=== vertical error (aim minus actual body centre) ===")
print("all       : " .. vstats(vJump and (function()
    local t = {}
    for _, s in ipairs(vJump) do t[#t + 1] = s end
    for _, s in ipairs(vLevel) do t[#t + 1] = s end
    return t
end)() or {}))
print("level     : " .. vstats(vLevel))
print("moving up/down: " .. vstats(vJump))

-- how many are inside the 1.8 tall body vertically
local vin = 0
for _, v in ipairs(verts) do if math.abs(v) <= 0.9 then vin = vin + 1 end end
print(("inside 1.8 tall body: %d of %d (%d%%)")
    :format(vin, #verts, math.floor(vin * 100 / math.max(#verts, 1))))
