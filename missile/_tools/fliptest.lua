-- Изолированная проверка переворота: из наклонного положения.
local src = io.open("_tools/simtest2.lua","rb"):read("a")
local head = src:match("^(.-)%-%- ==== FLIGHT ====")
head = head:gsub("local function runFlight%(target, Kv, verbose%)", "local function runFlightOld(target, Kv, verbose)")
local f = assert(load(head .. [[
-- Наклоняем ракету: поворот вокруг bodyX на angle.
local function setTilt(angle, yaw)
    local qa = { math.sin(angle/2), 0, 0, math.cos(angle/2) }
    local qb = { 0, math.sin(yaw/2), 0, math.cos(yaw/2) }
    -- q = qb * qa
    local ax,ay,az,aw = qa[1],qa[2],qa[3],qa[4]
    local bx,by,bz,bw = qb[1],qb[2],qb[3],qb[4]
    st.qx = bw*ax + bx*aw + by*az - bz*ay
    st.qy = bw*ay - bx*az + by*aw + bz*ax
    st.qz = bw*az + bx*ay - by*ax + bz*aw
    st.qw = bw*aw - bx*ax - by*ay - bz*az
    st.wx, st.wy, st.wz = 0, 0, 0
end
for _, tilt in ipairs({0.0, 0.5, 1.0, 1.57}) do
    for _, yaw in ipairs({0.0, 0.8, 2.4}) do
        reset(); K = 0.027
        st.y = 2000
        setTilt(tilt, yaw)
        local nd0 = noseDownAmount()
        local ok = flipNoseDown()
        print(string.format("tilt=%.2f yaw=%.2f nd %.2f -> %.2f  %s  spin=%.2f",
            tilt, yaw, nd0, noseDownAmount(), ok and "OK" or "FAILED", subSpin()))
    end
end
]]))
f()
