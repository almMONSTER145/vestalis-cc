# CC-CORE.md — Ядро, математика, физика и общие API

> **Источники:** cc_sable 1.3.4 (sublevel, quaternion, aero, matrix, pid, stats, mmath),
> create_avionics (PhysicsAssembler), cc-tweaked (vector, IArguments, MethodResult)
> **MT** = mainThread=true

---

## ⚠️ Общие правила

- `vector` — стандартный тип CC: Tweaked (`vector.new(x, y, z)`).
- `quaternion` — тип из cc_sable advanced_math (metatable `__name = "quaternion"`).
- `matrix` — тип из cc_sable advanced_math (`.rows`, `.columns`, `[i][j]`, `:trace()`).
- `IArguments` — тип для передачи аргументов (tab/args).
- `MethodResult` — результат метода (ok/err + data).

---

## Sub-Level API — физика сублевела

> **Мод:** cc_sable | **Модуль:** `sublevel` | **Загрузка:** автоматическая при нахождении на сублевеле
> Все методы с `@raise` — вызывают ошибку при вызове вне сублевела.

### Основные

| Метод | Возврат | Заметка |
|---|---|---|
| `isInPlotGrid()` | bool | компьютер на сублевеле? |
| `getUniqueId()` | string | UUID сублевела |
| `getName()` | string | имя |
| `setName(newName)` | string | — |

### Pose (позиция и ориентация)

| Метод | Возврат | Заметка |
|---|---|---|
| `getLogicalPose()` | table | `{position, orientation, scale, rotationPoint}` |
| `getLastPose()` | table | последняя физическая поза |

Каждый pose:
- `position` → `vector` (x, y, z)
- `orientation` → `quaternion` (x, y, z, w)
- `scale` → `vector` (x, y, z)
- `rotationPoint` → `vector` (x, y, z)

### Векторы движения

| Метод | Возврат | Заметка |
|---|---|---|
| `getVelocity()` | vector | глобальная скорость |
| `getLinearVelocity()` | vector | линейная скорость |
| `getAngularVelocity()` | vector | угловая скорость |

### Масса и инерция

| Метод | Возврат | Заметка |
|---|---|---|
| `getCenterOfMass()` | vector | центр масс |
| `getMass()` | number | масса |
| `getInverseMass()` | number | обратная масса |
| `getInertiaTensor()` | matrix | тензор инерции |
| `getInverseInertiaTensor()` | matrix | обратный тензор |

> **Возврат тензоров:** `matrix.from2DArray(result)` — двумерный массив `matrix[i][j]`.

### PhysicsAssembler — сборщик физических объектов

> **Мод:** create_avionics | **Периферия:** `PhysicsAssemblerPeripheral`

| Метод | Возврат | Заметка |
|---|---|---|
| `isAssembled()` | bool | собран? |
| `getMass()` | double | масса |
| `getCenterOfMass()` | {x, y, z} | центр масс |
| `getInertiaTensor()` | {x, y, z} | тензор инерции |
| `getSubLevelId()` | string | ID сублевела |
| `getSubLevelName()` | string | имя сублевела |

---

## Quaternion API — кватернионы

> **Мод:** cc_sable advanced_math | **Загрузка:** `quaternion = require "rom/apis/quaternion"` или автоматически из `sublevel`
> **Метатип:** `__name = "quaternion"`

### Конструкторы

| Функция | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `quaternion.new(vec, w)` | vector?, number? | quaternion | из вектора и w (не нормализован) |
| `quaternion.fromAxisAngle(axis, angle)` | vector, number | quaternion | из оси и угла (рад), нормализован |
| `quaternion.fromEuler(pitch, yaw, roll)` | number, number, number | quaternion | YXZ-фрейм, радианы |
| `quaternion.fromComponents(x, y, z, w)` | number, number, number, number | quaternion | из компонент (не нормализован) |
| `quaternion.fromMatrix(m)` | matrix (3×3 или 4×4) | quaternion | из матрицы поворота |
| `quaternion.identity()` | — | quaternion | единичный кватернион |

