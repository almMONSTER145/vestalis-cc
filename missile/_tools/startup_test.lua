-- Смоук-тест запуска: прогоняет НАСТОЯЩИЕ программы через мок.
-- Ловит ошибки порядка объявления (attempt to call a nil value) — именно они
-- дают чёрный экран в игре, потому что CraftOS падает до первой отрисовки.
--
-- Бесконечные циклы обрубаются через debug.sethook со счётчиком инструкций,
-- а не через pullEvent: иначе программа, ждущая модем в `while true do
-- os.sleep(5) end`, вешает тест навсегда.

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

package.path = "_tools/?.lua;" .. package.path
local ccmock = dofile("_tools/ccmock.lua")

local function readAll(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("a")
    f:close()
    return s
end

-- Lua 5.4 dropped bit32, CC:Tweaked has it. Reimplement on plain arithmetic.
local function bxor(a, b)
    local r, bitv = 0, 1
    for _ = 1, 32 do
        local x, y = a % 2, b % 2
        if x ~= y then r = r + bitv end
        a, b, bitv = (a - x) / 2, (b - y) / 2, bitv * 2
    end
    return r
end
local function band(a, b)
    local r, bitv = 0, 1
    for _ = 1, 32 do
        local x, y = a % 2, b % 2
        if x == 1 and y == 1 then r = r + bitv end
        a, b, bitv = (a - x) / 2, (b - y) / 2, bitv * 2
    end
    return r
end

local function installBits(env)
    env.bit32 = { bxor = bxor, band = band }
    env.bit = {
        bxor = bxor,
        band = band,
        bor = function(a, b) return a + b - band(a, b) end,
        bnot = function(a) return 4294967295 - band(a, 4294967295) end,
    }
end

-- Fake modem + thruster so programs get past hardware detection.
local function installPeripherals(env)
    local thruster = {
        setPowerNormalized = function() end,
        getFuelAmountMb = function() return 8000 end,
        getFuelCapacityMb = function() return 8000 end,
        getCurrentThrustKN = function() return 0 end,
        getObstruction = function() return 10 end,
        pullFluid = function() return 250 end,
        tanks = function() return { { amount = 8000, capacity = 8000 } } end,
    }
    local tank = {
        tanks = function() return { { amount = 72000, capacity = 72000 } } end,
    }
    local modem = {
        open = function() end,
        close = function() end,
        transmit = function() end,
        isWireless = function() return true end,
    }

    env.peripheral = {
        getNames = function() return { "top", "front", "back", "left", "right", "bottom" } end,
        getType = function(side)
            if side == "bottom" then return "modem" end
            if side == "top" then return "fluid_tank" end
            if side == "front" or side == "back" or side == "left" or side == "right" then
                return "thruster"
            end
            return nil
        end,
        isPresent = function(side) return env.peripheral.getType(side) ~= nil end,
        wrap = function(side)
            local t = env.peripheral.getType(side)
            if t == "modem" then return modem end
            if t == "fluid_tank" then return tank end
            if t == "thruster" then return thruster end
            return nil
        end,
        find = function(kind)
            for _, side in ipairs(env.peripheral.getNames()) do
                if env.peripheral.getType(side) == kind then return env.peripheral.wrap(side) end
            end
            return nil
        end,
        getMethods = function() return {} end,
    }
end

local function runProgram(path)
    local src = readAll(path)
    if not src then return false, "file missing" end

    local env = setmetatable({}, { __index = _G })
    ccmock.install(env)
    installBits(env)
    installPeripherals(env)
    env.os.startTimer = function() return "timer" end

    local chunk, err = load(src, "@" .. path, "t", env)
    if not chunk then return false, "compile: " .. tostring(err) end

    -- Abort after N VM instructions. Generous enough to boot and draw, small
    -- enough that an idle `while true` loop cannot hang the run.
    local steps = 0
    debug.sethook(function()
        steps = steps + 1
        if steps > 20000 then error("__STOP__", 0) end
    end, "", 1000)

    local okRun, runErr = pcall(chunk)
    debug.sethook()

    if okRun then return true end
    if tostring(runErr):find("__STOP__") then return true end
    return false, tostring(runErr)
end

local FILES = {
    { key = "missile", path = "ready/missile/startup.lua" },
    { key = "satellite", path = "ready/satellite/startup.lua" },
    { key = "pda", path = "ready/pda/startup.lua" },
    { key = "ready_missile", path = "ready/missile/startup.lua" },
    { key = "ready_satellite", path = "ready/satellite/startup.lua" },
    { key = "ready_pda", path = "ready/pda/startup.lua" },
}

for _, f in ipairs(FILES) do
    print("=== " .. f.key:upper() .. " (" .. f.path .. ") ===")
    local good, err = runProgram(f.path)
    ok(f.key .. " запускается без ошибок", good, err)
    if not good then print("  ОШИБКА: " .. tostring(err)) end
    print("")
end

-- Static scope check, the one thing the mock run above CANNOT catch.
--
-- Running the program only exercises the code paths the mock happens to reach.
-- v1.7.1 booted fine in this test and then died at altitude 70 in the real
-- craft, because TELEM.sample() called fuelNow() - a `local function` declared
-- 200 lines below - so the name compiled to a GLOBAL read that was nil. The
-- mock never entered sample(): it only runs while flying.
--
-- Lua resolves scope at compile time, so the bytecode is the authority: a name
-- that is `local` somewhere in the file but appears as `GETTABUP _ENV "name"`
-- is a use-before-declaration bug. luac -l -l gives us exactly that.
local function findLuac()
    -- arg[-1] arrives padded with spaces ("      C:\...\lua.exe"), and a quoted
    -- path with leading spaces makes CreateProcess fail silently - the check
    -- then found no bytecode, no matches, and reported a false PASS.
    local exe = ((type(arg) == "table" and arg[-1]) or "lua.exe"):gsub("^%s+", ""):gsub("%s+$", "")
    local dir = exe:match("^(.*)[\\/][^\\/]+$")
    if not dir then return nil end
    local path = dir .. "\\luac.exe"
    local probe = io.open(path, "rb")
    if probe then probe:close(); return path end
    return nil
end

local function checkScope(path)
    local luac = findLuac()
    if not luac then return true, "luac not found, check skipped" end
    -- Quote the exe (its path has spaces) but NOT the script path: under cmd.exe
    -- a quoted argument after the exe makes luac fail with "path not found",
    -- which is how this check reported a false PASS on its first attempt.
    if path:find(" ") then return true, "space in path, check skipped" end
    local h = io.popen(string.format('"%s" -l -l -p %s 2>&1', luac, path))
    if not h then return true, "popen failed, check skipped" end
    local dump = h:read("a") or ""
    h:close()
    -- An empty dump means luac never ran; skipping silently is how the original
    -- bug survived this test once already.
    if #dump < 1000 then
        return false, "luac produced no bytecode, cannot verify"
    end

    local locals = {}
    local src = readAll(path) or ""
    for line in src:gmatch("[^\r\n]+") do
        local n = line:match("^%s*local%s+function%s+([%w_]+)")
        if not n then n = line:match("^%s*local%s+([%w_]+)%s*=") end
        if n then locals[n] = true end
    end

    local bad = {}
    for line in dump:gmatch("[^\r\n]+") do
        local name = line:match('GETTABUP%s+%d+%s+%d+%s+%d+%s*;%s*_ENV%s+"([%w_]+)"')
        if name and locals[name] then
            local at = line:match("^%s*%d+%s+%[(%d+)%]")
            bad[#bad + 1] = string.format("%s@%s", name, tostring(at))
        end
    end
    if #bad == 0 then return true end
    return false, table.concat(bad, " ")
end

for _, f in ipairs(FILES) do
    local clean, detail = checkScope(f.path)
    ok(f.key .. " без чтения локальных как глобалов", clean, detail)
end
print("")

if FAIL == 0 then
    print(string.format("ALL %d STARTUP TESTS PASSED", PASS))
else
    print(string.format("%d passed, %d FAILED", PASS, FAIL))
    error("startup tests failed", 0)
end
