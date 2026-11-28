# PHYSICS.md — Физика сублевелов и тяги (Vestalis 1.21.1)

> **Источники:** sable 2.0.5, createpropulsion 1.1.5, aeronautics 1.3.2
> **Формат:** сигнатура / единицы / возврат / заметка

---

## Гравитация и окружение

| Параметр | Значение |
|---|---|
| `g` | **11.0 м/с²** (вертикаль, +Y вниз? или -Y? см. `aero.getGravity()`) |

```lua
-- aero API (cc_sable)
local g = aero.getGravity()    -- {x, y, z} — вектор гравитации
local drag = aero.getUniversalDrag()  -- универсальный коэффициент сопротивления
local pressure = aero.getAirPressure(x, y, z)  -- давление в точке
```

---

## Сублевел (сборка)

```lua
-- sublevel API (cc_sable)
local pose = sublevel.getLogicalPose()     -- {position, orientation (quaternion)}
local vel = sublevel.getVelocity()         -- {x, y, z} линейная скорость (м/с)
local linVel = sublevel.getLinearVelocity() -- то же?
local angVel = sublevel.getAngularVelocity() -- {x, y, z} угловая скорость (рад/с)
local com = sublevel.getCenterOfMass()     -- {x, y, z} центр масс (локальные координаты)
local mass = sublevel.getMass()            -- кг
local invMass = sublevel.getInverseMass()  -- 1/м
local inertia = sublevel.getInertiaTensor() -- 3×3 матрица (table of tables)
local invInertia = sublevel.getInverseInertiaTensor()
local uniqueId = sublevel.getUniqueId()    -- строка ID
local name = sublevel.getName()
sublevel.setName("newName")
local inGrid = sublevel.isInPlotGrid()     -- в сетке чертежа?
```

**⚠️ `getAngularVelocity()` низкого качества** — шумит, не используйте для PID без фильтрации.

**⚠️ GPS-трилатерация мертва** — позиция только из `sublevel.getLogicalPose()`.

### Настройки sable

Два файла: `sable-server.toml` (2 параметра) и `sable-common.toml` (14).

**`sable-server.toml` — то, что меняет точность физики:**

| Параметр | По умолчанию | Диапазон | Заметка |
|---|---|---|---|
| `sub_level_substeps_per_tick` | **2** | 1–10 | физика считается 2 раза за тик = 40 Гц |
| `sub_level_storage_pruning` | `false` | — | экспериментальная чистка пустых файлов |

`sub_level_substeps_per_tick = 2` означает, что за один игровой тик (50 мс)
сублевел интегрируется дважды с шагом 25 мс. Для программы это важно:
позиция сублевела, прочитанная через `sublevel.getLogicalPose()`, может
измениться **внутри** одного тика. Если поднять до 10, точность вырастет,
но нагрузка тоже.

**`sable-common.toml`:**

| Параметр | По умолчанию | Заметка |
|---|---|---|
| `sub_level_splitting` | `true` | сборка может распадаться при разрушении |
| `sub_level_splitting_heatmap_steps` | 200 | шагов расчёта развала за тик |
| `sub_level_tracking_range` | **320.0** | блоков до игрока |
| `sub_levels_with_players_cannot_unload` | `true` | |
| `sub_level_remove_min` | −10000.0 | нижняя граница Y |
| `sub_level_remove_max` | 100000.0 | верхняя граница Y |
| `sub_level_velocity_retained_on_load` | **0.9** | 90% скорости при перезагрузке |
| `sub_level_punch_strength_multiplier` | **2.1** | сила удара по сублевелу |
| `sub_level_punch_downward_strength_multiplier` | **0.175** | вертикальная часть |
| `sub_level_punch_cooldown_ticks` | 3 | |
| `disable_udp_pipeline` | `false` | отключить UDP-сеть Sable |
| `attempt_udp_networking` | `true` | |
| `sub_level_saving_log_message` | `true` | |
| `verbose_serialization_logging` | `false` | только для отладки |

Три числа, которые стоит запомнить:

