# INDEX.md — Карта документации CC-техники Vestalis

> **Сборка:** MC 1.21.1 NeoForge, Vestalis
> **Дата:** 2026-02-22
> **Модов с CC-API:** 10+ | **Периферий:** 100+

---

## 📚 Содержание

| Файл | Содержание | Размер |
|---|---|---|
| [AUTOCANNON.md](AUTOCANNON.md) | Автопушка: цепочка, константы, разбор 0.4.9.4, грабли | 44 КБ |
| [CC-WEAPONS.md](CC-WEAPONS.md) | Пушки: cannon_mount API, баллистика, боеприпасы | 32 КБ |
| [CC-CORE.md](CC-CORE.md) | Ядро: sublevel, quaternion, matrix, pid, stats, aero | 26 КБ |
| [CC-SENSORS.md](CC-SENSORS.md) | Датчики: radar, gimbal, nav, laser, optical, altitude | 26 КБ |
| [CC-POWER.md](CC-POWER.md) | Энергетика: electroenergetics, create кинетика, tfmg | 24 КБ |
| [CC-NEOPERIPHERAL.md](CC-NEOPERIPHERAL.md) | neoperipheral: 18 периферий, 144 метода, проверено по байткоду | 18 КБ |
| [PHYSICS.md](PHYSICS.md) | Физика: тяга, масса, инерция, гравитация, баги, константы | 20 КБ |
| [CC-FLIGHT.md](CC-FLIGHT.md) | Полёт: propulsion, avionics, aeronautics, simulated | 17 КБ |
| [CC-RAIL.md](CC-RAIL.md) | Поезда: simurail, station, signal, elevator, gantry | 15 КБ |
| [AUTOCANNON-HISTORY.md](AUTOCANNON-HISTORY.md) | Архив: прогоны T31–T35, отвергнутые гипотезы | 14 КБ |

---

## 🔍 Карта: «Мне нужно X → файл+раздел»

### Двигатели и тяга

| Мне нужно… | Файл | Раздел |
|---|---|---|
| Тяга термического двигателя | CC-FLIGHT.md → Thruster |
| Ионный двигатель | CC-FLIGHT.md → IonThruster |
| Векторный двигатель | CC-FLIGHT.md → VectorThruster |
| Жидкостный векторный | CC-FLIGHT.md → LiquidVectorThruster |
| Твердотопливный | CC-FLIGHT.md → SolidFuelThruster |
| Креативный двигатель | CC-FLIGHT.md → CreativeThruster |
| Креативный векторный | CC-FLIGHT.md → CreativeVectorThruster |
| Стирлинг-движок | CC-POWER.md → StirlingEngine |
| Формула тяги, константы | PHYSICS.md → Формула тяги |
| Баг getCurrentThrustKN | PHYSICS.md → ⚠️ Баг getCurrentThrustKN() |

### Стабилизация и управление полётом

| Мне нужно… | Файл | Раздел |
|---|---|---|
| Гироскоп / углы | CC-SENSORS.md → Gimbal Sensor |
| Навигация к цели | CC-SENSORS.md → Nav Table |
| Высота / давление | CC-SENSORS.md → Altitude Sensor |
| Скорость | CC-SENSORS.md → Velocity Sensor |
| Лазерный указатель | CC-SENSORS.md → Laser Pointer |
| Лазерный датчик | CC-SENSORS.md → Laser Sensor |
| Оптический датчик | CC-SENSORS.md → Optical Sensor |
| Стабилизация propeller bearing | CC-FLIGHT.md → Propeller Bearing |
| Gyroscopic propeller bearing | CC-FLIGHT.md → Gyroscopic Propeller Bearing |
| Mechanical bearing | CC-FLIGHT.md → Mechanical Bearing |
| Swivel bearing | CC-FLIGHT.md → Swivel Bearing |

### Радары

| Мне нужно… | Файл | Раздел |
|---|---|---|
| Бортовой радар | CC-SENSORS.md → PlaneRadar |
| Радарная опора | CC-SENSORS.md → RadarBearing |
| Контроллер возвышения | CC-SENSORS.md → PitchController |
| Контроллер курса | CC-SENSORS.md → YawController |
| Контроллер стрельбы | CC-SENSORS.md → FireController |
| Автонаведение пушки (0.4.9.4) | AUTOCANNON.md → раздел 4 |
| Монитор радарной станции | CC-SENSORS.md → Monitor |

> ⚠️ Все шесть периферий create_radar — generic-источники без имени типа.
> `peripheral.find("radar_bearing")` и подобные возвращают nil. Искать только
> по набору методов: CC-SENSORS.md → начало раздела «Create Radar».

### Поезда и рельсы