### Арифметика

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `q:add(other)` | quaternion | quaternion | сложение (не нормализован) |
| `q:sub(other)` | quaternion | quaternion | вычитание (не нормализован) |
| `q:mul(other)` | quaternion/vector/number | quaternion/vector | умножение (поворот вектора) |
| `q:div(other)` | quaternion/number | quaternion | деление |
| `-q` | — | quaternion | отрицание |
| `q / n` | number | quaternion | деление на скаляр |

### Свойства и преобразования

| Метод | Возврат | Заметка |
|---|---|---|
| `q:conjugate()` | quaternion | сопряжённый |
| `q:normalize()` | quaternion | нормализованный |
| `q:inverse()` | quaternion | обратный |
| `q:slerp(other, alpha)` | quaternion | сферическая интерполяция 0–1 |
| `q:getAngle()` | number | угол поворота (рад) |
| `q:getAxis()` | vector | ось вращения |
| `q:toEuler()` | pitch, yaw, roll | эйлеровы углы (рад, YXZ) |
| `q:length()` | number | длина (`#q`) |
| `q:isNan()` | bool | есть NaN? |
| `q:isInf()` | bool | есть бесконечность? |
| `q:copy()` | quaternion | копия |
| `q:equals(other)` | bool | равенство (`q1 == q2`) |
| `tostring(q)` | string | `"w + xi + yj + zk"` |

### Поля quaternion

| Поле | Тип | Заметка |
|---|---|---|
| `q.v` | vector | мнимая часть |
| `q.a` | number | действительная часть (w) |

**Пример:**
```lua
local q = require "rom/apis/quaternion"

-- кватернион из эйлеровых углов (30° yaw)
local yaw = math.rad(30)
local q_yaw = q.fromEuler(0, yaw, 0)

-- поворот вектора
local v = vector.new(1, 0, 0)
local rotated = q_yaw * v

-- slerp между двумя ориентациями
local q1 = q.identity()
local q2 = q.fromAxisAngle(vector.new(0, 1, 0), math.rad(90))
local q_mid = q1:slerp(q2, 0.5)

-- обратная задача: кватернион → эйлеровы углы
local pitch, yaw, roll = q_mid:toEuler()
print(math.deg(pitch), math.deg(yaw), math.deg(roll))
```

---

## Matrix API — матрицы

> **Мод:** cc_sable advanced_math | **Загрузка:** `matrix = require "rom/apis/matrix"`
> **Метатип:** `__name = "matrix"`, поля `.rows`, `.columns`, индексация `[i][j]`

### Конструкторы

| Функция | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `matrix.new(rows, columns, func)` | int, int, func\|number? | matrix | func(r,c) → value; число = fill; nil = 1 |
| `matrix.from2DArray(arr)` | {{number}} | matrix | из двумерного массива |
| `matrix.fromVector(v, row?)` | vector, bool? | matrix | row=true → 1×3, false → 3×1 |
| `matrix.fromQuaternion(q)` | quaternion | matrix | 3×3 rotation matrix |
| `matrix.identity(rows, columns)` | int, int | matrix | единичная матрица |

### Арифметика

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `m:add(other)` | matrix\|number | matrix | сложение + broadcasting |
| `m:sub(other)` | matrix\|number | matrix | вычитание |
| `m:mul(other)` | matrix\|number | matrix | умножение (матричное если columns/rows совпадают) |
| `m:div(other)` | matrix\|number | matrix | деление (÷ matrix = × inverse) |
| `-m` | — | matrix | отрицание |
| `m ^ n` | int | matrix | степень (квадратная) |

### Свойства и преобразования

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `m:trace()` | — | number | след (сумма диагонали) |
| `m:determinant()` | — | number | определитель |
| `m:inverse()` | — | matrix | обратная (квадратная) |
| `m:transpose()` | — | matrix | транспонирование |
| `m:minor(row, col)` | int, int | matrix | минор (удалить строку и столбец) |
| `m:cofactor()` | — | matrix | матрица миноров |
| `m:adjugate()` | — | matrix | присоединённая |
| `m:rank()` | — | int | ранг |
| `m:frobeniusNorm()` | — | number | норма Фробениуса |
| `m:maxNorm()` | — | number | max |abs| элемента |
| `m:length()` | — | int | rows × columns |
| `m:equals(other)` | matrix | bool | равенство (`m1 == m2`) |

