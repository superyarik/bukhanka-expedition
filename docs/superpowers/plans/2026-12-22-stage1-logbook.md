# Этап 1. Бортжурнал: план реализации

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Найденные места и счётчики (пробег, налёт, такси, мойки, картон) сохраняются между запусками и видны на странице журнала; выпуск 0.33.0.

**Architecture:**
- `logbook.gd` — хранилище без сцены: места, счётчики, рекорды, запись в `user://logbook.cfg`. Этапы 2 и 3 пишут в него же через `submit`.
- `logbook_page.gd` — страница журнала внутри панели карты, рисует сама, как `free_map.gd`.
- `lab.gd` только кормит журнал событиями и переключает страницы по **K**.

**Tech Stack:** Godot 4.8, GDScript, headless-тесты `extends SceneTree` в `tests/`.

**Spec:** `docs/superpowers/specs/2026-12-22-logbook-trials-hauls-design.md`, раздел «Этап 1».

## Global Constraints

- Запуск теста, каждый раз со своим пустым `HOME` и с будильником:
  ```bash
  GODOT=/Applications/Godot.app/Contents/MacOS/Godot
  HOME=$(mktemp -d) perl -e 'alarm 300; exec @ARGV' "$GODOT" --headless --path . --fixed-fps 120 --script res://tests/<name>.gd
  ```
  Сенсорный вариант: дописать `-- --touch` буквально, не через переменную. Не заканчивай ход, пока Godot работает в фоне.
- Одного exit 0 мало: в журнале теста ищи `SCRIPT ERROR`, `FAIL` и новые `ERROR`.
- Новые модули подключай через `preload`, без `class_name`: новый глобальный класс требует повторного импорта.
- Новых клавиш и сенсорных кнопок нет.
- Файл журнала: `user://logbook.cfg`. Секции `[meta] version=1`, `[places]`, `[stats]`, `[records]`.
- Ключи счётчиков: `ground_m`, `air_m`, `taxi`, `washes`, `houses`.
- Пробег пишется на диск не чаще раза в 20 с, события — сразу.
- Ступени пробега, км: 1, 5, 10, 25, 50, 100, 250, 500, 1000.
- Известные старые падения: `explore`, `free_roam`, `winter`, `touch` без флага, `trailer_towing -- --touch`. Любое другое — регрессия.
- Коммиты с адреса `1265590+superyarik@users.noreply.github.com`. В текстах нет марок автопроизводителей.

## Review Focus

1. Игру убили во время записи (Android): файл пишется во временный и переименовывается; обрезанный или испорченный файл даёт пустой журнал без ошибки. Тест — в Task 1.
2. Обновление, где место убрали или переименовали: незнакомые идентификаторы не считаются, «14 / 13» не бывает. Тест — в Task 1.
3. Телефон ушёл в фон, и система закрыла игру: пробег записан при уходе в фон. Тест — в Task 2.
4. Телепорты (R, N, пересадка, посадка) и стоящая машина не добавляют пробег. Тест — в Task 2.
5. Старые тесты видят журнал, заполненный прошлым запуском в том же `HOME`. Проверка — повторный прогон набора в одном `HOME`, Task 4.

---

### Task 1: Хранилище журнала

**Files:**
- Create: `logbook.gd`, `tests/logbook.gd`

**Interfaces:**
- Produces (`logbook.gd`, `extends RefCounted`):
  - `const DEFAULT_PATH := "user://logbook.cfg"`, `const KM_STEPS: Array[int] = [1,5,10,25,50,100,250,500,1000]`
  - `var path: String`, `var places: Dictionary` (id → `true`), `var dirty: bool`
  - `func load_from(from := DEFAULT_PATH, known_places: Array = []) -> void` — очищает и заполняет тот же объект `places`, не заменяет его. Пустой `known_places` — без отбора.
  - `func mark_place(id: String) -> bool` — `true`, если место новое; пишет на диск сразу.
  - `func add(stat: String, amount: float) -> void` — только память, ставит `dirty`.
  - `func count(stat: String) -> float` — 0, если счётчика нет.
  - `func flush() -> void` — пишет, если `dirty`: сначала `path + ".tmp"`, потом переименование.
  - `func submit(key: String, value: float) -> bool` — хранит максимум, `true` при улучшении, пишет сразу.
  - `func record(key: String) -> float` — 0, если записи нет.
  - `static func milestone(before_m: float, after_m: float) -> int` — пройденная ступень в км или 0.

