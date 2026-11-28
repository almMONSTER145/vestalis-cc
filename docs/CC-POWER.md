# CC-POWER.md — Энергетика и промышленность

> **Источники:** electroenergetics 1.2.0, create 6.0.10, createfactorycontroller 1.2.1,
> tfmg 1.3.2a (generic fluid-обёртка), cc-tweaked декомпиляция
> **MT** = mainThread=true

---

## ⚠️ Общие правила

- **MT-методы** — блокируют поток сервера. Опрос ≤ 10 раз/сек.
- Generic-методы (fluid, energy, items) работают с любым блоком, поддерживающим соответствующий capability.

---

## Generic-методы CC (универсальные)

> Работают с **любым** блоком, имеющим соответствующий capability (fluid, energy, items).
> **Тип периферии:** `energy_storage`, `fluid_storage`, `inventory`.

### Energy Methods — энергия (GenericPeripheral)

> **getType()** → `"energy_storage"`, **id()** → `"computercraft:energy"`

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `getEnergy()` | — | int | текущее кол-во FE (`getEnergyStored()`) |
| `getEnergyCapacity()` | — | int | макс. ёмкость FE (`getMaxEnergyStored()`) |

### Fluid Methods — жидкости (GenericPeripheral)

> **getType()** → `"fluid_storage"`, **id()** → `"computercraft:fluid"`

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `tanks()` | — | table | `{slot+1 → {name, amount, capacity, fluidName}}` |
| `pushFluid(toName, [limit], [fluidName])` | string, opt int, opt string | int | Закачать в соседний блок (объём передан) |
| `pullFluid(fromName, [limit], [fluidName])` | string, opt int, opt string | int | Забрать из соседнего блока (объём передан) |

> **limit** — макс. мБ за один вызов (по умолч. MAX_VALUE). **fluidName** — необязательный фильтр по названию fluid.

**Пример:**
```lua
-- проверить уровень воды в соседнем танке
local tanks = peripheral.call("tank_side", "tanks")
for slot, tank in pairs(tanks) do
    print("slot", slot, tank.fluidName, tank.amount, "/", tank.capacity)
end
-- закачать 1000 мБ воды в соседний блок
peripheral.call("tank_side", "pullFluid", "water_tank", 1000)
-- закачать только воду (с фильтром)
peripheral.call("tank_side", "pullFluid", "water_tank", 1000, "water")
```

### Inventory Methods — предметы (GenericPeripheral)

> **getType()** → `"inventory"`, **id()** → `"computercraft:inventory"`

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `size()` | — | int | кол-во слотов |
| `list()` | — | table | `{slot → {name, count, maxCount, nbt}}` |
| `getItemDetail(slot)` | int | table? | данные предмета в слоте (nullable) |
| `getItemLimit(slot)` | int | long | макс. предмет в слоте |
| `pushItems(toName, fromSlot, limit, [toSlot])` | string, int, int, opt int | int | Переместить в соседний |
| `pullItems(fromName, toSlot, limit, [fromSlot])` | string, int, int, opt int | int | Забрать из соседнего |

**Подтверждено в игре:** обычный сундук рядом с компьютером даёт
`minecraft:chest` с типом `inventory` и полным набором методов:

```
Attached Peripherals:
    right (minecraft:chest, inventory)
> peripheral.getMethods("right")
size, getItemDetail, pullItems, list, pushItems, getItemLimit
```

**Работает с любым блоком, имеющим `IItemHandler`:** сундуки, бочки,
воронки, механические руки, а также `cannon_mount`/`fixed_mount`
(но у них handler отдаёт `null`, если пушка не автопушка — см. CC-WEAPONS.md).

> ⚠️ **`pushItems` работает только между перифериями, доступными компьютеру.**
> Сундук должен быть приставлен к компьютеру (напрямую или через
> `wired modem`). Сундук, стоящий на пушке, но не подключённый к
> компьютеру, для `pushItems` невидим.

### Redstone Methods — встроенное API компьютера

