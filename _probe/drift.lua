-- ищем систематический сдвиг: компоненты ошибки вдоль и поперёк скорости
local f = io.open("t29_sample.log","r")
local shots = {}
for line in f:lines() do
  local n = line:match("T29 shot (%d+)")
  if n then
    n = tonumber(n)
    local v = line:match("vmeas=%(([^%)%)]-)%)")
    local ax, ay, az = line:match("aim=%(([%-%d%.]+),([%-%d%.]+),([%-%d%.]+)%)")
    local t = line:match(" t=([%d%.]+)")
    local late = line:match("late=([%-%d%.]+)")
    if v then
      local vx, vy, vz = v:match("([%-%d%.]+),([%-%d%.]+),([%-%d%.]+)")
      shots[n] = { vx=tonumber(vx), vy=tonumber(vy), vz=tonumber(vz),
                   ax=tonumber(ax), ay=tonumber(ay), az=tonumber(az),
                   t=tonumber(t) }
    end
  else
    n = line:match("T29 score (%d+)")
    if n then
      n = tonumber(n)
      local s = shots[n]
      local px, py, pz = line:match("actual=%(([%-%d%.]+),([%-%d%.]+),([%-%d%.]+)%)")
      if s and px then
        s.px, s.py, s.pz = tonumber(px), tonumber(py), tonumber(pz)
        s.late = tonumber(line:match("late=([%-%d%.]+)"))
        s.err = tonumber(line:match("lead_err=([%d%.]+)"))
      end
    end
  end
end
f:close()

local along, cross, clean = {}, {}, {}
for n = 1, 500 do
  local s = shots[n]
  if s and s.px and s.err then
    local vh = math.sqrt(s.vx^2 + s.vz^2)
    local ex, ez = s.px - s.ax, s.pz - s.az
    if vh > 0.10 then
      -- вдоль скорости: >0 значит снаряд отстал (цель ушла дальше)
      local a = (ex*s.vx + ez*s.vz)/vh
      -- поперёк: знак зависит от стороны
      local c = (ex*s.vz - ez*s.vx)/vh
      along[#along+1] = a
      cross[#cross+1] = c
      if s.late and math.abs(s.late) < 1.0 then
        clean[#clean+1] = { a=a, c=c, vh=vh, err=s.err, t=s.t }
      end
    end
  end
end

local function st(t, name)
  if #t == 0 then print(name..": n=0") return end
  local s, mn, mx = 0, t[1], t[1]
  for _,v in ipairs(t) do s=s+v; if v<mn then mn=v end; if v>mx then mx=v end end
  table.sort(t)
  print(("%-22s n=%3d mean=%+6.3f median=%+6.3f min=%+6.3f max=%+6.3f")
    :format(name, #t, s/#t, t[math.ceil(#t/2)], mn, mx))
end
st(along, "along the velocity")
st(cross, "across the velocity")

print("")
print("=== only shots with |late| < 1 tick (clean measurement) ===")
local ca, cc, cv = {}, {}, {}
for _, s in ipairs(clean) do ca[#ca+1]=s.a; cc[#cc+1]=s.c; cv[#cv+1]=s.vh end
st(ca, "along")
st(cc, "across")
st(cv, "speed")
local e = {}
for _, s in ipairs(clean) do e[#e+1]=s.err end
st(e, "total miss")

print("")
print("=== implied timing error (along / speed), clean shots ===")
local ticks = {}
for _, s in ipairs(clean) do ticks[#ticks+1] = s.a / s.vh end
st(ticks, "missing lead, ticks")
