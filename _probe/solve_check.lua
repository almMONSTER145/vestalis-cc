-- Проверка математики solve() без игры: синтетический крафт с известным
-- маркером, обратный расчёт должен вернуть заложенную точку.
local function solve(a, b)
    local dm = b.mass - a.mass
    if dm <= 1e-9 then return nil, "dm" end
    local k = b.mass / dm
    return {
        dmass = dm,
        delta = { x = b.com.x - a.com.x, y = b.com.y - a.com.y, z = b.com.z - a.com.z },
        offset = {
            x = k * (b.com.x - a.com.x),
            y = k * (b.com.y - a.com.y),
            z = k * (b.com.z - a.com.z),
        },
    }
end

local PASS, FAIL = 0, 0
local function ok(name, cond, extra)
    if cond then PASS = PASS + 1; print("PASS  " .. name)
    else FAIL = FAIL + 1; print("FAIL  " .. name .. "  [" .. tostring(extra) .. "]") end
end

-- Крафт 100 т, CoM в точке c1. Маркер 400 кг в точке rb.
local m1, c1 = 100000, { x = 20481023.5, y = 131.98, z = 20532236.505 }
local mb, rb = 400, { x = 20481023.5, y = 151.98, z = 20532236.505 }  -- 20 блоков выше

local m2 = m1 + mb
local c2 = {
    x = (m1 * c1.x + mb * rb.x) / m2,
    y = (m1 * c1.y + mb * rb.y) / m2,
    z = (m1 * c1.z + mb * rb.z) / m2,
}

local a = { mass = m1, com = c1 }
local b = { mass = m2, com = c2 }
local r = solve(a, b)

ok("mass of marker recovered", math.abs(r.dmass - mb) < 1e-6, r.dmass)
ok("offset y recovered", math.abs(r.offset.y - (rb.y - c1.y)) < 1e-6, r.offset.y)
ok("offset x recovered", math.abs(r.offset.x - (rb.x - c1.x)) < 1e-6, r.offset.x)
ok("offset z recovered", math.abs(r.offset.z - (rb.z - c1.z)) < 1e-6, r.offset.z)

-- Разрешение: сдвиг CoM при маркере 400 кг на 20 блоках в крафте 100 т.
local shift = math.abs(c2.y - c1.y)
print(string.format("\nshift=%.9f plot units (marker 400 kg, 20 blocks, 100 t craft)", shift))

-- Если Sable округляет до 1e-3, сдвиг 0.08 всё ещё различим: ошибка ответа
-- растёт как (m2/mb) * округление = 250 * 0.001 = 0.25 блока. Приемлемо, но
-- именно это число и объясняет, почему лёгкий маркер требует тяжёлого.
local noisy = { mass = m2, com = { x = c2.x, y = math.floor(c2.y * 1000 + 0.5) / 1000, z = c2.z } }
local rn = solve(a, noisy)
local err = math.abs(rn.offset.y - (rb.y - c1.y))
print(string.format("with 1e-3 rounding: offy=%.4f (true %.1f) err=%.3f blocks",
    rn.offset.y, rb.y - c1.y, err))
ok("light marker: rounding error stays under 1 block", err < 1.0, err)

-- Тяжёлый маркер 20 т (стопка) должен пережить округление
local mb2 = 20000
local m2b = m1 + mb2
local c2b = { x = c1.x, y = (m1 * c1.y + mb2 * rb.y) / m2b, z = c1.z }
local rb2 = solve({ mass = m1, com = c1 }, {
    mass = m2b,
    com = { x = c1.x, y = math.floor(c2b.y * 1000 + 0.5) / 1000, z = c1.z },
})
print(string.format("heavy marker 20 t: offy=%.2f (true 20.00)", rb2.offset.y))
ok("heavy marker survives rounding", math.abs(rb2.offset.y - 20) < 1.0, rb2.offset.y)

print(string.format("\n%d passed, %d failed", PASS, FAIL))
if FAIL > 0 then os.exit(1) end