- **`sub_level_tracking_range = 320`** — за этой границей сублевел не
  синхронизируется с игроком. Радар с дальностью больше 320 блоков увидит
  цель, но её физика на клиенте не обновится.
- **`sub_level_velocity_retained_on_load = 0.9`** — при выгрузке и загрузке
  сублевел теряет 10% скорости. Корабль, ушедший за границу и вернувшийся,
  будет медленнее. Для наведения по движущейся цели это скачок.
- **`sub_level_punch_strength_multiplier = 2.1`, downward `0.175`** —
  удар по сублевелу даёт импульс в 2.1 раза сильнее обычного, но
  вертикальная составляющая вниз гасится до 17.5%, чтобы нельзя было
  подпрыгнуть, ударив по земле под лёгким кораблём. Кулдаун — 3 тика.

---

## Тяга (createpropulsion 1.1.5)

### Формула (из декомпиляции)

```
Сила (Н) = baseThrust × fuelThrustPercent / 100 × min(drossel, obstruction) × startupProgress
```

| Параметр | Значение |
|---|---|
| `baseThrust` | **533.333** (конфиг propulsion) |
| `thrustUnitsPerKn` | **1000** (внутренние единицы → кН, но баг: делит на 1000 вместо 1e6) |
| `fuelTankCapacityMb` | 1000 мБ на двигатель |
| `fuelMbPerTick` | 1.0 мБ/тик = **20 мБ/сек** при дросселе 1.0 |
| `obstructionScanLength` | 10 блоков вперёд |
| `nozzleOffsetFromCenter` | **0.45** (плечо силы → крутящий момент) |
| `useAtmosphericPressure` | **false** (тяга НЕ зависит от высоты) |

### Multiblock-бонусы

| Размер | Множитель тяги | Множитель расхода |
|---|---|---|
| 1×1×1 (обычный) | ×1.0 | ×1.0 |
| 2×2×2 | ×1.25 | ×0.6 (дешевле на 40%) |
| 3×3×3 | ×1.5 | ×0.4 (дешевле на 60%) |

### Ion Thruster (FE-питание)

| Параметр | Значение |
|---|---|
| `ionThrusterBaseThrust` | 800.0 PN |
| `ionThrusterEnergyCapacityFe` | 4000 FE |
| `ionThrusterFePerTick` | 40 FE/тик |
| `ionMultiblock2x` | ×1.3 |
| `ionMultiblock3x` | ×1.4 |

### Creative Thruster

| Параметр | Значение |
|---|---|
| `creativeThrusterBaseThrust` | 666.667 кН |
| `creativeThrusterMaxThrust` | 10000 кН |
| 2×2×2 max | 100000 кН |
| 3×3×3 max | 5000000 кН |

---

### CC-периферия: `thruster`

> `peripheral.call("side", "thruster", "method", ...)`

| Метод | Аргументы | Возврат | Единицы | Заметка |
|---|---|---|---|---|
| `setPower(v)` | `v: 0–15` | — | redstone | Эквивалент дросселя |
| `setPowerNormalized(v)` | `v: 0.0–1.0` | — | доля | Удобнее для PID |
| `getPower()` | — | `n: 0.0–1.0` | доля | **Запрошенный** дроссель, не фактическая тяга |
| `getCurrentThrustPN()` | — | `n` | PN (мН) | PN = baseThrust × fuel% × min(drossel, obstruction) × startup |
| `getCurrentThrustKN()` | — | `n` | ⚠️ **Н, не кН** | Баг: делит на 1000 вместо 1e6. `459000/1000 = 459 Н` |
| `getDisplayedThrustPN()` | — | `n` | PN | Целевая/отображаемая тяга |
| `getDisplayedThrustKN()` | — | `n` | ⚠️ Н | То же, баг ×1000 |
| `getAirflowMs()` | — | `n` | м/с | Скорость потока. На месте = 0. Падает тяга при airflow ≈ скорости истечения |
| `getObstruction()` | — | `0–10` | блоков | 0 = полностью перекрыто → тяга 0. ≥3 для номинала |
| `getFuelAmountMb()` | — | `n` | мБ | Текущий уровень топлива |
| `getFuelCapacityMb()` | — | `n` | мБ | Ёмкость бака (1000) |
| `tanks()` | — | `table` | — | Как generic.tanks() |
| `pushFluid(...)` | — | `n` | — | Как generic |
| `pullFluid(...)` | — | `n` | — | Как generic |

