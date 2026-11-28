local f = io.open("t29_sample.log","r")
local rows = {}
for line in f:lines() do
  local n = line:match("T29 score (%d+)")
  if n and line:find("lead_err") then
    rows[#rows+1] = {
      age = tonumber(line:match("age=([%d%.]+)")),
      err = tonumber(line:match("lead_err=([%d%.]+)")),
      full = tonumber(line:match("full=([%d%.]+)")),
    }
  end
end
f:close()
local byAge = {}
for _,r in ipairs(rows) do
  local a = r.age or -1
  byAge[a] = byAge[a] or {n=0,s=0,sf=0,list={}}
  byAge[a].n = byAge[a].n+1
  byAge[a].s = byAge[a].s + r.err
  byAge[a].sf = byAge[a].sf + (r.full or r.err)
  table.insert(byAge[a].list, r.err)
end
print("age  n   mean   median   full")
for a = 0, 8 do
  local b = byAge[a]
  if b then
    table.sort(b.list)
    print(("%3d %3d  %5.2f  %5.2f   %5.2f"):format(a, b.n, b.s/b.n, b.list[math.ceil(#b.list/2)], b.sf/b.n))
  end
end
