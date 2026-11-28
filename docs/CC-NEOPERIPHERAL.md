# CC-NEOPERIPHERAL.md — Периферии мода neoperipheral

> **Мод:** neoperipheral 1.4ve (`neoperipheral-1.4ve.jar`)
> **Источник:** байткод (`javap -p -v -c -constants`), выгрузка —
> `_tools/sigs-yans6.txt`, раздел `== MOD neoperipheral-1.4ve.jar`
> **Проверено:** все 21 класс периферий, 144 Lua-метода. Сверка числа
> `@LuaFunction` в каждом классе с числом строк в выгрузке — совпадает.
> **MT** = `mainThread=true`: вызов уходит в поток сервера, блокирует его.

---

## ⚠️ Зачем этот файл

`neoperipheral` — единственный мод, дающий CC-периферии для **пушек
CreateBigCannons**, **закрылков, jet, dynamic motor** (мод synaxis),
**физики сублевелов** (sable) и собственных **радаров/NFC/сокетов**.

Важно: **этого мода нет в Surv10** (серверная сборка). Он есть только в
CreateYans6 (тестовый инстанс). Если пушкой на сервере управляют через CC —
значит, там используется другой путь (`create_radar` → `FireController`).

---

## Список периферий

Имя типа — то, что видит Lua в `peripheral.getType()`. Доп. типы работают
через `peripheral.find()`.

| Тип | Класс | Доп. типы | Lua-методов |
|---|---|---|---|
| `cannon_mount` | `CannonMountPeripheral` | `neo_cannon_mount`, `neo_mount` | 13 |
| `fixed_mount` | `FixedCannonMountPeripheral` | `neo_fixed_mount`, `neo_mount` | 13 |
| `compact_mount` | `CompactCannonMountPeripheral` | `neo_compact_mount`, `neo_mount` | 11 |
| `compact_flap` | `CompactFlapPeripheral` | — | 7 |
| `synaxis_jet` | `JetPeripheral` | — | 8 |
| `synaxis_dynamic_motor` | `DynamicMotorPeripheral` | — | 15 |
| `synaxis_anchor` | `AnchorPeripheral` | — | 8 |
| `synaxis_camera` | `CameraPeripheral` | — | 9 |
| `synaxis_kinetic_resistor` | `KineticResistorPeripheral` | — | 3 |
| `neo_sable_engine` | `SableEnginePeripheral` | — | 14 |
| `neo_radar` | `RadarPeripheral` | — | 3 |
| `neo_entity_radar` | `EntityRadarPeripheral` | — | 3 |
| `neo_triangle_radar` | `TriangleRadarPeripheral` | — | 2 |
| `neo_nfc_master` | `NfcMasterPeripheral` | — | 6 |
| `neo_socket` | `SocketPeripheral` | — | 4 |
| `neo_crypto` | `CryptoPeripheral` | — | 0 |
| `neo_modem` | `ModemPeripheral` | — | 0 |
| `linked_controller_hub` | `LinkedControllerHubPeripheral` | `controller_hub` | 4 |

> ⚠️ `neo_sable_engine`, а не `sable_engine`. Тип задан строкой в
> `getType()`, и там именно `neo_`.
>
> `NfcReaderPeripheral`, `CryptoPeripheral`, `ModemPeripheral` **не имеют
> `@LuaFunction` вовсе** — их API строится иначе (через `IPeripheral`
> напрямую), и в Lua они ведут себя не как остальные. Проверять в игре.

---

## Пушки (CBC)

### Общие методы

| Метод | Возврат | MT | cannon_mount | fixed_mount | compact_mount |
|---|---|---|---|---|---|
| `assemble()` | bool | **MT** | ✓ | ✓ | ✓ |
| `disassemble()` | bool | **MT** | ✓ | ✓ | ✓ |
| `fire()` | — | **MT** | ✓ | ✓ | ✓ |
| `isRunning()` | bool | — | ✓ | ✓ | ✓ |
| `getYaw()` | double | — | ✓ | ✓ | — |
| `setYaw(y)` | — | **MT** | ✓ | ✓ | — |
| `getPitch()` | double | — | ✓ | ✓ | ✓ |
| `setPitch(p)` | — | **MT** | ✓ | ✓ | ✓ |
| `getX()` / `getY()` / `getZ()` | int | **MT** | ✓ | ✓ | ✓ |
| `getDirection()` | string | **MT** | ✓ | ✓ | ✓ |

> **`compact_mount` действительно без yaw.** У него 11 методов: нет
> `getYaw`/`setYaw`. Поворот только по pitch.

