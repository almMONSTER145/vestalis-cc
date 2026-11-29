-- Minimal CC:Tweaked API mock for offline Lua 5.4 testing (NOT for in-game use).
local mock = {}

local function newDisk(cap)
    return { cap = cap or 262144, files = {} }
end

function mock.install(env, disk)
    disk = disk or newDisk()
    env.disk = disk

    -- os ------------------------------------------------------------------
    local clockT = 0
    local epochMs = 1730000000000
    env.os = {
        clock = function() clockT = clockT + 0.05; return clockT end,
        time = function() return 12 end,
        day = function() return 3 end,
        epoch = function(what)
            if what == "utc" then return epochMs end
            return 6000
        end,
        getComputerID = function() return 101 end,
        computerID = function() return 101 end,
        version = function() return "CraftOS 1.104.2" end,
        startTimer = function(t) return "timer_" .. tostring(t) end,
        sleep = function() end,
        pullEvent = function() return "timer" end,
        pullEventRaw = function() return "timer" end,
    }

    -- fs ------------------------------------------------------------------
    local function path(p) return (p or ""):gsub("^%./", "") end
    env.fs = {
        exists = function(p) return disk.files[path(p)] ~= nil end,
        getFreeSpace = function()
            local used = 0
            for _, v in pairs(disk.files) do used = used + #v end
            return math.max(0, disk.cap - used)
        end,
        getCapacity = function() return disk.cap end,
        attributes = function(p)
            local v = disk.files[path(p)]
            if v == nil then return nil end
            return { size = #v, isDirectory = false, modified = 0 }
        end,
        open = function(p, mode)
            p = path(p)
            mode = mode or "r"
            local cur = disk.files[p]
            if mode == "r" then
                if cur == nil then return nil end
                local data, pos = cur, 1
                return {
                    readAll = function() local r = data:sub(pos); pos = #data + 1; return r end,
                    readLine = function()
                        if pos > #data then return nil end
                        local nl = data:find("\n", pos, true)
                        if not nl then local r = data:sub(pos); pos = #data + 1; return r end
                        local r = data:sub(pos, nl - 1); pos = nl + 1; return r
                    end,
                    close = function() end,
                }
            end
            if mode == "a" then
                disk.files[p] = cur or ""
                local base = disk.files[p]
                return {
                    write = function(s)
                        if disk.cap - mock.usedSize(disk) < #tostring(s) then error("disk full", 0) end
                        disk.files[p] = disk.files[p] .. tostring(s)
                    end,
                    close = function() end,
                }
            end
            -- "w", "r+", "w+"
            local chunks = {}
            if mode == "r+" or mode == "w+" then
                disk.files[p] = cur or ""
            else
                disk.files[p] = ""
            end
            return {
                write = function(s) chunks[#chunks + 1] = tostring(s) end,
                readAll = function() return disk.files[p] end,
                close = function()
                    local joined = table.concat(chunks)
                    if mode == "w+" then
                        disk.files[p] = (disk.files[p] or "") .. joined
                    else
                        disk.files[p] = joined
                    end
                end,
            }
        end,
        delete = function(p) disk.files[path(p)] = nil end,
        list = function() return {} end,
    }
    function mock.usedSize(d)
        local u = 0
        for _, v in pairs(d.files) do u = u + #v end
        return u
    end

    -- misc globals --------------------------------------------------------
    env.textutils = {
        serialize = function(t)
            local out = {}
            for k, v in pairs(t or {}) do out[#out + 1] = tostring(k) .. "=" .. tostring(v) end
            return table.concat(out, ",")
        end,
        unserialize = function() return nil end,
        formatTime = function() return "12:00" end,
        template = function(s) return s end,
    }
    env.colors = { red = 0xFF0000, white = 0xF0F0F0, gray = 0xAAAAAA, black = 0 }
    env.colours = env.colors
    env.keys = { enter = 28, a = 30, b = 48, q = 16, x = 45, up = 200, down = 208, backspace = 14,
                 one = 2, two = 3, three = 4, four = 5, five = 6 }
    env.term = {
        write = function(s) env._w = (env._w or "") .. tostring(s or "") end,
        print = function(s) env._w = (env._w or "") .. tostring(s or "") .. "\n" end,
        getSize = function() return 51, 19 end,
        clear = function() env._w = "" end,
        setCursorPos = function() end,
        setTextColor = function() end,
        setBackgroundColor = function() end,
        setCursorBlink = function() end,
    }
    env.peripheral = {
        wrap = function() return nil end,
        find = function() return nil end,
        getType = function() return nil end,
        getNames = function() return {} end,
        isPresent = function() return false end,
        getMethods = function() return {} end,
    }
    env.bit32 = bit32
    env.print = function(...)
        local a = {}
        for i = 1, select("#", ...) do a[i] = tostring(select(i, ...)) end
        env._out = (env._out or "") .. table.concat(a, "\t") .. "\n"
    end
    env.write = function(s) env._out = (env._out or "") .. tostring(s or "") end
    -- CraftOS prompts (satellite master setup, PDA password). The smoke test
    -- only needs the program to boot past the prompt, so an empty line is the
    -- right answer: every prompt treats "" as "invalid, retry or reboot".
    env.read = function() return "" end
    env.rednet = { open = function() end, send = function() end, broadcast = function() end, receive = function() return nil end }
    env.modem = nil
    return env
end

mock.newDisk = newDisk
return mock
