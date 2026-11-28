local f = io.open("t29_sample.log","r")
local shots, scores = {}, {}
for line in f:lines() do
  local n = line:match("T29 shot (%d+)")
  if n then
    n = tonumber(n)
    local ax, ay, az = line:match("aim=%(([%-%d%.]+),([%-%d%.]+),([%-%d%.]+)%)")
    local v = line:match("vmeas=%(([^%)%)]-)%)")
    local vx, vy, vz = v:match("([%-%d%.]+),([%-%d%.]+),([%-%d%.]+)")
    shots[n] = { ax=tonumber(ax), ay=tonumber(ay), az=tonumber(az),
                 vx=tonumber(vx), vy=tonumber(vy), vz=tonumber(vz) }
  else
    n = line:match("T29 score (%d+)")
    if n then
      n = tonumber(n)
      local a2x, a2y, a2z = line:match("aim=%(([%-%d%.]+),([%-%d%.]+),([%-%d%.]+)%)")
      local px, py, pz = line:match("actual=%(([%-%d%.]+),([%-%d%.]+),([%-%d%.]+)%)")
      if px then
        scores[n] = { ax=tonumber(a2x), ay=tonumber(a2y), az=tonumber(a2z),
                      px=tonumber(px), py=tonumber(py), pz=tonumber(pz),
                      err=tonumber(line:match("lead_err=([%d%.]+)")) }
      end
    end
  end
end
f:close()
local n=0
for i=1,10 do
  local s, sc = shots[i], scores[i]
  if s and sc then
    local d = math.sqrt((sc.px-s.ax)^2+(sc.py-s.ay)^2+(sc.pz-s.az)^2)
    print(("shot %d: shot.aim=(%.2f,%.2f,%.2f) score.aim=(%.2f,%.2f,%.2f) err=%.2f recomputed=%.2f")
      :format(i, s.ax,s.ay,s.az, sc.ax,sc.ay,sc.az, sc.err, d))
  end
end