**⚠️ Все методы `thruster` имеют `mainThread=true`** — каждый `peripheral.call()` блокирует поток сервера.
**Правило:** опрашивай не чаще 1 раза на 2–3 тика, кешируй в локальные переменные.

### CC-периферия: `ion_thruster`

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `setPower(v)` | 0–15 | — | |
| `setPowerNormalized(v)` | 0.0–1.0 | — | |
| `getPower()` | — | 0.0–1.0 | |
| `getCurrentThrustPN()` | — | PN | |
| `getCurrentThrustKN()` | — | ⚠️ Н | Баг ×1000 |
| `getEnergyAmountFe()` | — | FE | |
| `getEnergyCapacityFe()` | — | FE | 4000 |

### CC-периферия: `vector_thruster`

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `setVector(x, y)` | 2 float | — | Направление тяги в плоскости XZ |
| `setVectorX(v)` | float | — | |
| `setVectorY(v)` | float | — | |
| `getVectorX/Y()` | — | float | Текущее направление |
| `setThrust(v)` | 0–15 | — | |
| `setThrustNormalized(v)` | 0.0–1.0 | — | |
| `getThrust()` | — | 0–15 | |

### CC-периферия: `solid_fuel_thruster`

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `setPower(v)` | 0–15 | — | |
| `getPower()` | — | 0.0–1.0 | |
| `getFuelAmount()` | — | int | мБ |
| `getFuelCapacity()` | — | int | мБ |
| `getBurnTimeRemaining()` | — | int | тиков |
| `isBurning()` | — | boolean | |
| `list()` | — | table | Инвентарь |
| `pushItems(...)` | — | int | |
| `pullItems(...)` | — | int | |

### CC-периферия: `creative_thruster`

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `setThrustConfig(percent)` | 0–1000 | — | Множитель тяги в % |
| `getThrustConfig()` | — | 0–1000 | % |
| `getTargetThrustPN()` | — | PN | |
| `getTargetThrustKN()` | — | ⚠️ Н | Баг ×1000 |

### CC-периферия: `creative_vector_thruster`

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `setThrustOutput(v)` | float | — | PN |
| `clearThrustOutput()` | — | — | Сброс к нормальному |
| `getMaxThrustOutputPn()` | — | float | |
| `isCustomThrustOutputActive()` | — | boolean | |

### CC-периферия: `redstone_transmission`

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `setTransmissionMode(mode)` | string | — | |
| `getTransmissionMode()` | — | string | |
| `setShiftLevel(level)` | int | — | |
| `getShiftLevel()` | — | int | |

### CC-периферия: `stirling_engine`

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `setSpeed(target)` | 0–64 | — | 16 → 4096 SU |
| `setActive(bool)` | bool | — | |
| `getRpm()` | — | int | |

### CC-периферия: `tilt_adapter`

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `setTargetAngle(angle)` | float | — | Целевой угол наклона |
| `getLeftSignal()` | — | float | Сигнал левого сенсора |
| `getRightSignal()` | — | float | Сигнал правого сенсора |

---

## Aeronautics — тяга пропеллеров

> **Без CC-API.** Управление через redstone/kinetic.
> Конфиг: `aeronautics-server.toml` (108 строк, 3 секции).

### `[physics]` — множители тяги

