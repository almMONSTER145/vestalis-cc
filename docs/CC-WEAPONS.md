# CC-WEAPONS.md — Оружие, пушки и баллистика

> **Источники:** createbigcannons 5.11.7, ritchiesprojectilelib 2.1.2,
> **neoperipheral 1.4ve** (CC-периферии для пушек), create_avionics (potato cannon)
> **MT** = mainThread=true

---

## ⚠️ Главное

**`cannon_mount` — полноценная CC-периферия**, но НЕ от createbigcannons.
Её регистрирует отдельный мод **`neoperipheral`** (jar `neoperipheral-1.4ve.jar`).

> Без `neoperipheral` периферии у пушки нет — только redstone.
> Проверь наличие мода: если `peripheral.getType("back")` возвращает `cannon_mount`, мод стоит.

---

## CannonMount — крепление пушки (neoperipheral)

> **Тип:** `cannon_mount` | **Доп. типы:** `neo_cannon_mount`, `neo_mount`
> **Виден с любой стороны блока.** Кабель не нужен.

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `assemble()` | — | bool | `false` если уже собрана; ошибка `"Failed assemble."` при AssemblyException |
| `disassemble()` | — | bool | `false` если не собрана |
| `fire()` | — | — | ⚠️ ошибка `"Cannon is not assembled"` если не собрана |
| `isRunning()` | — | bool | собрана? |
| `getYaw()` | — | double | текущий горизонтальный угол |
| `getPitch()` | — | double | текущий вертикальный угол |
| `setYaw(yaw)` | double | — | установить угол |
| `setPitch(pitch)` | double | — | установить угол |
| `getX()` / `getY()` / `getZ()` | — | int | позиция блока mount |
| `getDirection()` | — | string | направление |

### ⚠️ Ограничение скорострельности `fire()`

Внутри периферии стоит `CallLimiter` (bucket limiter). Значения из
`config/neoperipheral-common.toml`:

```toml
[cbc.cheat_cannon]
    enable = true
    max_fire_rate = 14      # вызовов
    rate_window = 20        # тиков (1 сек)
```

**Итого: не более 14 вызовов `fire()` за 20 тиков (≈14 выстр./сек).**
Превышение — вызов **молча игнорируется** (без ошибки, `return` без действия).

```lua
-- ⚠️ Плохо: 20 вызовов подряд, 6 из них потеряются
for i = 1, 20 do mount:fire() end

-- ✅ Правильно: не чаще 14 за тик-секунду
for i = 1, 14 do
    mount:fire()
    os.sleep(0.05)  -- 1 тик
end
```

### ⚠️ Как работает поворот: кинетика НЕ нужна

Из `CannonMountBlockEntity`:

```java
public void setYaw(float yaw)   { this.cannonYaw = yaw; }      // просто присваивание
public void setPitch(float pitch) { this.cannonPitch = pitch; }
```

**`setYaw`/`setPitch` пишут угол напрямую, без проверки кинетики.** Двигатели
на гранях mount для этого не нужны.

Но есть жёсткое условие — `tick()`:

```java
if (!this.running && !this.isVirtual()) {
    if (CBCBlocks.CANNON_MOUNT.has(this.getBlockState())) {
        this.cannonYaw   = HORIZONTAL_FACING.toYRot();   // ← СБРОС
        this.cannonPitch = 0.0F;
    }
} else {
    float yawSpeed = getAngularSpeed(-yawInterface.getSpeed(), ...);
    ...
    this.cannonYaw = (cannonYaw + yawSpeed) % 360;
    this.applyRotation();
}
```

| Состояние пушки | Что происходит с углом |
|---|---|
| **не собрана** (`isRunning() == false`) | каждый тик **сбрасывается** на `HORIZONTAL_FACING` / `0` |
| **собрана** (`isRunning() == true`) | угол сохраняется; меняется только на приращение от кинетики |

