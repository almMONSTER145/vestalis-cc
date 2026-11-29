-- Насколько модель чувствительна к угловой податливости корпуса.
local base = io.open("_tools/simtest2.lua", "rb"):read("a")
local head = base:match("^(.-)%-%- ==== TEST ====")
for _, Kv in ipairs({0.027, 0.06, 0.1, 0.2, 0.35, 0.5}) do
    local code = head:gsub("local K = [%d%.]+", "local K = " .. Kv)
    local chunk = assert(load(code .. [[
return function()
    local out = {}
    for _, r in ipairs({600, 1500, 3000}) do
        local t = { x = r, y = -50, z = math.floor(r * 0.6) }
        local hit, log, peak, dist = runFlight(t, K, false)
        table.insert(out, string.format("%d:%.0f", r, dist))
    end
    return table.concat(out, " ")
end
]]))
    print(string.format("K=%.3f  %s", Kv, chunk()()))
end
