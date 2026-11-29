-- Offline dry-run of compat_probe.lua under plain Lua 5.4.
-- The probe must survive a machine where NOTHING is available: no bit,
-- no sublevel, no modem. This checks exactly that, plus the happy path.
local script = arg[1] or "compat_probe.lua"

local function run(scenario)
    local env = {}
    for k, v in pairs(_G) do env[k] = v end
    setmetatable(env, { __index = _G })

    local printed = {}
    env.print = function(...)
        local t = {}
        for i = 1, select("#", ...) do t[i] = tostring(select(i, ...)) end
        printed[#printed + 1] = table.concat(t, "\t")
    end

    -- minimal fs
    local files = {}
    env.fs = {
        open = function(p, m)
            if m == "w" then files[p] = "" ; return {
                write = function(_, s) files[p] = (files[p] or "") .. s end,
                close = function() end } end
            if files[p] == nil then return nil end
            local d, pos = files[p], 1
            return { readAll = function() local r = d:sub(pos); pos = #d + 1; return r end,
                     close = function() end }
        end,
        exists = function(p) return files[p] ~= nil end,
        getFreeSpace = function() return 1000000 end,
        attributes = function(p) if files[p] == nil then return nil end
                                return { size = #files[p] } end,
        delete = function(p) files[p] = nil end,
    }
    env.os = { epoch = function(w) return w == "utc" and 1730000000000 or 6000 end,
               day = function() return 3 end, time = function() return 12 end,
               clock = function() return 0 end }
    env.textutils = { serialize = function() return "" end, unserialize = function() return nil end }
    env.term = { getSize = function() return 51, 19 end, write = function() end,
                 clear = function() end, setCursorPos = function() end }
    env.colors = { grey = 7 }
    env.keys = { enter = 28, up = 200, down = 208, backspace = 14 }
    env.peripheral = { getNames = function() return {} end, getType = function() return nil end,
                       isPresent = function() return false end, wrap = function() return nil end,
                       find = function() return nil end }

    if scenario == "full" then
        local b = { bxor = function(a, c) return a ~ c end, band = function(a, c) return a & c end }
        env.bit = b
        env.bit32 = b
        env.parallel = { waitForAll = function() end }
        env.keys.space = 57
        env.computer = { getDeviceInfo = function()
            return { bios = "CraftOS 1.104.2", computerCraft = "1.115.0",
                     cpu = "LuaJ 3.6.1", lua = "LuaJ 3.6.1" } end }
        env.sublevel = { getLogicalPose = function() return { x = 1, y = 2, z = 3 } end,
                         getLinearVelocity = function() return 0, 0, 0 end,
                         getAngularVelocity = function() return 0, 0, 0 end,
                         getMass = function() return 100 end }
        env.aero = { getGravity = function() return { x = 0, y = -9.8, z = 0 } end }
        env.peripheral = {
            getNames = function() return { "back", "modem_0", "thruster_1" } end,
            getType = function(n)
                if n == "modem_0" then return "modem" end
                if n == "thruster_1" then return { "thruster", "fluid" } end
                return "create:kinetic" end,
            isPresent = function() return true end,
            wrap = function(n)
                if n == "modem_0" then return { open = function() end, close = function() end,
                    transmit = function() return true end, isWireless = function() return true end } end
                if n == "thruster_1" then
                    local t = {}
                    for _, m in ipairs({ "setPowerNormalized", "getFuelAmountMb",
                                         "getFuelCapacityMb", "getObstruction", "pullFluid" }) do
                        t[m] = function() return 0 end end
                    return t end
                return {} end,
            find = function(t)
                if t == "modem" then return { open = function() end, close = function() end,
                    transmit = function() return true end, isWireless = function() return true end } end
                return nil end }
    end

    local chunk, err = loadfile(script, "t", env)
    if not chunk then print("LOAD FAIL: " .. tostring(err)); return end
    local okp, perr = pcall(chunk)
    print("### scenario=" .. scenario .. " ran=" .. tostring(okp) ..
          (okp and "" or (" err=" .. tostring(perr))))
    print(table.concat(printed, "\n"))
end

run("bare")
print("\n" .. string.rep("=", 60) .. "\n")
run("full")