| Мне нужно… | Файл | Раздел |
|---|---|---|
| Физическая тележка | CC-RAIL.md → PhysicsBogey |
| Зондирование пути/станций/сигналов | CC-RAIL.md → PhysicsBogey (подразделы) |
| ProbeReader | CC-RAIL.md → ProbeReader |
| RemoteController | CC-RAIL.md → RemoteController |
| Станция (assemble/disassemble) | CC-RAIL.md → Station |
| Сигнал | CC-RAIL.md → Signal |
| Наблюдатель рельсов | CC-RAIL.md → TrackObserver |
| Лифт | CC-RAIL.md → ElevatorPulley / ElevatorContact |
| Гантри-шафт | CC-RAIL.md → GantryShaft |
| Блок-тяга (rope pulley) | CC-RAIL.md → RopePulley |

### Энергетика

| Мне нужно… | Файл | Раздел |
|---|---|---|
| Аккумулятор | CC-POWER.md → Accumulator |
| Датчик напряжения/тока | CC-POWER.md → ElectricGauge |
| Счётчик энергии | CC-POWER.md → EnergyMeter |
| Кинетическая энергия (SU) | CC-POWER.md → StressGauge / SpeedGauge |
| Креативный мотор | CC-POWER.md → CreativeMotor |
| Контроллер скорости | CC-POWER.md → SpeedController |
| Переключатель передач | CC-POWER.md → SequencedGearshift |
| Редстоун-запрос | CC-POWER.md → RedstoneRequester |
| Настройки электросети | CC-POWER.md → ⚙️ Настройки electroenergetics |

### Предметы, жидкости, энергия (generic)

| Мне нужно… | Файл | Раздел |
|---|---|---|
| Энергия (FE) | CC-POWER.md → Energy Methods |
| Жидкости (мБ) | CC-POWER.md → Fluid Methods |
| Предметы (слоты) | CC-POWER.md → Item Methods |
| Редстоун-вывод | CC-POWER.md → Redstone Methods |

### Математика и физика (ядро)

| Мне нужно… | Файл | Раздел |
|---|---|---|
| Сублевел (позиция, масса, инерция) | CC-CORE.md → Sub-Level API |
| Кватернионы (w, x, y, z) | CC-CORE.md → Quaternion API |
| Матрицы | CC-CORE.md → Matrix API |
| ПИД-регулятор | CC-CORE.md → PID API |
| Статистика | CC-CORE.md → Stats API |
| Аэродинамика | CC-CORE.md → Aero API |
| PhysicsAssembler | CC-CORE.md → PhysicsAssembler |

### Дирижабли и аэронавтика

| Мне нужно… | Файл | Раздел |
|---|---|---|
| GasProvider (воздушный шар) | CC-FLIGHT.md → GasProvider |
| Propeller (винт) | CC-FLIGHT.md → Propeller |
| PortableEngine | CC-FLIGHT.md → PortableEngine |
| TorsionSpring | CC-FLIGHT.md → TorsionSpring |
| Топливные баки (TFMG) | CC-POWER.md → TFMG |

### Упаковка и логистика

| Мне нужно… | Файл | Раздел |
|---|---|---|
| Packager / Repackager | CC-POWER.md → Packager / Repackager |
| Postbox | CC-POWER.md → Postbox |
| TableClothShop | CC-POWER.md → TableClothShop |
| StockTicker | CC-POWER.md → StockTicker |
| DisplayLink | CC-POWER.md → DisplayLink |
| NixieTube | CC-POWER.md → NixieTube |
| Frogport | CC-POWER.md → Frogport |
| Sticker | CC-POWER.md → Sticker |
| PackageLuaObject | CC-POWER.md → PackageLuaObject |
| FactoryController | CC-POWER.md → CreateFactoryController |

### Деньги и торговля

| Мне нужно… | Файл | Раздел |
|---|---|---|
| Банковский счёт, перевод | CC-POWER.md → CreateNumismatics → BankTerminal |
| Приём монет | CC-POWER.md → CreateNumismatics → BrassDepositor |
| Точка продажи, транзакции | CC-POWER.md → CreateNumismatics → Salepoint |
| Торговый автомат | CC-POWER.md → CreateNumismatics → Vendor |

> Имена периферий с префиксом `Numismatics_`. `BrassDepositor` называется
> `Numismatics_Depositor` — не совпадает с именем класса.

### Прочее (моды, которых нет в CreateYans6)

| Мне нужно… | Файл | Раздел |
|---|---|---|
| Видоискатель (yaw/pitch/zoom) | CC-SENSORS.md → Vista → ViewFinder |
| Волновые врата (URL) | CC-SENSORS.md → Vista → WaveGate |
| Фара с сеткой ламп | CC-SENSORS.md → Bits and Bobs → Headlamp |
| Поиск рудных жил (turtle) | CC-SENSORS.md → Create Ore Excavation |

### Оружие

