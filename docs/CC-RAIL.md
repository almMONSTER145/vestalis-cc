# CC-RAIL.md — Поезда, рельсы и сигнализация

> **Источники:** simurail 0.1.0, create 6.0.10, simulated (fat-jar)
> **MT** = mainThread=true

---

## ⚠️ Общие правила

- Поезда в Simurail — физические вагоны с инерцией, изгибами, смещениями.
- Create Station/Signal — классическая система станций и сигналов Create.
- `front` — boolean: `true` = передний вагон, `false` = задний.

---

## Simurail — физический рельсовый транспорт

> **Мод:** simurail 0.1.0. 3 периферии, 77 методов (61 + 12 + 4).
> **Имена с префиксом `Simurail_`**, не совпадают с именами классов.

**Какие методы MT** (блокируют поток сервера). В таблицах ниже колонки MT
нет — она не помещалась, поэтому списки здесь:

- `PhysicsBogey` — **17 из 61**: все `setPhysicsEnabled`,
  `setAllow*` (5 штук), `setAxleOffset`, `setMaxStress`, `setTiltStrength`,
  `setProbeDistance`, `setControlMode`, `set*Override`,
  `disable*Override` (4 штуки)
- `ProbeReader` — **6 из 12**: `setTargetPos`, `setTargetFront`, `setMode`
  (обе перегрузки), `setMinDistance`, `setMaxDistance`
- `RemoteController` — **2 из 4**: `setTargetPos`, `setMode`

Все геттеры (`get*`, `is*`, `allows*`, `has*`) — **не MT**. Правило простое:
читать можно в цикле, писать — не чаще 10 раз в секунду.

### PhysicsBogey — физическая тележка

> **Периферия:** `Simurail_PhysicsBogey`

#### Основные параметры

| Метод | Возврат | Заметка |
|---|---|---|
| `isPhysicsEnabled()` | bool | физика вкл? |
| `setPhysicsEnabled(enabled)` | bool | — |
| `allowsYawOffset()` | bool | смещение курса разрешено? |
| `setAllowYawOffset(allow)` | bool | — |
| `allowsPitchOffset()` | bool | наклон разрешён? |
| `setAllowPitchOffset(allow)` | bool | — |
| `allowsVerticalOffset()` | bool | вертикальное смещение? |
| `setAllowVerticalOffset(allow)` | bool | — |
| `allowsLateralOffset()` | bool | боковое смещение? |
| `setAllowLateralOffset(allow)` | bool | — |
| `allowsVerticalMovement()` | bool | вертикальное движение? |
| `setAllowVerticalMovement(allow)` | bool | — |

#### Настройка тележки

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `getAxleOffset()` | — | double | смещение оси |
| `setAxleOffset(axleOffset)` | double | — | |
| `getMaxStress()` | — | double | макс. нагрузка |
| `setMaxStress(stress)` | double | — | |
| `getTiltStrength()` | — | double | сила наклона |
| `setTiltStrength(tiltStrength)` | double | — | |
| `getProbeDistance()` | — | double | дистанция зонда |
| `setProbeDistance(distance)` | double | — | |
| `getControlMode()` | — | int | режим управления |
| `setControlMode(mode)` | int | — | |
| `getBrakeStrength()` | — | double | сила торможения |
| `getGroupBrakeStrength()` | — | double | групповое торможение |
| `hasBrakeStrengthOverride()` | bool | есть перев. тормоза? |
| `setBrakeStrengthOverride(strength)` | double | — | |
| `disableBrakeStrengthOverride()` | — | — | |
| `getSteerValue()` | — | double | значение руля |
| `getGroupSteerValue()` | — | double | групповой руль |
| `hasSteerValueOverride()` | bool | есть перев. руля? |
| `setSteerValueOverride(value)` | double | — | |
| `disableSteerValueOverride()` | — | — | |
| `getStressMultiplier()` | — | double | множитель стресса |
| `hasStressMultiplierOverride()` | bool | есть перев. стресса? |
| `setStressMultiplierOverride(mult)` | double | — | |
| `disableStressMultiplierOverride()` | — | — | |

#### Состояние пути

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `hasTrack([front])` | bool? | bool | есть путь вперёд/назад? |
| `isDerailed([front])` | bool? | bool | сошёл с рельс? |
| `getLateralCurvature([front])` | bool? | double | боковое искривление |
| `getVerticalCurvature([front])` | bool? | double | вертикальное искривление |
| `getTrackPos(front)` | bool | {x, y, z} | позиция пути |
| `getTrackDir(front)` | bool | {x, y, z} | направление пути |
| `getTrackVert(front)` | bool | {x, y, z} | вертикаль пути |

#### Зондирование станций

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `getProbeStationDistance(front)` | bool | double | расстояние до станции |
| `getProbeStationName(front)` | bool | string | имя станции |
| `getProbeStationId(front)` | bool | string | ID станции |
| `getProbeStationPos(front)` | bool | {x, y, z} | позиция |
| `getProbeStationBlockPos(front)` | bool | {x, y, z} | блок-позиция |
| `getProbeStationPowered(front)` | bool | bool | станция активна? |

