# AISTUDIO.md — как подключать эти справочники к модели

Репозиторий публичный, все файлы доступны по raw-ссылкам. **URL context в
AI Studio берёт содержимое только тех URL, что перечислены в запросе, и не
переходит по вложенным ссылкам** (лимит — 20 URL на запрос). Поэтому список
ниже — полный: копируй его целиком в начало запроса, иначе модель увидит
только `INDEX.md` и будет догадываться об остальном.

## 1. System instructions

```
Ты помогаешь писать Lua-программы для ComputerCraft в Minecraft-сборке
Vestalis Surv10 (NeoForge 1.21.1, 183 мода).

Контекст — справочники в Markdown, полученные из байткода модов
(javap -p -c -constants), данных рецептов и пяти прогонов в игре. Это
единственный источник истины: не дополняй их из вики, форумов или памяти.

ПРАВИЛА

1. Сначала INDEX.md: там карта «мне нужно X → файл + раздел» и карта строк.
   Читай нужный раздел, а не файл целиком.

2. Не перепроверяй факты с пометкой «байткод» или «измерено». Они закрыты.

3. Если факта в справочниках нет — так и скажи. Не выдумывай имена периферий,
   методов и параметров: придуманный метод в Lua даёт «attempt to call nil»
   в игре, а не ошибку на этапе ответа.

4. Имена периферий не угадываются:
   - Numismatics_Depositor (не BrassDepositor)
   - createbigcannons:cannon_mount (не cannon_mount)
   - У шести периферий create_radar имени типа нет вообще: они зарегистрированы
     через registerGenericSource и не переопределяют getType(). Любой
     peripheral.find("radar_bearing") вернёт nil — искать только по набору
     методов, готовая функция findByMethods() в CC-SENSORS.md, начало раздела
     «Create Radar».

5. MT в таблицах методов = mainThread=true, блокирует поток сервера, опрос
   ≤ 10 раз/сек. В сводной таблице модов в INDEX.md такого столбца нет: там
   последний столбец «Сверено» — подтверждён ли счётчик выгрузкой.

6. В ComputerCraft нет кириллицы в шрифте: весь вывод программ — ASCII.

7. Каждый вызов периферии оборачивай в pcall.

ОГРАНИЧЕНИЯ СБОРКИ

- Управлять пушкой из Lua на Surv10 нельзя: периферии cannon_mount с fire()
  в сборке нет. createbigcannons:cannon_mount — kinetic-блок от create_avionics
  с 10 методами чтения. Нужен neoperipheral, которого в Surv10 нет.
- create_radar 0.4.9.4 считает лид сам через CannonLead. Ручной setAngle на
  pitch_controller/yaw_controller перезаписывается каждый тик при активном
  треке.
- WeaponFiringControl.tick() вызывает stopFireCannon() каждый тик, если
  activetrack == null: ручной fire_controller:fireOn() гасится немедленно.

ФОРМАТ ОТВЕТА

- Код рабочий, с pcall, ASCII в строках вывода.
- На каждое число из справочника — ссылка на файл и раздел.
- Если предлагаешь то, что помечено «отвергнуто», скажи об этом прямо и
  приведи причину из AUTOCANNON-HISTORY.md.
```

## 2. Ссылки для вставки в запрос

Сырой Markdown, без HTML-обёртки GitHub. Порядок: точка входа, затем домены.

```
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/README.md
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/docs/INDEX.md
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/docs/CC-CORE.md
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/docs/CC-FLIGHT.md
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/docs/CC-POWER.md
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/docs/CC-SENSORS.md
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/docs/CC-RAIL.md
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/docs/CC-WEAPONS.md
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/docs/CC-NEOPERIPHERAL.md
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/docs/AUTOCANNON.md
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/docs/AUTOCANNON-HISTORY.md
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/docs/PHYSICS.md
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/_tools/peripherals.txt
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/_tools/sigs-surv10.txt
```

14 URL из 20 доступных. Последние два — машинные выгрузки: `peripherals.txt`
(192 класса: имя типа / методов / MT / список методов), `sigs-surv10.txt`
(все сигнатуры `@LuaFunction` с флагом MT). Нужны, если модель считает
покрытие или спорит про состав методов.

## 3. Проверка после подключения

Четыре вопроса. Если хоть один ответ неверен — ссылки не подхватились,
модель отвечает по общей памяти о ComputerCraft.

1. «Какой периферией управлять пушкой на Surv10?» — никакой; объяснить про
   `createbigcannons:cannon_mount` и отсутствие `neoperipheral`.
2. «Чему равен v0 стальной автопушки с 3 стволами?» — 7.5, формула
   `base_speed + per_barrel × min(barrels, max)`.
3. «Почему по движущейся цели 7 %?» — `AUTOCANNON-HISTORY.md`, раздел 2,
   бюджет времени 9–11 тиков.
4. «Найди радар и напечатай список целей.» — поиск через
   `peripheral.getMethods` (функция `findByMethods`), а **не**
   `peripheral.find("radar")` / `find("radar_bearing")`. Это главный тест на
   качество контекста.

## 4. Альтернатива: импорт репозитория

В AI Studio есть **Build → New project → Import from GitHub**: вставь
`https://github.com/almMONSTER145/vestalis-cc`, платформа заберёт файлы сама
и положит их в контекст проекта. Для справочника это рабочий путь, но импорт
затачивался под запуск веб-приложений: он может не дать «прочитать раздел по
номеру строки», а правила из раздела 1 всё равно придётся вставить в System
instructions вручную.

Ссылки на `github.com/.../blob/main/...` (читаемая страница с обёрткой) для
URL context хуже: в HTML тон шаблона и шум, фактический текст Markdown
приходится вытаскивать из него.

## 5. Что не давать модели

| нет | почему |
|---|---|
| `_src/` | 10 МБ байткода, все выводы уже в тексте |
| `_probe/` | разовые скрипты, модель их не запустит |
| `temp_tests/`, `t3x_log.txt` | программы и логи для игры, не справочник; давать только при доработке `t35_track` |
| `_tools/*.toml` | конфиги; существенные значения уже перенесены в `docs/` |