| Мне нужно… | Файл | Раздел |
|---|---|---|
| Cannon mount (assemble/fire/yaw/pitch) | CC-WEAPONS.md → CannonMount |
| Fixed cannon mount | CC-WEAPONS.md → FixedCannonMount |
| Compact cannon mount | CC-WEAPONS.md → CompactCannonMount |
| Лимит `fire()` (14/сек) | CC-WEAPONS.md → ⚠️ Ограничение скорострельности |
| Баллистика снарядов | CC-WEAPONS.md → Баллистика снарядов |
| **Автопушка с радаром: наведение, упреждение, темп** | **AUTOCANNON.md** |
| **Как измерять скорость цели (радар врёт)** | **AUTOCANNON.md → 3.2** |
| **Почему по движущейся цели 7% и это предел** | **AUTOCANNON-HISTORY.md → 2** |
| **Что уже проверено и отвергнуто** | **AUTOCANNON-HISTORY.md → 3** |
| Закрылки (compactflap) | CC-NEOPERIPHERAL.md → CompactFlap |
| Реактивный двигатель (jet) | CC-NEOPERIPHERAL.md → Jet |
| PID-мотор (dynamic motor) | CC-NEOPERIPHERAL.md → DynamicMotor |
| Физика сублевела (sable engine) | CC-NEOPERIPHERAL.md → SableEngine |
| MountedPotatoCannon | CC-FLIGHT.md → MountedPotatoCannon |
| Bigcannons gravity | PHYSICS.md → Bigcannons Gravity |

---

## 📊 Таблица: Мод → Периферия → Кол-во методов

| Мод | Тип | Периферия | Методов | Сверено |
|---|---|---|---|---|
| **createpropulsion** | Peripheral | Thruster | ~13 | ✓ |
| | | IonThruster | ~11 | ✓ |
| | | VectorThruster | ~11 | ✓ |
| | | LiquidVectorThruster | ~13 | ✓ |
| | | SolidFuelThruster | ~11 | ✓ |
| | | CreativeThruster | ~10 | ✓ |
| | | CreativeVectorThruster | ~4 | — |
| | | StirlingEngine | ~3 | ✓ |
| | | RedstoneTransmission | ~2 | ✓ |
| | | TiltAdapter | ~3 | ✓ |
| **create_avionics** | Peripheral | PropellerBearing | ~13 | ✓ |
| | | Propeller | ~5 | — |
| | | GyroscopicPropellerBearing | ~6 | ✓ |
| | | GimbalSensor | ~6 | — |
| | | NavTable | ~13 | — |
| | | AltitudeSensor | ~3 | — |
| | | LaserPointer | ~7 | ✓ |
| | | LaserSensor | ~2 | — |
| | | VelocitySensor | ~2 | — |
| | | ThrottleLever | ~2 | ✓ |
| | | SteeringWheel | ~5 | — |
| | | ElevatorPulley | ~13 | ✓ |
| | | ElevatorContact | ~10 | ✓ |
| | | GantryShaft | ~9 | ✓ |
| | | MechanicalBearing | ~8 | ✓ |
| | | MechanicalPiston | ~9 | ✓ |
| | | RopePulley | ~12 | ✓ |
| | | SwivelBearing | ~9 | ✓ |
| | | TorsionSpring | ~4 | ✓ |
| | | WheelMount | ~9 | ✓ |
| | | PhysicsAssembler | ~6 | ✓ |
| | | SequencedGearshift | ~7 | ✓ |
| | | SpeedController | ~2 | ✓ |
| | | StressGauge | ~2 | — |
| | | CreativeMotor | ~2 | ✓ |
| | | AnalogTransmission | ~10 | ✓ |
| | | DirectionalGearshift | ~4 | — |
| | | GasProvider | ~12 | ✓ |
| | | MountedPotatoCannon | ~7 | ✓ |
| | | PortableEngine | ~6 | — |
| | | RopeWinch | ~5 | — |
| | | KineticScadaSurface | ~10 | ✓ |
| | | KineticSource | ~10 | ✓ |
| **create** | Peripheral | Station | ~14 | ✓ |
| | | Signal | ~6 | ✓ |
| | | TrackObserver | ~1 | — |
| | | CreativeMotor | ~2 | ✓ |
| | | DisplayLink | ~10 | ✓ |
| | | NixieTube | ~4 | ✓ |
| | | Packager | ~7 | ✓ |
| | | Postbox | ~6 | ✓ |
| | | Repackager | ~6 | ✓ |
| | | RedstoneRequester | ~8 | ✓ |
| | | Sticker | ~4 | ✓ |
| | | StockTicker | ~5 | ✓ |
| | | SpeedController | ~2 | ✓ |
| | | SpeedGauge | ~1 | — |
| | | StressGauge | ~2 | — |
| | | SequencedGearshift | ~3 | ✓ |
| | | TableClothShop | ~7 | ✓ |
| | | Frogport | ~6 | ✓ |
| | | PackageLuaObject | ~6 | ✓ |
| | | PackageOrderLuaObject | ~9 | ✓ |
| **simurail** | Peripheral | PhysicsBogey | 61 | ✓ |
| | | ProbeReader | 12 | ✓ |
| | | RemoteController | 4 | ✓ |
| **create_radar** | Peripheral | PlaneRadar | ~3 | ✓ |
| | | RadarBearing | ~7 | ✓ |
| | | PitchController | ~3 | ✓ |
| | | YawController | ~3 | ✓ |
| | | FireController | ~5 | ✓ |
| | | Monitor | ~3 | ✓ |
| **cc_sable** | API | SubLevelAPI | ~13 | ✓ |
| | | AerodynamicsAPI | ~6 | ✓ |
| **electroenergetics** | Peripheral | Accumulator | ~7 | — |
| | | ElectricGauge | ~1 | — |
| | | EnergyMeter | ~2 | — |
| **createfactorycontroller** | Peripheral | FactoryController | 8 | ✓ |
| **CreateNumismatics** | Peripheral | BankTerminal | 8 | ✓ |
| | | BrassDepositor | 4 | ✓ |
| | | Salepoint | 8 | ✓ |
| | | Vendor | 4 | ✓ |
| **vista** | Peripheral | ViewFinder | 8 | ✓ |
| | | WaveGate | 2 | ✓ |
| **bits_n_bobs** | Peripheral | Headlamp | 1 | ✓ |
| **createoreexcavation** | Turtle | OreVeinFinder | 2 | ✓ |
| **simulated** | Peripheral | AltitudeSensor | ~2 | — |
| | | DirectionalLink | ~2 | — |
| | | DockingConnector | ~1 | — |
| | | GimbalSensor | ~4 | — |
| | | LinkedTypewriter | ~1 | — |
| | | ModulatingLink | ~1 | — |
| | | NamePlate | ~2 | — |
| | | NavTable | ~2 | — |
| | | OpticalSensor | ~5 | ✓ |
| | | SwivelBearing | ~2 | — |
| | | TorsionSpring | ~5 | — |
| | | VelocitySensor | ~1 | — |
| **neoperipheral** | Peripheral | CannonMount (`cannon_mount`) | 13 | — |
| | | FixedCannonMount (`fixed_mount`) | 13 | — |
| | | CompactCannonMount (`compact_mount`) | 11 | — |
| | | CompactFlap (`compact_flap`) | 7 | — |
| | | Jet (`synaxis_jet`) | 8 | — |
| | | DynamicMotor (`synaxis_dynamic_motor`) | 15 | — |
| | | Anchor (`synaxis_anchor`) | 8 | — |
| | | Camera (`synaxis_camera`) | 9 | — |
| | | KineticResistor (`synaxis_kinetic_resistor`) | 3 | — |
| | | SableEngine (`neo_sable_engine`) | 14 | — |
| | | Radar / EntityRadar / TriangleRadar | 3 / 3 / 2 | — |
| | | Modem / Socket / Crypto / NFC | 0 / 4 / 0 / 6 | — |
| | | LinkedControllerHub (`linked_controller_hub`) | 4 | — |