А `getAngularSpeed()` при нулевой кинетике возвращает ровно `0.0F`:

```java
float speed = convertToAngular(value) * 0.125F;
if (value == 0.0F) speed = 0.0F;
```

**Вывод:**
```lua
mount:assemble()          -- обязательно сначала
mount:setYaw(45)          -- угол держится
mount:setPitch(20)        -- угол держится
mount:fire()              -- стреляем в нужном направлении
```

Без `assemble()` углы сбросятся в следующем тике.

### ⚠️ Исключение: автопушка с ручкой (HANDLE)

```java
// AbstractMountedCannonContraption
public boolean canBeTurnedByController(ControlPitchContraption c) {
    return !this.isHandle;
}
```

`isHandle` = `true`, если у казённика автопушки включено свойство
`AutocannonBreechBlock.HANDLE` (это режим «ручки» — когда на автопушку
поставили сиденье для ручного наведения игроком).

| Автопушка | `canBeTurnedByController` | CC управляет углами? |
|---|---|---|
| обычная | `true` | **да** |
| с ручкой (HANDLE) | `false` | **нет**, углы читаются из contraption |

Если `canBeTurnedByController == false`, `applyRotation()` идёт в другую ветку:
```java
this.cannonPitch = clamp(contraption.pitch, -maxDepress, maxElevation) * sgn;
this.cannonYaw   = contraption.yaw;
```
То есть CC-углы **перезатираются** значением из contraption, и `setYaw` не даёт эффекта.

### Скорость поворота от кинетики (если всё-таки крутить валом)

```java
convertToAngular(rpm) = rpm * 360 / 60 / 20 = rpm * 0.3
angularSpeed = convertToAngular(rpm) * 0.125 = rpm * 0.0375   // градусов за тик
```

| Обороты вала | °/тик | °/сек |
|---|---|---|
| 16 rpm | 0.6 | **12** |
| 32 rpm | 1.2 | **24** |
| 64 rpm | 2.4 | **48** |
| 128 rpm | 4.8 | **96** |
| 256 rpm | 9.6 | **192** |

### Лимиты углов

Pitch ограничен только в ветке кинетики:
```java
this.cannonPitch = clamp(newPitch % 360, -maximumDepression(), maximumElevation());
```
В `setPitch()` **clamp отсутствует** — можно записать любое значение.
Практический диапазон надо измерить (тест `t4`).

---

## FixedCannonMount — фиксированное крепление

> **Тип:** `fixed_mount`

| Метод | Возврат | Заметка |
|---|---|---|
| `assemble()` | bool | |
| `disassemble()` | bool | |
| `fire()` | — | |
| `isRunning()` | bool | |
| `getYaw()` | double | |
| `getPitch()` | double | |
| `setYaw(yaw)` | — | |
| `setPitch(pitch)` | — | |
| `getX()` / `getY()` / `getZ()` | int | |
| `getDirection()` | string | |

> Внешне тот же API, что у `cannon_mount`.

---

## CompactCannonMount — компактное крепление (cbc_compact_mount)

> **Тип:** `compact_mount`
> ⚠️ **Нет `getYaw`/`setYaw`** — только pitch.

| Метод | Возврат | Заметка |
|---|---|---|
| `assemble()` | bool | |
| `disassemble()` | bool | |
| `fire()` | — | |
| `isRunning()` | bool | |
| `getPitch()` | double | |
| `setPitch(pitch)` | — | |
| `getX()` / `getY()` / `getZ()` | int | |
| `getDirection()` | string | |

---

## Типы боеприпасов и подача

### Сундук через кабель — работает

Сундук рядом с компьютером (или через `wired modem`) даёт
полный generic-инвентарь:

```
Attached Peripherals:
    right (minecraft:chest, inventory)
> peripheral.getMethods("right")
size, getItemDetail, pullItems, list, pushItems, getItemLimit
```

### ⚠️ Но в mount толкать нечего

