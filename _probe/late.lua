-- распределение late и ошибки по его величине
local f = io.open("t29_sample.log","r")
local rows = {}
for line in f:lines() do
  local n = line:match("T29 score (%d+)")
  if n and line:find("lead_err") then
    rows[#rows+1] = {
      late = tonumber(line:match("late=([%-%d%.]+)")),
      err  = tonumber(line:match("lead_err=([%d%.]+)")),
      full = tonumber(line:match("full=([%d%.]+)")),
      age  = tonumber(line:match("age=([%d%.]+)")),
    }
  end
end
f:close()

local function bucket(pred, name)
  local n, s, sf = 0, 0, 0
  for _,r in ipairs(rows) do
    if r.late and pred(r.late) then n=n+1; s=s+r.err; sf=sf+(r.full or r.err) end
  end
  print(("%-28s n=%3d  applied=%5.2f  full=%5.2f"):format(name, n, n>0 and s/n or 0, n>0 and sf/n or 0))
end
bucket(function(v) return math.abs(v) <= 0.5 end, "|late| <= 0.5")
bucket(function(v) return math.abs(v) > 0.5 and math.abs(v) <= 1.5 end, "0.5 < |late| <= 1.5")
bucket(function(v) return math.abs(v) > 1.5 and math.abs(v) <= 3 end, "1.5 < |late| <= 3")
bucket(function(v) return math.abs(v) > 3 end, "|late| > 3")

print("")
local ls = {}
for _,r in ipairs(rows) do if r.late then ls[#ls+1]=r.late end end
table.sort(ls)
print(("late: n=%d min=%+.1f median=%+.1f max=%+.1f"):format(#ls, ls[1], ls[math.ceil(#ls/2)], ls[#ls]))
local inband = 0
for _,v in ipairs(ls) do if math.abs(v)<=1 then inband=inband+1 end end
print(("|late| <= 1 tick: %d of %d (%d%%)"):format(inband, #ls, math.floor(inband*100/#ls)))
