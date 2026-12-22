# Этап 2. Испытания на площадках: план реализации

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Четыре необязательных испытания со звёздами — глина, дрифт, прицеп в бокс, картон; результаты в бортжурнале; выпуск 0.34.0.

**Architecture:**
- Каждое испытание — маленький файл без сцены (`extends RefCounted`): получает числа, возвращает событие. Его проверяет тест без запуска игры.
- `site_trials.gd` — узел-координатор: читает машину, прицеп и городок, кормит четыре испытания, пишет рекорды в журнал, отдаёт текст для экрана и строки для журнала.
- `lab.gd` вызывает координатор раз в физический кадр и показывает его сообщения.

**Tech Stack:** Godot 4.8, GDScript, headless-тесты `extends SceneTree` в `tests/`.

**Spec:** `docs/superpowers/specs/2026-12-22-logbook-trials-hauls-design.md`, раздел «Этап 2».

**Перед началом:** этап 1 выпущен (0.33.0). Сверь `logbook.gd` и `logbook_page.gd` с блоками Interfaces этапа 1; если имена изменились, поправь этот план до первой задачи.

## Global Constraints

- Запуск теста, каждый раз со своим пустым `HOME` и с будильником:
  ```bash
  GODOT=/Applications/Godot.app/Contents/MacOS/Godot
  HOME=$(mktemp -d) perl -e 'alarm 300; exec @ARGV' "$GODOT" --headless --path . --fixed-fps 120 --script res://tests/<name>.gd
  ```
  `-- --touch` писать буквально. Не заканчивай ход, пока Godot работает в фоне.
- Одного exit 0 мало: ищи `SCRIPT ERROR`, `FAIL` и новые `ERROR`.
- Новые модули — через `preload`, без `class_name`. Новых клавиш и сенсорных кнопок нет.
- Испытания идут только в свободной езде. Заезд на время, тренировка участков и такси с пассажиром их не запускают.
- Ключи рекордов в журнале: `clay/0` … `clay/3` (метры по режимам раздатки), `drift/best` (очки), `bay/0` … `bay/3` (звёзды по прицепам), `cardboard/streak` (дома подряд).
- Сообщения пишут звёзды словами: `звёзд: 2 из 3`. Символы звёзд в `_notify` не используются.
- Новый рекорд сопровождается `_play_signal("gate")`.
- Физика машины, сцепление и поведение площадок не меняются: испытания только наблюдают.
- Известные старые падения: `explore`, `free_roam`, `winter`, `touch` без флага, `trailer_towing -- --touch`.
- Коммиты с адреса `1265590+superyarik@users.noreply.github.com`. В текстах нет марок автопроизводителей.

## Review Focus

1. Три звезды недостижимы из-за порога. Дрифт калибруется сценарием (Task 2), картон проверяется проездом (Task 4).
2. «Прогулка» сама включает пониженную посреди подъёма: попытка идёт в зачёт самого сильного режима, а не 2H. Тест — в Task 1.
3. Круг на месте в дрифт-зоне: после 8 с очки не растут. Тест — в Task 2.
4. Прицеп заехал в бокс носом, отцеплен в боксе или стоит там минуту: первое и второе не засчитываются, третье засчитывается один раз. Тест — в Task 3.
5. Эвакуация R и телепорт посреди попытки, въезд на глину сверху, 8×8 и полёт: попытка тихо заканчивается или не начинается, ложных рекордов нет. Тесты — в Task 1 и Task 5.

---

### Task 1: Координатор и глинистый подъём

**Files:**
- Create: `clay_trial.gd`, `site_trials.gd`, `tests/clay_trial.gd`, `tests/site_trials.gd`
- Modify: `lab.gd` (`_ready`, `_physics_process`, `_process`, обновление журнала)