Три причины, все из кода:

**1. `CannonMountPeripheral` не переопределяет `getTarget()`**
(в `javap` метода нет, значит берётся дефолт из `IPeripheral` — `return null`).

**2. CC-методы инвентаря смотрят только на `getTarget()`:**

```java
private static @Nullable IItemHandler extractHandler(IPeripheral peripheral) {
    Object object = peripheral.getTarget();
    ...
    return object instanceof IItemHandler handler ? handler : null;
}
```

При `null` → `null`.

**3. Даже если бы `getTarget()` вернул mount, у большой пушки handler `null`:**

```java
// CannonMountBlockEntity
public IItemHandler getItemHandler(Direction side) {
    return this.mountedContraption != null
        ? (IItemHandler) this.mountedContraption.getCapability(ItemHandler.ENTITY)
        : null;
}
```

`ItemHandler.ENTITY` у contraption есть **только у автопушки**:

```java
// MountedAutocannonContraption implements GetItemStorage
public IItemHandler getItemStorage() {
    return presentBlockEntities.get(startPos) instanceof AutocannonBreechBlockEntity breech
        ? breech.createItemHandler()
        : null;
}
```

`MountedBigCannonContraption` **не реализует** `GetItemStorage` →
у большой пушки `getItemHandler()` всегда `null`.

**Итог:**

| Пушка | `pushItems` в mount |
|---|---|
| большая | невозможно (handler = null) |
| автопушка | handler есть, но CC его не достаёт (getTarget = null) |

**Проверка на твоей сборке:** тест `t7_chest_feed` пробует все три варианта
вызова и печатает точный ответ. Если `Mount has pushItems(): false` —
путь закрыт, работает только воронка снизу.

### Рабочая схема подачи

```
[воронка снизу] → [казённик автопушки]
```

CC в этом не участвует. Патроны попадают в казённик механически,
CC только читает факт выстрела через `fire()`.

### Заряжание большой пушки

Снаряд хранится в `CannonBehavior.block()` как `StructureBlockInfo`,
не в `IItemHandler`. CC его не видит ни через `list()`, ни через
`getItemDetail()`.

**Для ПО:** «выстрелил и забыл». Проверять факт выстрела по внешним
признакам (звук, разлёт, взрыв), не по инвентарю.

---

## Баллистика снарядов

### Формула (из AbstractCannonProjectile)

Интегратор — **Верле**, а не Эйлер:

```java
// tick():
Vec3 accel = getForces(pos, vel);
setPos(pos.add(vel).add(accel.scale(0.5)));
setDeltaMovement(vel.add(accel));

// getForces():
return vel.normalize().scale(-getDragForce()).add(0, getGravity(), 0);
```

`getGravity()`:

```java
return isNoGravity() ? 0
     : ballisticProperties.gravity() * dimensionProperties.gravityMultiplier();
```

`getDragForce()` — **линейное** сопротивление, не квадратичное:

```java
double speed  = getDeltaMovement().length();
double drag   = ballisticProperties.drag() * dimensionProperties.dragMultiplier();
if (fluid at position) drag += FluidDragHandler.getFluidDrag(fluidState);

double force = drag * speed;                       // НЕ speed^2
if (ballisticProperties.isQuadraticDrag()) force *= speed;   // только флаг
return Math.min(force, speed);                     // кламп!
```

Три вещи, которые легко перепутать:

1. **По умолчанию сопротивление линейное.** `quadratic_drag` есть только как
   флаг, и ни у одного снаряда в 5.11.7 он не выставлен в `true`.
2. **`Math.min(force, speed)`** — сила сопротивления не может превысить
   скорость. Это защита от разноса при больших `drag`, а не физика.
3. **Множители измерения.** `gravity_multiplier` и `drag_multiplier` берутся
   из `DimensionMunitionProperties` по измерению; по умолчанию оба `1.0`
   (`GsonHelper.getAsDouble(json, "gravity_multiplier", 1)`).

