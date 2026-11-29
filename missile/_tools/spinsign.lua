-- Проверка знака демпфера вращения: растит он спин или гасит.
local g, MASS, A_MAX, K = 11.0, 103.5, 4*459/103.5, 0.027
local st = {}
local function rot(qx,qy,qz,qw,vx,vy,vz)
  local tx=2*(qy*vz-qz*vy); local ty=2*(qz*vx-qx*vz); local tz=2*(qx*vy-qy*vx)
  return vx+qw*tx+(qy*tz-qz*ty), vy+qw*ty+(qz*tx-qx*tz), vz+qw*tz+(qx*ty-qy*tx)
end
local function body(n)
  if n=="X" then return rot(st.qx,st.qy,st.qz,st.qw,1,0,0) end
  if n=="Z" then return rot(st.qx,st.qy,st.qz,st.qw,0,0,1) end
  return rot(st.qx,st.qy,st.qz,st.qw,0,1,0)
end
local function init(wx,wz)
  st.qx,st.qy,st.qz,st.qw=0,0,0,1; st.wx,st.wy,st.wz=wx,0,wz
  st.P={front=0,back=0,left=0,right=0}; st.t=0
end
local function physics(dt)
  local tx=A_MAX*K*(st.P.back-st.P.front); local tz=A_MAX*K*(st.P.left-st.P.right)
  local axx,axy,axz=body("X"); local azx,azy,azz=body("Z")
  st.wx=st.wx+(tx*axx+tz*azx)*dt
  st.wy=st.wy+(tx*axy+tz*azy)*dt
  st.wz=st.wz+(tx*axz+tz*azz)*dt
  local dqx=0.5*(st.qw*st.wx+st.qy*st.wz-st.qz*st.wy)
  local dqy=0.5*(st.qw*st.wy+st.qz*st.wx-st.qx*st.wz)
  local dqz=0.5*(st.qw*st.wz+st.qx*st.wy-st.qy*st.wx)
  local dqw=-0.5*(st.qx*st.wx+st.qy*st.wy+st.qz*st.wz)
  st.qx,st.qy,st.qz,st.qw=st.qx+dqx*dt,st.qy+dqy*dt,st.qz+dqz*dt,st.qw+dqw*dt
  local ql=math.sqrt(st.qx^2+st.qy^2+st.qz^2+st.qw^2)
  st.qx,st.qy,st.qz,st.qw=st.qx/ql,st.qy/ql,st.qz/ql,st.qw/ql
  st.t=st.t+dt
end
local function dampStep(base, sgn)
  local bx,by,bz=body("X"); local gx,gy,gz=body("Z")
  local wX=st.wx*bx+st.wy*by+st.wz*bz
  local wZ=st.wx*gx+st.wy*gy+st.wz*gz
  local dFB=math.max(-0.9,math.min(0.9,1.6*wX))*sgn
  local dLR=math.max(-0.9,math.min(0.9,-1.6*wZ))*sgn
  local function cl(v) return math.max(0,math.min(1,v)) end
  st.P.front=cl(base+dFB*0.5); st.P.back=cl(base-dFB*0.5)
  st.P.left=cl(base+dLR*0.5);  st.P.right=cl(base-dLR*0.5)
end
for _, sgn in ipairs({1,-1}) do
  for _, w in ipairs({ {0.6,0}, {0,0.6}, {0.4,0.4} }) do
    init(w[1], w[2])
    local s0=math.sqrt(st.wx^2+st.wy^2+st.wz^2)
    for i=1,30 do dampStep(0.5, sgn); physics(0.1) end
    local s1=math.sqrt(st.wx^2+st.wy^2+st.wz^2)
    print(string.format("sign=%2d start=(%.1f,%.1f) spin %.2f -> %.2f %s",
      sgn, w[1], w[2], s0, s1, s1<s0 and "DAMPS" or "GROWS"))
  end
end
