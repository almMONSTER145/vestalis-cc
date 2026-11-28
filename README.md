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
```

`SigDump` читает jar через `java.util.zip` и запускает `javap` только для
классов с аннотацией `LuaFunction`. 57 с на 148 jar / 47 000 классов.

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
_tools/         SigDump.java, diff-sigs.sh, выгрузки, конфиги TOML
_probe/         разовые проверки на локальном Lua (README внутри)
temp_tests/     тесты в игре (t10…t35)
t31…t35_log.txt логи прогонов
```

## Лицензия

Справочники — производная работа от байткода модов. Имена классов,
методов и константы принадлежат их авторам. Текст описаний — мой.
