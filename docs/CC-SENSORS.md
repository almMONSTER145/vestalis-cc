# CC-SENSORS.md — Датчики, радары и навигация

> **Источники:** create_avionics 0.5.2, create_radar 0.4.9.4,
> simulated (fat-jar decomp), cc_sable 1.3.4
> **MT** = mainThread=true

---

## ⚠️ Общие правила

- Все списки (векторы, углы) — в формате Lua-таблицы `List<Double>` → `{x, y, z}`.
- Углы в градусах, если не указано `Rad` (радианы).
- `nil` / `null` → `nil` в Lua.

---

## Gimbal Sensor — гироскопический датчик

> **Мод:** create_avionics | **Периферия:** `GimbalSensorPeripheral`

| Метод | Возврат | Заметка |
|---|---|---|
| `getAngles()` | {x, y, z} | углы Эйлера (градусы) |
| `getAnglesRad()` | {x, y, z} | углы в радианах |
| `getAngularRates()` | {x, y, z} | угловые скорости (°/с) |
| `getAngularRatesRad()` | {x, y, z} | угловые скорости (рад/с) |
| `getGravity()` | {x, y, z} | вектор гравитации |
| `getLinearAcceleration()` | {x, y, z} | линейное ускорение |

**Пример:**
```lua
local sensor = peripheral.find("gimbal_sensor")
local angles = sensor:getAngles()
print("Pitch:", angles[1], "Yaw:", angles[2], "Roll:", angles[3])
local accel = sensor:getLinearAcceleration()
print("Accel:", unpack(accel))
```

---

## Nav Table — навигационный стол

> **Мод:** create_avionics | **Периферия:** `NavTablePeripheral`

| Метод | Возврат | Заметка |
|---|---|---|
| `hasTarget()` | bool | есть цель? |
| `getTargetType()` | string | тип цели |
| `getTargetMetadata()` | table | метаданные цели |
| `getRelativeAngle()` | float | относительный угол (°) |
| `getRelativeAngleRad()` | float | относительный угол (рад) |
| `getBearing()` | double | пеленг на цель (°) |
| `getBearingRad()` | double | пеленг (рад) |
| `getDistanceToTarget()` | double | расстояние до цели |
| `getClosureRate()` | double | скорость сближения |
| `getVerticalOffsetToTarget()` | double | вертикальное смещение |
| `getOrientation()` | {x, y, z} | ориентация |
| `getHeading()` | double | курс (°) |
| `getHeadingRad()` | double | курс (рад) |

---

## Altitude Sensor — датчик высоты

> **Мод:** create_avionics / simulated | **Периферия:** `AltitudeSensorPeripheral`

| Метод | Возврат | Заметка |
|---|---|---|
| `getHeight()` | float | высота (блоки) |
| `getAirPressure()` | double | давление воздуха |
| `getVerticalSpeed()` | double | вертикальная скорость |

---

## Velocity Sensor — датчик скорости

> **Мод:** create_avionics / simulated | **Периферия:** `VelocitySensorPeripheral`

| Метод | Возврат | Заметка |
|---|---|---|
| `getVelocity()` | float | скорость |
| `getAxis()` | string | ось измерения |

---

## Laser Pointer — лазерный указатель

> **Мод:** create_avionics | **Периферия:** `LaserPointerPeripheral`

| Метод | Возврат | Заметка |
|---|---|---|
| `getAxis()` | string | ось |
| `isFiring()` | bool | стреляет? |
| `getPower()` | int | мощность |
| `getRange()` | double | дальность |
| `getColor()` | int | цвет |
| `isRainbow()` | bool | радуга? |
| `setColor(color)` | int | — |
| `setRainbow(rainbow)` | bool | — |

---

## Laser Sensor — лазерный датчик

> **Мод:** create_avionics | **Периферия:** `LaserSensorPeripheral`

| Метод | Возврат | Заметка |
|---|---|---|
| `getPower()` | int | мощность |
| `getClosestHitDistance()` | double? | расстояние до ближайшего попадания (nil если нет) |

---

