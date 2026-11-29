-- Detects global reads that shadow a later `local` declaration.
--
-- Why bytecode and not regex: in Lua a name resolves at COMPILE time. Inside a
-- function body, `fuelNow()` compiles to a local/upvalue read only if the local
-- is already in scope at that point of the file; otherwise it silently becomes
-- `GETTABUP _ENV "fuelNow"` - a global read that is nil at runtime. No warning,
-- no compile error. That is how v1.7.1 crashed at altitude 70 mid-launch.
--
-- The dump tells us the truth: every global read appears as
--   GETTABUP <reg> 0 <k>  ; _ENV "name"
-- and parameters/locals never do. So: cross-reference global reads against
-- names that ARE declared `local` somewhere in the file. A match means the code
-- meant the local but the compiler saw a global.
--
-- usage: lua globalscope.lua <source.lua> <luac-dump.txt>

local srcPath, dumpPath = ...
if not srcPath or not dumpPath then
    print("usage: lua globalscope.lua <source.lua> <luac-dump.txt>")
    os.exit(1)
end

local function readAll(p)
    local f = assert(io.open(p, "r"))
    local s = f:read("a")
    f:close()
    return s
end

-- Every name declared `local`, with the line where it happens.
local localDecl = {}
for line in readAll(srcPath):gmatch("[^\r\n]+") do
    local n = line:match("^%s*local%s+function%s+([%w_]+)")
    if not n then n = line:match("^%s*local%s+([%w_]+)%s*=") end
    if n then localDecl[n] = true end
end

local hits, seen = 0, {}
for line in readAll(dumpPath):gmatch("[^\r\n]+") do
    local name = line:match('GETTABUP%s+%d+%s+%d+%s+%d+%s*;%s*_ENV%s+"([%w_]+)"')
    if name and localDecl[name] then
        local srcLine = line:match("^%s*%d+%s+%[(%d+)%]")
        -- One report per (name, line) pair.
        local key = name .. "@" .. tostring(srcLine)
        if not seen[key] then
            seen[key] = true
            hits = hits + 1
            print(string.format("BUG  %s read as GLOBAL at line %s (declared local somewhere)",
                name, tostring(srcLine)))
        end
    end
end

if hits == 0 then
    print("OK: no global read of a locally declared name in " .. srcPath)
else
    print(string.format("%d suspect read(s) in %s", hits, srcPath))
    os.exit(1)
end