### mmath — математические утилиты

| Функция | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `F.solveSysEq(f, g, min, max, steps, tol, closeThresh)` | func, func, ... | table | решение системы уравнений |
| `F.weightedTable(values, weights)` | {number}, {number} | table | взвешенная таблица |
| `F.scramble(t)` | table | table | перемешивание |
| `F.integrateSimple(f, n, a, b, init)` | func, int, number, number | number | простая интеграция |
| `F.integrateComplex(f, n, a, b, init)` | func, int, number, number | number | сложная интеграция |
| `F.ARC(f, x, h)` | func, number, number | number | автоматический шаг |
| `F.solveRoot(f, x0, tol)` | func, number, number | number? | корень уравнения |

---

## PID API — ПИД-регулятор

> **Мод:** cc_sable advanced_math | **Загрузка:** `pid = require "rom/modules/main/advanced_math/pid"`

### new(target, p, i, d, discrete)

| Аргумент | Тип | Заметка |
|---|---|---|
| target | number / vector / quaternion | заданное значение |
| p | number | Kp (по умолч. 1) |
| i | number | Ki (по умолч. 0) |
| d | number | Kd (по умолч. 0) |
| discrete | boolean? | дискретный режим (по умолч. true) |

**Возврат:** PID-контроллер с методом `step()`.

| Поле | Тип | Заметка |
|---|---|---|
| `sp` | number/vector/quaternion | заданное значение |
| `kp` | number | пропорциональный |
| `ki` | number | интегральный |
| `kd` | number | дифференциальный |
| `discrete` | boolean | дискретный/непрерывный |

### Методы

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `pid:step(value, [dt])` | number/vector/quaternion, number? | number/vector | шаг ПИД-регулятора |
| `pid:clampOutput(min, max)` | number, number | — | ограничение выхода |
| `pid:limitIntegral(min, max)` | number, number | — | ⚠️ **НЕ РАБОТАЕТ** (см. ниже) |
| `tostring(pid)` | — | string | `"Discrete/Continuous PID {SP = ..., Kp = ..., Ki = ..., Kd = ...}"` |

> **⚠️ БАГ `limitIntegral`** (подтверждён в исходнике `pid.lua`, cc_sable 1.3.4):
> ```lua
> self.integral_min = min
> self.integral = max        -- ← должно быть self.integral_max = max
> ```
> Метод **не устанавливает** `integral_max`, а вместо этого **затирает текущее значение интеграла** числом `max`.
> Следствие: анти-windup интеграла не работает вообще — в `step()` проверка `if self.integral_min and self.integral_max`
> всегда ложна, так как `integral_max` остаётся `nil`.
> **Обход:** ограничивать интеграл вручную после каждого шага, либо не использовать `ki`.
>
> **⚠️ БАГ отключения лимитов:** вызов `pid:clampOutput(nil, nil)` или `pid:limitIntegral(nil, nil)`
> падает с `attempt to compare nil with nil`, т.к. проверка `if min >= max` выполняется до разветвления.
> Лимиты можно только задать, но не снять штатным способом.

**dt по умолчанию = 1** (1 тик = 1/20 с).

**Пример:**
```lua
local pid = require "rom/modules/main/advanced_math/pid"

-- ПИД для высоты (скаляр)
local h_pid = pid.new(64, 2.0, 0.5, 1.0)
h_pid:clampOutput(-100, 100)

local gimbal = peripheral.find("gimbal_sensor")
while true do
    local height = 0 -- получить из altitude_sensor
    local output = h_pid:step(height, 0.05)
    print("PID output:", output)
    os.sleep(0.05)
end

-- ПИД для ориентации (кватернион)
local q_target = quaternion.fromEuler(0, 0, 0)
local q_pid = pid.new(q_target, 1.5, 0.3, 0.8)
while true do
    local q_current = gimbal:getAngles()
    -- преобразовать углы в кватернион
    local q_output = q_pid:step(q_current, 0.05)
    print("Angular velocity:", q_output.x, q_output.y, q_output.z)
    os.sleep(0.05)
end
```