## Optical Sensor — оптический датчик (simulated)

> **Мод:** simulated | **Периферия:** `OpticalSensorPeripheral`

| Метод | Возврат | Заметка |
|---|---|---|
| `hasHit()` | bool | есть попадание? |
| `getDistance()` | float | расстояние до попадания |
| `getBlock()` | string | блок на линии |
| `getRange()` | float | текущий радиус |
| `setRange(blocks)` | int | — |

---

## Create Radar — радары

> **Мод:** create_radar 0.4.9.4

> ⚠️ **У этих шести периферий нет имени типа, по которому их находит
> `peripheral.find`.** Байткод `CCCompatRegister.registerPeripherals`
> регистрирует все шесть через `ComputerCraftAPI.registerGenericSource`, а не
> через реестр типов, и ни один из шести классов не переопределяет `getType()`.
> У каждого есть только `id()`:
>
> | Класс | `id()` (байткод) |
> |---|---|
> | `RadarBearingPeripheral` | `create_radar:radar` |
> | `PlaneRadarPeripheral` | `create_radar:plane_radar` |
> | `PitchControllerPeripheral` | `create_radar:pitch_controller` |
> | `YawControllerPeripheral` | `create_radar:yaw_controller` |
> | `FireControllerPeripheral` | `create_radar:fire_controller` |
> | `MonitorPeripheral` | `create_radar:monitor` |
>
> `id()` — это не имя периферии в Lua. Имя типа generic-периферии CC строит
> из registry name блока, с префиксом мода: у `create:deployer` это
> `create:deployer` (подтверждено логом `test_results_poligon.txt:1`), у
> радарной опоры — `create_radar:radar_bearing`. Короткие имена `radar`,
> `radar_bearing`, `plane_radar` в `peripheral.find` не работают: проверено на
> Surv10, `peripheral.find("radar")` и `peripheral.find("radar_bearing")` не
> находят ничего (`temp_tests/t10_radar.lua:49`, поле `radar=` во всех логах
> T31–T35). find с полным именем `create_radar:radar_bearing` не проверялся.
>
> **Единственный надёжный способ их найти — по набору методов.** Так делают
> все рабочие программы, от `t10_radar.lua` до `t35_track.lua`:
>
> ```lua
> local function findByMethods(required)
>     for _, n in ipairs(peripheral.getNames()) do
>         local has = {}
>         for _, m in ipairs(peripheral.getMethods(n) or {}) do has[m] = true end
>         local ok = true
>         for _, m in ipairs(required) do
>             if not has[m] then ok = false break end
>         end
>         if ok then return n, peripheral.wrap(n) end
>     end
>     return nil
> end
>
> -- радарная опора: getDishCount есть только у неё
> local radarName, radar = findByMethods({"getTracks", "getDishCount"})
> -- контроллер угла: setAngle + stopAuto, но getDishCount быть не должно
> ```
>
> Для `pitch_controller` и `yaw_controller` сигнатуры методов одинаковы
> (`setAngle`, `getAngle`, `stopAuto`), различить их по методам нельзя —
> обходите все найденные и сверяйте текущий угол с ожидаемым.

### PlaneRadar — бортовой радар

> **Периферия:** `PlaneRadarPeripheral`

| Метод | Возврат | Заметка |
|---|---|---|
| `getTracks()` | {table} | список целей |
| `getPosition()` | {string → double} | позиция радара |
| `getRange()` | double | дальность сканирования |

Каждый трек: `{position: {x, y, z}, velocity: {x, y, z}, category, id, scannedTime, entityType}`

### RadarBearing — радиолокационная опора

> **Периферия:** `RadarBearingPeripheral`

| Метод | Возврат | Заметка |
|---|---|---|
| `getTracks()` | {table} | список целей |
| `getPosition()` | {string → double} | позиция |
| `getRotation()` | double | угол поворота dishes |
| `getRotationSpeed()` | double | скорость поворота |
| `getRange()` | double | дальность |
| `getDishCount()` | int | кол-во dish-антенн |