**Interfaces:**
- Consumes: `logbook.gd` (`submit`, `record`), `logbook_page.gd` (`refresh(book, places, sections)`), `clay_climb.gd` (`X`).
- Produces (`clay_trial.gd`, `extends RefCounted`):
  - константы: `START := Rect2(ClayClimb.X-3.0, 531.0, 6.0, 7.0)`, `BASE_Z := 538.0`, `TOP_Z := 570.0`, `LENGTH := 32.0`, `LANE_HALF := 1.4`, `ARM_SPEED := 0.5`, `GO_SPEED := 0.8`, `STALL_SPEED := 0.4`, `STALL_TIME := 2.0`, `EXIT_Z := 529.0`;
  - `func step(dt: float, pos: Vector3, speed: float, heading_z: float, mode: int) -> Dictionary` — `{}`, `{"event":"armed"}` или `{"event":"done","mode":int,"metres":float,"top":bool}`;
  - `func cancel() -> void` — тихо сбрасывает попытку;
  - `static func stars(metres_by_mode: Array) -> int` — 0…3 по правилу из спецификации.
  - Взвод: машина в `START`, скорость ниже `ARM_SPEED`, `heading_z > 0.7`. Старт: скорость выше `GO_SPEED`. Конец: `pos.z >= TOP_Z` (метры = 32, `top`), скорость ниже `STALL_SPEED` дольше `STALL_TIME`, `absf(pos.x - ClayClimb.X) > LANE_HALF` или `pos.z < EXIT_Z`. Режим попытки — наибольший `mode` за попытку.
- Produces (`site_trials.gd`, `extends Node`):
  - `func setup(book, car: Vehicle, drift: Node, rig: Node, town: Node) -> void`
  - `func step(dt: float, mode: int, eligible: bool, airborne: bool) -> String` — сообщение для `_notify` или `""`. При `eligible == false` отменяет все попытки.
  - `func hud() -> String` — текст для строки подсказки или `""`.
  - `func section() -> Dictionary` — раздел журнала: `{"title":"ИСПЫТАНИЯ","stars":int,"of":12,"rows":[…]}`. Каждая строка — пара `[текст, звёзды 0…3]`, по одной на испытание.
  - `func total_stars() -> int`
  - `var improved := false` — стало `true` в кадре нового рекорда; `lab.gd` читает и сбрасывает.
- `lab.gd`: `var trials` (узел `SiteTrials`). `eligible = free_mode and not taxi.locked() and not is_instance_valid(taxi.passenger)`. Строка `hint` берёт `trials.hud()`, когда он не пуст, такси выключено и нет подсказок гаража, ангара и сцепки.
- Тексты глины: взвод — `Глина · старт с места в %s · газ!`; итог — `Глина · %s: %d м` или `Глина · %s: вершина!`, при рекорде в конце `  ·  лучший результат`. Строка журнала: `Глина  ·  2H 14 м  ·  4H 22 м  ·  4L вершина  ·  БЛОК —`.

- [ ] **Step 1: Написать `tests/clay_trial.gd`** (без сцены, шаг 1/120 с):
  - стоит в `START` носом вверх → `armed` один раз;
  - стоит в `START` носом вниз (`heading_z = -1`) → событий нет;
  - едет от `START` до `z = 571` по оси → `done`, `top == true`, `metres == 32.0`;
  - встаёт на `z = 552` на 2,1 с → `done`, `metres` от 13,9 до 14,1, `top == false`;
  - на 1,9 с стоянки события нет;
  - уходит на `x = ClayClimb.X + 1.5` при `z = 550` → `done`, `metres` около 12;
  - старт в режиме 0, с `z = 545` режим 2 → `done.mode == 2`;
  - въезд сверху, с `z = 575` вниз, без остановки в `START` → событий нет;
  - `cancel()` посреди попытки → дальше событий нет до нового взвода;
  - `stars([0,0,0,0]) == 0`, `stars([14,0,0,0]) == 1`, `stars([14,0,32,0]) == 2`, `stars([14,22,32,32]) == 3`, `stars([14,22,20,5]) == 1`.