> **НЕ GenericPeripheral!** Это встроенное API компьютера/карты расширения.

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `getOutput(side)` | ComputerSide | bool | выход > 0 |
| `setOutput(side, on)` | ComputerSide, bool | void | 15/0 |
| `getInput(side)` | ComputerSide | bool | вход > 0 |
| `getAnalogOutput(side)` | ComputerSide | int | 0–15 |
| `setAnalogOutput(side, value)` | ComputerSide, int | void | 0–15 |
| `getAnalogInput(side)` | ComputerSide | int | 0–15 |
| `getBundledOutput(side)` | ComputerSide | int | битовая маска |
| `setBundledOutput(side, output)` | ComputerSide, int | void | |
| `getBundledInput(side)` | ComputerSide | int | |

---

## Electroenergetics — энергосеть

> Переменная мощность, напряжение, аккумуляторы, счётчики.

### AccumulatorPeripheral — аккумулятор

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `getWattHours()` | — | double | accumulated energy (Wh) |
| `getCapacity()` | — | double | макс. ёмкость (Wh) |
| `getChargePercentage()` | — | double | 0–100% |
| `getCellChargePercentage(idx)` | int | double | % ячейки |
| `getCellWattHours(idx)` | int | double | Wh ячейки |
| `getCellCapacity()` | — | double | ёмкость 1 ячейки |
| `hasTwoCells()` | — | bool | двухъячеечный? |

### ElectricGaugePeripheral — датчик напряжения/тока

| Метод | Возврат | Заметка |
|---|---|---|
| `getValue()` | double | текущее значение (вольт/ампер/Вт) |

### EnergyMeterPeripheral — счётчик энергии

| Метод | Возврат | Заметка |
|---|---|---|
| `isConnected()` | bool | подключён к сети? |
| `getTotalEnergy()` | double | суммарно потреблено/произведено (Wh) |

### ⚙️ Настройки electroenergetics-server.toml

| Параметр | Значение |
|---|---|
| `wattFeTConversionRate` | **34.0** (1 Вт = 34 FE/тик) |
| `converterMaxPower` | **100.0 кВт** |
| `wireLength` | 128 м |
| `bundledWireLength` | 64 м |
| `heavilyInsulatedWireLength` | 32 м |
| `busWireLength` | 8 м |
| `catenaryLength` | 64 м |
| `maxFuseAmperage` | 500 A |
| `wiresBreak` | true |
| `enableElectrocution` | true |
| `componentDamage` | true |

### Rotor (генератор)

| Параметр | Значение |
|---|---|
| `rotorStressMultiplier` | 1.0 |
| `rotorPowerMultiplier` | 48.0 (FE/тик на 1 SU) |

---

## Create — кинетическая энергия

### StressGaugePeripheral — датчик нагрузки

| Метод | Возврат | Заметка |
|---|---|---|
| `getStress()` | float | текущая нагрузка (SU) |
| `getStressCapacity()` | float | макс. нагрузка (SU) |

### SpeedControllerPeripheral — контроллер скорости

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `setTargetSpeed(speed)` | int | — | целевая скорость |
| `getTargetSpeed()` | — | float | текущая |

### SpeedGaugePeripheral — датчик скорости

| Метод | Возврат | Заметка |
|---|---|---|
| `getSpeed()` | float | скорость (об/мин) |

### CreativeMotorPeripheral — креативный мотор

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `setGeneratedSpeed(speed)` | int | — | бесконечная мощность |
| `getGeneratedSpeed()` | — | float | текущая |

### SequencedGearshiftPeripheral — секвенсор (create)

> ⚠️ В **create** секвенсор имеет только 3 метода. Полный набор (`getInstructions`, `start`, `stop`) — у версии из **create_avionics** (см. CC-FLIGHT.md).

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `rotate(args)` | IArguments | — | MT, добавить команду поворота |
| `move(args)` | IArguments | — | MT, добавить команду движения |
| `isRunning()` | — | bool | выполняется? |

### RedstoneRequesterPeripheral — редстоун-запрос

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `request()` | — | — | запросить craft |
| `setRequest(filters)` | table | — | фильтры |
| `setCraftingRequest(filters)` | table | — | craft запрос |
| `getRequest()` | — | table | текущий запрос |
| `getConfiguration()` | — | string | |
| `setConfiguration(cfg)` | string | — | |
| `setAddress(addr)` | string | — | адрес |
| `getAddress()` | — | string | адрес |

