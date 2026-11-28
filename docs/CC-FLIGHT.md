# CC-FLIGHT.md — Управление полётом через ComputerCraft

> **Источники:** create_avionics 0.5.2 (265 LuaFn), createpropulsion 1.1.5 (101 LuaFn),
> simulated (из fat-jar aeronautics, 26 LuaFn)
> **MT** = mainThread=true (блокирует поток сервера)

---

## ⚠️ Общие правила

- **MT-методы** — каждый `peripheral.call()` = синхронный переход в поток сервера.
- **Правило:** опрашивай не чаще 1 раза на 2–3 тика (0.1–0.15 сек).
- Для стабилизации: вычисляй PID локально, отправляй управляющее воздействие, не опрашивай чаще целевого шага.

---

## propulsion — двигатели

Смотри **PHYSICS.md** для полного раздела `thruster` / `ion_thruster` / `vector_thruster` / `solid_fuel_thruster` / `creative_thruster`.

### TiltAdapter — адаптер наклона

> Блок, который физически наклоняет двигатель. Управление через `setTargetAngle`.

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `setTargetAngle(angle)` | float | — | Целевой угол в радианах |
| `getLeftSignal()` | — | float | Сигнал левого сенсора |
| `getRightSignal()` | — | float | Сигнал правого сенсора |

---

## avionics — аэродинамические поверхности

### ⭐ PropellerBearing — несущий пропеллер (основной для подъёмной силы)

> Аналог крыла/винта. Генерирует подъёмную силу от скорости потока.

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `getAxis()` | — | string | Ось вращения |
| `getThrustVector()` | — | [x,y,z] | Направление тяги |
| `getFacingVector()` | — | [x,y,z] | Направление "вперёд" |
| `getRotationSpeed()` | — | float | об/сек |
| `getAngularSpeed()` | — | float | рад/сек |
| `getAngle()` | — | float | текущий угол |
| `getThrust()` | — | float | тяга (PN) |
| `getAirflow()` | — | float | м/с потока |
| `getSailPower()` | — | float | мощность паруса |
| `isActive()` | — | bool | работает ли |
| `getThrustHandedness()` | — | string | лев./прав. |
| `setThrustHandedness(h)` | string | — | Поменять направление |
| `isAssembled()` | — | bool | собран ли |
| `assemble()` | — | — | |
| `disassemble()` | — | — | |

### GyroscopicPropellerBearing — гироскопический пропеллер (стабилизация)

> Динамический гироскоп. `setManualTarget` задаёт целевой вектор стабилизации.

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `getBlockNormal()` | — | [x,y,z] | |
| `getTiltAngle()` | — | float | угол наклона |
| `getStabilizationStrength()` | — | float | сила стабилизации |
| `setManualTarget(target)` | [x,y,z] | — | целевой вектор |
| `clearManualTarget()` | — | — | сброс |
| `getManualTarget()` | — | [x,y,z] | |

### Propeller — обычный пропеллер (меньше методов, только чтение)

| Метод | Возврат | Заметка |
|---|---|---|
| `getAxis()` | string | |
| `getRotationSpeed()` | float | |
| `getThrust()` | float | PN |
| `getAirflow()` | float | м/с |
| `isActive()` | bool | |

### MechanicalBearing — механический подшипник (рули направления)

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `isAssembled()` | — | bool | |
| `assemble()` | — | — | |
| `disassemble()` | — | — | |
| `getAngle()` | — | float | рад |
| `getAngleRad()` | — | float | рад |
| `getAngularSpeed()` | — | float | рад/сек |
| `isNearInitialAngle()` | — | bool | в нуле? |
| `getRotationMode()` | — | string | |
| `setRotationMode(mode)` | string | — | |

### MechanicalPiston — механический поршень (руль высоты?)

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `isAssembled()` | — | bool | |
| `assemble()` | — | — | |
| `disassemble()` | — | — | |
| `getOffset()` | — | float | смещение |
| `getMovementSpeed()` | — | float | |
| `getMotionVector()` | — | [x,y,z] | |
| `getState()` | — | string | |
| `isSticky()` | — | bool | |
| `getMovementMode()` | — | string | |
| `setMovementMode(mode)` | string | — | |

### WheelMount — колёсное шасси (управляемое)

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `setSteering(v)` | float | — | Угол поворота |
| `clearSteering()` | — | — | |
| `getSteering()` | — | float | |
| `getSteeringAngle()` | — | float | |
| `isSteeringOverridden()` | — | bool | |
| `setBrake(v)` | float | — | Торможение |
| `clearBrake()` | — | — | |
| `getBrake()` | — | float | |
| `isBrakeOverridden()` | — | bool | |
| `hasTire()` | — | bool | |
| `getTireRadius()` | — | float | |
| `getExtension()` | — | float | |
| `getAngularVelocity()` | — | float | рад/сек |
| `getTouchingFriction()` | — | float | коэффициент трения |
| `isLiftedUp()` | — | bool | в воздухе? |