- [ ] **Step 2: Написать `tests/site_trials.gd`** (сцена):
  - `game.trials` есть, `section().of == 12`, `total_stars() == 0` в новом журнале;
  - водитель с удержанием линии из `tests/traction.gd`, режим 4L, старт с места из `START`: сообщение содержит `вершина` и `лучший результат`, `logbook.record("clay/2") == 32.0`;
  - то же в 2H, до 20 с: `logbook.record("clay/0") > 0.0`; `total_stars() >= 2`;
  - `game._set_assist(DrivingAssist.STROLL)`, старт в 4H, попытка: если раздатка сама ушла в 4L, запись появилась в `clay/2` или `clay/3`, а `clay/1` не выросла выше прежнего;
  - нажать `reset_car` посреди попытки → нового сообщения о глине нет, запись не изменилась;
  - пересесть на 8×8 (`_set_eight_variant(0)`) и встать в `START` → взвода нет;
  - `_new_run()` и остановка в `START` → взвода нет;
  - страница журнала получает раздел: `game.journal` обновлён с `sections.size() == 1`.
- [ ] **Step 3: Запустить** оба — FAIL.
- [ ] **Step 4: Реализовать** `clay_trial.gd`, `site_trials.gd` (пока только глина) и подключение в `lab.gd`.
- [ ] **Step 5: Запустить** `clay_trial`, `site_trials`, `traction`, `driving_assist`, `logbook_page`, `smoke` — PASS. Если водитель из `tests/traction.gd` в 4L выходит за `LANE_HALF`, увеличивай `LANE_HALF` по 0,2 м, но не больше 2,0; если не помогло, остановись и передай замеры координатору.
- [ ] **Step 6: Commit** `feat: clay climb trial with a transfer case table`

### Task 2: Очки за занос

**Files:**
- Create: `drift_score.gd`, `tests/drift_score.gd`
- Modify: `site_trials.gd`, `tests/site_trials.gd`

**Interfaces:**
- Consumes: `site_trials.gd` из Task 1, `drift_kit.gd` (`active`, `blend`).
- Produces (`drift_score.gd`, `extends RefCounted`):
  - константы: `MIN_ANGLE := 15.0`, `MAX_ANGLE := 75.0`, `MIN_SPEED := 5.0`, `GRACE := 0.6`, `MAX_SLIDE := 8.0`, `RATE := 10.0`, `MIN_BANK := 50.0`, `STARS: Array[float]` (три порога, из калибровки);
  - `var current := 0.0`, `var sliding := false`;
  - `func step(dt: float, speed: float, angle_deg: float, on_pad: bool) -> float` — очки законченного заноса или 0. Заносы слабее `MIN_BANK` дают 0;
  - `func cancel() -> void`;
  - `static func stars(best: float) -> int`.
  - Прирост: `RATE * speed * angle_deg / 30.0 * dt`, пока угол в `MIN_ANGLE…MAX_ANGLE`, скорость от `MIN_SPEED`, `on_pad` и время начисления меньше `MAX_SLIDE`.
- `site_trials.gd`: угол — как `angle()` в `tests/easy_drift.gd` (вектор скорости в осях машины), по модулю. `on_pad = drift.active and drift.blend > 0.98`. `hud()` во время заноса: `ЗАНОС  %d`, после 8 с — `ЗАНОС  %d  ·  выровняй машину`. Итог: `Занос: %d  ·  рекорд %d` и `  ·  звёзд: %d из 3` при новой звезде. Строка журнала: `Дрифт  ·  лучший занос 640`.