**Итого по `sigs-surv10.txt`:** 126 классов с `@LuaFunction`, 886 методов,
13 модов. Из них **38 классов и 230 методов — это сам cc-tweaked** (его
встроенные API и периферии: `fs`, `os`, `term`, `http`, `turtle`, `redstone`,
`commands`, `monitor`, `speaker`, `printer`, `diskdrive`, generic
inventory/fluid/energy). Остальные **88 периферий и 656 методов** — моды.

Столбец «✓/—» — это не «описано/не описано», а **«сверено с выгрузкой
Surv10»**. `—` стоит там, где счётчик взят из старой декомпиляции и с
`sigs-surv10.txt` не сверялся (simulated, electroenergetics). Точные
счётчики есть у всех модов, разобранных в этой ревизии: simurail (61+12+4),
createfactorycontroller (8), CreateNumismatics (8+4+8+4), vista (8+2),
bits_n_bobs (1), createoreexcavation (2).

> **Важно:** `cannon_mount`, `compact_flap`, `synaxis_jet`,
> `synaxis_dynamic_motor`, `neo_sable_engine` даёт мод **neoperipheral**,
> а не сами моды-владельцы блоков. Без него этих методов нет.
>
> ⚠️ `neoperipheral` **есть только в CreateYans6**, в Surv10 его нет.
> Имена типов у него с префиксом `neo_` (кроме `cannon_mount`, `fixed_mount`,
> `compact_mount`, `compact_flap`, `synaxis_*`, `linked_controller_hub`).

---

## 🍳 Cookbook — готовые сниппеты

### Инициализация всех API