| Параметр | По умолчанию | Заметка |
|---|---|---|
| `propellerBearingThrust` | **0.2** | в 5 раз слабее обычного пропеллера |
| `propellerBearingAirflow` | 0.05 | |
| `woodenPropellerThrust` | 1.0 | |
| `woodenPropellerAirflow` | 0.1 | |
| `andesitePropellerThrust` | 1.0 | |
| `andesitePropellerAirflow` | 0.1 | |
| `smartPropellerThrust` | 1.0 | |
| `smartPropellerAirflow` | 0.1 | |
| `hotAirStrength` | **1.5** | кг подъёма на м³ горячего воздуха |
| `steamStrength` | **1.5** | то же для пара |
| `recoil_magnitude` | 0.2 | отдача картофельной пушки |

**`propellerBearingThrust = 0.2` против `woodenPropellerThrust = 1.0`** —
это в 5 раз. Один и тот же по размеру пропеллер на подшипнике даёт тягу в
5 раз меньше, чем обычный. При расчёте TWR нельзя считать их
эквивалентными.

Воздушный поток (`airflow`) у подшипника тоже в 2 раза ниже (0.05 против
0.1) — это второй, независимый множитель.

### `[blocks]` — баллоны и горелки

| Параметр | По умолчанию |
|---|---|
| `hot_air_burner_max` | **500** |
| `hot_air_burner_max_range` | 80 блоков |
| `steam_vent_hot_air_amount` | **5000** |
| `steam_vent_max_range` | 80 блоков |
| `break_blocks_on_levitite_crystallize` | `true` |

Паровая форсунка даёт **в 10 раз больше** подъёма, чем горелка горячего
воздуха (5000 против 500), но ищет баллон в том же радиусе 80 блоков.

### `[kinetics]` — стресс

| Блок | SU |
|---|---|
| `smart_propeller` | 4.0 |
| `andesite_propeller` | 4.0 |
| `wooden_propeller` | 4.0 |
| `gyroscopic_propeller_bearing` | 2.0 |
| `propeller_bearing` | 2.0 |
| `mounted_potato_cannon` | 2.0 |

Стресс удваивается на каждое удвоение скорости (стандартное правило Create).

### TFMG — топливные свойства

tfmg не имеет CC-API, но использует `SmartFluidTank` → доступны generic-методы:
- `peripheral.call("side", "tanks")` — список баков
- `peripheral.call("side", "pullFluid", name, amount)` — подать топливо
- `peripheral.call("side", "pushFluid", name, amount)` — слить

Разные топлива дают разный `fuelThrustPercent`:
- Обычное: 100% → 533 Н
- Твоё: **~86%** → 459 Н
- Выше % = больше тяги, но возможно больше расхода

---

## Формулы

### ТЯГА (Н)

```
F = baseThrust × fuelThrustPercent / 100 × min(drossel, obstruction) × startupProgress × multiblockMultiplier
```

### ИМПУЛЬС (Н·с) — применяется к сублевелу

```
impulse = thrustPN × timeStep / thrustUnitsPerKn
        = F × timeStep
```

где `timeStep = 1 / (20 × sub_level_substeps_per_tick) = 1/40 = 0.025`

### ТРЕНИЕ/СОПРОТИВЛЕНИЕ

```lua
-- universal drag из aero API
local drag = aero.getUniversalDrag()
-- сопротивление воздуха: F_drag = drag × v² (предположительно, точная формула в aero.getRaw())
```

### TWR (тяговооружённость)

```
TWR = (N_двигателей × F_двигателя × min(drossel, obstruction)) / (mass × g)
```

При drossel=1.0, obstruction=1.0, mass=103.5 кг:
```
TWR = 4 × 459 / (103.5 × 11) = 1836 / 1138.5 = **1.61** ✅
```

### РАСХОД ТОПЛИВА

```
fuel_mb_per_sec = fuelMbPerTick × 20 × N_двигателей × drossel
                = 1.0 × 20 × 4 × drossel = 80 × drossel мБ/сек
```

Бак 72000 мБ → при дросселе 1.0: 72000 / 80 = **900 секунд** (15 минут).

---

## Баги и подводные камни

### ⚠️ getCurrentThrustKN() врёт в 1000 раз