Для flak-автопушки (`gravity=-0.025`, `drag=0.01`) при `v0=7.52`:
`F_drag = 0.01 × 7.52 = 0.0752` бл/тик², `F_grav = -0.025`. То есть
сопротивление втрое сильнее гравитации на старте — снаряд заметно тормозит.

### Типы снарядов — реальные параметры

Из `data/createbigcannons/munition_properties/projectiles/*.json`. Знак
гравитации **отрицательный** у всех — в доке раньше стояли положительные
числа, это была ошибка чтения.

| Снаряд | gravity | drag | Урон | Заметка |
|---|---|---|---|---|
| `flak_autocannon` | **−0.025** | 0.01 | 10 | 15 осколков, разброс 0.25, взрыв 2.5/1 |
| `ap_autocannon` | **−0.025** | 0.01 | 14 | пробитие 2, прочность 1 |
| `machine_gun_bullet` | **−0.025** | 0.01 | 8 | отдача 0.5, отбрасывание 0.025 |
| `he_shell` | **−0.05** | 0.01 | 30 | взрыв 12/8, игнорирует броню |
| `ap_shell` | **−0.05** | 0.01 | 50 | пробитие 2, `base_fuze` |
| `shot` | **−0.05** | 0.01 | 30 | пробитие 1.1, прочность 2 |
| `ap_shot` | **−0.05** | 0.01 | — | |
| `shrapnel_shell` | **−0.05** | 0.01 | — | |
| `smoke_shell` | **−0.05** | 0.01 | — | |
| `fluid_shell` | **−0.05** | 0.01 | — | |
| `drop_mortar_shell` | **−0.05** | 0.01 | — | |
| `traffic_cone` | **−0.05** | 0.01 | — | |
| `mortar_stone` | **−0.025** | 0.01 | 50 | взрыв 4.0, макс. 6 зарядов |
| `flak_burst` | **−0.025** | 0 | — | осколок, сопротивления нет |
| `shrapnel_burst` | **−0.025** | 0 | — | |
| `grapeshot_burst` | **−0.025** | 0 | — | |
| `fluid_blob_burst` | **−0.3** | 0 | — | самое сильное падение |

Обратите внимание: **гравитация принимает всего три значения** — `−0.025`
(лёгкие: автопушка, мортира, осколки), `−0.05` (тяжёлые: снаряды большой
пушки) и `−0.3` (жидкие брызги). Никаких `0.5`, `0.0025` или `3e-6`, как
было в доке, в моде нет.

Для сравнения: ванильная гравитация игрока — `0.08` бл/тик². Снаряд падает
в 3.2 раза медленнее (лёгкий) или в 1.6 раза (тяжёлый).

### Пропелланты

Из `block_propellant/*.json`:

| Параметр | `powder_charge` | `big_cartridge` |
|---|---|---|
| `strength` | 2 | 2 |
| `added_stress` | 0.5 | 1 |
| `added_recoil` | 2 | 2 |
| `added_spread` | 2 | 2 |
| `explosion_power` | 1.5 | **6** |
| `maximum_power_levels` | 4 | — (без лимита) |

`maximum_power_levels` — сколько зарядов можно положить в ствол до
перегрузки. У `big_cartridge` ключа нет, значит лимит не применяется.
Перегрузка даёт `overloadBurstChance` (0.5) на разрыв ствола.

### Разброс

```
baseSpread = 3.0°
minimumSpread = 0.05°
spreadReductionPerBarrel = 0.5°
spread = max(baseSpread - barrels × 0.5, minimumSpread)
```

Плюс `added_spread` от каждого заряда (2 у обоих пропеллантов).

Разброс **не константа мода** — он тоже из материала:

```java
spread = max(base_spread - barrels * spread_reduction_per_barrel, 0.05)
```