```lua
-- Проверка на сублевеле
local sublevel = require "rom/apis/sublevel"
if not sublevel.isInPlotGrid() then
    error("Компьютер не на сублевеле!")
end

-- Загрузка модулей
local quaternion = require "rom/apis/quaternion"
local pid = require "rom/modules/main/advanced_math/pid"
local stats = require "rom/modules/main/advanced_math/stats"
local matrix = require "rom/apis/matrix"
```

### Чтение гироскопа

```lua
local gimbal = peripheral.find("gimbal_sensor")
assert(gimbal, "Gimbal sensor not found")

while true do
    local angles = gimbal:getAngles()
    local rates = gimbal:getAngularRatesRad()
    print(string.format("P:%.2f° Y:%.2f° R:%.2f° | dP:%.3f dY:%.3f dR:%.3f rad/s",
        angles[1], angles[2], angles[3],
        rates[1], rates[2], rates[3]))
    os.sleep(0.1)
end
```

### ПИД-стабилизация курса

```lua
local pid = require "rom/modules/main/advanced_math/pid"
local gimbal = peripheral.find("gimbal_sensor")

local yaw_pid = pid.new(0, 3.0, 0.5, 1.5)
yaw_pid:clampOutput(-100, 100)
-- ⚠️ НЕ вызывать yaw_pid:limitIntegral() — метод сломан (см. CC-CORE.md)
-- Интеграл ограничиваем вручную:
local I_MAX = 50

while true do
    local angles = gimbal:getAngles()
    yaw_pid.integral = math.max(-I_MAX, math.min(I_MAX, yaw_pid.integral))
    local output = yaw_pid:step(angles[2], 0.1)
    -- output → steering_wheel или throttle_lever
    print("Yaw PID:", output)
    os.sleep(0.1)
end
```

### Управление тягой двигателя

```lua
local thruster = peripheral.find("thruster")
assert(thruster, "Thruster not found")

-- Установить дроссель 75%
thruster:setPowerNormalized(0.75)

-- Мониторинг
while true do
    print("Power:", thruster:getPower())
    print("Current thrust:", thruster:getCurrentThrustPN(), "mN")
    print("Obstruction:", thruster:getObstruction())
    os.sleep(1)
end
```

### Обход бага getCurrentThrustKN()

```lua
local thruster = peripheral.find("thruster")

-- ❌ НЕПРАВИЛЬНО (баг: возвращает Н вместо кН)
-- local kn = thruster:getCurrentThrustKN()

-- ✅ ПРАВИЛЬНО
local pn = thruster:getCurrentThrustPN()  -- миллиньютон
local kn = pn / 1000  -- ньютон
local kn_f = kn / 1000  -- килоньютон
print("Thrust:", kn_f, "kN")
```

### Навигация к координатам

```lua
local nav = peripheral.find("nav_table")
local target = {x = 1000, y = 64, z = -500}

-- Пилотирование по nav_table
while true do
    if nav:hasTarget() then
        local bearing = math.deg(nav:getBearingRad())
        local dist = nav:getDistanceToTarget()
        local closure = nav:getClosureRate()
        print(string.format("Bearing: %.1f°  Dist: %.1f  Closure: %.2f",
            bearing, dist, closure))
        
        -- корректировка курса
        -- if bearing > 5 then turn_left()
        -- elseif bearing < -5 then turn_right()
        -- end
    end
    os.sleep(0.5)
end
```

### Мониторинг энергии

```lua
local meter = peripheral.find("energy_meter")
local gauge = peripheral.find("electric_gauge")
local accumulator = peripheral.find("accumulator")

while true do
    print("Total Energy:", meter:getTotalEnergy(), "Wh")
    print("Voltage/Current:", gauge:getValue())
    print("Accumulator:", accumulator:getChargePercentage(), "%")
    if accumulator:hasTwoCells() then
        for i = 0, 1 do
            print(string.format("Cell %d: %.1f%% (%.0f/%.0f Wh)",
                i, accumulator:getCellChargePercentage(i),
                accumulator:getCellWattHours(i),
                accumulator:getCellCapacity()))
        end
    end
    os.sleep(5)
end
```

### Перемещение жидкостей

```lua
-- Забрать 5000 мБ масла из танка
local tank = peripheral.find("oil_tank")
local amount = tank:pullFluid("target_side", 5000, "oil")
print("Pumped:", amount, "mB")

-- Проверить все танки
local tanks = tank:tanks()
for slot, info in pairs(tanks) do
    print(string.format("Slot %d: %s %d/%d mB",
        slot, info.name, info.amount, info.capacity))
end
```

### Станция — отправить поезд

```lua
local station = peripheral.find("station")
assert(station, "Station not found")

-- Расписание
station:setSchedule({
    {station = "depot", time = 0},
    {station = "mine", time = 300},
    {station = "processing", time = 600},
    {station = "depot", time = 900}
})

-- Проверка и сборка
if station:hasSchedule() and not station:isTrainPresent() then
    station:assemble()
    print("Train assembling...")
end

-- Ждать поезд
while not station:isTrainPresent() do
    print("Waiting for train...")
    os.sleep(10)
end

print("Train arrived:", station:getTrainName())
```

