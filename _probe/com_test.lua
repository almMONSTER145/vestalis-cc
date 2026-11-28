-- Дымовой прогон com_probe под моком CraftOS: два замера, решение, лог.
local function readAll(p)
    local f = io.open(p, "rb"); if not f then return nil end
    local s = f:read("a"); f:close(); return s
end
local SRC = assert(readAll("com_probe.lua"), "no file")

local PASS, FAIL = 0, 0
local function ok(n, c, e)
    if c then PASS = PASS + 1; print("PASS  " .. n)
    else FAIL = FAIL + 1; print("FAIL  " .. n .. "  [" .. tostring(e) .. "]") end
end

local files, out, inputs = {}, {}, {}
local comY = 131.98
local mass = 100000
local env = setmetatable({}, { __index = _G })
env.print = function(s) out[#out + 1] = tostring(s) end
env.write = function() end
env.read = function()
    if #inputs == 0 then return nil end
    return table.remove(inputs, 1)
end
env.os = {
    epoch = function() return 1730000000000 end,
    clock = function() return 1 end,
    sleep = function() end,
}
env.term = {
    clear = function() end,
    setCursorPos = function() end,
    setTextColor = function() end,
    getSize = function() return 51, 19 end,
}
env.fs = {
    exists = function(p) return files[p] ~= nil end,
    open = function(p, mode)
        if mode == "w" then files[p] = ""
        elseif mode == "a" then files[p] = files[p] or ""
        elseif mode == "r" then
            if not files[p] then return nil end
            local d = files[p]
            return { readAll = function() return d end, close = function() end }
        end
        local h = {}
        h.write = function(s) files[p] = (files[p] or "") .. s end
        h.readAll = function() return files[p] or "" end
        h.close = function() end
        return h
    end,
}
env.sublevel = {
    getName = function() return "TestCraft" end,
    getMass = function() return mass end,
    getCenterOfMass = function() return { x = 20481023.5, y = comY, z = 20532236.505 } end,
    getLogicalPose = function()
        return {
            position = { x = -346.83, y = -54.022, z = 698.273 },
            rotationPoint = { x = 20481023.5, y = comY, z = 20532236.505 },
            orientation = { v = { x = 0, y = -0.034, z = 0 }, a = 0.999 },
            scale = { x = 1, y = 1, z = 1 },
        }
    end,
}

local chunk = assert(load(SRC, "@com_probe.lua", "t", env))

-- Прогон 1: базовый замер, затем выход.
inputs = { "", "q" }
local okRun, err = pcall(chunk)
ok("run1 no error", okRun, err)
local log = files["com_log.txt"] or ""
ok("run1 wrote A samples", select(2, log:gsub("A t=", "")) == 5, select(2, log:gsub("A t=", "")))
ok("run1 wrote A_avg", log:find("A_avg mass=", 1, true) ~= nil)
local massA = tonumber(log:match("A_avg mass=([%d%.]+)"))
ok("run1 massA", massA and math.abs(massA - 100000) < 1e-6, massA)

-- Прогон 2: маркер 400 кг, CoM сдвинулся вверх на 20*400/100400.
mass = 100400
comY = (100000 * 131.98 + 400 * 151.98) / 100400
inputs = { "", "2", "", "", "q" }
local ok2, err2 = pcall(chunk)
ok("run2 no error", ok2, err2)
log = files["com_log.txt"]
ok("run2 wrote B samples", select(2, log:gsub("B t=", "")) == 5, select(2, log:gsub("B t=", "")))
ok("run2 wrote RESULT", log:find("RESULT dmass=", 1, true) ~= nil)
local dm = tonumber(log:match("RESULT dmass=([%d%.]+)"))
ok("run2 marker mass 400", dm and math.abs(dm - 400) < 1e-3, dm)
local offy = tonumber(log:match("RESULT .-offy=([%-%d%.]+)"))
ok("run2 offset y ~ 20", offy and math.abs(offy - 20) < 0.05, offy)
ok("run2 quality good", log:find("quality=good", 1, true) ~= nil)

-- Прогон 3: повторный замер A не должен смешиваться со старым.
inputs = { "1", "", "", "q" }
local ok3, err3 = pcall(chunk)
ok("run3 no error", ok3, err3)
log = files["com_log.txt"]
local n = select(2, log:gsub("A t=", ""))
ok("run3 A re-taken, not appended", n == 5, n)

print(string.format("\n%d passed, %d failed", PASS, FAIL))
if FAIL > 0 then os.exit(1) end