---

## Stats API — статистика

> **Мод:** cc_sable advanced_math | **Загрузка:** `stats = require "rom/modules/main/advanced_math/stats"`

### Базовые

| Функция | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `stats.sum(data)` | {number} | number | сумма |
| `stats.mean(data)` | {number} | number | среднее |
| `stats.min(data)` | {number} | number | минимум |
| `stats.max(data)` | {number} | number | максимум |
| `stats.variance(data, isSample?)` | {number}, bool? | number | дисперсия |
| `stats.stdev(data, isSample?)` | {number}, bool? | number | станд. отклонение |
| `stats.size(data)` | {number} | int | размер |
| `stats.range(data)` | {number} | number | размах |
| `stats.median(data)` | {number} | number | медиана |
| `stats.mode(data)` | {number} | number | мода |
| `stats.skewness(data)` | {number} | number | асимметрия |
| `stats.kurtosis(data)` | {number} | number | эксцесс |

### Средние

| Функция | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `stats.geometricMean(data)` | {number} | number | геометрическое |
| `stats.harmonicMean(data)` | {number} | number | гармоническое |
| `stats.trimmedMean(data, trim)` | {number}, number | number | усечённое |
| `stats.winsorMean(data, alpha)` | {number}, number | number | винзоризированное |
| `stats.weightedMean(data, weights)` | {number}, {number} | number | взвешенное |
| `stats.madMedian(data)` | {number} | number | медиана MAD |
| `stats.gini(data)` | {number} | number | индекс Джини |

### Статистика выборки

| Функция | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `stats.covariance(x, y)` | {number}, {number} | number | ковариация |
| `stats.correlation(x, y)` | {number}, {number} | number | корреляция |
| `stats.percentile(data, p)` | {number}, number | number | перцентиль |
| `stats.quartiles(data)` | {number} | table | квартили |
| `stats.iqr(data)` | {number} | number | межквартильный размах |
| `stats.outliers(data)` | {number} | {number} | выбросы |
| `stats.find(tbl, value)` | table, number | number? | индекс значения |

### Линейная регрессия и тесты

| Функция | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `stats.linReg(x, y)` | {number}, {number} | table | коэффициенты регрессии |
| `stats.linRegPred(model, xval)` | table, number | number | предсказание |
| `stats.r2(x, y, model)` | {number}, {number}, table | number | R² |
| `stats.tCDF(t, df)` | number, int | number | t-распределение |
| `stats.normalCDF(x)` | number | number | нормальное распределение |
| `stats.oneSampleTTest(data, mu0)` | {number}, number | table | t-тест (1 выборка) |
| `stats.twoSampleTTest(x, y, equalVar?)` | {number}, {number}, bool? | table | t-тест (2 выборки) |
| `stats.pairTTest(before, after)` | {number}, {number} | table | парный t-тест |
| `stats.linRegTTest(x, y)` | {number}, {number} | table | t-тест регрессии |
| `stats.testdata(n, a, b)` | int, number, number | {number} | тестовые данные |
| `stats.sex(data)` | {number} | number | skewness (alias?) |

---

## Aero API — аэродинамика

> **Мод:** cc_sable | **Модуль:** `aero` | **Загрузка:** автоматическая
> Все методы с `@raise` — вызывают ошибку вне измерений с физикой Sable.

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `getAirPressure(position)` | vector | number | давление в точке |
| `getGravity()` | — | vector | вектор гравитации |
| `getMagneticNorth()` | — | vector | магнитный север |
| `getUniversalDrag()` | — | number | универсальный драг |
| `getRaw()` | — | table | сырые данные физики |
| `getDefault()` | — | table | дефолтные данные физики |

**getRaw() возвращает:**
- `gravity` → vector
- `magneticNorth` → vector
- `baseGravity` → number
- `basePressure` → number
- `universalDrag` → number
- `airPressureFunction` → table (если есть)

---

## Vector API — стандартный CC: Tweaked