Причём `base_spread` и `spread_reduction_per_barrel` для автопушек совсем
другие, чем 3.0/0.5 из старой версии этого файла. Реальные значения —
в таблице материалов ниже.

### Материалы автопушки — скорость, время жизни, разброс

Из `data/example_createbigcannons/autocannon_materials/*.json`. Вот откуда
берётся `v0`, который в `AUTOCANNON.md` был «измеренной константой 7.52».

```java
v0 = base_speed + speed_increase_per_barrel * min(barrels, max_speed_increases)
```

| Материал | base_speed | +за ствол | max прибавок | длина ствола | v0 макс | life | base_spread | −за ствол |
|---|---|---|---|---|---|---|---|---|
| bronze | 3 | 1.5 | 3 | 5 | **7.5** | 25 | 2.5 | 2.0 |
| cast_iron | 5 | 2.0 | 2 | 3 | **9.0** | 11 | 2.0 | 1.5 |
| example | 5 | 1.0 | 2 | 6 | **7.0** | 30 | 4.0 | 0.5 |
| steel | 3 | 1.5 | 4 | 7 | **9.0** | 60 | 3.0 | 1.5 |

Проверка: `steel`, 3 ствола → `3 + 1.5×3 = 7.50`. В игре на `t14`/`t16`
измерено `7.520` / `7.5116`. Совпадение в пределах погрешности подгонки.

**Ключевое следствие:** `v0 = 7.52` в `AUTOCANNON.md` — это не свойство
снаряда, а свойство **конкретной пушки из стали с 3 стволами**. На бронзе
будет 7.5 при 3 прибавках, на чугуне 9.0 уже при 2. Любая замена материала
или числа стволов меняет всю таблицу наведения.

### Время жизни снаряда

`projectile_lifetime` из того же файла — сколько тиков снаряд существует.
После этого он исчезает, не долетев. Отсюда практический потолок дальности:

| Материал | life | Дальность по X | Падение к концу |
|---|---|---|---|
| cast_iron | 11 | **94** | −1.5 |
| bronze | 25 | **166** | −7.2 |
| example | 30 | **181** | −10.3 |
| steel | 60 | **406** | −37.4 |

Посчитано `_probe/autocannon_materials.lua` интегратором игры при
`drag=0.01`, `g=−0.025`, горизонтальном выстреле. **Стальной ствол летит
в 4 раза дальше чугунного**, и это ограничение не баллистическое, а
дискретное: снаряд просто удаляется на 11-м или 60-м тике.

Если `CannonLead` считает упреждение на дальность больше 94 блоков для
чугунной пушки, снаряд исчезнет до прилёта — попадания не будет никогда,
независимо от угла. Проверять `projectile_lifetime` до расчёта лида
обязательно.

### Отдача

```
recoil = baseRecoil × recoilScale × damage / projectileMass
```

`recoilScale` в конфиге: `bigCannonRecoilScale = 1.0`,
`autocannonRecoilScale = 0.5`.

`base_recoil` из материала: bronze 2, cast_iron 1, example 1, steel 3.

Для пушки на корабле Sable отдача домножается на
`sableRecoilMultiplier = 40.0` — это не опечатка, а компенсация разницы
масштабов между блоками и физическими объектами.

---

## Скорострельность автопушки (redstone)

> Только если управлять редстоуном, а не через `fire()`.

```java
FIRE_RATES = {120, 80, 60, 48, 40, 30, 24, 20, 15, 12, 10, 8, 6, 5, 4}  // тики
```

| Сигнал | Тики | Выстр./сек |
|---|---|---|
| 1 | 120 | 0.17 |
| 4 | 48 | 0.42 |
| 8 | 20 | 1.00 |
| 12 | 8 | 2.50 |
| 15 | 4 | **5.00** |

`canFire()` = `fireRate > 0 && firingCooldown <= 0`.
`fireRate` по умолчанию = **7** (24 тика, ≈0.83 выстр./сек).

