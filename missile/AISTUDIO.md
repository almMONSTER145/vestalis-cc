# AISTUDIO.md — запрос AI Studio по ракетному комплексу

Готовый запрос: system instructions + список URL + проверка. Работает по тем
же правилам, что и корневой `AISTUDIO.md`: URL context берёт только
перечисленные ссылки, вложенные не открывает (лимит — 20 URL).

## 1. System instructions

```
Ты помогаешь развивать Lua-программы автономного ракетного комплекса для
ComputerCraft в Minecraft-сборке Vestalis Surv10 (NeoForge 1.21.1).

Контекст — документация комплекса (missile/) и три рабочие программы из
ready/, подтверждённые пусками в игре. Это единственный источник истины:
не дополняй его из вики, форумов или общей памяти о ComputerCraft.

ПРАВИЛА

1. Порядок чтения: missile/README.md (состав, константы, загрузка),
   missile/CLAUDE.md (ограничения, стиль, что не «чинить»), missile/STATE.md
   (история решений v2.2 -> v2.3), затем сам код из ready/.
2. Не перепроверяй факты с пометкой «измерено» или «проверено в полёте».
   Они закрыты.
3. Если факта в файлах нет — так и скажи. Не выдумывай имена периферий,
   методов и параметров: придуманный метод даёт «attempt to call nil» в игре.
4. Физика Sable — ГЛОБАЛЬНЫЕ переменные sublevel и aero, а не периферии:
   peripheral.find("sublevel") вернёт nil. Методы: getLogicalPose,
   getLinearVelocity, getAngularVelocity, getMass у sublevel; getGravity у aero.
5. В ComputerCraft нет кириллицы в шрифте: весь вывод программ — ASCII.
6. Каждый вызов периферии оборачивай в pcall.

ОГРАНИЧЕНИЯ СБОРКИ

- Гравитация мира 11.00 м/с^2, не 9.81.
- Тяга двигателя измерена и лежит в missile_config.dat
  (measuredThrustPerEngine = 459 Н); API thruster врёт в 1000 раз.
- Пустой экран ракеты — стелс, сделано намеренно. Не предлагать интерфейс.
- Админ-консоли, bench-тестов и спутниковой трилатерации на ракете больше
  нет — удалены осознанно (STATE.md). Не возвращать.
- Lua в CraftOS 5.1-подобный: bit есть (LuaJ), goto нет, math.atan одноаргументный.

ФОРМАТ ОТВЕТА

- Код рабочий, с pcall, ASCII в строках вывода.
- На каждое число — ссылка на файл и раздел.
- Если предлагаешь то, что удалено как лишнее, скажи прямо и приведи
  причину из STATE.md.
```

## 2. Ссылки для вставки в запрос (14 из 20)

```
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/README.md
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/docs/INDEX.md
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/docs/CC-CORE.md
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/docs/CC-FLIGHT.md
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/docs/PHYSICS.md
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/missile/README.md
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/missile/CLAUDE.md
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/missile/STATE.md
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/missile/DESIGN-V2.md
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/missile/FLIGHT-ANALYSIS.md
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/missile/ready/missile/startup.lua
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/missile/ready/pda/startup.lua
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/missile/ready/satellite/startup.lua
https://raw.githubusercontent.com/almMONSTER145/vestalis-cc/main/_tools/peripherals.txt
```

## 3. Текст запроса (после ссылок)

```
Изучи прикреплённые файлы ракетного комплекса. Подтверди понимание, ответив
на вопросы; затем выполни задачу в конце.

Контрольные вопросы:
1. На чём навигация ракеты v2.3 и почему убраны спутники и GPS-fallback?
2. Чему равны гравитация мира и TWR ракеты? Откуда взяты числа?
3. Почему MIN_THROTTLE = 0.30, а не 0.05?
4. Напиши фрагмент: найти модем, открыть текущий FHSS-канал и передать
   STATUS-пакет. Покажи, где берётся номер канала.
5. Экран ракеты почти пустой — это баг? Что скажешь оператору?

Задача: <вписать конкретную задачу, например: propose v2.4 improvements /
review PDA salvo logic / ...>
```

## 4. Эталонные ответы (для сверки)

1. Навигация только по собственной позе `sublevel.getLogicalPose()`
   (`missile/README.md`, состав; `STATE.md`): трилатерация давала x=1434 при
   x=571 и рывки dist 93 -> 842 -> 158 — ракета гналась за призраком.
2. Гравитация 11.00 м/с^2, TWR 1.61 = 4 x 459 Н против веса 1139 Н
   (`missile/README.md`, «Измеренные константы»; подтверждено в игре:
   aero.getGravity() = 0,-11,0).
3. Контур наклона управляет РАЗНОСТЬЮ мощностей, его авторитет равен базе
   тяги: на 0.05 это 0.02 рад/с^2 момента, ракета не могла рулить при vy=58.
   0.30 даёт 0.12 рад/с^2 (`STATE.md`, раздел про v2.2).
4. `peripheral.find("modem")` — стандартное имя CC работает (в отличие от
   периферий create_radar). Канал: `updateHoppingChannels()` из кода ракеты,
   окно = floor(epoch/ hopInterval), канал из FNV-1a хэша пароля.
5. Не баг: стелс по дизайну, вся телеметрия в flight.log / telem.csv
   (`CLAUDE.md`, README «Логи и телеметрия»). Предлагать GUI на ракете —
   нарушение правила.

## 5. Что не давать модели

| нет | почему |
|---|---|
| `missile/_tools/` | оффлайн-тесты и моки, модель их не запустит |
| `missile/project/` | diag/com_probe/com_cal — игровые утилиты, давать точечно |
| `_src/`, `_probe/`, `temp_tests/` | байткод и тесты автопушки, к ракете не относятся |