> **Встроенный модуль:** `require "vector"`

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `vector.new(x, y, z)` | number, number, number | vector | создание вектора |
| `v:copy()` | — | vector | копия |
| `v:add(other)` | vector | vector | сложение |
| `v:sub(other)` | vector | vector | вычитание |
| `v:mul(scalar)` | number | vector | умножение |
| `v:div(scalar)` | number | vector | деление |
| `v:neg()` | — | vector | отрицание |
| `v:dot(other)` | vector | number | скалярное произведение |
| `v:cross(other)` | vector | vector | векторное произведение |
| `v:len()` | — | number | длина |
| `v:len2()` | — | number | длина² |
| `v:dist(other)` | vector | number | расстояние |
| `v:dist2(other)` | vector | number | расстояние² |
| `v:normalize()` | — | vector | нормализация |
| `v:toTable()` | — | {x, y, z} | в таблицу |
| `#v` | — | number | длина (metamethod) |
| `v == other` | — | bool | равенство |

---

## Wired modem — периферии по кабелю

> **Блоки:** `wired_modem` + `cable` | **Тип:** `peripheral_hub`

### Как это работает

Модем ставится **вплотную к компьютеру** (с одной стороны) и **вплотную к блоку**
(с другой стороны). Между ними — кабель. Модем нужно **активировать**
(right click), иначе он виден как сторона, но удалённых периферий не отдаёт.

### ⚠️ Ключевое: API прозрачен

`peripheral.lua` сам подмешивает удалённые периферии:

```lua
function getNames()
    local results = {}
    for n = 1, #sides do
        local side = sides[n]
        if native.isPresent(side) then
            table.insert(results, side)
            if native.hasType(side, "peripheral_hub") then
                local remote = native.call(side, "getNamesRemote")
                for _, name in ipairs(remote) do
                    table.insert(results, name)   -- ← удалённые добавляются сюда
                end
            end
        end
    end
    return results
end
```

То же самое в `isPresent`, `getType`, `hasType`, `getMethods`, `call`, `wrap`, `find`.

**Значит `peripheral.find("cannon_mount")` находит пушку за кабелем.**
Никакого `callRemote` вручную писать не надо — это делается внутри.

### Имена удалённых периферий

Имя — то, что выдаёт сам блок при активации модема (обычно
`cannon_mount_0` или похожее). Посмотреть список:

```lua
local modem = peripheral.find("modem")
for _, name in ipairs(modem.getNamesRemote()) do
    print(name, modem.getTypeRemote(name))
end
```

### Низкоуровневые методы модема

| Метод | Аргументы | Возврат |
|---|---|---|
| `getNamesRemote()` | — | {string} |
| `isPresentRemote(name)` | string | bool |
| `getTypeRemote(name)` | string | {string} |
| `hasTypeRemote(name, type)` | string, string | {bool} |
| `getMethodsRemote(name)` | string | {{string}} |
| `callRemote(name, method, ...)` | string, string, ... | ... |
| `getNameLocal()` | — | {string}? |

> Обычно не нужны — высокоуровневый API делает то же самое.

### ⚠️ Ограничение: периферия только к компьютеру

Сундук нельзя подключить кабелем к пушке, а потом видеть его через пушку.
Кабель соединяет **компьютер** с блоком. Если нужно два блока — два модема
у компьютера или один модем + блок вплотную.

```
[chest] --- computer --- [modem] ~~~ cable ~~~ [modem] --- [cannon mount]
   напрямую                hub                    hub
```

### Сниппет: проверка сети

```lua
-- какие стороны — модемы
for _, side in ipairs({"top","bottom","left","right","front","back"}) do
    if peripheral.isPresent(side) and peripheral.hasType(side, "peripheral_hub") then
        local remote = peripheral.call(side, "getNamesRemote") or {}
        print(side, "hubs", #remote, "peripherals")
        for _, name in ipairs(remote) do
            print("  ", name, peripheral.getType(name))
        end
    end
end
```

---

## IArguments — тип для передачи аргументов

> Используется в API Create (DisplayLink, NixieTube, StockTicker и др.)