---

## Redstone-грани CannonMount (если без neoperipheral)

> Актуально только если `neoperipheral` НЕ установлен.

Из `CannonMountBlock.hasNeighborSignal()`:

```java
FIRE_POWERED     → getSignal(pos.relative(getFiringFace(state)), ...)
ASSEMBLY_POWERED → getSignal(pos.relative(getAssemblyFace(state)), ...)
```

`getFiringFace()` / `getAssemblyFace()` зависят от `HORIZONTAL_FACING`
**и** `ROTATION`, то есть «перед» в мире ≠ «front» компьютера.
Грани надо определять эмпирически.

Остальные 4 грани редстоун **не читают**.

---

## PotatoCannon — гранатомёт (aeronautics)

> **Периферия:** `MountedPotatoCannonPeripheral` (create_avionics)

| Метод | Возврат | Заметка |
|---|---|---|
| `getAimingVector()` | {x, y, z} | вектор прицеливания |
| `getBarrelPos()` | {x, y, z} | позиция ствола |
| `getCogwheelSpeed()` | double | скорость шестерни |
| `isBlocked()` | bool | заблокирован? |
| `getBlockedLength()` | double? | длина блокировки |
| `hasAmmo()` | bool | есть снаряд? |
| `getAmmoCount()` | int | кол-во снарядов |
| `getAmmoType()` | string | тип снаряда |

**Это единственная пушка с CC-методом `hasAmmo()`** — можно проверить
заряженность перед выстрелом.

---

## Сниппеты

### Минимальный цикл: собрать → навести → выстрелить

```lua
local mount = peripheral.find("cannon_mount")
assert(mount, "no cannon_mount peripheral")

-- 1. Собрать. Без этого углы сбрасываются каждый тик.
if not mount:isRunning() then
    mount:assemble()
end

-- 2. Навести. Кинетика НЕ нужна.
mount:setYaw(45.0)
mount:setPitch(15.0)

-- 3. Проверить, что угол применился
print("yaw:", mount:getYaw(), "pitch:", mount:getPitch())

-- 4. Выстрелить
mount:fire()
```

### Наведение и выстрел с проверкой

```lua
local mount = peripheral.find("cannon_mount")
if not mount then error("no cannon mount") end

if not mount:isRunning() then mount:assemble() end

local targetYaw, targetPitch = 90.0, 20.0
mount:setYaw(targetYaw)
mount:setPitch(targetPitch)

-- setYaw/setPitch применяются мгновенно, ждать сервоприводы не нужно.
-- Проверяем только, что значение действительно записалось.
print(("yaw: %.1f (want %.1f)  pitch: %.1f (want %.1f)")
    :format(mount:getYaw(), targetYaw, mount:getPitch(), targetPitch))

mount:fire()
```

> ⚠️ Если `getYaw()` возвращает не то, что задали — скорее всего автопушка
> в режиме `HANDLE` (`canBeTurnedByController == false`). Проверяется тестом `t4`.

### Залп с учётом лимита 14/сек

```lua
local mount = peripheral.find("cannon_mount")
local MAX_PER_SEC = 14

local function salvo(count)
    for i = 1, count do
        mount:fire()
        if i % MAX_PER_SEC == 0 then
            os.sleep(1.0)
        else
            os.sleep(0.05)
        end
    end
end

salvo(28)  -- 2 секунды, 28 выстрелов
```

### Перезарядка через `assemble`/`disassemble`

```lua
local mount = peripheral.find("cannon_mount")

mount:disassemble()
-- вставить снаряд вручную или механической рукой
mount:assemble()
mount:fire()
```

### Проверка состояния

```lua
local mount = peripheral.find("cannon_mount")
print(("pos: %d %d %d"):format(mount:getX(), mount:getY(), mount:getZ()))
print("dir:", mount:getDirection())
print("assembled:", mount:isRunning())
print(("yaw: %.1f  pitch: %.1f"):format(mount:getYaw(), mount:getPitch()))
```