> ⚠️ **В 0.4.9.4 `getPosition()` всё ещё сломан на RadarBearing.** Параметр
> объявлен как `StationaryRadarBlockEntity`, а не `RadarBearingBlockEntity` —
> копи-паст из 0.4.4 остался. На радарной опоре метод возвращает `nil` или
> падает. В `PlaneRadarPeripheral` всё в порядке: там параметр
> `StationaryRadarBlockEntity` корректен.
>
> На практике это не мешает: позицию опоры можно взять один раз через
> поиск по методам (см. начало раздела «Create Radar») и вызвать
> `getPosition()`, а если нужна позиция самого блока — она известна из
> постройки. Проверено на 0.4.4 (CreateYans6).
>
> ⚠️ **В 0.4.9.4 (Surv10) `getPosition()` на RadarBearing всё ещё сломан**
> (см. предупреждение выше).
>
> Остальные пять методов в обеих версиях совпадают по сигнатурам. Полная
> таблица различий — `_tools/sigs-surv10.txt` против `_tools/sigs-yans6.txt`,
> сравнение: `_tools/diff-sigs.sh`.

### PitchController — контроллер угла возвышения

> **Периферия:** `PitchControllerPeripheral`

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `setAngle(angle)` | double | — | угол возвышения |
| `getAngle()` | — | double | текущий угол |
| `stopAuto()` | — | — | остановить авто-следование |

### YawController — контроллер курса

> **Периферия:** `YawControllerPeripheral`
>
> ⚠️ **В 0.4.9.4 `stopAuto()` принимает `AutoPitchControllerBlockEntity` вместо
> `AutoYawControllerBlockEntity`** — явный копи-паст. На самом контроллере курса
> метод работает (CC GenericPeripheral передаёт первый блок через
> `peripheral.wrap`), но сигнатура в сигнатурах не совпадает.

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `setAngle(angle)` | double | — | курс |
| `getAngle()` | — | double | текущий курс |
| `stopAuto()` | — | — | остановить авто-следование |

### FireController — контроллер стрельбы

> **Периферия:** `FireControllerPeripheral`
> **Мод:** create_radar 0.4.9.4

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `isPowered()` | — | bool | включён? |
| `fireOn()` | — | — | включить |
| `fireOff()` | — | — | выключить |
| `setPowered(on)` | bool | — | |
| `keepFiring()` | — | — | непрерывная стрельба |

Все пять — тонкие обёртки над `FireControllerBlockEntity.setPowered`, кроме
`isPowered` (читает поле). Никакой наводки они не делают.

Что важно для программы:

- **`keepFiring()` надо повторять каждые ≤10 тиков.** `FAILSAFE_TICKS = 10`:
  если с последней команды прошло больше 10 тиков, контроллер сам
  выключается.
- **Без репитера сверху** включённый контроллер даёт сигнал 15 на моунт
  постоянно, и автопушка стреляет с периодом 4 тика (5 выстр/с).
- **С репитером сверху** сигнал держится 1 тик из `2×delay` (2–8), то есть
  темп падает до 0.6–2.5 выстр/с.
- **Точный темп задаёт сила сигнала** с блока перед моунтом:
  `FIRE_RATES = {120,80,60,48,40,30,24,20,15,12,10,8,6,5,4}` тиков.
  Периферия этим не управляет — только редстоун.
- **Наводку эти методы не включают.** `fireOn()` стреляет туда, куда
  смотрят контроллеры yaw/pitch. Для автонаведения нужны
  `AutoYawController`/`AutoPitchController` с треком, и тогда мод сам
  считает лид (`CannonLead`) и сам вызывает `setPowered`. Смешивать оба
  пути в одной пушке не стоит: `WeaponFiringControl` каждый тик вызывает
  `stopFireCannon()`, если его условия не выполнены, и погасит ваш
  `fireOn()`.

Подробности расчёта — `AUTOCANNON.md` → раздел 4.

### Monitor — монитор радарной станции

> **Периферия:** `MonitorPeripheral`

