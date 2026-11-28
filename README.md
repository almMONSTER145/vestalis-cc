# Vestalis CC — справочник по ComputerCraft API

Справочники по CC-API для Minecraft-сборки **Vestalis Surv10**
(NeoForge 1.21.1, 183 мода). Плюс полный разбор автопушки с радарным
наведением и пять прогонов в игре.

Всё получено из **байткода модов** (`javap -p -c -constants`), данных
рецептов и измерений в игре. Ничего не взято из вики или по памяти.

## Что внутри

| файл | что |
|---|---|
| [docs/INDEX.md](docs/INDEX.md) | точка входа: карта «мне нужно X → файл + раздел», номера строк разделов |
| [docs/PHYSICS.md](docs/PHYSICS.md) | физика сублевелов, тяга, конфиги sable и aeronautics |
| [docs/CC-FLIGHT.md](docs/CC-FLIGHT.md) | propulsion, avionics, aeronautics, simulated |
| [docs/CC-POWER.md](docs/CC-POWER.md) | энергетика, кинетика, логистика, Numismatics |
| [docs/CC-SENSORS.md](docs/CC-SENSORS.md) | радары, датчики, навигация, vista |
| [docs/CC-RAIL.md](docs/CC-RAIL.md) | поезда, simurail, лифты |
| [docs/CC-WEAPONS.md](docs/CC-WEAPONS.md) | пушки, баллистика, боеприпасы, конфиг CBC |
| [docs/CC-NEOPERIPHERAL.md](docs/CC-NEOPERIPHERAL.md) | neoperipheral: 18 периферий, 144 метода |
| [docs/AUTOCANNON.md](docs/AUTOCANNON.md) | автопушка: цепочка, константы, разбор create_radar 0.4.9.4 |
| [docs/AUTOCANNON-HISTORY.md](docs/AUTOCANNON-HISTORY.md) | архив: прогоны T31–T35, отвергнутые гипотезы |
| [docs/CC-CORE.md](docs/CC-CORE.md) | ядро: sublevel, quaternion, matrix, PID |

## Подключение к модели

[AISTUDIO.md](AISTUDIO.md) — правила для System instructions, 14 готовых
raw-ссылок для URL context и четыре контрольных вопроса, по которым видно,
подхватился справочник или модель отвечает по памяти.

## Покрытие

**126 классов с `@LuaFunction`, 886 методов, 13 модов.** Из них 38 классов
и 230 методов — сам cc-tweaked (встроенные `fs`, `os`, `term`, `http`,
`turtle`, `monitor` и generic inventory/fluid/energy). Остальные
**88 периферий и 656 методов** — моды.

Сверено с выгрузкой `_tools/sigs-surv10.txt`.

## Инструменты

```bash
# Выгрузка периферий из jar напрямую (JDK 11+)
java _tools/SigDump.java "<путь к mods>" _tools/sigs-out.txt

# Сравнение двух выгрузок
bash _tools/diff-sigs.sh _tools/sigs-surv10.txt _tools/sigs-surv11.txt
bash _tools/diff-sigs.sh _tools/sigs-surv10.txt _tools/sigs-surv11.txt --signatures

# Сводная таблица периферий (методы, mainThread, имена типов)
bash _tools/periph-table.sh > _tools/peripherals.txt
```

`SigDump` читает jar через `java.util.zip` и запускает `javap` только для
классов с аннотацией `LuaFunction`. 57 с на 148 jar / 47 000 классов.

`peripherals.txt` — производный файл, не редактировать руками. Колонка имени
заполнена только там, где имя подтверждено `getType()` в байткоде или вызовом
`peripheral.getType()` в игре; `unverified` в wrap не передавать. `NONE:no
type name` — generic-источник без имени типа, искать по методам.

## Источники истины

| что | где |
|---|---|
| периферии и методы | [_tools/sigs-surv10.txt](_tools/sigs-surv10.txt) — выгрузка `SigDump.java` |
| сводка по классам | [_tools/peripherals.txt](_tools/peripherals.txt) — имя типа, методы, MT |
| конфиги модов | `_tools/*.toml` |
| параметры снарядов | `data/createbigcannons/munition_properties/projectiles/*.json` |
| материалы автопушек | `data/example_createbigcannons/autocannon_materials/*.json` |
| результаты прогонов | `t31_log.txt`, `t32_log.txt`, `t34_log.txt`, `t35_log.txt` |

## Правила работы со справочниками

1. Справочники описывают **Surv10**. CreateYans6 — тестовый инстанс: другой
   набор модов и `create_radar` 0.4.4 вместо 0.4.9.4, различия помечены в тексте.
2. Факты с пометкой «байткод» или «измерено» закрыты, перепроверять не нужно.
3. `docs/AUTOCANNON-HISTORY.md` — архив прогонов T31–T35 и отвергнутых гипотез.
4. Имена периферий подтверждены `getType()` в байткоде или вызовом
   `peripheral.getType()` в игре. Префиксы не угадываются: `Numismatics_Depositor`
   (не `BrassDepositor`), `view_finder`, `coe_vein_finder`.
5. У периферий `create_radar` имени типа нет вообще — все шесть зарегистрированы
   через `registerGenericSource` и не переопределяют `getType()`. Любой
   `peripheral.find("radar_bearing")` вернёт nil; искать по набору методов
   (функция `findByMethods` в `docs/CC-SENSORS.md`).
6. `MT` в таблицах методов = `mainThread=true`. В сводной таблице модов в
   `docs/INDEX.md` такого столбца нет — там последний столбец «Сверено».

## Ограничения сборки

Три факта, которые ломают наивные решения:

**1. Управлять пушкой из Lua на Surv10 нельзя.** Периферии `cannon_mount`
с `fire()` в сборке нет. `createbigcannons:cannon_mount` — это kinetic-блок
от `create_avionics` с 10 методами чтения (`getSpeed`, `isOverstressed`,
generic-транспорт). Нужен `neoperipheral`, которого в Surv10 нет.

**2. `create_radar` 0.4.9.4 считает лид сам.** Ручной `setAngle` на
`pitch_controller`/`yaw_controller` перезаписывается каждый тик, если есть
активный трек.

**3. `WeaponFiringControl.tick()` гасит ручную стрельбу.** Без активного
трека `stopFireCannon()` вызывается 20 раз в секунду, так что
`fire_controller:fireOn()` не держится.

## Границы применимости

Все пять прогонов автопушки шли на **14–55 блоках**. Числа в
`AUTOCANNON.md` раздел 1 — про стрельбу в упор по бегающему игроку.
Дальше 150 блоков поведение не проверено.

## Структура

```
docs/           справочники (11 файлов)
AISTUDIO.md     подключение справочников к модели: правила, raw-ссылки, тесты
_tools/         SigDump.java, diff-sigs.sh, periph-table.sh, выгрузки, TOML
_probe/         разовые проверки на локальном Lua (README внутри)
temp_tests/     тесты в игре (t10…t35)
t31…t35_log.txt логи прогонов
```

## Лицензия

Справочники — производная работа от байткода модов. Имена классов,
методов и константы принадлежат их авторам. Текст описаний — мой.