### PhysicsBogey — управление поездом Simurail

```lua
local bogey = peripheral.find("Simurail_PhysicsBogey")
assert(bogey, "PhysicsBogey not found")

-- Включить физику и настроить
bogey:setPhysicsEnabled(true)
bogey:setBrakeStrengthOverride(0.8)
bogey:setSteerValueOverride(0.0)

-- Зондирование
while true do
    -- Станция
    local sDist = bogey:getProbeStationDistance(true)
    if sDist > 0 then
        print("Station:", bogey:getProbeStationName(true),
              "at", sDist)
    end
    
    -- Сигналы
    local sigDist = bogey:getProbeSignalDistance(true)
    if sigDist > 0 then
        print("Signal at", sigDist)
    end
    
    -- Путь
    if not bogey:hasTrack(true) then
        print("WARNING: Track discontinuity!")
    end
    
    os.sleep(0.5)
end
```

### Радар — сканирование целей

```lua
-- generic-периферии create_radar не ищутся по имени (см. CC-SENSORS.md,
-- начало раздела «Create Radar»), только по набору методов
local radar
for _, n in ipairs(peripheral.getNames()) do
    local has = {}
    for _, m in ipairs(peripheral.getMethods(n) or {}) do has[m] = true end
    if has["getTracks"] then radar = peripheral.wrap(n) break end
end
assert(radar, "no create_radar peripheral found")

while true do
    local tracks = radar:getTracks()
    print(string.format("Targets: %d  Range: %.0f",
        #tracks, radar:getRange()))
    
    for i, track in ipairs(tracks) do
        local pos = track.position or {}
        print(string.format("  [%d] id=%s cat=%s pos=(%.0f,%.0f,%.0f)",
            i, track.id or "?", track.category or "?",
            pos.x or 0, pos.y or 0, pos.z or 0))
    end
    os.sleep(2)
end
```

### Подъёмник — управление этажами

```lua
local pulley = peripheral.find("elevator_pulley")
local contact = peripheral.find("elevator_contact")

-- Получить этажи
local floors = pulley:getFloors()
print("Floors:")
for i, floor in ipairs(floors) do
    print(string.format("  %d: %s (y=%d)", i, floor.name, floor.y))
end

-- Перемещение
pulley:setTargetY(100)
print("Moving to y=100...")

while not pulley:isArrived() do
    print(string.format("At y=%d / %d", pulley:getCurrentY(), pulley:getMaxLength()))
    os.sleep(0.5)
end
print("Arrived!")
```

### Статистика и анализ

```lua
local stats = require "rom/modules/main/advanced_math/stats"

-- Сбор данных скорости
local speeds = {}
local sensor = peripheral.find("velocity_sensor")
for i = 1, 50 do
    table.insert(speeds, sensor:getVelocity())
    os.sleep(0.2)
end

-- Анализ
print("Mean speed:", stats.mean(speeds))
print("Max speed:", stats.max(speeds))
print("Std dev:", stats.stdev(speeds))
print("Median:", stats.median(speeds))
print("IQR:", stats.iqr(speeds))

-- Корреляция с временем
local time = {}
for i = 1, #speeds do table.insert(time, i) end
print("Correlation:", stats.correlation(time, speeds))

-- Регрессия
local model = stats.linReg(time, speeds)
print("Trend slope:", model.slope)
```

### Аэродинамика

```lua
-- Гравитация измерения
local g = aero.getGravity()
print("Gravity:", #g, "blocks/t²")

-- Давление на разных высотах
for y = 40, 200, 20 do
    local p = aero.getAirPressure(vector.new(0, y, 0))
    print(string.format("y=%d: pressure=%.2f", y, p))
end

-- Универсальный драг
local drag = aero.getUniversalDrag()
print("Universal drag:", drag)
```

### Quaternion — поворот вектора

```lua
local q = require "rom/apis/quaternion"

-- Поворот на 45° вокруг Y
local yaw = math.rad(45)
local q_yaw = q.fromAxisAngle(vector.new(0, 1, 0), yaw)

-- Вектор вперёд
local forward = vector.new(0, 0, 1)
local rotated = q_yaw * forward

print("Forward rotated:", rotated.x, rotated.y, rotated.z)

-- Кватернион → эйлеровы углы
local pitch, yaw_deg, roll = q_yaw:toEuler()
print("Euler:", math.deg(pitch), math.deg(yaw_deg), math.deg(roll))
```

### Статус двигателя (комплексный)