> **Читающие методы не блокируют поток.** `isRunning`, `getYaw`,
> `getPitch` помечены как обычные (`--`), а `getX/getY/getZ/getDirection`
> — как MT. Это странно, но так в байткоде. Практический вывод: `getYaw` и
> `getPitch` можно опрашивать каждый тик, а `getX/getY/getZ` — лучше один
> раз при старте.

### Поведение `fire()`

Байткод, по порядку:

```
1. mount.getContraption() == null
       -> LuaException("Cannon is not assembled")
2. level instanceof ServerLevel == false
       -> LuaException("Cannot fire")
3. callLimiter.tryCall(server.getTickCount()) == false
       -> return            (молча, без ошибки)
4. contraption instanceof MountedAutocannonContraption
       -> setNeoperipheral$cc_call(true)      // помечает вызов как CC
5. FireShot(serverLevel, contraption)
```

Шаг 4 важен: мод помечает вызов флагом `cc_call`, чтобы CBC не считал это
выстрелом игрока. Без этого автострельба, вероятно, не работала бы.

### Поведение `assemble()`

```
1. mount.isRunning() == true          -> return false   (уже собрана)
2. Assemble() бросает исключение      -> LuaException("Failed assemble.")
3. return true
```

Байткод подтверждает: возврат `false` — это нормальный «уже собрана», а не
ошибка.

### Поведение `disassemble()`

```
1. mount.isRunning() == false         -> return false
2. disassemble()                      -> return true
```

### Лимит вызовов `fire()`

`RingCallLimiter(maxCalls, window)`, создаётся из конфига:

```java
new RingCallLimiter(Config._CHEAT_CANNON_MAX_FIRE_RATE,
                    Config._CHEAT_CANNON_RATE_WINDOW)
```

Логика `tryCall(tick)`:

```
пока в голове кольца запись старше window тиков — вытеснить её
если занято >= maxCalls  ->  false
иначе записать текущий тик, true
```

То есть **не «14 в секунду», а «не более 14 за любые 20 тиков»** —
скользящее окно, а не фиксированный бакет.

Значения по умолчанию (`config/neoperipheral-common.toml`, совпадает с
байткодом `Config`):

```toml
[cbc.cheat_cannon]
    enable = true
    max_fire_rate = 14     # Range: > 1
    rate_window = 20       # Range: > 1
```

При `enable = false` лимитер не создаётся (поле остаётся `null`) —
ограничения нет.

> ⚠️ Превышение лимита **не даёт ошибку**. `fire()` просто возвращает
> управление. В Lua это неотличимо от успешного выстрела.

---

## Synaxis

### `compact_flap` — закрылок

| Метод | Аргументы | Возврат | MT |
|---|---|---|---|
| `setAngle(a)` | double | — | MT |
| `getAngle()` | — | double | MT |
| `setTilt(t)` | double | — | MT |
| `getTilt()` | — | double | MT |
| `assemble()` | — | — | MT |
| `disassemble()` | — | — | MT |

`collect()` у `compact_flap` **нет вообще** — только шесть методов выше.
Пользоваться `getAngle()` / `getTilt()`.

### `synaxis_jet` — реактивный двигатель

| Метод | Аргументы | Возврат | MT |
|---|---|---|---|
| `setTrust(v)` | double | — | MT |
| `getTrust()` | — | double | MT |
| `setHorizontalAngle(a)` | double | — | MT |
| `getHorizontalAngle()` | — | double | MT |
| `setVerticalAngle(a)` | double | — | MT |
| `getVerticalAngle()` | — | double | MT |
| `collect()` | — | table | MT |

`collect()` возвращает `{ thrust, horizontalAngle, verticalAngle }`.

> ⚠️ В Lua метод называется **`setTrust`**, через `u`. Это не опечатка в
> документации, а имя в байткоде. `setThrust` вызовет ошибку «attempt to
> call nil».

### `synaxis_dynamic_motor` — мотор со встроенным PID

| Метод | Аргументы | Возврат | MT |
|---|---|---|---|
| `setGainP(v)` | double | — | MT |
| `setGainI(v)` | double | — | MT |
| `setGainD(v)` | double | — | MT |
| `setPID(p, i, d)` | double×3 | — | MT |
| `getGainP()` / `getGainI()` / `getGainD()` | — | double | MT |
| `setTarget(v)` | double | — | MT |
| `GetTarget()` | — | double | MT |
| `setMode(on)` | boolean | — | MT |
| `getMode()` | — | boolean | MT |
| `setGravityCompensation(on)` | boolean | — | MT |
| `getGravityCompensation()` | — | boolean | MT |
| `collect()` | — | table | MT |