- [ ] **Step 1: Написать `tests/logbook.gd`** (без сцены, путь `user://t-logbook.cfg`):
  - новый журнал: `places.is_empty()`, `count("ground_m") == 0.0`, `record("drift/best") == 0.0`;
  - `mark_place("ford")` — `true`, повторно — `false`; новый экземпляр после `load_from(path, ["ford","town"])` содержит `ford`;
  - в файле записано `places/bogus=true` → после `load_from(path, ["ford","town"])` в `places` нет `bogus`; с пустым списком — есть;
  - `load_from` не заменяет словарь: `is_same(book.places, saved_reference)`;
  - `add("ground_m", 1500.0)` без `flush()`: новый экземпляр читает 0; после `flush()` — 1500;
  - `submit("drift/best", 300.0)` — `true`, `submit("drift/best", 200.0)` — `false`, `record` равен 300 и у нового экземпляра;
  - файл из строки `[[[мусор`: `load_from` даёт пустой журнал без ошибок в выводе; `add` и `flush` после этого пишут читаемый файл;
  - после `flush()` файла `path + ".tmp"` нет;
  - `milestone(9990.0, 10010.0) == 10`, `milestone(10010.0, 10500.0) == 0`, `milestone(0.0, 1200.0) == 1`, `milestone(900.0, 5100.0) == 5`.
- [ ] **Step 2: Запустить** — FAIL (файла `logbook.gd` нет).
- [ ] **Step 3: Реализовать `logbook.gd`.** Разбор файла — `ConfigFile`; при ошибке `load` журнал пустой.
- [ ] **Step 4: Запустить** `logbook` — PASS.
- [ ] **Step 5: Commit** `feat: persistent logbook storage`

### Task 2: Игра пишет в журнал

**Files:**
- Modify: `lab.gd` (`_ready`, `_physics_process`, `_discover`, `_notification`), `cardboard_town.gd` (`_impact`)
- Create: `tests/logbook_game.gd`

**Interfaces:**
- Consumes: всё из Task 1.
- Produces:
  - `lab.gd`: `var logbook` (экземпляр `logbook.gd`), загружается сразу после создания `course`, до `_make_ui()`; `found_places` — тот же словарь, что `logbook.places`.
  - `cardboard_town.gd`: `var broken_total := 0` — растёт на 1 при каждом разрушении, включая арку.
  - Сообщения: `"Найдено: %s  ·  %s  ·  %d / %d"`, `"Все %d мест найдены!"`, `"Пробег: %d км"`.

- [ ] **Step 1: Написать `tests/logbook_game.gd`** (сцена `lab.tscn`):
  - `is_same(game.found_places, game.logbook.places)`;
  - телепорт к броду (468, 65) → `logbook.places.has("ford")`, сообщение содержит `1 / 13`; новый экземпляр `logbook.gd` после `load_from` тоже содержит `ford`;
  - освободить сцену и создать её второй раз в том же процессе: `found_places.has("ford")`, `map_discovery.text == "Места  1 / 13"`;
  - 3 с газа по дороге: `count("ground_m")` отличается от пройденного пути не больше чем на 15 %;
  - `_teleport` на 300 м добавляет к `ground_m` меньше 1 м; 10 с стоянки — меньше 0,5 м;
  - взлёт и 3 с полёта вперёд: `air_m` растёт, `ground_m` — нет;
  - `taxi.rides += 1` → `count("taxi") == 1`; `local_wash.completed += 1` → `count("washes") == 1`; `town.broken_total += 2` → `count("houses") == 2`; каждое видно новому экземпляру без `flush()`;
  - `logbook.add("ground_m", 999.0 - count)` и езда → сообщение `Пробег: 1 км`;
  - езда, затем `game._notification(NOTIFICATION_APPLICATION_PAUSED)` → новый экземпляр видит тот же пробег;
  - в заезде на время (`_new_run`) пробег растёт, места не открываются;
  - 12 мест отмечены заранее, найдено 13-е → сообщение `Все 13 мест найдены!`.
- [ ] **Step 2: Запустить** — FAIL.
- [ ] **Step 3: Реализовать.**
  - Пробег: `скорость × dt`, пока есть контакт хотя бы одного колеса и скорость выше 0,3 м/с. Налёт: горизонтальная `flight.velocity × dt`. Считать до раннего `return` полётной ветки.
  - Такси, мойки и картон: сравнение с прошлым значением `taxi.rides`, `local_wash.completed`, `broken_total`; после прибавки — `flush()`.
  - Запись пробега: раз в 20 с при `dirty`, а также на `NOTIFICATION_APPLICATION_PAUSED`, `NOTIFICATION_WM_CLOSE_REQUEST`, `NOTIFICATION_WM_GO_BACK_REQUEST`, `NOTIFICATION_APPLICATION_FOCUS_OUT`.
  - При новом месте и при ступени пробега — `_play_signal("gate")`.
- [ ] **Step 4: Запустить** `logbook_game`, `cardboard`, `taxi`, `mud_wash`, `flight`, `smoke`, `map_orientation` — PASS.
- [ ] **Step 5: Commit** `feat: places and counters survive a restart`

### Task 3: Страница журнала по K

**Files:**
- Create: `logbook_page.gd`, `tests/logbook_page.gd`
- Modify: `lab.gd` (`_make_ui`, обработка `full_map`, `_announce_finish`)