- [ ] **Step 1: Написать `tests/drift_score.gd`** (без сцены):
  - 10 м/с, 30°, 3 с, затем 0° на 0,7 с → возвращает от 295 до 305;
  - 10 м/с, 30°, 20 с подряд → `current` не больше 805; после конца возвращает то же;
  - провал угла до 5° на 0,5 с внутри заноса → занос не прерван, один итог;
  - 10° всё время → 0, `sliding == false`;
  - 90° (разворот) → очки не растут;
  - 4 м/с, 40° → очки не растут;
  - `on_pad == false` при том же → 0;
  - занос на 0,3 с (меньше `MIN_BANK`) → итог 0;
  - `stars(0.0) == 0`, `stars(STARS[0]) == 1`, `stars(STARS[1]) == 2`, `stars(STARS[2]) == 3`, `STARS[0] < STARS[1] < STARS[2]`.
- [ ] **Step 2: Запустить** — FAIL.
- [ ] **Step 3: Реализовать `drift_score.gd`** с временными порогами `[150.0, 400.0, 700.0]` и подключить в `site_trials.gd`.
- [ ] **Step 4: Калибровка порогов.** В `tests/site_trials.gd` добавь два прогона водителя `arc` из `tests/easy_drift.gd` (полный газ и одна клавиша руля, удержание 9 с): `S_easy` со входом 8 м/с и `S_fast` со входом 14 м/с. Напечатай оба. Пороги: `STARS[2]` = 0,9 × больший из двух, округлить вниз до 50; `STARS[1]` = 0,6 × `STARS[2]`, округлить до 50; `STARS[0]` = 0,25 × `STARS[2]`, округлить до 50. Запиши `S_easy`, `S_fast` и дату замера в комментарий у `STARS`.
- [ ] **Step 5: Проверки в `tests/site_trials.gd`:**
  - после прогона `arc` `logbook.record("drift/best") >= DriftScore.STARS[0]`;
  - лучший из двух прогонов даёт `DriftScore.stars(...) == 3`;
  - во время заноса `trials.hud()` начинается с `ЗАНОС`;
  - тот же манёвр вне площадки (на дороге у кордона) рекорд не меняет.
- [ ] **Step 6: Запустить** `drift_score`, `site_trials`, `drift`, `easy_drift` — PASS.
- [ ] **Step 7: Commit** `feat: drift score on the drift pad`

### Task 3: Прицеп задним ходом в бокс

**Files:**
- Create: `bay_trial.gd`, `tests/bay_trial.gd`
- Modify: `trailer_layout.gd` (константы боксов), `trailer_yard.gd` (рисует по константам), `site_trials.gd`, `tests/site_trials.gd`

**Interfaces:**
- Consumes: `site_trials.gd`, `trailer_rig.gd` (`attached`, метаданные `kind`, `LENGTHS`).
- Produces (`trailer_layout.gd`): `const REVERSE_BAYS_X: Array[float] = [200.0, 214.0, 228.0]`, `const REVERSE_HALF := 3.1`, `const REVERSE_FRONT_Z := 393.0`, `const REVERSE_BACK_Z := 408.5`, `const REVERSE_CONE := Vector2(3.14, 392.65)` (смещение по x и координата z). `trailer_yard.gd` рисует боксы и конусы по ним; разметка на местности не сдвигается.
- Produces (`bay_trial.gd`, `extends RefCounted`):
  - константы: `HALF_WIDTHS: Array[float] = [1.06, 1.06, 1.06, 1.21]`, `DEPTH := Vector2(396.0, 405.5)` (допустимый z оси прицепа), `HOLD := 1.0`, `STOP_SPEED := 0.3`, `CONE_RADIUS := 0.25`, `REARM_Z := 388.0`;
  - `func step(dt: float, towing: bool, kind: int, axle: Vector2, yaw_error_deg: float, van_speed: float, cone_gap: float) -> Dictionary` — `{}` или `{"event":"parked","kind":int,"stars":int,"cone":bool}`;
  - `func cancel() -> void`;
  - `static func grade(yaw_error_deg: float, offset: float, cone: bool) -> int` — 0…3 по правилу из спецификации.
  - `yaw_error_deg` — угол между направлением дышла и осью −Z мира: прицеп, загнанный задом, даёт около 0, загнанный носом — около 180.
  - В боксе: `absf(axle.x - bay_x) <= REVERSE_HALF - HALF_WIDTHS[kind]` и `axle.y` внутри `DEPTH`. Событие одно на заезд; новый заезд — после выхода оси за `REARM_Z`.
  - `cone_gap` — расстояние от ближайшего конуса до ближайшего из двух осевых отрезков (машина, прицеп) минус полуширина. Конус задет, когда `cone_gap < CONE_RADIUS`; флаг снимается при выходе оси за `REARM_Z`.