> ⚠️ `GetTarget()` — с большой `G`. Остальные геттеры с маленькой.
> Это байткод, не опечатка.

Встроенный PID означает, что внешний `pid.lua` из cc_sable не нужен:
мотор сам держит целевое значение, а скрипт только задаёт уставку.

### `synaxis_anchor` — якорь

| Метод | Аргументы | Возврат | MT |
|---|---|---|---|
| `setAirResistance(v)` | double | — | — |
| `getAirResistance()` | — | double | MT |
| `setExtraGravity(v)` | double | — | MT |
| `getExtraGravity()` | — | double | MT |
| `setRotationalResistance(v)` | double | — | MT |
| `getRotationalResistance()` | — | double | MT |
| `collect()` | — | table | MT |

`collect()` возвращает `{ air_resistance, extra_gravity, rotational_resistance }`
(имена с подчёркиваниями, в отличие от jet).

### `synaxis_camera` — камера

| Метод | Возврат | MT |
|---|---|---|
| `getPitch()` | double | **MT** |
| `getYaw()` | double | **MT** |
| `getDistance()` | double | **MT** |
| `isRayEnabled()` | boolean | **MT** |
| `setRayEnabled(on)` | — | **MT** |
| `rayRange()` | double | **MT** |
| `setRayRange(v)` | — | **MT** |
| `collect()` | table | **MT** |

`collect()` возвращает `{ yaw, pitch, distance, rayEnabled, rayRange }`.

> ⚠️ Геттер дальности называется `rayRange()`, а сеттер —
> `setRayRange(v)`. Префикса `get` нет.
>
> **Все методы камеры блокируют поток сервера.** Опрашивать не чаще
> нескольких раз в секунду.

### `synaxis_kinetic_resistor` — кинетическое сопротивление

| Метод | Аргументы | Возврат | MT |
|---|---|---|---|
| `getRatio()` | — | double | MT |
| `setRatio(v)` | double | — | MT |

`collect()` у `synaxis_kinetic_resistor` **нет** — только эти два метода.

---

## `neo_sable_engine` — физика сублевела

| Метод | Возврат | MT |
|---|---|---|
| `getUUID()` | string | — |
| `isOnSubLevel()` | bool | — |
| `getName()` | string | — |
| `getMass()` | double | — |
| `getPosition()` | {x, y, z} | — |
| `getOrientation()` | {x, y, z} | — |
| `getLinearVelocity()` | {x, y, z} | — |
| `getAngularVelocity()` | {x, y, z} | — |
| `getCenterOfMass()` | {x, y, z} | — |
| `applyLinearImpulse(x, y, z)` | MethodResult | — |
| `applyAngularImpulse(x, y, z)` | MethodResult | — |
| `applyImpulseAtPoint(px,py,pz, ix,iy,iz)` | MethodResult | — |
| `applyImpulseAtRelativePoint(px,py,pz, ix,iy,iz)` | MethodResult | — |

> **Ни один метод не помечен MT.** Это значит, что импульсы применяются
> не в потоке сервера. Для физики это подозрительно — если импульс теряется,
> причина может быть здесь. Проверять в игре.

Лимит из конфига:

```toml
[sable_engine]
    enable = true
    max_rate = 19          # Range: > 1
    rate_window = 20       # Range: > 1
```

Импульс — это `масса × Δv`. Чтобы придать 1000 кг скорости 0.5 бл/тик,
нужен импульс 500 по нужной оси.

```lua
local engine = peripheral.find("neo_sable_engine")
if engine and engine:isOnSubLevel() then
    local m = engine:getMass()
    engine:applyLinearImpulse(0, m * 0.5, 0)
end
```

---

## Радары neoperipheral

Все три возвращают `TableArray` — массив таблиц (в Lua обычный список).

### `neo_radar` — сублевелы

| Метод | Аргументы | Возврат |
|---|---|---|
| `isCreative()` | — | bool |
| `scanForSubLevels(args)` | optInt, optInt, optBoolean | table |

Аргументы: `range` (по умолчанию 16, ограничен `radar_range_limit`),
`?` (второй optInt, тоже 16), третий `optBoolean` (по умолчанию `true`).

Поля результата: `id`, `name`, `x`, `y`, `z`, `distance`,
`q_w`, `q_x`, `q_y`, `q_z` (кватернион ориентации).

### `neo_entity_radar` — сущности и игроки

| Метод | Аргументы | Возврат | MT |
|---|---|---|---|
| `scanForEntities(args)` | optInt | table | — |
| `scanForPlayers(args)` | optInt | table | **MT** |