**Interfaces:**
- Consumes: `logbook.gd` из Task 1, `game.logbook` из Task 2.
- Produces (`logbook_page.gd`, `extends Control`):
  - `var sections: Array` — разделы из последнего `refresh`.
  - `func refresh(book, places: Array, sections: Array) -> void` — запоминает данные и перерисовывает.
  - `static func place_rows(book, places: Array) -> Array` — `[[название: String, найдено: bool], …]` в порядке `places`, только записи с `id`.
  - `static func stat_rows(book) -> Array[String]` — ровно: `"Пробег  42,3 км"`, `"Налёт  3,1 км"`, `"Такси  7"`, `"Мойки  3"`, `"Картон  25"`.
  - `static func km(metres: float) -> String` — один знак после запятой, запятая: `km(42349.0) == "42,3 км"`, `km(40.0) == "0,0 км"`.
  - `sections` — для этапов 2 и 3: `[{"title": String, "stars": int, "of": int, "rows": [[текст: String, звёзды: int], …]}]`; звёзды −1 — строка без звёзд. В этапе 1 `lab.gd` передаёт `[]`.
  - Отметки мест и звёзды рисуются в `_draw` кругами и многоугольниками, не символами шрифта.
- `lab.gd`: `var map_page := 0` (0 карта, 1 журнал), `var journal` (страница), `var map_title: Label`, `var map_legend: Label`. Нажатие `full_map`: закрыто → карта → журнал → закрыто. При любом закрытии панели `map_page = 0`. Тексты:
  - заголовок: `КАРТА МЕСТНОСТИ` / `БОРТЖУРНАЛ`;
  - подпись карты на ПК: `K — журнал   ·   Голубой квадрат — такси   ·   Янтарный — цель`, на телефоне вместо `K — журнал` — `КАРТА ещё раз — журнал`;
  - подпись журнала: `K — закрыть` / `КАРТА ещё раз — закрыть`.

- [ ] **Step 1: Написать `tests/logbook_page.gd`:**
  - `km` и `stat_rows` дают строки из Interfaces;
  - `place_rows` для журнала с одним местом `ford`: 13 строк, найдена ровно одна, порядок как в `course.exploration_places()`;
  - сцена: одно нажатие `full_map` — панель видна, `expanded_map.visible`, `not journal.visible`, заголовок `КАРТА МЕСТНОСТИ`;
  - второе — `journal.visible`, `not expanded_map.visible`, заголовок `БОРТЖУРНАЛ`, `full_map == true`;
  - третье — панель скрыта, `full_map == false`, `map_page == 0`;
  - `game.full_map = true` напрямую (так делает `tests/light_switch.gd`) не ломает кадр;
  - журнал открыт, финиш заезда (`_announce_finish`) → панель скрыта, `map_page == 0`;
  - с `-- --touch`: на обеих страницах кнопки «СВЕТ», «ПТФ», «НАКЛОН» и режим вождения скрыты, подпись содержит `КАРТА ещё раз`;
  - страница журнала целиком внутри панели карты: `Rect2(Vector2.ZERO, map_popup.size).encloses(Rect2(journal.position, journal.size))`.
- [ ] **Step 2: Запустить** — FAIL.
- [ ] **Step 3: Реализовать.** Страница занимает место `expanded_map` (15, 41, 509×312): слева места, справа счётчики и разделы.
- [ ] **Step 4: Запустить** `logbook_page` (обычный и `-- --touch`), `touch_menu` (оба), `light_switch` (оба), `map_orientation` — PASS.
- [ ] **Step 5: Снимки** в окне игры: карта и журнал на ПК и с `-- --touch`. Проверь глазами, что строки не обрезаны и не налезают друг на друга.
- [ ] **Step 6: Commit** `feat: logbook page behind the map key`

### Task 4: Документация и версия 0.33.0

**Files:**
- Modify: `README.md` (строка **K** в таблице клавиш, новый раздел «Бортжурнал»), `AGENTS.md` (разделы 2, 3, 4, 5, 7), `docs/history.md` (0.33.0), `project.godot` (0.33.0), `export_presets.cfg` (0.33.0, code 49)

- [ ] **Step 1: Обновить документы и версию.** В `AGENTS.md`, раздел 4: тесты `logbook`, `logbook_game`, `logbook_page` в списке; правило «каждому запуску теста свой пустой `HOME`», потому что журнал теперь сохраняется.
- [ ] **Step 2: Полный прогон** всех `tests/*.gd` и сенсорных вариантов из `AGENTS.md`, у каждого свой `HOME` — только известные старые падения.
- [ ] **Step 3: Повторный прогон в одном `HOME`.** Запусти `logbook_game`, затем в том же `HOME` — `smoke`, `cardboard`, `explore`, `taxi`, `mud_wash`, `drift`, `traction`, `touch_menu`. Результат каждого совпадает с прогоном из Step 2.
- [ ] **Step 4: Commit** `docs: 0.33.0 — logbook`

Релиз (ZIP, APK, черновик, подпись, эмулятор, публикация, Telegram со ссылкой на APK) делает координатор после общей проверки ветки и слияния PR. На эмуляторе проверь: найденное место и пробег остаются после закрытия игры смахиванием.