- `site_trials.gd`: считает `cone_gap` (отрезок машины: 2,26 м вперёд и назад от центра, полуширина 0,99; отрезок прицепа: от 1,7 м позади оси до дышла, полуширина из `HALF_WIDTHS`). Итог: `%s в боксе  ·  звёзд: %d из 3`, при задетом конусе в конце `  ·  конус задет`. Строка журнала: `Задний ход с прицепом  ·  прицепов 3 / 4`, звёзды — лучшие из четырёх.

- [ ] **Step 1: Написать `tests/bay_trial.gd`** (без сцены):
  - ось в (214, 400), ошибка 2°, скорость 0, зазор 1 м, 1,1 с → `parked`, `stars == 3`;
  - то же 0,9 с → события нет;
  - ещё 60 с стоянки → второго события нет;
  - ось уходит на `z = 387` и возвращается → новое событие;
  - ошибка 10° → `stars == 1`; ошибка 5°, смещение 0,5 м → 2; ошибка 2°, смещение 0,2 м, конус задет → 2;
  - ошибка 175° (носом) → события нет;
  - ось в (214 + 2,3, 400) → события нет; для `kind == 3` ось в (214 + 2,0, 400) → события нет;
  - ось на `z = 394` (неглубоко) → события нет;
  - `towing == false` → события нет;
  - скорость 0,5 м/с → события нет;
  - зазор 0,1 м на подъезде, затем стоянка → `cone == true`.
- [ ] **Step 2: Запустить** — FAIL.
- [ ] **Step 3: Реализовать** `bay_trial.gd`, константы в `trailer_layout.gd`, подключение в `site_trials.gd`.
- [ ] **Step 4: Проверки в `tests/site_trials.gd`:**
  - поставь лодку в бокс `x = 214` дышлом к −Z, машину перед ней, сцепи через `trailer_rig._connect_hitch`, стой 1,5 с → `logbook.record("bay/2") == 3.0`, сообщение содержит `Лодка в боксе`;
  - разверни тот же прицеп на 10° и повтори после выезда за `REARM_Z` → запись остаётся 3;
  - отцепи прицеп в боксе (`trailer_rig.detach()`) и стой → новых событий нет;
  - то же на 8×8 с мотоциклом → `logbook.record("bay/0") >= 1.0`.
- [ ] **Step 5: Запустить** `bay_trial`, `site_trials`, `trailer_towing`, `trailer_jackknife`, `eight_by_eight_hitch` — PASS. Снимок полигона сверху до и после: разметка совпадает.
- [ ] **Step 6: Commit** `feat: trailer reverse-parking trial`

### Task 4: Серия в картонном городке

**Files:**
- Create: `cardboard_streak.gd`, `tests/cardboard_streak.gd`
- Modify: `cardboard_town.gd`, `site_trials.gd`, `tests/site_trials.gd`

**Interfaces:**
- Consumes: `site_trials.gd`, `cardboard_town.gd`.
- Produces (`cardboard_town.gd`): `const HOUSES := 12`, `func houses_broken() -> int` — число разрушенных построек без `EntryArch`.
- Produces (`cardboard_streak.gd`, `extends RefCounted`):
  - константы: `WINDOW := 10.0`, `STARS: Array[int] = [4, 8, 12]`;
  - `var count := 0`;
  - `func step(dt: float, broken: int, counting: bool) -> int` — длина законченной серии (от 2) или 0. При `counting == false` новые поломки не входят в серию. Если `broken` уменьшился (городок собрался), серия не рвётся, меняется только точка отсчёта;
  - `static func stars(best: int) -> int`.
