-- Validates the embedded LOG module in pda_startup.lua and satellite_startup.lua.
local mock = dofile("_tools/ccmock.lua")

local fail = 0
local function ok(cond, msg, extra)
    if cond then io.write("PASS  " .. msg .. "\n")
    else fail = fail + 1; io.write("FAIL  " .. msg .. (extra and ("   [" .. tostring(extra) .. "]") or "") .. "\n") end
end

local function readFile(p)
    local h = fs.open(p, "r")
    if not h then return nil end
    local s = h.readAll(); h.close(); return s
end

local function checkProgramLog(file, tag, logName, cols)
    io.write("=== " .. tag .. " (" .. file .. ") ===\n")
    local srcF = assert(io.open(file, "r"))
    local src = srcF:read("*a"); srcF:close()

    local compiled, err = load(src, file)
    ok(compiled ~= nil, tag .. " compiles", err)
    if not compiled then return end

    local fnStart = src:find("local function nowMs()", 1, true)
    local a = src:find("local LOG = (function()", 1, true)
    local b = a and src:find("end)()", a, true)
    ok(fnStart ~= nil and a ~= nil and b ~= nil, tag .. " LOG + clock block located")
    if not (fnStart and a and b) then return end

    local block = src:sub(fnStart, b + 5) .. "\nreturn LOG\n"
    local factory, ferr = load(block, tag .. "LOG")
    ok(factory ~= nil, tag .. " LOG block compiles", ferr)
    if not factory then return end

    mock.install(_G, mock.newDisk(262144))
    local LOG = factory()
    for _, m in ipairs({ "init", "i", "w", "e", "d", "raw", "flush", "tick", "tail", "size", "guard" }) do
        ok(type(LOG[m]) == "function", tag .. " exposes " .. m .. "()")
    end

    LOG.init(tag, logName, cols)
    LOG.i("boot ok")
    LOG.w("warning line")
    LOG.d("debug line")
    LOG.flush()
    local txt = readFile(logName) or ""
    ok(txt:find(tag, 1, true) ~= nil, tag .. " header contains node tag")
    ok(txt:find("boot ok", 1, true) ~= nil, tag .. " writes info")
    ok(txt:find("warning line", 1, true) ~= nil, tag .. " writes warn")
    ok(txt:find("debug line", 1, true) ~= nil, tag .. " writes debug")

    LOG.i(string.rep("m", 200) .. "|TAIL")
    LOG.flush()
    local body = readFile(logName) or ""
    ok(body:find("|TAIL", 1, true) == nil, tag .. " clips long lines when cols > 0")

    local passed, val = LOG.guard("fn", function(n) return n + 1 end, 41)
    ok(passed == true and val == 42, tag .. " guard returns values")
    LOG.guard("boom", function() error("kaboom") end)
    ok((readFile(logName) or ""):find("CRASH in boom", 1, true) ~= nil, tag .. " guard records crash")

    _G.disk.cap = 4096
    for i = 1, 400 do LOG.i(string.rep("q", 32) .. i) end
    LOG.flush()
    local attrs = fs.attributes(logName)
    ok(attrs and attrs.size <= 6144, tag .. " survives full disk", "size=" .. tostring(attrs and attrs.size))
    ok((readFile(logName) or ""):find("log trimmed", 1, true) ~= nil, tag .. " trim marker written")

    LOG.e("critical line")
    ok((readFile(logName) or ""):find("critical line", 1, true) ~= nil, tag .. " error flushes at once")
    local tl = LOG.tail(4)
    ok(type(tl) == "string" and #tl > 0, tag .. " tail returns text")
    local sz, fr = LOG.size()
    ok(type(sz) == "number" and type(fr) == "number" and fr >= 0, tag .. " size() sane")

    local hasViewer = src:find("local function showLog", 1, true) ~= nil
    ok(hasViewer, tag .. " ships a showLog() viewer")
    io.write("\n")
end

checkProgramLog("ready/pda/startup.lua", "PDA", "pda.log", 22)
checkProgramLog("ready/satellite/startup.lua", "SAT", "sat.log", 44)

io.write(fail == 0 and "ALL PATCH TESTS PASSED\n" or (fail .. " TEST(S) FAILED\n"))
if fail > 0 then error("tests failed", 0) end