```lua
-- Создание IArguments из таблицы
local args = create.createArguments()
args:setString(1, "text")
args:setNumber(2, 42)
args:setBoolean(3, true)

-- Или из таблицы напрямую
local args = create.createArguments({
    {type = "string", value = "text"},
    {type = "number", value = 42}
})
```

---

## MethodResult — тип результата

> Возвращается методами `canTrainReach()`, `distanceTo()`, `search()`

```lua
local ok, data = result:isSuccess()
if ok then
    print(data)
else
    print("Error:", result:getError())
end
```

---

## Сниппеты

### Мониторинг сублевела

```lua
local sublevel = require "rom/apis/sublevel"

if not sublevel.isInPlotGrid() then
    error("Not on a Sub-Level!")
end

local pose = sublevel:getLogicalPose()
print("Position:", pose.position.x, pose.position.y, pose.position.z)
print("Orientation:", pose.orientation:toEuler())

local vel = sublevel:getLinearVelocity()
print("Velocity:", vel.x, vel.y, vel.z)

local mass = sublevel:getMass()
print("Mass:", mass)
```

### PID-стабилизация гироскопа

```lua
local pid = require "rom/modules/main/advanced_math/pid"
local gimbal = peripheral.find("gimbal_sensor")

-- ПИД для каждого угла
local pitch_pid = pid.new(0, 2.0, 0.5, 1.0)
local yaw_pid = pid.new(0, 2.0, 0.5, 1.0)
local roll_pid = pid.new(0, 2.0, 0.5, 1.0)

while true do
    local angles = gimbal:getAngles()
    local rates = gimbal:getAngularRates()
    
    local pitch_out = pitch_pid:step(angles[1], 0.05)
    local yaw_out = yaw_pid:step(angles[2], 0.05)
    local roll_out = roll_pid:step(angles[3], 0.05)
    
    print(string.format("P:%.1f→%.2f  Y:%.1f→%.2f  R:%.1f→%.2f",
        angles[1], pitch_out, angles[2], yaw_out, angles[3], roll_out))
    
    os.sleep(0.05)
end
```

### Статистика скорости

```lua
local stats = require "rom/modules/main/advanced_math/stats"
local velocities = {}

local sensor = peripheral.find("velocity_sensor")
for i = 1, 100 do
    table.insert(velocities, sensor:getVelocity())
    os.sleep(0.1)
end

print("Mean velocity:", stats.mean(velocities))
print("Std dev:", stats.stdev(velocities))
print("Max:", stats.max(velocities))
print("Min:", stats.min(velocities))
print("Median:", stats.median(velocities))
```

### Аэродинамика

```lua
-- получить гравитацию измерения
local g = aero.getGravity()
print("Gravity:", g.x, g.y, g.z, "magnitude:", #g)

-- давление на высоте
local pos = vector.new(0, 100, 0)
local pressure = aero.getAirPressure(pos)
print("Pressure at y=100:", pressure)

-- универсальный драг
local drag = aero.getUniversalDrag()
print("Universal drag:", drag)
```

### Matrix → Quaternion

```lua
local matrix = require "rom/apis/matrix"
local quaternion = require "rom/apis/quaternion"

-- создать единичную матрицу 3×3
local m = matrix.identity(3, 3)

-- получить кватернион
local q = quaternion.fromMatrix(m)
print("Identity quaternion:", q)

-- получить эйлеровы углы
local p, y, r = q:toEuler()
print("Euler:", math.deg(p), math.deg(y), math.deg(r))
```

### Stats — корреляция и регрессия

```lua
local stats = require "rom/modules/main/advanced_math/stats"

-- данные: время vs скорость
local time = {1, 2, 3, 4, 5}
local speed = {10, 21, 29, 42, 51}

-- линейная регрессия
local model = stats.linReg(time, speed)
print("Slope:", model.slope, "Intercept:", model.intercept)

-- предсказание
print("Predicted at t=6:", stats.linRegPred(model, 6))

-- R²
print("R²:", stats.r2(time, speed, model))

-- корреляция
print("Correlation:", stats.correlation(time, speed))
```
