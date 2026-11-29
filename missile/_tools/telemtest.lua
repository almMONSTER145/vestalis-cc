-- Тест логики телеметрии ракеты без игры.
-- Проверяет TELEM-модуль: заголовок, строки, лимит байт, разбор скорости.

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

-- Мини-эмуляция fs
local files = {}
local freeSpace = 1000000
local fs = {
    open = function(path, mode)
        if mode == "w" then files[path] = "" end
        if mode == "r" and not files[path] then return nil end
        local h = {}
        h.write = function(s) files[path] = (files[path] or "") .. tostring(s) end
        h.readAll = function() return files[path] or "" end
        h.close = function() end
        return h
    end,
    getFreeSpace = function() return freeSpace end,
    attributes = function(p)
        if not files[p] then return nil end
        return { size = #files[p] }
    end,
    exists = function(p) return files[p] ~= nil end,
}
_G.fs = fs

local clockValue = 0
local os = {
    clock = function() return clockValue end,
    time = function() return 1 end,
    getComputerID = function() return 1 end,
    version = function() return "CraftOS 1.9" end,
}
_G.os = os

-- TELEM-модуль в том же виде, что в missile_startup.lua
local TELEM_FILE = "telem.csv"
local TELEM_MAX_BYTES = 400
local TELEM_PERIOD = 0.25

local subVel = { y = 2.5, x = 0.1, z = -0.2 }
local subMass = 123.0
local fuel = 24000
local spin = 0.0005
local obs = 10

local TELEM = (function()
    local f = nil
    local rows, bytes = 0, 0
    local t0 = 0
    local lastSample = 0
    local capped = false
    local startAlt = nil
    local lastAlt, lastAltT = nil, nil

    local function open()
        if f then return end
        local h = fs.open(TELEM_FILE, "w")
        if not h then return end
        f = h
        t0 = os.clock()
        rows, bytes = 0, 0
        capped = false
        startAlt, lastAlt, lastAltT = nil, nil, nil
        lastSample = t0 - TELEM_PERIOD
        local header = "t,alt,vy,vygps,th,fuel,spin,obs,mass\n"
        f.write(header)
        bytes = #header
    end

    local function close()
        if not f then return end
        f.close()
        f = nil
    end

    local function sample(throttle, gpsAlt)
        if not f or capped then return end
        local now = os.clock()
        if now - lastSample < TELEM_PERIOD then return end
        lastSample = now

        local alt = gpsAlt
        if alt == nil then alt = lastAlt end
        if alt ~= nil and startAlt == nil then startAlt = alt end

        local vygps = 0
        if alt ~= nil and lastAlt ~= nil and lastAltT ~= nil then
            local dt = now - lastAltT
            if dt > 0.05 then vygps = (alt - lastAlt) / dt end
        end
        if alt ~= nil then lastAlt, lastAltT = alt, now end

        local row = string.format("%.2f,%s,%s,%.3f,%.3f,%s,%s,%s,%s\n",
            now - t0,
            alt and string.format("%.2f", alt) or "",
            string.format("%.3f", subVel.y),
            vygps,
            throttle or 0,
            string.format("%.1f", fuel),
            string.format("%.4f", spin),
            tostring(obs),
            string.format("%.3f", subMass))

        f.write(row)
        rows = rows + 1
        bytes = bytes + #row
        if bytes >= TELEM_MAX_BYTES then
            capped = true
            close()
        end
    end

    return {
        open = open, close = close, sample = sample,
        rows = function() return rows end,
        bytes = function() return bytes end,
    }
end)()

-- 1. заголовок
TELEM.open()
local txt = files[TELEM_FILE]
ok("header written", txt and txt:find("t,alt,vy,vygps,th,fuel,spin,obs,mass") ~= nil)

-- 2. период выборки соблюдается
clockValue = 0
TELEM.sample(1.0, 70)
local rowsAfterFirst = TELEM.rows()
clockValue = 0.1
TELEM.sample(1.0, 70)
ok("sample rate limited", TELEM.rows() == rowsAfterFirst, TELEM.rows())

-- 3. вторая строка появляется после периода
clockValue = 0.5
TELEM.sample(1.0, 75)
ok("second row after period", TELEM.rows() == rowsAfterFirst + 1, TELEM.rows())

-- 4. vy берётся из sublevel
local body = files[TELEM_FILE]
ok("vy from sublevel", body:find("2.500") ~= nil)

-- 5. vygps считается из изменения высоты
--    dt=0.5, alt 70 -> 75 => 10 m/s
ok("vygps computed", body:find("10.000") ~= nil, body)

-- 6. fuel записан
ok("fuel column", body:find("24000.0") ~= nil)

-- 7. строка имеет 8 запятых (9 колонок)
local function countCommas(s)
    local n = 0
    for _ in s:gmatch(",") do n = n + 1 end
    return n
end
local firstData = body:match("[^\n]*\n([^\n]+)")
ok("9 columns", firstData and countCommas(firstData) == 8, firstData)

-- 8. лимит байт останавливает запись
for i = 1, 100 do
    clockValue = clockValue + 0.3
    TELEM.sample(1.0, 100 + i)
end
ok("capped at byte limit", TELEM.bytes() >= TELEM_MAX_BYTES, TELEM.bytes())
ok("rows stopped growing", TELEM.rows() < 100, TELEM.rows())

-- 9. после close sample молчит
local rowsNow = TELEM.rows()
clockValue = clockValue + 1
TELEM.sample(1.0, 999)
ok("closed telem silent", TELEM.rows() == rowsNow)

-- 10. повторный open обнуляет файл и счётчики
TELEM.open()
ok("reopen resets rows", TELEM.rows() == 0, TELEM.rows())
ok("reopen truncates file", #files[TELEM_FILE] < TELEM_MAX_BYTES)

print("")
if FAIL == 0 then
    print(string.format("ALL %d TELEM TESTS PASSED", PASS))
else
    print(string.format("%d passed, %d FAILED", PASS, FAIL))
    error("telem tests failed", 0)
end