`scanForEntities` → поля `id`, `type`, `x`, `y`, `z`, `health`, `max`.
`scanForPlayers` → поля `username`, `x`, `y`, `z`, `health`, `max`.

> ⚠️ `scanForEntities` **не MT**, а `scanForPlayers` — **MT**. Разница
> важна: второй блокирует сервер, первый нет.

### `neo_triangle_radar`

| Метод | Возврат | MT |
|---|---|---|
| `scanForSubLevels()` | MethodResult | **MT** |

Аргументов нет, в отличие от `neo_radar`.

Конфиг:

```toml
radar_range_limit = 2048
radar_default_range = 1024

[entity_radar]
    entity_range_limit = 2048
    player_range_limit = 1024
    show_player_names = true
```

---

## NFC, сокет, крипто, модем

### `neo_nfc_master`

| Метод | Аргументы | Возврат | MT |
|---|---|---|---|
| `hashCard()` | — | bool | MT |
| `getLabel()` | — | string | MT |
| `setLabel(s)` | string | — | MT |
| `flash(args)` | IArguments | bool | MT |
| `read()` | — | MethodResult | MT |

### `neo_socket` — слоты под модули

| Метод | Аргументы | Возврат |
|---|---|---|
| `findModule(type)` | string | MethodResult |
| `hashModule(slot)` | int | bool |
| `getModule(slot)` | int | MethodResult |

Модуль `RadarModule` внутри сокета добавляет свои методы:
`isCreative()`, `scanForSubLevels(args)`, `getType()`.

### `neo_crypto`, `neo_modem`, `neo_nfc_reader`

`@LuaFunction` в этих классах **нет**. Методы объявлены через
`IPeripheral` напрямую, поэтому в выгрузку сигнатур они не попадают.
Если нужны — читать `javap -p` по классу, а не по аннотациям.

---

## Linked Controller Hub

| Метод | Аргументы | Возврат |
|---|---|---|
| `getButton(name)` | string | boolean |
| `getButtons(tbl)` | LuaTable | — |
| `getKeys()` | — | string[] |

Тип: `linked_controller_hub`, доп. тип `controller_hub`.

Служебный `receivePressed(Collection<Integer>, boolean)` — вызывается
игрой, не из Lua.

---

## Сниппеты

### Полный цикл стрельбы

```lua
local mount = peripheral.find("cannon_mount")
if not mount then error("no cannon_mount") end

if not mount:isRunning() then mount:assemble() end

mount:setYaw(90)
mount:setPitch(12)

-- лимитер: не более 14 вызовов за 20 тиков = 1 вызов на 1.5 тика.
-- 2 тика между выстрелами дают 10 выстрелов за 20 тиков, с запасом.
for i = 1, 10 do
    mount:fire()
    os.sleep(0.1)
end
```

### Проверка, собран ли

```lua
local mount = peripheral.find("cannon_mount")
print("running:", mount:isRunning())   -- false = не собрана
```

`assemble()` вернёт `false`, если уже собрана — это не ошибка.

### PID-мотор

```lua
local motor = peripheral.find("synaxis_dynamic_motor")
motor:setPID(2.0, 0.1, 0.5)
motor:setTarget(45.0)
motor:setGravityCompensation(true)

while true do
    print("target:", motor:GetTarget())   -- большая G
    print("mode:", motor:getMode())
    os.sleep(0.5)
end
```

### Импульс сублевелу

```lua
local engine = peripheral.find("neo_sable_engine")
if engine:isOnSubLevel() then
    local m = engine:getMass()
    local v = engine:getLinearVelocity()
    print(("mass %.0f  vel %.2f,%.2f,%.2f"):format(m, v.x, v.y, v.z))

    -- погасить вертикальную скорость: импульс = -m * v.y
    engine:applyLinearImpulse(0, -m * v.y, 0)
end
```

---

## Известные ловушки

| Ловушка | Следствие |
|---|---|
| `setTrust`, не `setThrust` | вызов `nil` |
| `GetTarget()` с большой G | вызов `nil` |
| `rayRange()`, не `getRayRange()` | вызов `nil` |
| `neo_sable_engine`, не `sable_engine` | `peripheral.find` вернёт `nil` |
| `fire()` молча игнорируется лимитером | нельзя отличить от выстрела |
| `compact_mount` без yaw | `setYaw` = `nil` |
| `scanForPlayers` блокирует поток | не чаще 10 раз/сек |
| `NfcReader`/`Crypto`/`Modem` без `@LuaFunction` | методов может не быть |
| мода нет в Surv10 | на сервере искать другой путь |
