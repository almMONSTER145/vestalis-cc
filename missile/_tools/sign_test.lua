-- Что делает знак калибровки, пришедший из игры.
--
-- Оба полёта 07.11 записали в лог `signFB=-1 signLR=1`, и оба ушли от цели.
-- Замер, на котором основан этот знак:
--   calib front dtilt=(-0.0118,-0.0246) len=0.0273
--   calib front model=(-0.014,1.000) measured=(-0.433,-0.901) dot=-0.99
--
-- Модель говорит "срезать front -> ось наклоняется в +bodyZ", замер сказал
-- "в -bodyZ", то есть ровно наоборот. Один из двух ошибается.
--
-- Проверка: в симуляции модель заведомо верна (24/24 попаданий при знаках
-- +1/+1). Если с signFB=-1 те же сценарии перестают попадать, значит виноват
-- знак, а не замер "прав".
local src = io.open("_tools/simtest2.lua", "rb"):read("a")
local head = src:match("^(.-)%-%- ==== TEST ====")
assert(head, "test marker not found")

head = head:gsub("local wantFB = %(ux %* ax %+ uz %* az%) %* TILT_AUTHORITY",
    "local wantFB = (ux * ax + uz * az) * TILT_AUTHORITY * axisSignFB")
head = head:gsub("local wantLR = %(ux %* bx %+ uz %* bz%) %* TILT_AUTHORITY",
    "local wantLR = (ux * bx + uz * bz) * TILT_AUTHORITY * axisSignLR")
head = "local axisSignFB, axisSignLR = 1, 1\n" .. head

local harness = [[
local function flight(target, sfb, slr, K)
    reset(); K = K or 0.027
    axisSignFB, axisSignLR = sfb, slr
    local dt = 0.02
    local phase = "climb"
    local commitT
    local startT = st.t
    while st.t - startT < 400 do
        local vx, vy, vz = st.vx, st.vy, st.vz
        local yt = target.y or 70
        local dx, dz = target.x - st.x, target.z - st.z
        local dist = math.sqrt(dx * dx + dz * dz)
        local h = st.y - yt
        if phase == "climb" then
            setAll(1.0)
            if st.y >= 270 then phase = "boost" end
        elseif phase == "boost" then
            local tx, tz, _, th = guidanceStep(target, st.x, st.y, st.z, vx, vy, vz, "boost")
            steerToTilt(tx, tz, th)
            if dist <= COMMIT_DIST and math.sqrt(vx * vx + vz * vz) <= COMMIT_VH and h >= COMMIT_H then
                phase = "coast"; commitT = st.t
            end
        elseif phase == "coast" then
            setAll(0.0)
            if vy < 0.5 or st.t - commitT > 4 then phase = "flip" end
        elseif phase == "flip" then
            flipNoseDown(); phase = "damp"
        elseif phase == "damp" then
            dampSpin(2.5, 0.25); phase = "dive"
        elseif phase == "dive" then
            local tx, tz, d = guidanceStep(target, st.x, st.y, st.z, vx, vy, vz, "dive")
            steerToTilt(tx, tz, DIVE_THROTTLE)
            if st.y <= yt + 12 then return d end
        end
        physics(dt)
    end
    return math.sqrt((target.x - st.x) ^ 2 + (target.z - st.z) ^ 2)
end
]]

local flight = assert(load(head .. harness .. "\nreturn flight\n"))()

local targets = {
    { name = "400,200", t = { x = 400, y = -50, z = 200 } },
    { name = "1500,900", t = { x = 1500, y = -50, z = 900 } },
    { name = "4000,1000", t = { x = 4000, y = -50, z = 1000 } },
    { name = "3000,1800", t = { x = 3000, y = -50, z = 1800 } },
}

local signs = {
    { sfb = 1, slr = 1, name = "+1/+1 (модель)" },
    { sfb = -1, slr = 1, name = "-1/+1 (как в игре)" },
    { sfb = 1, slr = -1, name = "+1/-1" },
    { sfb = -1, slr = -1, name = "-1/-1" },
}

print("=== ПОПАДАНИЕ ПО ЗНАКУ КАЛИБРОВКИ ===")
print(string.format("%-22s %s", "знаки", "цели: 400,200 | 1500,900 | 4000,1000 | 3000,1800"))
for _, s in ipairs(signs) do
    local parts = {}
    local hits = 0
    for _, tg in ipairs(targets) do
        local d = flight(tg.t, s.sfb, s.slr, 0.027)
        table.insert(parts, string.format("%6.0f", d))
        if d < 60 then hits = hits + 1 end
    end
    print(string.format("%-22s %s   hits=%d/%d", s.name,
        table.concat(parts, " | "), hits, #targets))
end