### PackagerPeripheral — упаковка предметов

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `makePackage()` | — | bool | упаковать |
| `list()` | — | table | слоты |
| `getItemDetail(slot)` | int | table | данные предмета |
| `getAddress()` | — | string | |
| `setAddress(addr)` | string | — | |
| `getConfiguration()` | — | string | |
| `setConfiguration(cfg)` | string | — | |

### PostboxPeripheral — почтовый ящик

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `list()` | — | table | слоты |
| `getItemDetail(slot)` | int | table | предмет |
| `getAddress()` | — | string | |
| `setAddress(addr)` | string | — | |
| `getConfiguration()` | — | string | |
| `setConfiguration(cfg)` | string | — | |

### RepackagerPeripheral — переупаковка

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `makePackage()` | — | bool | |
| `list()` | — | table | слоты |
| `getItemDetail(slot)` | int | table | предмет |
| `getAddress()` | — | string | |
| `setAddress(addr)` | string | — | |
| `getPackage()` | — | table | текущая посылка |

### StickerPeripheral — этикетка

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `extend()` | — | bool | вытянуть |
| `retract()` | — | bool | втянуть |
| `toggle()` | — | bool | переключить |
| `isExtended()` | — | bool | вытянута? |
| `isAttachedToBlock()` | — | bool | приклеена? |

### StockTickerPeripheral — тикер склада

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `stock(detailed)` | bool | table | состояние склада |
| `getStockItemDetail(slot)` | int | table | предмет |
| `requestFiltered(addr, filters)` | string, table | int | запросить |
| `list()` | — | table | слоты |
| `getItemDetail(slot)` | int | table | предмет |

### DisplayLinkPeripheral — дисплейное соединение

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `setCursorPos(x, y)` | int, int | — | |
| `getCursorPos()` | — | table | [x, y] |
| `getSize()` | — | table | [w, h] |
| `write(text)` | string | — | |
| `writeBytes(args)` | IArguments | — | |
| `clearLine()` | — | — | |
| `clear()` | — | — | |
| `update()` | — | — | обновить |
| `isColor()` | — | bool | цветной? |
| `isColour()` | — | bool | цветной? |

### NixieTubePeripheral — трубка Николы

| Метод | Аргументы | Заметка |
|---|---|---|
| `setText(args)` | IArguments | текст |
| `setTextColour(colour)` | string | цвет |
| `setTextColor(color)` | string | цвет |
| `setSignal(args)` | IArguments | сигнал |

### FrogportPeripheral — фрогпорт

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `list()` | — | table | слоты |
| `getItemDetail(slot)` | int | table | предмет |
| `getAddress()` | — | string | |
| `setAddress(addr)` | string | — | |
| `getConfiguration()` | — | string | |
| `setConfiguration(cfg)` | string | — | |

### PackageLuaObject — объект посылки

| Метод | Возврат | Заметка |
|---|---|---|
| `isEditable()` | bool | |
| `getAddress()` | string | адрес |
| `setAddress(addr)` | string | — |
| `list()` | table | слоты |
| `getItemDetail(slot)` | int, table | предмет |
| `getOrderData()` | table | данные заказа |

### PackageOrderLuaObject — заказ

| Метод | Возврат | Заметка |
|---|---|---|
| `getOrderID()` | int | ID заказа |
| `getIndex()` | int | индекс |
| `isFinal()` | bool | финальный? |
| `getLinkIndex()` | int | индекс ссылки |
| `isFinalLink()` | bool | финальная ссылка? |
| `list()` | table | предметы |
| `getItemDetail(slot)` | int, table | предмет |
| `getCrafts()` | table | крафты |

### TableClothShopPeripheral — магазин

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `isShop()` | — | bool | магазин? |
| `getAddress()` | — | string | |
| `setAddress(addr)` | string | — | |
| `getPriceTagItem()` | — | table | ценник |
| `setPriceTagItem(itemName)` | opt string | — | |
| `getPriceTagCount()` | — | int | кол-во |
| `setPriceTagCount(arg)` | opt int | — | |
| `getWares()` | — | table | товары |
| `setWares(args)` | IArguments | — | |

### TrackObserverPeripheral — наблюдатель рельсов

| Метод | Возврат | Заметка |
|---|---|---|
| `isTrainPassing()` | bool | поезд на рельсе? |