```
getCurrentThrustPN() = 459000 PN (мН)
getCurrentThrustKN() = 459000 / 1000 = 459.0  ← это Н, не кН!
```

**Обход:** `тяга_н = getCurrentThrustPN() / 1000`

### ⚠️ getCurrentThrustKN() возвращает Н вместо кН

История: `thrustUnitsPerKn = 1000` означает "тысяча PN в кН". Но PN = мН, значит в кН — 1e6 PN. Деление на 1000 даёт Н.

### ⚠️ getPower() = запрошенный дроссель, не тяга

`getPower()` возвращает `envelopePower` (0.0–1.0) — это **ввод**, а не выход. Фактическая тяга зависит от `obstruction` и `fuelThrustPercent`.

### ⚠️ getObstruction() < 3 → тяга падает

Скан 10 блоков вперёд. Если `emptyBlocks < 10`:
```
obstructionEfficiency = emptyBlocks / 10
```
При obstruction=0 → тяга 0.

### ⚠️ startupProgress — 10 тиков разгона

При включении двигатель набирает тягу за 10 тиков (0.5 сек). `startupProgress = clamp(0, 1, ticks/10)`.

### ⚠️ mainThread=true на всех методах propulsion

Каждый `peripheral.call()` блокирует поток сервера. 4 двигателя × 5 методов × 20 раз/сек = 400 блокировок/сек.

**Правило:** опрашивай не чаще 1 раза на 2–3 тика.

### ⚠️ sublevel.getAngularVelocity() низкого качества

Шумит. Для PID-стабилизации используй кватернион из `getLogicalPose()` и вычисляй угловую скорость как разность углов за тик.

---

## Конфигурация propulsion (createpropulsion-common.toml)

### thruster
- `baseThrust = 533.333` — тяга при redstone 15 и obstruction=1
- `fuelTankCapacityMb = 1000` — бак
- `fuelMbPerTickAtFullThrottle = 1.0` — расход (20 мБ/сек)
- `obstructionScanLength = 10` — скан вперёд

### multiblockThruster
- `multiblock2xThrustMultiplier = 1.25` — бонус 2×2×2
- `multiblock3xThrustMultiplier = 1.5` — бонус 3×3×3
- `multiblock2xFuelEfficiency = 0.6` — расход ×0.6
- `multiblock3xFuelEfficiency = 0.4` — расход ×0.4

### physics
- `nozzleOffsetFromCenter = 0.45` — плечо силы
- `useAtmosphericPressure = false`
- `thrustUnitsPerKn = 1000.0` — **источник бага ×1000**

---

## Быстрый справочник: единицы

| Единица | Значение |
|---|---|
| 1 PN | 1 мН (милли-ньютон) |
| 1 thrustUnitsPerKn | 1000 PN = 1 Н (не кН!) |
| 1 гравитация | 11 м/с² |
| 1 мБ | 1/1000 ведра (~1 мЛ) |
| 1 тик | 0.05 сек (20 тиков/сек) |
| 1 substep | 0.025 сек (2 substeps/тик) |
| 1 rad/s | угловая скорость |
| 1 rad | угол (≈ 57.3°) |

---

## Сниппеты

### Расчёт TWR
```lua
local thrustPN = peripheral.call("thruster_side", "getCurrentThrustPN")
local thrustN = thrustPN / 1000  -- Н, не кН!
local twr = (4 * thrustN) / (mass * 11.0)
```

### Безопасное чтение тяги (без блокировки сервера)
```lua
local lastRead = 0
function readThrust()
    local now = os.clock()
    if now - lastRead < 0.1 then return currentThrust end  -- не чаще 10 раз/сек
    currentThrust = peripheral.call("thruster_side", "getCurrentThrustPN") / 1000
    lastRead = now
    return currentThrust
end
```

### Расчёт расхода топлива
```lua
-- При дросселе d (0.0-1.0) и N двигателях:
-- расход = 80 * d мБ/сек (для 4 двигателей)
function estFuelLeft(seconds, throttle)
    return fuelMb - 80 * throttle * seconds
end
```
