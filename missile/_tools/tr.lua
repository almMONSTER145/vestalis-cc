-- Пошаговая трасса одного полёта на текущих коэффициентах.
local src = io.open("_tools/simtest2.lua", "rb"):read("a")
local head = src:match("^(.-)%-%- ==== FLIGHT ====")
assert(head, "flight section not found")
head = head:gsub("local function runFlight%(target, Kv, verbose%)", "local function runFlightOld(target, Kv, verbose)")

local targetX = tonumber(arg[1]) or 600
local targetZ = tonumber(arg[2]) or math.floor(targetX * 0.6)
local Kv = tonumber(arg[3]) or 0.027
local every = tonumber(arg[4]) or 1.0

local body = [[
local target = { x = __TX__, y = -50, z = __TZ__ }
local Kv = __K__
local every = __EVERY__
reset(); K = Kv
local dt = 0.02
local phase = "boost"
local commitT
local lastLog = -100
local peak = -44
while st.t < 900 do
    local vx, vy, vz = st.vx, st.vy, st.vz
    local yt = target.y
    local dx, dz = target.x - st.x, target.z - st.z
    local dist = math.sqrt(dx*dx + dz*dz)
    local vh = math.sqrt(vx*vx + vz*vz)
    local h = st.y - yt
    if phase == "boost" then
        if st.y < 190 then setAll(1.0) else
            local tx, tz, _, th = guidanceStep(target, st.x, st.y, st.z, vx, vy, vz, "boost")
            steerToTilt(tx, tz, th)
            if st.t - lastLog > every then
                lastLog = st.t
                print(string.format("B t=%5.1f y=%5.0f dist=%5.0f vh=%5.1f w=%5.1f vy=%6.1f aH=%4.1f tilt=(%.2f,%.2f) th=%.2f spin=%.2f",
                    st.t, st.y, dist, vh, guide.vhCmd, vy, guide.aH, tx, tz, th, subSpin()))
            end
            if dist <= COMMIT_DIST and vh <= COMMIT_VH and h > COMMIT_H then
                phase = "coast"; commitT = st.t
                print(string.format(">>> COMMIT t=%.1f y=%.0f dist=%.0f vh=%.1f", st.t, st.y, dist, vh))
            end
        end
    elseif phase == "coast" then
        setAll(0.0)
        if vy < 0.5 or st.t - commitT > 4 then phase = "flip"; print(string.format(">>> FLIP start t=%.1f y=%.0f", st.t, st.y)) end
    elseif phase == "flip" then
        local ok = flipNoseDown()
        phase = "damp"
        print(string.format(">>> FLIP done t=%.1f ok=%s nd=%.2f spin=%.2f", st.t, tostring(ok), noseDownAmount(), subSpin()))
    elseif phase == "damp" then
        dampSpin(2.5, 0.25)
        phase = "dive"
        print(string.format(">>> DIVE t=%.1f y=%.0f nd=%.2f spin=%.2f", st.t, st.y, noseDownAmount(), subSpin()))
        lastLog = st.t
    elseif phase == "dive" then
        local tx, tz, d = guidanceStep(target, st.x, st.y, st.z, vx, vy, vz, "dive")
        steerToTilt(tx, tz, DIVE_THROTTLE)
        if st.t - lastLog > every then
            lastLog = st.t
            print(string.format("D t=%5.1f y=%5.0f dist=%5.0f vh=%5.1f vy=%6.1f tilt=(%.2f,%.2f) nd=%.2f spin=%.2f",
                st.t, st.y, d, vh, vy, tx, tz, noseDownAmount(), subSpin()))
        end
        if st.y <= yt + 12 then
            print(string.format(">>> IMPACT t=%.1f dist=%.0f nd=%.2f", st.t, d, noseDownAmount()))
            return
        end
    end
    physics(dt)
    if st.y > peak then peak = st.y end
end
print(string.format("TIMEOUT peak=%.0f", peak))
]]

body = body:gsub("__TX__", tostring(targetX))
body = body:gsub("__TZ__", tostring(targetZ))
body = body:gsub("__K__", tostring(Kv))
body = body:gsub("__EVERY__", tostring(every))

local f = assert(load(head .. body))
f()