---

## CreateFactoryController — конвейеры и логика

> **Мод:** createfactorycontroller 1.2.1. **Периферия:** `factory_controller`
> **Все 8 методов — MT** (блокируют поток сервера).

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `getInfo()` | — | table | информация о контроллере |
| `getNetworks()` | — | list | список сетей |
| `getComponents()` | — | list | компоненты |
| `getGauges()` | — | list | датчики |
| `getLogicTubes()` | — | list | логические трубки |
| `getMissingLinks()` | — | list | пропущенные ссылки |
| `getPromiseCountForGauge(net, gaugeId)` | string, string | int | обещаний для датчика |
| `getPromiseCountForAddress(net, addr)` | string, string | int | обещаний для адреса |

Методов записи нет: периферия **только читает** состояние сети. Управлять
конвейерами через CC нельзя — только наблюдать и считать обещания.

Поскольку все методы MT, опрашивать чаще 10 раз в секунду нельзя:
`getComponents()` и `getGauges()` возвращают списки таблиц и на большой
фабрике могут быть тяжёлыми.

---

## CreateNumismatics — банк, магазины, торговля

> **Мод:** CreateNumismatics 1.1.0. 4 периферии, 24 метода.
> **Имена с префиксом `Numismatics_`** (проверено `getType()` в байткоде),
> и одно **не совпадает с именем класса**:
> `BrassDepositorPeripheral` → `Numismatics_Depositor`.

| Класс | `getType()` |
|---|---|
| `BankTerminalPeripheral` | `Numismatics_BankTerminal` |
| `BrassDepositorPeripheral` | `Numismatics_Depositor` |
| `SalepointPeripheral` | `Numismatics_Salepoint` |
| `VendorPeripheral` | `Numismatics_Vendor` |

### BankTerminal — банковский терминал

> **Периферия:** `Numismatics_BankTerminal`

| Метод | Аргументы | Возврат | MT | Заметка |
|---|---|---|---|---|
| `getAccounts()` | — | list\<string\> | — | список счетов |
| `getAccountLabel(id)` | string | string | — | название счёта |
| `isPlayerOwned(id)` | string | bool | — | счёт игрока? |
| `getBalance(id)` | string | int | — | баланс |
| `getSubAccounts(id)` | string | list\<string\> | — | подключённые счета |
| `getSubAccountLabel(id, sub)` | string, string | string | — | |
| `getMaxAvailableWithdrawal(id, sub)` | string, string | int | — | сколько можно снять |
| `transfer(id, sub, to, amount)` | string×3, int | — | **MT** | перевод |

Единственный метод, меняющий состояние, — `transfer`. Остальные читают.
Баланс в **центах** (внутренняя единица мода), не в монетах.

### BrassDepositor — приёмник монет

> **Периферия:** `Numismatics_Depositor` (не `BrassDepositor`!)

| Метод | Аргументы | Возврат | MT |
|---|---|---|---|
| `setCoinAmount(coin, amount)` | string, int | — | **MT** |
| `setTotalPrice(price)` | int | — | **MT** |
| `getTotalPrice()` | — | int | — |
| `getPrice(coin)` | string | int | — |

### Salepoint — точка продажи

> **Периферия:** `Numismatics_Salepoint`

| Метод | Аргументы | Возврат | MT |
|---|---|---|---|
| `setCoinAmount(coin, amount)` | string, int | — | **MT** |
| `setTotalPrice(price)` | int | — | **MT** |
| `getTotalPrice()` | — | int | — |
| `getPrice(coin)` | string | int | — |
| `getSaleObject()` | — | table | — |
| `getTransaction()` | — | table | **MT** |
| `startTransaction(buyer, account, amount)` | string, string, int | — | **MT** |
| `cancelTransaction()` | — | — | **MT** |

`Salepoint` — надмножество `BrassDepositor`: те же 4 метода плюс
транзакции. Пять из восьми методов MT.

### Vendor — торговый автомат

> **Периферия:** `Numismatics_Vendor`

| Метод | Аргументы | Возврат | MT |
|---|---|---|---|
| `setCoinAmount(coin, amount)` | string, int | — | **MT** |
| `setTotalPrice(price)` | int | — | **MT** |
| `getTotalPrice()` | — | int | — |
| `getPrice(coin)` | string | int | — |

