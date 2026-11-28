-- Офлайн-тест project/engine_probe.lua под моком CraftOS.
-- Проверяет то, что нельзя проверить в терминале: вывод вердикта для разных
-- наборов периферии, сохранение probe.txt и обмен по каналу моста.

local PASS, FAIL = 0, 0
local function ok(name, cond, extra)
    if cond then
        PASS = PASS + 1
        print("PASS  " .. name)
    else
        FAIL = FAIL + 1
        print("FAIL  " .. name .. (extra and ("  [" .. tostring(extra) .. "]") or ""))
    end
end

local function readAll(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("a")
    f:close()
    return s
end

local SRC = readAll("engine_probe.lua")
assert(SRC, "engine_probe.lua not found")

-- Фабрика окружения ---------------------------------------------------------
-- devices: name -> table of methods; types: name -> {types}; modems: name -> opts
local function makeEnv(devices, types, modemOpts, eventQueue, disk)
    local env = setmetatable({}, { __index = _G })
    disk = disk or {}
    env.print = function(s) disk.out[#disk.out + 1] = tostring(s) end
    env.write = function() end
    local inputs = disk.inputs
    env.read = function()
        if #inputs == 0 then return nil end
        return table.remove(inputs, 1)
    end
    env.fs = {
        open = function(p, mode)
            if mode == "w" then
                disk.files[p] = ""
                local h = {}
                h.write = function(s) disk.files[p] = (disk.files[p] or "") .. s end
                h.close = function() end
                return h
            end
            if not disk.files[p] then return nil end
            return { readAll = function() return disk.files[p] end, close = function() end }
        end,
    }
    local timerSeq = 0
    env.os = {
        getComputerID = function() return 101 end,
        getComputerLabel = function() return "probe" end,
        startTimer = function() timerSeq = timerSeq + 1; return timerSeq end,
        cancelTimer = function() end,
        pullEventRaw = function()
            if #eventQueue == 0 then return "terminate" end
            return table.unpack(table.remove(eventQueue, 1))
        end,
    }
    env.os.pullEvent = env.os.pullEventRaw

    local wrapped = {}
    env.peripheral = {
        getNames = function()
            local out = {}
            for n in pairs(devices) do out[#out + 1] = n end
            table.sort(out)
            return out
        end,
        getType = function(name)
            local t = types[name]
            if not t then return nil end
            return table.unpack(t)
        end,
        getMethods = function(name)
            local out = {}
            for k, v in pairs(devices[name] or {}) do
                if type(v) == "function" then out[#out + 1] = k end
            end
            table.sort(out)
            return out
        end,
        isPresent = function(name) return devices[name] ~= nil end,
        wrap = function(name)
            if wrapped[name] then return wrapped[name] end
            local src = devices[name]
            if not src then return nil end
            local w = {}
            for k, v in pairs(src) do w[k] = v end
            wrapped[name] = w
            return w
        end,
        call = function(name, method, ...)
            local d = devices[name]
            if not d or type(d[method]) ~= "function" then
                error("No such method " .. tostring(method), 0)
            end
            return d[method](...)
        end,
    }
    return env
end
local function runProbe(devices, types, inputs, eventQueue)
    local disk = { out = {}, files = {}, inputs = inputs or {} }
    local env = makeEnv(devices, types, nil, eventQueue or {}, disk)
    local chunk = assert(load(SRC, "@engine_probe.lua", "t", env))
    local okRun, err = pcall(chunk)
    return okRun, err, disk
end

local function joined(disk)
    return table.concat(disk.out, "\n")
end

-- 1. Беспроводной модем рядом, двигатель на этом же компьютере --------------
do
    local fuel = 500
    local power = 0
    local devices = {
        top = {
            isWireless = function() return true end,
            open = function() end,
            transmit = function() end,
        },
        back = {
            setPowerNormalized = function(p) power = p end,
            getFuelAmountMb = function() return fuel end,
            getFuelCapacityMb = function() return 1000 end,
            getCurrentThrustKN = function() return 586.667 end,
            getObstruction = function() return 10 end,
        },
    }
    local types = { top = { "modem" }, back = { "thruster" } }
    local okRun, err, disk = runProbe(devices, types, { "q" })
    local out = joined(disk)
    ok("wireless: run without error", okRun, err)
    ok("wireless: remote api absent", out:find("remote_api=absent", 1, true) ~= nil)
    ok("wireless: have=0 of=7", out:find("have=0 of=7", 1, true) ~= nil)
    ok("wireless: direct=NO", out:find("verdict direct=NO", 1, true) ~= nil)
    ok("wireless: bridge=REQUIRED", out:find("verdict bridge=REQUIRED", 1, true) ~= nil)
    ok("wireless: local thruster counted", out:find("local_thrusters=1", 1, true) ~= nil)
    ok("wireless: thruster listed", out:find("periph back type=thruster", 1, true) ~= nil)
    ok("wireless: probe.txt written", disk.files["probe.txt"] ~= nil)
end

-- 2. Проводной модем видит двигатель по сети --------------------------------
do
    local devices = {
        left = {
            isWireless = function() return false end,
            getNamesRemote = function() return { "t1" } end,
            getTypeRemote = function(n) return n == "t1" and "thruster" or nil end,
            getMethodsRemote = function() return { "setPowerNormalized", "getFuelAmountMb" } end,
            getNameLocal = function() return "craft" end,
            callRemote = function() end,
            isPresentRemote = function() return true end,
            hasTypeRemote = function() return true end,
        },
    }
    local types = { left = { "modem" } }
    local okRun, err, disk = runProbe(devices, types, { "q" })
    local out = joined(disk)
    ok("wired: run without error", okRun, err)
    ok("wired: remote api present", out:find("remote_api=present", 1, true) ~= nil)
    ok("wired: net_name printed", out:find("net_name=craft", 1, true) ~= nil)
    ok("wired: remote thruster visible", out:find("remote t1 type=thruster", 1, true) ~= nil)
    -- Провод дотягивается до двигателя, но радио по-прежнему не может: это
    -- wired=YES, а не direct=YES. Разница принципиальная - именно её тест и
    -- охраняет, потому что старое ожидание тут было неверным.
    ok("wired: direct=NO", out:find("verdict direct=NO", 1, true) ~= nil)
    ok("wired: wired=YES", out:find("verdict wired=YES", 1, true) ~= nil)
    ok("wired: bridge=REQUIRED", out:find("verdict bridge=REQUIRED", 1, true) ~= nil)
    ok("wired: cable note", out:find("cable reaches the thruster", 1, true) ~= nil)
end

-- 2b. Провод и радио на одном компьютере: bridge обязан взять радио -------
do
    local sent = {}
    local devices = {
        left = {
            isWireless = function() return false end,
            getNamesRemote = function() return { "t1" } end,
            getTypeRemote = function(n) return n == "t1" and "thruster" or nil end,
            getMethodsRemote = function() return { "setPowerNormalized" } end,
        },
        top = {
            isWireless = function() return true end,
            open = function() end,
            transmit = function(ch, reply, payload)
                sent[#sent + 1] = payload
            end,
        },
        back = {
            setPowerNormalized = function() end,
            getFuelAmountMb = function() return 100 end,
            getFuelCapacityMb = function() return 1000 end,
        },
    }
    local types = { left = { "modem" }, top = { "modem" }, back = { "thruster" } }
    local events = {
        { "modem_message", "top", 48830, 48830, { k = "set", p = 0.5 }, 3 },
        { "terminate" },
    }
    local okRun, err, disk = runProbe(devices, types, { "3", "", "q" }, events)
    local out = joined(disk)
    ok("mixed: run without error", okRun, err)
    ok("mixed: bridge picked the radio", out:find("Bridge on top", 1, true) ~= nil)
    ok("mixed: ack came back", sent[1] ~= nil and sent[1].k == "ack")
end

-- 2c. Только провод, мост: честное сообщение вместо тишины -----------------
do
    local devices = {
        left = {
            isWireless = function() return false end,
            getNamesRemote = function() return {} end,
            getTypeRemote = function() return nil end,
            getMethodsRemote = function() return {} end,
        },
        back = {
            setPowerNormalized = function() end,
            getFuelAmountMb = function() return 100 end,
            getFuelCapacityMb = function() return 1000 end,
        },
    }
    local types = { left = { "modem" }, back = { "thruster" } }
    local okRun, err, disk = runProbe(devices, types, { "3", "q" })
    local out = joined(disk)
    ok("wired-only bridge: run without error", okRun, err)
    ok("wired-only bridge: explained", out:find("cannot reach a radio", 1, true) ~= nil)
end

-- 3. Ничего не подключено ---------------------------------------------------
do
    local okRun, err, disk = runProbe({}, {}, { "q" })
    local out = joined(disk)
    ok("empty: run without error", okRun, err)
    ok("empty: no modem reported", out:find("none - no modem on this computer", 1, true) ~= nil)
    ok("empty: no thruster", out:find("local_thrusters=0", 1, true) ~= nil)
    ok("empty: direct=NO", out:find("verdict direct=NO", 1, true) ~= nil)
end

-- 4. Мост: сообщение set двигает мощность, ack уходит -----------------------
do
    local power = 0
    local sent = {}
    local devices = {
        top = {
            isWireless = function() return true end,
            open = function() end,
            transmit = function(ch, reply, payload)
                sent[#sent + 1] = { ch = ch, reply = reply, payload = payload }
            end,
        },
        back = {
            setPowerNormalized = function(p) power = p end,
            getFuelAmountMb = function() return 400 end,
            getFuelCapacityMb = function() return 1000 end,
            getCurrentThrustKN = function() return 586.667 end,
            getObstruction = function() return 9 end,
        },
    }
    local types = { top = { "modem" }, back = { "thruster" } }
    local events = {
        { "modem_message", "top", 48830, 48830, { k = "set", p = 0.42 }, 5 },
        { "terminate" },
    }
    local okRun, err = runProbe(devices, types, { "3", "", "q" }, events)
    ok("bridge: run without error", okRun, err)
    local ack = sent[#sent]
    ok("bridge: ack sent", ack ~= nil and ack.payload and ack.payload.k == "ack")
    ok("bridge: ack echoes power", ack and math.abs((ack.payload.p or -1) - 0.42) < 1e-9,
        ack and ack.payload and ack.payload.p)
    ok("bridge: power zeroed on exit", power == 0, power)
end

-- 5. Remote: шлёт set и читает ack -----------------------------------------
do
    local sent = {}
    local devices = {
        top = {
            isWireless = function() return true end,
            open = function() end,
            transmit = function(ch, reply, payload)
                sent[#sent + 1] = { ch = ch, payload = payload }
            end,
        },
    }
    local types = { top = { "modem" } }
    local events = {
        { "modem_message", "top", 48830, 48830, { k = "ack", p = 0.7, fuel = 300, cap = 1000, thrustRaw = 586.667, obs = 8 }, 4 },
    }
    local okRun, err, disk = runProbe(devices, types, { "4", "70", "q", "q" }, events)
    local out = joined(disk)
    ok("remote: run without error", okRun, err)
    local set = sent[1]
    ok("remote: set transmitted", set ~= nil and set.payload.k == "set")
    ok("remote: set power 0.70", set and math.abs(set.payload.p - 0.70) < 1e-9)
    ok("remote: ack parsed", out:find("ack p=0.70", 1, true) ~= nil)
    local last = sent[#sent]
    ok("remote: zero sent on exit", last and last.payload.k == "set"
        and last.payload.p == 0, last and last.payload.p)
end

-- 6. Remote без ответа сообщает об этом ------------------------------------
do
    local devices = {
        top = {
            isWireless = function() return true end,
            open = function() end,
            transmit = function() end,
        },
    }
    local types = { top = { "modem" } }
    local events = { { "timer", 1 } }
    local okRun, err, disk = runProbe(devices, types, { "4", "50", "q", "q" }, events)
    local out = joined(disk)
    ok("remote timeout: run without error", okRun, err)
    ok("remote timeout: reported", out:find("no ack", 1, true) ~= nil)
end

-- 7. Bench: пульс ставит мощность и снимает её ------------------------------
do
    local power = 0
    local fuel = 500
    local devices = {
        back = {
            setPowerNormalized = function(p) power = p; if p > 0 then fuel = fuel - 2 end end,
            getFuelAmountMb = function() return fuel end,
            getFuelCapacityMb = function() return 1000 end,
            getCurrentThrustKN = function() return 586.667 end,
            getObstruction = function() return 10 end,
        },
    }
    local types = { back = { "thruster" } }
    local events = { { "timer", 1 } }
    local okRun, err, disk = runProbe(devices, types, { "2", "50", "q", "q" }, events)
    local out = joined(disk)
    ok("bench: run without error", okRun, err)
    ok("bench: pulse executed", out:find("burned=2 mB", 1, true) ~= nil)
    ok("bench: power zero after pulse", power == 0, power)
end

-- 8. Синтаксис и отсутствие запрещённых в CraftOS конструкций --------------
do
    ok("no goto", SRC:find("goto ", 1, true) == nil)
    ok("no math.atan2", SRC:find("math.atan2", 1, true) == nil)
    ok("no bit32 dependency", SRC:find("bit32", 1, true) == nil)
end

print(string.format("\n%d passed, %d failed", PASS, FAIL))
if FAIL > 0 then os.exit(1) end