| Метод | Возврат | Заметка |
|---|---|---|
| `getSelectedTrackId()` | string | ID выбранного трека |
| `getTracks()` | {table} | список треков |
| `getSelectedTrack()` | table | выбранный трек |

---

## Simulated Peripherals — датчики simulated

> **Мод:** simulated (из fat-jar decomp, 905 классов)

### AltitudeSensorPeripheral

| Метод | Возврат | Заметка |
|---|---|---|
| `getHeight()` | float | высота |
| `getAirPressure()` | double | давление |

### GimbalSensorPeripheral

| Метод | Возврат | Заметка |
|---|---|---|
| `getAngles()` | {x, y, z} | углы |
| `getAnglesRad()` | {x, y, z} | радианы |

### NavTablePeripheral

| Метод | Возврат | Заметка |
|---|---|---|
| `getRelativeAngle()` | float | относительный угол |
| `getRelativeAngleRad()` | float | радианы |

### VelocitySensorPeripheral

| Метод | Возврат | Заметка |
|---|---|---|
| `getVelocity()` | float | скорость |

### SwivelBearingPeripheral

| Метод | Возврат | Заметка |
|---|---|---|
| `getTargetAngle()` | double | целевой угол |
| `getTargetAngleRad()` | double | радианы |

### TorsionSpringPeripheral

| Метод | Возврат | Заметка |
|---|---|---|
| `setLimit(limit)` | int | — |
| `getAngle()` | float | угол |
| `getAngleRad()` | double | радианы |
| `getLimit()` | int | лимит |
| `isRunning()` | bool | работает? |

### OpticalSensorPeripheral

| Метод | Возврат | Заметка |
|---|---|---|
| `hasHit()` | bool | попадание |
| `getDistance()` | float | расстояние |
| `getBlock()` | string | блок |
| `getRange()` | float | радиус |
| `setRange(blocks)` | int | — |

### DirectionalLinkPeripheral

| Метод | Возврат | Заметка |
|---|---|---|
| `getClosestAngle()` | double | ближайший угол |
| `getClosestAngleRad()` | double | радианы |

### DockingConnectorPeripheral

| Метод | Возврат | Заметка |
|---|---|---|
| `getConnectedName()` | string | имя подключённого |

### ModulatingLinkPeripheral

| Метод | Возврат | Заметка |
|---|---|---|
| `getClosestDistance()` | double | ближайшая дистанция |

### NamePlatePeripheral

| Метод | Возврат | Заметка |
|---|---|---|
| `setName(name)` | string | — |
| `getName()` | — | string |

### LinkedTypewriterPeripheral

| Метод | Возврат | Заметка |
|---|---|---|
| `getPressedKeyCodes()` | {int} | нажатые коды клавиш |

---

## Drive-by-Wire / Connected — управление

> **Мод:** simulated / drivebywire (нет в txt, но есть в fat-jar)

### DockingConnectorWiredElement

> wired-элемент для подключения по проводной сети

| Метод | Возврат | Заметка |
|---|---|---|
| `getConnectedName()` | string | имя подключённого |

---

## Gyroscopic Propeller Bearing — стабилизация

> **Мод:** create_avionics | **Периферия:** `GyroscopicPropellerBearingPeripheral`

| Метод | Возврат | Заметка |
|---|---|---|
| `getBlockNormal()` | {x, y, z} | нормаль блока |
| `getTiltAngle()` | double | угол наклона |
| `getStabilizationStrength()` | double | сила стабилизации |
| `setManualTarget(target)` | table | — |
| `clearManualTarget()` | — | — |
| `getManualTarget()` | {x, y, z} | текущая цель |

---

## Аналоговая передача (Analog Transmission)

> **Мод:** create_avionics | **Периферия:** `AnalogTransmissionPeripheral`

| Метод | Возврат | Заметка |
|---|---|---|
| `getSignal()` | int | сигнал 0–15 |
| `setSignal(signal)` | int | — |
| `releaseSignal()` | — | сбросить |
| `isExternallyControlled()` | bool | внешнее управление? |
| `getRotationModifier()` | double | модификатор поворота |
| `getOutputSpeed()` | double | выходная скорость |
| `getOutputTheoreticalSpeed()` | double | теоретическая скорость |
| `getOutputStressImpact()` | double | стресс-влияние |
| `isOversaturated()` | bool | перегружена? |
| `getAxis()` | string | ось |