- `site_trials.gd`: `counting = not airborne`. `hud()` во время серии: `КАРТОН  %d / 12`. Итог: `Картон: %d подряд  ·  рекорд %d`; после серии короче 12: `  ·  отъедь, и городок соберётся заново`. Строка журнала: `Картонный городок  ·  подряд 7 / 12`.

- [ ] **Step 1: Написать `tests/cardboard_streak.gd`** (без сцены):
  - поломки на 0, 3 и 6 с, затем тишина 10,1 с → возвращает 3;
  - на 9,9 с тишины возврата ещё нет;
  - поломки на 0 и 11 с → первая серия не возвращается (длина 1), вторая начинается с 1;
  - 12 поломок с шагом 2 с → возвращает 12 сразу, не дожидаясь окна;
  - две поломки при `counting == false` → 0, `count == 0`;
  - `broken` падает с 5 до 0 посреди серии → серия продолжается со следующей поломки;
  - `stars(3) == 0`, `stars(4) == 1`, `stars(8) == 2`, `stars(12) == 3`.
- [ ] **Step 2: Запустить** — FAIL.
- [ ] **Step 3: Реализовать** и подключить.
- [ ] **Step 4: Проверки в `tests/site_trials.gd`:**
  - `town.houses_broken() == 0` на старте; проезд по прямой сквозь `StarterHouse` и `Lookout` (как в `tests/cardboard.gd`) и 10,5 с ожидания → `logbook.record("cardboard/streak") == 2.0`;
  - разрушение арки `EntryArch` `houses_broken()` не меняет;
  - поломка в полёте серию не начинает.
- [ ] **Step 5: Проверка трёх звёзд.** В окне игры пройди все 12 домов одной серией. Если при окне 10 с не выходит за пять попыток, увеличивай `WINDOW` на 2 с до первого успеха. Запиши итоговое окно и число попыток в комментарий у `WINDOW`.
- [ ] **Step 6: Запустить** `cardboard_streak`, `site_trials`, `cardboard` — PASS.
- [ ] **Step 7: Commit** `feat: cardboard town streak`

### Task 5: Документация, общий прогон и версия 0.34.0

**Files:**
- Modify: `README.md` (раздел «Испытания», таблица «Что есть в мире»), `AGENTS.md` (разделы 2, 3, 4, 5, 7), `docs/history.md` (0.34.0), `project.godot` (0.34.0), `export_presets.cfg` (0.34.0, code 50), `tests/site_trials.gd`

- [ ] **Step 1: Дописать в `tests/site_trials.gd` общие случаи:**
  - в заезде на время ни одно из четырёх испытаний не даёт сообщений и записей;
  - с включённым такси и пассажиром на борту — тоже;
  - после всех прогонов `section().rows.size() == 4`, `total_stars()` равен сумме звёзд по записям журнала;
  - новый экземпляр сцены в том же процессе показывает те же звёзды.
- [ ] **Step 2: Обновить документы и версию.** В `README.md` для каждого испытания: где оно, как начать, за что звёзды.
- [ ] **Step 3: Полный прогон** всех `tests/*.gd` и сенсорных вариантов из `AGENTS.md`, у каждого свой `HOME` — только известные старые падения.
- [ ] **Step 4: Снимки** журнала с разделом «ИСПЫТАНИЯ» на ПК и с `-- --touch`; строка `ЗАНОС` на экране во время заноса.
- [ ] **Step 5: Commit** `docs: 0.34.0 — site trials`

Релиз делает координатор после общей проверки ветки и слияния PR.