#### Зондирование сигналов

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `getProbeSignalDistance(front)` | bool | double | расстояние до сигнала |
| `getProbeSignalNames(front)` | bool | {string} | имена сигналов |
| `getProbeSignalPos(front)` | bool | {x, y, z} | позиция |
| `getProbeSignalAligned(front)` | bool | bool | сигнал выровнен? |
| `getProbeSignalBidirectional(front)` | bool | bool | двусторонний? |

#### Зондирование занятых сигналов

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `getProbeOccupiedSignalDistance(front)` | bool | double | расстояние |
| `getProbeOccupiedSignalNames(front)` | bool | {string} | имена |
| `getProbeOccupiedSignalPos(front)` | bool | {x, y, z} | позиция |
| `getProbeOccupiedSignalAligned(front)` | bool | bool | выровнен? |
| `getProbeOccupiedSignalBidirectional(front)` | bool | bool | двусторонний? |
| `getProbeOccupiedSignalForced(front)` | bool | bool | принудительно занят? |

#### Прочее

| Метод | Возврат | Заметка |
|---|---|---|
| `getProbeDiscontinuityDistance(front)` | bool | double | расстояние до разрыва пути |

---

### ProbeReader — зондирующий читер

> **Периферия:** `Simurail_ProbeReader`

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `getTargetPos()` | — | {x, y, z} | цель |
| `setTargetPos(x, y, z)` | int, int, int | — | |
| `getTargetFront()` | — | bool | вперёд? |
| `setTargetFront(front)` | bool | — | |
| `getMode()` | — | int | режим |
| `setMode(mode)` | int | — | |
| `getFilter()` | — | string | фильтр |
| `setMode(filter)` | string | — | |
| `getMinDistance()` | — | double | мин. дистанция |
| `setMinDistance(dist)` | double | — | |
| `getMaxDistance()` | — | double | макс. дистанция |
| `setMaxDistance(dist)` | double | — | |

---

### RemoteController — удалённый контроллер

> **Периферия:** `Simurail_RemoteController`

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `getTargetPos()` | — | {x, y, z} | цель |
| `setTargetPos(x, y, z)` | int, int, int | — | |
| `getMode()` | — | int | режим |
| `setMode(mode)` | int | — | |

---

## Create — станции и сигналы

### Station — станция

> **Периферия:** `StationPeripheral`

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `assemble()` | — | — | собрать поезд |
| `disassemble()` | — | — | разобрать |
| `setAssemblyMode(mode)` | bool | — | режим сборки |
| `isInAssemblyMode()` | — | bool | режим сборки? |
| `getStationName()` | — | string | имя станции |
| `setStationName(name)` | string | — | |
| `isTrainPresent()` | — | bool | поезд есть? |
| `isTrainImminent()` | — | bool | поезд скоро? |
| `isTrainEnroute()` | — | bool | поезд в пути? |
| `getTrainName()` | — | string | имя поезда |
| `setTrainName(name)` | string | — | |
| `hasSchedule()` | — | bool | есть расписание? |
| `getSchedule()` | — | table | расписание |
| `setSchedule(args)` | IArguments | — | установить расписание |
| `canTrainReach(dest)` | string | MethodResult | доедет? |
| `distanceTo(dest)` | string | MethodResult | расстояние? |

### Signal — сигнал

> **Периферия:** `SignalPeripheral`

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `getState()` | — | string | состояние |
| `isForcedRed()` | — | bool | принудительно красный? |
| `setForcedRed(state)` | bool | — | |
| `listBlockingTrainNames()` | — | table | заблокированные поезда |
| `getSignalType()` | — | string | тип сигнала |
| `cycleSignalType()` | — | — | переключить тип |

### TrackObserver — наблюдатель рельсов

> **Периферия:** `TrackObserverPeripheral`

| Метод | Возврат | Заметка |
|---|---|---|
| `isTrainPassing()` | bool | поезд на рельсе? |

---

## Simulated — Elevator / Gantry / Pulley

> **Мод:** simulated (fat-jar decomp)

### ElevatorPulleyPeripheral

| Метод | Возврат | Заметка |
|---|---|---|
| `isAssembled()` | bool | собран? |
| `assemble()` | — | — |
| `disassemble()` | — | — |
| `getOffset()` | double | смещение |
| `getMaxLength()` | int | макс. длина |
| `getCurrentY()` | int | текущая Y |
| `getMovementSpeed()` | double | скорость движения |
| `isArrived()` | bool | прибыл? |
| `getColumnId()` | — | string | ID колонны |
| `getCurrentTargetY()` | — | int? | целевая Y |
| `getFloors()` | — | {table} | этажи |
| `getCurrentFloor()` | — | table | текущий этаж |
| `getColumnContacts()` | — | {table} | контакты колонны |
| `stop()` | — | — | остановка |
| `setTargetY(y)` | int | — | |
| `setTargetFloor(y)` | int | — | |
| `getLastAssemblyError()` | — | string | ошибка сборки |