---

## Vista — видоискатель и волновые врата

> **Мод:** vista 1.21.1-5.5.3. 2 периферии, 10 методов.
> Обе — **без MT**: все методы дешёвые.

### ViewFinder — видоискатель

> **Периферия:** `view_finder`

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `getYaw()` | — | float | текущий курс |
| `setYaw(deg)` | double | — | |
| `getPitch()` | — | float | текущее возвышение |
| `setPitch(deg)` | double | — | |
| `getZoom()` | — | int | кратность |
| `setZoom(level)` | int | — | |
| `isLocked()` | — | bool | зафиксирован? |
| `setLocked(locked)` | boolean | — | |

Это **не** камера и не радар: `ViewFinder` только двигает оптику. Картинку
программа не получает — CC не умеет читать изображение с этого блока.
Полезен как дешёвая «голова» для наведения, если нужен угол, но нет
радара.

Сеттеры принимают `double`, геттеры возвращают `float` — обратное чтение
после `setYaw(90.5)` даст `90.5` (во `float` влезает), но после
`setYaw(90.123456789)` — уже усечённое значение. Для точного наведения
использовать радар, не видоискатель.

### WaveGate — волновые врата

> **Периферия:** `wave_gate`

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `getUrl()` | — | string | текущий адрес |
| `setUrl(url)` | string | — | задать адрес |

Два метода. `setUrl` не проверяет доступность адреса и не возвращает
признак успеха — только пишет строку в блок.

---

## Bits and Bobs — фара

> **Мод:** bits_n_bobs 2.2.9. 1 периферия, 1 метод.

### Headlamp

> **Периферия:** `Create_Bits_N_Bobs_Headlamp`

| Метод | Аргументы | Возврат | MT |
|---|---|---|---|
| `setLamp(context, x, y, on)` | ILuaContext, int, int, boolean | — | — |

Метод необычный: **первым аргументом идёт `ILuaContext`**, потому что это
ручная реализация `IPeripheral`, а не `@LuaFunction`. CC подставляет
контекст сама, поэтому из Lua передаются **три** аргумента:

```lua
local lamp = peripheral.find("Create_Bits_N_Bobs_Headlamp")
lamp.setLamp(x, y, true)
```

`x` и `y` — **не цвет и не яркость, а смещение в сетке ламп**. Байткод:

```
range = BnbConfigs.server().HEADLAMP_CC_BLOCK_RANGE     // дефолт 32, диапазон 1..128
lo = 3 - range*2                                        // при 32 -> -61
hi = range*2                                            // при 32 -> 64
если x или y вне [lo, hi] -> LuaException
```

Сам текст ошибки в конфиге мода: *«Lamp coordinates must be within
[3 - blockRange * 2, blockRange * 2]»*.

Смысл координат:

```
бит 0 числа x  -> какой блок по оси «вправо» от фары
бит 0 числа y  -> какой блок по оси «вверх»
x >> 1, y >> 1 -> смещение по этой оси
```

Логика выбора цели в `getTargetPosForOffset`:

- если **оба** `x>>1` и `y>>1` равны нулю — берётся позиция самой фары;
- иначе — `pos.relative(clockwise, x>>1).relative(up, y>>1)`.

Итог: `setLamp(0, 0, true)` включает саму фару, `setLamp(2, 0, true)` —
соседнюю справа (в системе координат блока, а не мира). `on` — последний
аргумент, включает или выключает выбранную лампу.

Смысл бита 0 (`x & 1`, `y & 1`) из байткода не восстанавливается
однозначно: он читается, но в `getTargetPosForOffset` не передаётся —
уходит в `queueMaskChange(level, pos, bitX, bitY, on)`. Скорее всего это
выбор конкретной лампы **внутри** мультиблочной фары. Проверять в игре.

---