Полностью совпадает с `BrassDepositor` по набору методов. Разница только в
блоке.

> ⚠️ **Не все методы доступны всегда.** `getMaxAvailableWithdrawal` и часть
> других могут ответить строкой `"Function disabled by config"` — это
> выключенная в конфиге мода возможность, а не ошибка CC. Проверять тип
> возврата перед арифметикой.

---

## TFMG — двигатели и топливо

> **Нет CC-API**, но использует `SmartFluidTank` → доступны generic-методы.

### Управление топливом через generic

```lua
-- проверить уровень топлива в двигателе tfmg
local tanks = peripheral.call("tfmg_side", "tanks")
for _, tank in ipairs(tanks) do
    print(tank.fluidName, tank.amount, "/", tank.capacity)
end

-- подать топливо (название fluid из Minecraft)
peripheral.call("tfmg_side", "pullFluid", "steam", 1000)
-- или жидкое топливо
peripheral.call("tfmg_side", "pullFluid", "oil", 500)
```

### ⚙️ Настройки tfmg-common.toml

| Параметр | Значение |
|---|---|
| `enginePower` | 100.0% (мощность двигателя) |
| `engineElectricPower` | 100.0% (электрическая мощность) |
| `polarizerChargeRate` | FE/тик |

---

## Create — стресс (нагрузка)

### ⚙️ create-server.toml

| Параметр | Значение |
|---|---|
| `disableStress` | false |
| `mediumStressImpact` | **4.0 SU** |
| `highStressImpact` | **8.0 SU** |
| `mediumCapacity` | **256.0 SU** |

### StirlingEnginePeripheral — стирлинг (из propulsion)

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `getRpm()` | — | int | обороты |
| `setSpeed(target)` | 0–64 | — | 16 = 4096 SU |
| `setActive(active)` | bool | — | вкл/выкл |

### ⚙️ createpropulsion-common.toml

| Параметр | Значение |
|---|---|
| `stirlingEngineStress` | **16.0** (→ 4096 SU) |

---

## Станция и поезда (create)

### StationPeripheral — станция

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `assemble()` | — | — | собрать поезд |
| `disassemble()` | — | — | разобрать |
| `setAssemblyMode(mode)` | bool | — | режим сборки |
| `isInAssemblyMode()` | — | bool | |
| `getStationName()` | — | string | |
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

### SignalPeripheral — сигнал

| Метод | Аргументы | Возврат | Заметка |
|---|---|---|---|
| `getState()` | — | string | состояние |
| `isForcedRed()` | — | bool | принудительно красный? |
| `setForcedRed(state)` | bool | — | |
| `listBlockingTrainNames()` | — | table | заблокированные поезда |
| `getSignalType()` | — | string | тип сигнала |
| `cycleSignalType()` | — | — | переключить тип |

---

## Сниппеты

### Управление энергосетью

```lua
-- мониторинг электростанции
local meter = peripheral.find("energy_meter")
local gauge = peripheral.find("electric_gauge")
local accumulator = peripheral.find("accumulator")

while true do
    print("Energy:", meter.getTotalEnergy(), "Wh")
    print("Voltage:", gauge.getValue())
    print("Accumulator:", accumulator.getChargePercentage(), "%")
    os.sleep(5)
end
```

### Перемещение предметов между танками

```lua
-- перекачать воду из источника в приёмник
local source = peripheral.find("water_source")
local dest = peripheral.find("water_tank")

local tanks = source.tanks()
for _, tank in ipairs(tanks) do
    if tank.fluidName == "water" and tank.amount > 0 then
        dest.pushFluid(tank.id, tank.amount)
    end
end
```

### Управление конвейером

```lua
local controller = peripheral.find("factory_controller")
local networks = controller.getNetworks()
local components = controller.getComponents()

print("Components:", #components)
for _, comp in ipairs(components) do
    print(comp.id, comp.type)
end
```

### Станция — отправить поезд

```lua
local station = peripheral.find("station")
station.setSchedule({
    {station = "depot", time = 0},
    {station = "mine", time = 300},
    {station = "depot", time = 600}
})
station.assemble()
```