### SpeedController — контроллер скорости

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `setTargetSpeed(speed)` | int | — | целевая скорость |
| `getTargetSpeed()` | — | float | текущая |

### StressGauge — датчик нагрузки

| Метод | Возврат | Заметка |
|---|---|---|
| `getStress()` | float | текущая нагрузка |
| `getStressCapacity()` | float | макс. нагрузка |

### SequencedGearshift — переключатель передач

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `getInstructions()` | — | table | список команд |
| `setInstructions(instr)` | table | — | |
| `start()` | — | — | |
| `stop()` | — | — | |
| `getProgress()` | — | float | 0–1 |
| `getRemainingTicks()` | — | int | |

### ThrottleLever — дроссельный рычаг

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `getState()` | — | int | состояние |
| `setSignal(sig)` | int | — | сигнал |

### SteeringWheel — рулевое колесо

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `isHeld()` | — | bool | удерживается? |
| `getAngle()` | — | float | рад |
| `getAngleRad()` | — | float | рад |
| `getTargetAngle()` | — | float | рад |
| `getTargetAngleRad()` | — | float | рад |
| `getMaxAngle()` | — | int | макс. угол |
| `getNormalizedAngle()` | — | float | 0–1 |

### TorsionSpring — торсионная пружина

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `setLimit(limit)` | int | — | |
| `getAngle()` | — | float | рад |
| `getAngleRad()` | — | float | рад |
| `getLimit()` | — | int | |
| `isRunning()` | — | bool | работает? |

### RopeWinch — канатная лебёдка

| Метод | Возврат | Заметка |
|---|---|---|
| `getLength()` | int | |
| `getMaxLength()` | int | |
| `getMinLength()` | int | |
| `getMovementSpeed()` | float | |

### RopePulley — канатный блок

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `isAssembled()` | — | bool | |
| `assemble()` | — | — | |
| `disassemble()` | — | — | |
| `getOffset()` | — | float | |
| `getMaxLength()` | — | int | |
| `getMovementSpeed()` | — | float | |
| `getMotionVector()` | — | [x,y,z] | |
| `getCurrentY()` | — | int | |
| `getMovementMode()` | — | string | |
| `setMovementMode(mode)` | string | — | |
| `isMirrorChild()` | — | bool | |
| `getMirrorParentId()` | — | string | |

### GantryShaft — портал-вал

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `getPart()` | — | string | |
| `getAxis()` | — | string | |
| `isPowered()` | — | bool | |
| `getMovementSpeed()` | — | float | |
| `canAssembleOn()` | — | bool | |
| `getRailLength()` | — | int | |
| `getRailIndex()` | — | int | |
| `getCarriagePosition()` | — | int | |
| `hasCarriage()` | — | bool | |
| `getCarriageId()` | — | string | |

### ElevatorPulley — лифтовой блок

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `isAssembled()` | — | bool | |
| `assemble()` | — | — | |
| `disassemble()` | — | — | |
| `getOffset()` | — | float | |
| `getMaxLength()` | — | int | |
| `getCurrentY()` | — | int | |
| `getMovementSpeed()` | — | float | |
| `isArrived()` | — | bool | |
| `getColumnId()` | — | string | |
| `getCurrentTargetY()` | — | int | |
| `getFloors()` | — | table | |
| `getCurrentFloor()` | — | table | |
| `getColumnContacts()` | — | table | |
| `stop()` | — | — | |
| `setTargetY(y)` | int | — | |
| `setTargetFloor(y)` | int | — | |

### ElevatorContact — контакт лифта

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `getSelfId()` | — | string | |
| `getColumnId()` | — | string | |
| `getY()` | — | int | |
| `getShortName()` | — | string | |
| `getLongName()` | — | string | |
| `setShortName(n)` | string | — | |
| `setLongName(n)` | string | — | |
| `getDoorMode()` | — | string | |
| `setDoorMode(m)` | string | — | |
| `isPowered()` | — | bool | |
| `isCalling()` | — | bool | |
| `isPowering()` | — | bool | |
| `getLastReportedFloor()` | — | string | |
| `call()` | — | — | вызвать лифт |

### CreativeMotor — креативный мотор

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `setGeneratedSpeed(s)` | int | — | бесконечная мощность |
| `getGeneratedSpeed()` | — | float | |

---

## Симуляция — simulated (из aeronautics fat-jar)

> **Важно:** эти периферии есть в реальной сборке через `simulated_addition` и `arcon`, но их сигнатуры были в fat-jar.

### GimbalSensor — гироскоп-акселерометр (⭐ критично для стабилизации)

| Метод | Возврат | Заметка |
|---|---|---|
| `getAngles()` | [x,y,z] | углы в градусах |
| `getAnglesRad()` | [x,y,z] | радианы |
| `getAngularRates()` | [x,y,z] | град/сек |
| `getAngularRatesRad()` | [x,y,z] | рад/сек |
| `getGravity()` | [x,y,z] | вектор гравитации |
| `getLinearAcceleration()` | [x,y,z] | ускорение |

### AltitudeSensor — датчик высоты

