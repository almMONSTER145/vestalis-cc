local f = io.open("t29_sample.log","r")
local full, err, lead = {}, {}, {}
for line in f:lines() do
  local n = line:match("T29 score (%d+)")
  if n then
    local a = tonumber(line:match("lead_err=([%d%.]+)"))
    local b = tonumber(line:match("full=([%d%.]+)"))
    if a and b then full[#full+1]=b; err[#err+1]=a end
  end
  local m = line:match("T29 shot (%d+)")
  if m then
    local l = tonumber(line:match("lead=([%d%.]+)"))
    if l then lead[#lead+1]=l end
  end
end
f:close()
local function count(t, pred) local n=0 for _,v in ipairs(t) do if pred(v) then n=n+1 end end return n end
print(("shots with full lead under 0.30: %d of %d"):format(count(full,function(v) return v<=0.30 end), #full))
print(("shots with full lead under 0.60: %d"):format(count(full,function(v) return v<=0.60 end)))
print(("shots with full lead under 1.00: %d"):format(count(full,function(v) return v<=1.00 end)))
print(("lead scale distribution: cut=%d full=%d"):format(count(lead,function(v) return v<0.9 end), count(lead,function(v) return v>=0.9 end)))
-- if we only fired at shots where full would be under 0.3, what fraction of shots is that
print(("selectivity: %.0f%% of shots would remain"):format(count(full,function(v) return v<=0.30 end)*100/#full))