### ElevatorContactPeripheral

| Метод | Возврат | Заметка |
|---|---|---|
| `getSelfId()` | — | string | ID |
| `getColumnId()` | — | string | ID колонны |
| `getY()` | — | int | этаж |
| `getShortName()` | — | string | короткое имя |
| `getLongName()` | — | string | полное имя |
| `setShortName(name)` | string | — | |
| `setLongName(name)` | string | — | |
| `getDoorMode()` | — | string | режим двери |
| `setDoorMode(mode)` | string | — | |
| `isPowered()` | — | bool | запитан? |
| `isCalling()` | — | bool | вызов? |
| `isPowering()` | — | bool | питание? |
| `getLastReportedFloor()` | — | string | последний этаж |
| `call()` | — | — | вызвать |

### GantryShaftPeripheral

| Метод | Возврат | Заметка |
|---|---|---|
| `getPart()` | — | string | часть |
| `getAxis()` | — | string | ось |
| `isPowered()` | — | bool | запитан? |
| `getMovementSpeed()` | double | скорость |
| `canAssembleOn()` | — | bool | можно собрать? |
| `getRailLength()` | — | int | длина рельса |
| `getRailIndex()` | — | int | индекс |
| `getCarriagePosition()` | — | int? | позиция вагонетки |
| `hasCarriage()` | — | bool | есть вагонетка? |
| `getCarriageId()` | — | string | ID вагонетки |

### RopePulleyPeripheral

| Метод | Возврат | Заметка |
|---|---|---|
| `isAssembled()` | bool | собран? |
| `assemble()` | — | — |
| `disassemble()` | — | — |
| `getOffset()` | double | смещение |
| `getMaxLength()` | int | макс. длина |
| `getMovementSpeed()` | double | скорость |
| `getMotionVector()` | {x, y, z} | вектор движения |
| `getCurrentY()` | int | текущая Y |
| `getMovementMode()` | — | string | режим движения |
| `setMovementMode(mode)` | string | — | |
| `isMirrorChild()` | — | bool | зеркальный ребёнок? |
| `getMirrorParentId()` | — | string | ID родителя |
| `getLastAssemblyError()` | — | string | ошибка сборки |

---

## Сниппеты

### Управление PhysicsBogey

```lua
local bogey = peripheral.find("Simurail_PhysicsBogey")

-- включить физику
bogey:setPhysicsEnabled(true)

-- настроить торможение
bogey:setBrakeStrengthOverride(0.8)

-- проверить путь
if bogey:hasTrack(true) then
    print("Path ahead OK")
    local pos = bogey:getTrackPos(true)
    print("Track at:", unpack(pos))
end

-- зондировать станции
local dist = bogey:getProbeStationDistance(true)
if dist > 0 then
    local name = bogey:getProbeStationName(true)
    print("Station in", dist, "blocks:", name)
end

-- зондировать сигналы
local sigDist = bogey:getProbeSignalDistance(true)
local sigNames = bogey:getProbeSignalNames(true)
print("Signals in", sigDist, ":", #sigNames)
```

### ProbeReader — навигация к цели

```lua
local reader = peripheral.find("Simurail_ProbeReader")
reader:setTargetPos(100, 64, -200)
reader:setTargetFront(true)
reader:setMode(1)
reader:setMaxDistance(64)
print("Mode:", reader:getMode())
print("Filter:", reader:getFilter())
```

### Station — расписание

```lua
local station = peripheral.find("station")

-- установить расписание
station:setSchedule({
    {station = "depot", time = 0},
    {station = "mine", time = 300},
    {station = "processing", time = 600},
    {station = "depot", time = 900}
})

-- проверить состояние
print("Train present:", station:isTrainPresent())
print("Train imminent:", station:isTrainImminent())
print("Enroute:", station:isTrainEnroute())
print("Schedule:", station:hasSchedule())
```

### Elevator — управление лифтом

```lua
local pulley = peripheral.find("elevator_pulley")
local contact = peripheral.find("elevator_contact")

-- получить список этажей
local floors = pulley:getFloors()
for i, floor in ipairs(floors) do
    print(i, floor.name, floor.y)
end

-- вызвать на этаж
contact:call()
contact:setShortName("Floor 3")

-- движение
print("Target Y:", pulley:getCurrentTargetY())
print("Arrived:", pulley:isArrived())
```

### Signal — принудительный красный

```lua
local signal = peripheral.find("signal")
signal:setForcedRed(true)
print("State:", signal:getState())
print("Forced red:", signal:isForcedRed())
print("Blocking trains:", unpack(signal:listBlockingTrainNames()))
```