```lua
local thruster = peripheral.find("thruster")

while true do
    print("=== Thruster Status ===")
    print("Power:", string.format("%.1f%%", thruster:getPower() * 100))
    print("Fuel:", thruster:getFuelAmountMb(), "/", thruster:getFuelCapacityMb(), "mB")
    print("Thrust:", string.format("%.2f kN", thruster:getCurrentThrustPN() / 1000))
    print("Airflow:", string.format("%.2f m/s", thruster:getAirflowMs()))
    print("Obstruction:", thruster:getObstruction(), "%")
    print("========================")
    os.sleep(2)
end
```

---

## 🔧 Периферии без отдельного файла

Некоторые периферии не попали в основные файлы. Ссылки на выгрузки:

| Мод | Периферия | Файл |
|---|---|---|
| createpropulsion | CoralGenerator | sigs-surv10.txt |
| simulated | AltitudeSensor, DirectionalLink, DockingConnector | sigs-surv10.txt |
| simulated | GimbalSensor, LinkedTypewriter, ModulatingLink | sigs-surv10.txt |
| simulated | NamePlate, NavTable, OpticalSensor | sigs-surv10.txt |
| simulated | SwivelBearing, TorsionSpring, VelocitySensor | sigs-surv10.txt |
| CreateNumismatics | BankTerminal, BrassDepositor, Salepoint, Vendor | sigs-surv10.txt |
| AdvancedPeripherals | BlockReader, ChatBox, GeoScanner, ME Bridge, PlayerDetector, InventoryManager и ещё 31 | sigs-yans6.txt |
| neoperipheral | CannonMount, FixedCannonMount, CompactCannonMount, Jet, DynamicMotor | sigs-yans6.txt |

---

## 🔄 Как обновлять при переходе на новый инстанс

Справочники описывают **Surv10** — это серверная сборка, на которой играют.
CreateYans6 — тестовый инстанс в том же лаунчере; он отличается набором модов
и версией `create_radar` (0.4.4 против 0.4.9.4).

Когда появится Surv11:

```bash
# 1. Выгрузить сигнатуры нового инстанса
java _tools/SigDump.java "<путь к Surv11/mods>" _tools/sigs-surv11.txt

# 2. Сравнить с текущим серверным
bash _tools/diff-sigs.sh _tools/sigs-surv10.txt _tools/sigs-surv11.txt

# 3. Для изменившихся классов — что именно поменялось
bash _tools/diff-sigs.sh _tools/sigs-surv10.txt _tools/sigs-surv11.txt --signatures
```

Вывод делится на три части: периферии только в старом, только в новом, и
классы, у которых изменился sha1 (то есть код другой). Третья часть — то, что
надо читать и править в `docs/`.

`SigDump` читает jar напрямую через `java.util.zip` и запускает `javap` только
для классов, содержащих аннотацию `LuaFunction`. Полный проход по 148 jar-ам
(~47 000 классов) занимает около минуты. Требуется JDK 11+ в `PATH`.

> ⚠️ Старые `sigs.txt` и `sigs.sh` оставлены для истории, но не обновляются:
> они читают декомпилированные `.txt` и не знают ни версии мода, ни инстанса.

---

## 📍 Карта файлов: строки разделов

Для чтения по `offset`/`limit` вместо файла целиком. Номера — строка
заголовка `##`.

### CC-CORE.md (656)

| раздел | строка |
|---|---|
| Sub-Level API | 19 |
| Quaternion API | 81 |
| Matrix API | 157 |
| PID API | 214 |
| Stats API | 293 |
| Aero API | 356 |
| Vector API (CC) | 380 |
| Wired modem | 406 |
| IArguments | 498 |
| MethodResult | 518 |

### CC-FLIGHT.md (444)

| раздел | строка |
|---|---|
| propulsion — двигатели | 17 |
| avionics — поверхности | 33 |
| simulated | 273 |
| ПИД-стабилизация | 391 |

### CC-NEOPERIPHERAL.md (479)

| раздел | строка |
|---|---|
| Зачем этот файл | 12 |
| Список периферий | 24 |
| Пушки (CBC) | 59 |
| Synaxis | 160 |
| neo_sable_engine | 264 |
| Радары | 308 |
| NFC / сокет / крипто / модем | 360 |
| Linked Controller Hub | 391 |
| Ловушки | 467 |

### CC-POWER.md (601)

| раздел | строка |
|---|---|
| Generic-методы CC | 16 |
| Electroenergetics | 105 |
| Create — кинетика | 159 |
| CreateFactoryController | 346 |
| CreateNumismatics | 371 |
| TFMG | 453 |
| Create — стресс | 482 |
| Станция и поезда | 509 |

### CC-RAIL.md (393)

| раздел | строка |
|---|---|
| Simurail (3 периферии) | 16 |
| Create — станции и сигналы | 171 |
| Simulated — elevator/gantry | 219 |

### CC-SENSORS.md (662)