### Расчёт траектории (упрощённая баллистика)

⚠️ **Формула ниже — без сопротивления, она не совпадает с игрой.** У всех
снарядов CBC `drag = 0.01`, а `gravity` мала (−0.025…−0.05), поэтому
снаряд тормозит сильнее, чем падает: `x(t)` — не линейная функция.
Использовать только для грубой прикидки. Точный расчёт — в `AUTOCANNON.md`
(раздел 4.5, замкнутая формула с сопротивлением).

```lua
-- ГРУБО: без сопротивления. Для настоящего прицела см. AUTOCANNON.md 4.5.
function calcTrajectory(v0, angle, gravity)
    local vx = math.cos(angle) * v0
    local vy = math.sin(angle) * v0
    local t = 2 * vy / gravity
    return {
        range = vx * t,
        maxHeight = vy ^ 2 / (2 * gravity),
        time = t,
    }
end
```

Реальные константы для подстановки: `gravity = 0.025` (автопушка, мортира)
или `0.05` (снаряды большой пушки), `drag = 0.01`, `v0` — из таблицы
материалов автопушки.

### Угол на цель

```lua
local mount = peripheral.find("cannon_mount")
local nav = peripheral.find("nav_table")

if nav and nav:hasTarget() then
    local bearing = math.deg(nav:getBearingRad())
    mount:setYaw(bearing)
    print("aiming at bearing", bearing)
end
```

---

## Конфигурация createbigcannons-server.toml

Полный файл — 381 строка, 6 секций. Ниже то, что реально влияет на
стрельбу и на то, что видит программа.

### `[failure]` — отказы пушек

| Параметр | По умолчанию | Что делает |
|---|---|---|
| `disableAllCannonFailure` | `false` | отключает все отказы разом |
| `squibChance` | 0.25 | снаряд застревает в стволе при перегрузке |
| `barrelChargeBurstChance` | 0.20 | разрыв при поджиге заряда в стволе |
| `failureExplosionPower` | 2.0 | сила взрыва при отказе |
| `overloadBurstChance` | 0.50 | разрыв при превышении зарядов |
| `interruptedIgnitionChance` | 0.33 | заряд не догорает при промежутках |

**Отказы вероятностные.** Программа не может предсказать, рванёт ствол или
нет — только ограничить число зарядов. `disableAllCannonFailure = false`
означает, что на сервере Surv10 пушки **ломаются**.

### `[munitions]` — снаряды

| Параметр | По умолчанию | Заметка |
|---|---|---|
| `projectilesCanBounce` | `true` | рикошет включён |
| `baseProjectileBounceChance` | 0.33 | |
| `baseProjectileFluidBounceChance` | 0.90 | по воде почти всегда |
| `minimumVelocityForPenetrationBonus` | 1.0 | бл/тик |
| `penetrationBonusScale` | 0.10 | |
| `damageRestriction` | `ALL_DAMAGE` | `NO_DAMAGE` / `NO_EXPLOSIVE_DAMAGE` |
| `projectilesChangeSurroundings` | `true` | |
| `munitionBlocksCanExplode` | `true` | |

Рикошет важен для наведения: снаряд с `deflection = 0.70` при ударе под
острым углом отскочит с вероятностью 0.33 и уйдёт в сторону. Это ещё одна
причина, почему процент попаданий в `t35` нельзя объяснить только ошибкой
прицела.

`[munitions.chunkloading]`: `projectilesCanChunkload = true`,
`smokeCloudsCanChunkload = true` — снаряды держат чанки загруженными.
Полезно для стрельбы за пределы симуляции.

`[munitions.bigCannonMunitions]` и `[munitions.autocannonMunitions]`:
`trailType = "SHORT"` (трассер), `all*ProjectilesAreTracers = false`.
Вместимость контейнера: **64** патрона автопушки / **128** пулемётных.