## Create Ore Excavation — поиск руд черепахой

> **Мод:** createoreexcavation 1.21-1.6.8. 1 периферия, 2 метода.
> **Это периферия черепахи, а не блока.** Работает только на turtle.

### OreVeinFinder

> **Периферия:** `coe_vein_finder`

| Метод | Возврат | Заметка |
|---|---|---|
| `search()` | `MethodResult` | ищет жилу под черепахой |
| `getCooldown()` | `MethodResult` | остаток кулдауна |

Условия из `VeinFinderCommand.execute()`:

```
1. gameTime - lastSearch >= Config.veinFinderCd   иначе "Ore Vein Finder on cooldown"
2. блок ПОД черепахой должен быть полным (isCollisionShapeFullBlock),
   иначе "Ore Vein Finder requires a full block below the turtle"
3. если черепахе нужно топливо и его < 5 -> "Out of fuel"
4. списывается 5 единиц топлива
```

Кулдаун по умолчанию — **100 тиков** (5 секунд), диапазон 10–1000.
`veinFinderNear = 1` (точность «Found traces of…»), `veinFinderFar = 25`
(радиус в чанках для дальней разведки).

`search()` возвращает `MethodResult`, то есть в Lua — либо значение, либо
`nil, строка_ошибки`. Все три текста ошибок выше приходят **вторым**
значением, а не исключением:

```lua
local found, err = peripheral.find("coe_vein_finder"):search()
if not found then
    print("не вышло:", err)   -- "Ore Vein Finder on cooldown" и т.п.
end
```

При успехе возвращается список: `[true, "<recipe id>", <размер жилы>]` —
первый элемент признак наличия жилы в чанке, дальше ID рецепта и объём.

---

## Сниппеты

### Мониторинг гироскопа

```lua
local gimbal = peripheral.find("gimbal_sensor")
while true do
    local angles = gimbal:getAngles()
    local rates = gimbal:getAngularRates()
    print(string.format("P:%.1f Y:%.1f R:%.1f | dP:%.1f dY:%.1f dR:%.1f",
        angles[1], angles[2], angles[3],
        rates[1], rates[2], rates[3]))
    os.sleep(0.25)
end
```

### Навигация к цели

```lua
local nav = peripheral.find("nav_table")
while true do
    if nav:hasTarget() then
        print("Bearing:", nav:getBearing(), "Dist:", nav:getDistanceToTarget())
        print("Closure rate:", nav:getClosureRate())
    end
    os.sleep(1)
end
```

### Радар — сканирование

```lua
-- generic-периферии create_radar ищутся по методам, не по имени:
-- см. начало раздела «Create Radar»
local radar
for _, n in ipairs(peripheral.getNames()) do
    local has = {}
    for _, m in ipairs(peripheral.getMethods(n) or {}) do has[m] = true end
    if has["getTracks"] then radar = peripheral.wrap(n) break end
end
assert(radar, "no create_radar peripheral found")

while true do
    local tracks = radar:getTracks()
    print("Targets:", #tracks)
    for i, track in ipairs(tracks) do
        local pos = track.position or {}
        print(i, track.id or "",
            track.category or "",
            pos.x or 0, pos.y or 0, pos.z or 0)
    end
    os.sleep(2)
end
```

### Оптический датчик

```lua
local sensor = peripheral.find("optical_sensor")
sensor:setRange(32)
while true do
    if sensor:hasHit() then
        print("Hit at", sensor:getDistance(), "blocks —", sensor:getBlock())
    end
    os.sleep(0.5)
end
```

### Gyroscopic стабилизация

```lua
local bearing = peripheral.find("gyroscopic_propeller_bearing")
-- установить цель стабилизации
bearing:setManualTarget({0, 0, 0})
print("Tilt:", bearing:getTiltAngle())
print("Stab strength:", bearing:getStabilizationStrength())
```

### Аналоговая передача

```lua
local tx = peripheral.find("analog_transmission")
tx:setSignal(10)
print("Signal:", tx:getSignal())
print("Oversaturated:", tx:isOversaturated())
```