| раздел | строка |
|---|---|
| Gimbal Sensor | 17 |
| Nav Table | 41 |
| Altitude Sensor | 63 |
| Velocity Sensor | 75 |
| Laser Pointer / Sensor | 86 / 103 |
| Optical Sensor | 114 |
| Create Radar | 128 |
| **как искать периферии create_radar (по методам)** | **130** |
| Simulated Peripherals | 292 |
| Drive-by-Wire | 384 |
| Gyroscopic Propeller Bearing | 398 |
| Analog Transmission | 413 |
| Vista | 432 |
| Bits and Bobs | 476 |
| Create Ore Excavation | 533 |
| Сниппеты | 577 |

### CC-WEAPONS.md (791)

| раздел | строка |
|---|---|
| CannonMount (neoperipheral) | 19 |
| FixedCannonMount | 164 |
| CompactCannonMount | 185 |
| Типы боеприпасов и подача | 203 |
| Баллистика снарядов | 292 |
| Скорострельность (redstone) | 476 |
| Redstone-грани CannonMount | 497 |
| PotatoCannon | 516 |
| **Конфигурация CBC** | 665 |

### PHYSICS.md (474)

| раздел | строка |
|---|---|
| Гравитация | 8 |
| Сублевел + настройки sable | 23 |
| Тяга propulsion | 97 |
| Aeronautics — пропеллеры | 251 |
| Формулы | 320 |
| Баги и грабли | 367 |
| Конфиг propulsion | 410 |
| Справочник единиц | 431 |

### AUTOCANNON.md (798)

| раздел | строка |
|---|---|
| 1. Задача и результат | 16 |
| 2. Константы (пушка, снаряд, радар) | 58 |
| 3. Цепочка обработки | 171 |
| 4. create_radar 0.4.9.4 | 222 |
| 5. Как запускать | 706 |
| 6. Подводные камни | 734 |
| 7. Инструменты | 761 |

### AUTOCANNON-HISTORY.md (247)

| раздел | строка |
|---|---|
| 1. Результаты прогонов T31–T35 | 10 |
| 2. Где теряются попадания | 42 |
| 3. Проверено и отвергнуто | 93 |
| 4. Отложено | 167 |

---

## 📝 Примечания

- **MT** в таблицах методов внутри `CC-*.md` = `mainThread=true` — блокирует
  поток сервера. Опрос ≤ 10 раз/сек. В сводной таблице модов выше этого столбца
  нет: там последний столбец называется «Сверено» (сверено с `sigs-surv10.txt`).
- `opt` в аргументах = optional (Optional<T> в Java → nil в Lua).
- `table` в возврате = Lua-таблица. Конкретная структура — в описании метода.
- Все углы в градусах, если не указано `Rad` (радианы).
- Векторы — `{x, y, z}` или `vector.new(x, y, z)`.
- `quaternion` — тип с metatable `__name = "quaternion"`, поля `.v` (vector) и `.a` (number/w).
- Generic-методы работают с любым блоком, имеющим соответствующий capability.

---

## 🗂 Структура проекта

```
docs/
├── INDEX.md          ← Вы читаете этот файл
├── PHYSICS.md        ← Физика, тяга, константы
├── CC-FLIGHT.md      ← Полёт: propulsion, avionics, aeronautics
├── CC-POWER.md       ← Энергетика, кинетика, логистика
├── CC-SENSORS.md     ← Датчики, радары, навигация
├── CC-RAIL.md        ← Поезда, рельсы, лифты
├── CC-WEAPONS.md     ← Пушки: API, баллистика, боеприпасы
├── AUTOCANNON.md     ← Автопушка: цепочка, константы, разбор 0.4.9.4
├── AUTOCANNON-HISTORY.md ← Архив: прогоны T31–T35, отвергнутое
└── CC-CORE.md        ← Ядро: sublevel, quaternion, matrix, pid, stats

_probe/                ← Разовые проверки на локальном Lua
├── README.md         ← Что чем проверяет (26 действующих, 64 в _archive/)
└── _archive/         ← Закрытые заглушки прогонов T30–T35

temp_tests/            ← Тесты в игре (t10…t35)

_tools/
├── SigDump.java      ← Выгрузка периферий из jar (класс, sha1, сигнатуры, версия)
├── diff-sigs.sh      ← Сравнение двух выгрузок: что добавилось/исчезло/изменилось
├── sigs-surv10.txt   ← Выгрузка Surv10 (сервер, 126 периферий, 13 модов)
├── sigs-yans6.txt    ← Выгрузка CreateYans6 (тестовый, 144 периферии, 12 модов)
├── sigs.txt          ← ⚠️ УСТАРЕЛО: 104 периферии без версий и инстанса
├── sigs.sh           ← ⚠️ УСТАРЕЛО: читает декомпиляцию, не jar
└── *.toml            ← Конфиги модов

cc_sable/             ← Lua-API из мода
  └── data/.../apis/
      ├── sublevel.lua
      ├── quaternion.lua
      └── ...

_probe/ccsable/       ← Probe-версия для тестирования
```
