-- Runs all offline test suites in one command with global environment isolation.
-- Usage: lua _tools/run_all_tests.lua

local TESTS = {
    "_tools/startup_test.lua",
    "_tools/tiltfix_test.lua",
    "_tools/parity_test.lua",
    "_tools/simtest2.lua",
    "_tools/runaway_test.lua",
    "_tools/telemtest.lua",
    "_tools/stealth_test.lua",
    "_tools/multimissile_test.lua",
    "_tools/fix171_test.lua",
    "_tools/fuelfix_test.lua",
    "_tools/abortfix_test.lua",
    "_tools/flightfix_test.lua",
    "_tools/guidance_test.lua",
    "_tools/tankfix_test.lua",
    "_tools/benchfix_test.lua",
    "_tools/smoketest.lua",
    "_tools/smoketest2.lua",
    "_tools/tanktest.lua",
    "_tools/comtest.lua",
    "_tools/v24_test.lua",
}

local realPrint = print
local realIoWrite = io.write
local realOs = os
local realExit = os and os.exit or nil

-- Snapshot initial globals so ccmock mutations in one suite do not leak into the next.
local initialGlobals = {}
for k, v in pairs(_G) do
    initialGlobals[k] = v
end

local function restoreGlobals()
    local toRemove = {}
    for k in pairs(_G) do
        if initialGlobals[k] == nil then
            toRemove[#toRemove + 1] = k
        end
    end
    for _, k in ipairs(toRemove) do
        _G[k] = nil
    end
    for k, v in pairs(initialGlobals) do
        _G[k] = v
    end
    if type(realOs) == "table" then
        realOs.exit = function(code)
            if code and code ~= 0 then
                error("exited with code " .. tostring(code), 0)
            end
            error("__EXIT_OK__", 0)
        end
    end
end

local passed, failed = 0, 0
for _, t in ipairs(TESTS) do
    restoreGlobals()
    realIoWrite(string.format("=== %s ===\n", t))
    local ok, err = pcall(dofile, t)
    if not ok and err == "__EXIT_OK__" then
        ok = true
    end
    if ok then
        passed = passed + 1
    else
        failed = failed + 1
        realIoWrite(string.format("FAIL  %s: %s\n", t, tostring(err)))
    end
end

restoreGlobals()
if type(realOs) == "table" then
    realOs.exit = realExit
end

realIoWrite(string.format("\nSUMMARY: %d/%d test suites passed\n", passed, #TESTS))
if failed > 0 then error("some test suites failed", 0) end