| Метод | Возврат | Заметка |
|---|---|---|
| `getHeight()` | float | высота |
| `getAirPressure()` | float | давление |
| `getVerticalSpeed()` | float | вертикальная скорость |

### VelocitySensor — датчик скорости

| Метод | Возврат | Заметка |
|---|---|---|
| `getVelocity()` | float | скорость |
| `getAxis()` | string | ось |

### OpticalSensor — оптический датчик

| Метод | Возврат | Заметка |
|---|---|---|
| `hasHit()` | bool | обнаружил препятствие? |
| `getDistance()` | float | расстояние |
| `getBlock()` | string | блок |
| `getRange()` | float | дальность |
| `setRange(blocks)` | int | — | установить дальность |

### NavTable — навигационный стол (⭐ для навигации)

| Метод | Возврат | Заметка |
|---|---|---|
| `hasTarget()` | bool | есть цель? |
| `getTargetType()` | string | тип |
| `getTargetMetadata()` | table | данные цели |
| `getRelativeAngle()` | float | угол |
| `getRelativeAngleRad()` | float | радианы |
| `getBearing()` | float | курс |
| `getBearingRad()` | float | радианы |
| `getDistanceToTarget()` | float | расстояние |
| `getClosureRate()` | float | скорость сближения |
| `getVerticalOffsetToTarget()` | float | вертикальное смещение |
| `getOrientation()` | table | ориентация |
| `getHeading()` | float | курс |
| `getHeadingRad()` | float | радианы |

### SwivelBearing — поворотный подшипник

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `isAssembled()` | — | bool | |
| `assemble()` | — | — | |
| `disassemble()` | — | — | |
| `getTargetAngle()` | — | float | рад |
| `getTargetAngleRad()` | — | float | рад |
| `getPlateId()` | — | string | |
| `getSubLevelId()` | — | string | |
| `isLocked()` | — | bool | |
| `getLockingMode()` | — | string | |
| `setLockingMode(mode)` | string | — | |

### DirectionalLink — направленная связь

| Метод | Возврат | Заметка |
|---|---|---|
| `getClosestAngle()` | float | угол |
| `getClosestAngleRad()` | float | радианы |

### ModulatingLink — модулируемая связь

| Метод | Возврат | Заметка |
|---|---|---|
| `getClosestDistance()` | float | расстояние |

### DockingConnector — док-коннектор

| Метод | Возврат | Заметка |
|---|---|---|
| `getConnectedName()` | string | имя подключённого |

### NamePlate — табличка

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `setName(name)` | string | — | |
| `getName()` | — | string | |

### LinkedTypewriter — связанный пишущий механизм

| Метод | Возврат | Заметка |
|---|---|---|
| `getPressedKeyCodes()` | [int] | нажатые клавиши |

### AnalogTransmission — аналоговая передача сигнала

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `getSignal()` | — | int | 0–15 |
| `setSignal(sig)` | int | — | |
| `releaseSignal()` | — | — | |
| `isExternallyControlled()` | — | bool | |
| `getRotationModifier()` | — | float | |
| `getOutputSpeed()` | — | float | |

---

## Создание ракетного ПУСКОВОГО алгоритма (PID-стабилизация)

### Пример: стабилизация по крену/тангажу/рысканью

```lua
local pid = require("advanced_math").pid  -- из cc_sable

local roll_pid = pid.new(0.5, 0.0, 0.1)  -- P, I, D
local pitch_pid = pid.new(0.5, 0.0, 0.1)
local yaw_pid = pid.new(0.3, 0.0, 0.05)

local lastAngle = {0, 0, 0}
local lastTime = os.clock()

function stabilize()
    local now = os.clock()
    local dt = now - lastTime
    lastTime = now

    local pose = sublevel.getLogicalPose()
    local angles = pose.orientation  -- quaternion или углы

    -- вычисление угловой скорости
    local angRate = {
        (angles.x - lastAngle.x) / dt,
        (angles.y - lastAngle.y) / dt,
        (angles.z - lastAngle.z) / dt
    }
    lastAngle = {angles.x, angles.y, angles.z}

    -- PID-расчёт
    local rollOut = roll_pid.calculate(angles.x, 0, dt)
    local pitchOut = pitch_pid.calculate(angles.y, 0, dt)
    local yawOut = yaw_pid.calculate(angles.z, 0, dt)

    -- применение к двигателям
    peripheral.call("thruster_left", "setPowerNormalized", math.max(0, rollOut))
    peripheral.call("thruster_right", "setPowerNormalized", math.max(0, -rollOut))
end
```

### Чтение тяги безопасно (без блокировки сервера)

```lua
local cache = {thrust = 0, fuel = 0, time = 0}
function readThruster()
    local now = os.clock()
    if now - cache.time < 0.15 then return cache end
    cache.thrust = peripheral.call("thruster_side", "getCurrentThrustPN") / 1000
    cache.fuel = peripheral.call("thruster_side", "getFuelAmountMb")
    cache.time = now
    return cache
end
```