Множители импульса на физические объекты:
`autocannonProjectileImpactForceMultiplier = 0.1`,
`machineGunProjectileImpactForceMultiplier = 0.01`,
`bigCannonProjectileImpactForceMultiplier = 1.0`.
То есть автопушка почти не толкает корабли, а большая пушка — толкает.

### `[munitions.fuzes]` — взрыватели

| Параметр | По умолчанию |
|---|---|
| `impactFuzeDetonationChance` | 0.67 |
| `impactFuzeDurability` | 3 (блоков до поломки) |
| `inertiaFuzeDetonationChance` | 0.90 |
| `inertiaFuzeDurability` | 3 |
| `proximityFuzeArmingTime` | 5 тиков |
| `proximityFuzeScale` | 5 (1–10) |
| `proximityFuzeSpacing` | 1.5 блока |

**Ударный взрыватель срабатывает только в 67% случаев.** Это значит, что
даже точное попадание не гарантирует взрыв. Невзрывательский снаряд
наносит только прямой урон.

`proximityFuzeArmingTime = 5` — первые 5 тиков полёта взрыватель не
взведён: на короткой дистанции (ближе ~35 блоков при `v0=7.5`) он не
успевает сработать.

### `[cannons]` — сами пушки

| Параметр | По умолчанию |
|---|---|
| `maxCannonLength` | 64 |
| `bigCannonRecoilScale` | 1.0 |
| `autocannonRecoilScale` | 0.5 |
| `quickfiringBreechLoadingCooldown` | 40 тиков |
| `quickfiringBreechOpeningCooldown` | 5 тиков |

`[cannons.carriage]`: `carriageSpeed = 0.04` бл/тик (**0.8 бл/с**),
`carriageTurnRate = 1.0` °/тик (**20 °/с**),
`cannonWeightAffectsCarriageSpeed = true`. Лафет — самый медленный способ
наведения, для автопушки не годится.

`[cannons.dropMortar]`: `dropMortarDelay = 5`, `dropMortarItemCooldown = 40`.

`[cannons.loadingTools]`: `deployersCanUseLoadingTools = false` — **раздатчики
не могут** заряжать пушки. Автоматизация только через воронки и механические
руки.

### `[kinetics]` — стресс

| Блок | SU |
|---|---|
| `nethersteel_screw_breech` | 40.0 |
| `steel_sliding_breech` | 32.0 |
| `cast_iron_sliding_breech` | 16.0 |
| `steel_screw_breech` | 16.0 |
| `bronze_sliding_breech` | 12.0 |
| `cannon_builder` | 8.0 |
| `cannon_drill` | 8.0 |
| `cannon_loader` | 4.0 |

`maxLoaderLength = 64`, `enableIntersectionLoading = false`.

### `[crafting]`

`maxCannonCastHeight = 32`, `maxCannonDrillLength = 32`,
`maxCannonBuilderLength = 32`, `maxCannonBuilderRange = 32`,
`builtUpCannonHeatingTime = 6000` тиков (**5 минут** реального времени).

### `[compat.sable]` — пушки на кораблях

| Параметр | По умолчанию | Заметка |
|---|---|---|
| `sableRecoilMultiplier` | **40.0** | отдача на корабле ×40 |
| `sableImpactForceMultiplier` | **40.0** | попадание по кораблю ×40 |
| `sableProjectilesInheritPhysicsObjectVelocity` | `true` | снаряд наследует скорость корабля |
| `sableFuzedProjectilesCanExplodeAsPhysicsObject` | `true` | |

`sableProjectilesInheritPhysicsObjectVelocity = true` — критично для
наведения: если пушка стоит на движущемся корабле, снаряд летит со
скоростью `v_корабля + v_выстрела`. `CannonLead` это учитывает (см.
`AUTOCANNON.md` 4.3), а вот наивный Lua-лид — нет.
