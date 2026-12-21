# Свет, ангар и 8×8: план реализации

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** ручной переключатель света и противотуманки, фонари на прицепах, целый горный ангар, нормальная оптика и подарки на 8×8, полёт Кибербуханки для 8×8; выпуск 0.27.0.

**Architecture:** весь свет идёт через `vehicle_lamps.gd`: он владеет состоянием (свет, ПТФ, стоп, поворот, задний ход) и группами светящихся материалов. Прицепы и 8×8 только регистрируют свои стёкла и точки крепления. Полёт обобщается: `cyber_flight.gd` получает профиль корпуса (двигатели, габарит, наклоняемый арт) вместо констант Буханки.

**Tech Stack:** Godot 4.8, GDScript, headless-тесты `extends SceneTree` в `tests/`.

**Spec:** `docs/superpowers/specs/2026-12-21-lights-hangar-8x8-design.md`

## Global Constraints

- Godot 4.8; тесты запускаются `"$GODOT" --headless --path . --fixed-fps 120 --script res://tests/<name>.gd` (на macOS с `HOME=/tmp/...`).
- Клавиши: свет — `KEY_Q` (действие `toggle_lights`), противотуманки — `KEY_O` (действие `toggle_fog`). Сенсорные кнопки «СВЕТ» и «ПТФ».
- По умолчанию свет включён, противотуманки выключены.
- Стоп-сигналы, поворотники и задний ход работают при любом положении переключателя света.
- Новые источники света (`SpotLight3D`/`OmniLight3D`) без теней на телефоне и только в сумерках и ночью (`lit = smoothstep(0, 0.52, night)`), как лучи фар.
- Мировые эффекты из ноды в начале координат — в `MobileQuality.kept_nodes()`.
- В текстах нет марок автопроизводителей.
- Известные старые падения: explore, free_roam, winter, `trailer_towing -- --touch`. Любое другое падение — регрессия.
- Коммиты с адреса `1265590+superyarik@users.noreply.github.com`.

## Review Focus

1. Переключение машины (U: гараж, ангар 8×8 → обычная) при выключенном свете или включённых ПТФ: состояние переключателей сохраняется, стёкла новой машины горят по нему, у старой гаснут.
2. Прицеп отцеплен ночью: его фонари гаснут; прицепили снова — повторяют машину.
3. Взлёт 8×8 и посадка при прицепе, такси или вне свободной езды: запреты как у Буханки; после посадки 8×8 едет на 8 колёсах, а пересадка в обычную Буханку возвращает её профиль полёта.
4. Сенсорный интерфейс: новые кнопки не перекрывают существующие и не ломают свайп камеры.
5. Телефонный профиль: новые лампы и подарки не получают `visibility_range`, из-за которого пропадали бы вблизи; ПТФ без теней.

---

### Task 1: Горный ангар без дыр

**Files:**
- Modify: `mountain_hangar.gd`
- Test: `tests/mountain_hangar.gd` (дополнить)

**Interfaces:**
- Produces: ничего нового; публичное поведение и коллизии проезда прежние.

- [ ] **Step 1: Сделать снимки «до»** — `/tmp`-скрипт с камерами вокруг ангара по 8 направлениям (радиус 24 м, высота 7 м) и внутри у входа, смотрящими вбок; сохранить PNG. Найти точную причину каждой дыры в `_vault()`/`_mountain()` (пропущенные сегменты, односторонние грани, обрезанная оболочка за `TUNNEL_BACK`, оторванные плиты).
- [ ] **Step 2: Добавить падающие проверки в `tests/mountain_hangar.gd`:**
  - `shell_closes_tunnel`: 48 отрезков снаружи к оси тоннеля (16 направлений, радиус 30 м, высоты 2, 5, 8 м, кроме сектора входа ±25°). Каждый пересекает треугольник визуальных мешей ангара (`Geometry3D.segment_intersects_triangle` по `mesh.get_faces()` в мировых координатах) до того, как войдёт в объём тоннеля.
  - `tunnel_walls_closed`: из точек на оси тоннеля (z от входа до `TUNNEL_BACK`, шаг 3 м, высота 2 м) лучи влево и вправо пересекают стену в пределах `WIDTH + 1.5`.
  - `no_floating_slabs`: у каждого меша оболочки нижняя точка AABB не выше рельефа под ним плюс 0,5 м или он касается другого меша оболочки.
- [ ] **Step 3: Запустить** `tests/mountain_hangar.gd` — ожидание: новые проверки FAIL, старые PASS.
- [ ] **Step 4: Исправить геометрию** в `mountain_hangar.gd` по найденным причинам. Входной проём и подъезд не трогать.
- [ ] **Step 5: Запустить** `mountain_hangar`, `mountain_fleet`, `eight_by_eight`, `explore` (explore — только сравнить с известным падением) — ожидание: PASS, explore падает так же, как до правки.
- [ ] **Step 6: Снимки «после»** теми же камерами, приложить сравнение к отчёту.
- [ ] **Step 7: Commit** `fix: close the holes in the mountain hangar`

### Task 2: Переключатель света и противотуманки на Буханке

**Files:**
- Modify: `vehicle_lamps.gd`, `lab.gd` (`_setup_actions`, вызов `lamps.advance`, сенсорные кнопки), `mobile_quality.gd`
- Create: `tests/light_switch.gd`

**Interfaces:**
- Produces (в `vehicle_lamps.gd`):
  - `var headlights_on := true`, `var fog_on := false`
  - `func set_headlights(on: bool) -> void`, `func set_fog(on: bool) -> void`
  - `func add_lens(material: StandardMaterial3D, id: String) -> void` — регистрирует материал в группе `id` (существующая логика `_material_lenses` вызывает его). Новые группы: `fog_front`, `fog_rear`.
  - `func mount_fog(front: Array[Vector3], rear: Vector3) -> void` — строит стёкла ПТФ (диск Ø 0,16 м спереди, прямоугольник 0,12×0,06 м сзади) и два `SpotLight3D` `FogBeam` (дальность 28 м, угол 62°, без теней) как дети `VehicleLamps`; `var fog_beams: Array[SpotLight3D]`.
  - `func energy(id)` без изменений.
- Яркости: `head` 2.9 и `tail` 0.62/2.85 при включённом свете; при выключенном `head` 0, `tail` 0 без тормоза и 2.85 с тормозом; `corner_*` 0.32 только при включённом свете; `fog_front` 2.4, `fog_rear` 2.2 при `fog_on`; лучи фар — `lit*13.5` только при `headlights_on`; `FogBeam` — `lit*6.0` при `fog_on`.
- Позиции ПТФ Буханки: подобрать по бамперу (передний бампер около z −2.15, y 0.35–0.45, x ±0.55); проверить снимком.
- Ввод: `toggle_lights` → `[KEY_Q]`, `toggle_fog` → `[KEY_O]` в `_setup_actions`; обработка в `_physics_process` рядом с `toggle_night` с `_notify("Свет включён"/"Свет выключен")`, `_notify("Противотуманки включены"/"выключены")`.
- Сенсорные кнопки: `Rect2(589,273,84,29)` «СВЕТ», `Rect2(499,273,84,29)` «ПТФ», только при `touch_ui`, добавить в `camera_reserved`.
- `mobile_quality.gd`: `FogBeam` без теней, дальность не больше `HEADLIGHT_REACH`.

- [ ] **Step 1: Написать `tests/light_switch.gd`:** по умолчанию `headlights_on` и не `fog_on`; клавиша Q (через `Input.parse_input_event`) → `energy("head")==0`, `energy("tail")==0`, `energy("corner_l")==0`; при выключенном свете тормоз даёт `tail>2.0`, задний ход даёт `reverse>1.0`, левый поворот мигает; ночью при выключенном свете все `beams` скрыты; Q снова → `head>1`; O → `fog_front>1` и `fog_rear>1`, ночью оба `fog_beams` видимы, днём скрыты; O снова → 0; после `MobileQuality.apply(game)` у `fog_beams` нет теней и дальность ≤ `HEADLIGHT_REACH`; при `-- --touch` есть кнопки с действиями `toggle_lights` и `toggle_fog`, и прямоугольники всех `TouchScreenButton` попарно не пересекаются.
- [ ] **Step 2: Запустить** — ожидание: FAIL (действий и методов нет).
- [ ] **Step 3: Реализовать** интерфейсы выше.
- [ ] **Step 4: Запустить** `light_switch`, `light_switch -- --touch`, `day_lamps`, `night`, `night -- --touch`, `mobile_quality`, `cyber_spill`, `smoke` — PASS.
- [ ] **Step 5: Снимок** Буханки спереди днём и ночью с ПТФ; проверить, что стёкла ПТФ стоят на бампере.
- [ ] **Step 6: Commit** `feat: light switch (Q) and fog lamps (O)`

### Task 3: Фонари на прицепах

**Files:**
- Create: `trailer_lamps.gd`, `tests/trailer_lamps.gd`
- Modify: `trailer_rig.gd` (`_spawn`), `lab.gd` (синхронизация после `lamps.advance`)

**Interfaces:**
- Consumes: `VehicleLamps.energy(id)` для `tail`, `blinker_l`, `blinker_r`, `fog_rear`.
- Produces (`trailer_lamps.gd`, `extends Node3D`, имя ноды `TrailerLamps`):
  - `static func attach(trailer: RigidBody3D) -> Node3D` — по AABB визуальных мешей прицепа ставит на задние углы по блоку из двух стёкол (красное `tail`, янтарное `blinker`) на высоте настила; материалы собственные.
  - `func mirror(source: Node3D) -> void` — копирует энергии `tail` (обе стороны), `blinker_l` → левая, `blinker_r` → правая, `fog_rear` → левая красная (добавка).
  - `func darken() -> void` — все энергии 0.
  - `func energy(id: String) -> float` для `tail_l`, `tail_r`, `blinker_l`, `blinker_r`.
- `trailer_rig.gd`: `var trailer_lamps := {}` (тело → лампы), заполняется в `_spawn`. `lab.gd` каждый кадр: для `trailer_rig.attached` — `mirror(lamps)`; при `detach()` — `darken()`.

- [ ] **Step 1: Написать `tests/trailer_lamps.gd`:** у всех 4 прицепов есть `TrailerLamps` с 4 стёклами за задним краем рамы; прицепить мотоцикл; тормоз → `tail_l>2.0` и `tail_r>2.0`; левый поворот мигает только `blinker_l`; Q выключает свет → без тормоза `tail_l==0`; отцепить → все 0; прицепить снова → повторяет машину.
- [ ] **Step 2: Запустить** — FAIL.
- [ ] **Step 3: Реализовать.**
- [ ] **Step 4: Запустить** `trailer_lamps`, `trailer_towing`, `trailer_jackknife`, `sports_car_carrier` — PASS.
- [ ] **Step 5: Снимок** автовоза сзади с включённым поворотником.
- [ ] **Step 6: Commit** `feat: tail, brake and turn lamps on trailers`

### Task 4: Оптика 8×8

**Files:**
- Modify: `eight_by_eight_art.gd`, `lab.gd` (`_set_eight_variant`), `vehicle_lamps.gd`
- Create: `tests/eight_by_eight_lamps.gd`

**Interfaces:**
- Consumes: `VehicleLamps.add_lens`, `mount_fog` из Task 2.
- Produces:
  - `EightArt.lamp_mounts(variant: int) -> Dictionary` с ключами `head` (Array[Vector3] — центры фар), `tail` (Array[Vector3]), `fog` (Array[Vector3]), `fog_rear` (Vector3) в координатах машины; значения подобрать по GLB (центры AABB существующих стёкол `vanlamp_head`/`Tail lamp`).
  - `EightArt.add_lenses(skin: Node3D, variant: int) -> Array` — недостающие стёкла как отдельные меши с собственными материалами: у «Головастика» красные `tail` и белые `reverse` на месте материала «Tail lamp»; у обоих светящиеся передние диски поверх тусклых `vanlamp_head`. Возвращает пары `[material, id]` для `add_lens`.
  - `VehicleLamps.set_mounts(head: Array[Vector3], tail_y: float) -> void` — переставляет `beams` и `tail_pool`/`reverse_pool`; `lab.gd` вызывает его при смене машины (для Буханки — исходные точки из `setup`). Убрать сдвиг `lamps.position.y = 0.16`.

- [ ] **Step 1: Написать `tests/eight_by_eight_lamps.gd`:** для `variant` 0 и 1 ночью `energy("head")>1` и есть видимые светящиеся меши группы `head` впереди центра машины (локальный z < −1.5); `beams` стоят в пределах 0,3 м от `lamp_mounts(variant).head`; тормоз даёт у «Головастика» видимый красный меш группы `tail` с энергией >2; задний ход — меш `reverse`; Q гасит стёкла фар; O зажигает ПТФ; при выключенном свете пересадка в 8×8 и обратно не включает стёкла ни на одной машине, а ПТФ остаются включёнными; после возврата в Буханку лучи снова на исходных точках.
- [ ] **Step 2: Запустить** — FAIL.
- [ ] **Step 3: Реализовать.**
- [ ] **Step 4: Запустить** `eight_by_eight_lamps`, `eight_by_eight`, `eight_by_eight_art`, `mountain_fleet`, `light_switch`, `night`, `mud_wash` — PASS.
- [ ] **Step 5: Снимки** обеих 8×8 ночью спереди и сзади с тормозом.
- [ ] **Step 6: Commit** `feat: proper head and tail lamps on both 8×8`

### Task 5: Подарки в кузове «Головастика»

**Files:**
- Modify: `eight_by_eight_art.gd`
- Test: `tests/eight_by_eight_art.gd` (дополнить)

**Interfaces:**
- Produces: `EightArt.gifts() -> Node3D` (имя `NewYearGifts`): 7–9 коробок разных размеров (0,25–0,6 м) и цветов (красный, зелёный, синий, золотой, белый) с лентами крест-накрест и бантами, сложенные пирамидой; добавляется к скину «Головастика» над `FlatbedDeck`.

- [ ] **Step 1: Дополнить тест:** у скина варианта 1 есть `NewYearGifts` с ≥7 коробками; AABB подарков внутри AABB `FlatbedDeck` по X/Z и не ниже его верха; нет `CollisionObject3D`; у фургона (вариант 0) подарков нет.
- [ ] **Step 2: Запустить** — FAIL.
- [ ] **Step 3: Реализовать** (меши `BoxMesh` с общими материалами по цвету, `cast_shadow` включён).
- [ ] **Step 4: Запустить** `eight_by_eight_art`, `mobile_quality` — PASS (подарки на машине не получают `visibility_range`: машина в `kept_nodes`).
- [ ] **Step 5: Снимок** кузова сверху.
- [ ] **Step 6: Commit** `feat: New Year gifts in the Golovastik flatbed`

### Task 6: Кибербуханка для 8×8

**Files:**
- Modify: `cyber_flight.gd`, `lab.gd` (`toggle_flight`, `_set_eight_variant`), `eight_by_eight_art.gd`
- Create: `tests/eight_by_eight_flight.gd`

**Interfaces:**
- Produces (`cyber_flight.gd`):
  - `func configure(art_node: Node3D, pods: Array[Vector3], sweep_size: Vector3, tuck_side: float, tuck_lift: float) -> void` — пересобирает `fx` (двигатели в точках `pods`, неоновые полосы по длине `sweep_size.z`), запоминает арт для наклона и параметры складывания (сейчас константы 0.32 и 0.52 в `_tuck`-коде). Вызов без смены параметров — без пересборки.
  - Константы профилей в `eight_by_eight_art.gd`: `EightArt.flight_profile(variant) -> Dictionary` с ключами `pods` (4 точки, разнесены по длине кузова, примерно x ±1.0, z ±1.75 и подняты под днище), `sweep` (габарит), `tuck_side`, `tuck_lift`.
- `lab.gd`: убрать запрет «8×8 · наземный вездеход»; при смене машины вызвать `flight.configure(...)` с профилем 8×8 или Буханки (исходные значения: pods `(±0.73,0.03,±1.13)`, sweep `(1.75,1.48,4.0)`, 0.32, 0.52, арт `ArtBody`). Остальные запреты (прицеп, такси, не свободная езда) как были. Подсказки клавиш для 8×8 добавляют «H — взлёт».

- [ ] **Step 1: Написать `tests/eight_by_eight_flight.gd`:** для обоих вариантов: H → `flight.active`; через 3 с все 8 колёс сложены (`gear_tuck>0.97`, ноды колёс скрыты) и высота над землёй >2 м; двигатели видимы и стоят в точках профиля; Y → свободное падение, у земли тяга восстанавливается без касания корпусом; H → посадка, через 6 с `not flight.active` и `get_wheel_contact_count()==8`; с прицепом H отказывает; в заезде на время (E) H отказывает; пересадка в Буханку → `configure` вернул её профиль, и полёт Буханки проходит `tests/flight.gd`.
- [ ] **Step 2: Запустить** — FAIL.
- [ ] **Step 3: Реализовать.**
- [ ] **Step 4: Запустить** `eight_by_eight_flight`, `flight`, `flight_audio`, `engine_drop`, `drop_clearance`, `cyber_spill`, `eight_by_eight`, `mountain_fleet` — PASS.
- [ ] **Step 5: Снимки** обеих 8×8 в полёте днём и ночью.
- [ ] **Step 6: Commit** `feat: Cyber flight for both 8×8`

### Task 7: Документация и релиз 0.27.0

**Files:**
- Modify: `README.md` (клавиши Q и O, кнопки «СВЕТ» и «ПТФ», полёт 8×8, подарки), `AGENTS.md` (раздел 2: свет, прицепы, 8×8 летают; раздел 4: новые тесты в списке; раздел 5: последняя сборка), `docs/history.md` (запись 0.27.0), `project.godot` (0.27.0), `export_presets.cfg` (0.27.0, code 42)

- [ ] **Step 1: Обновить документы и версию.**
- [ ] **Step 2: Полный прогон** всех `tests/*.gd` и сенсорных вариантов из AGENTS.md — ожидание: только известные старые падения.
- [ ] **Step 3: Выпуск** по AGENTS.md, раздел 5: ZIP через `git archive`, проверка распаковки, APK в отдельной копии с `build-home`, черновик, подпись в CI, сертификат `bdb7bfb1e2eed041595ff5e41b9814de2fab3e5b06a56ce33f4c4d5ae6baff37`, установка поверх 0.26.1 на эмуляторе, публикация, проверка запускателей.
- [ ] **Step 4: Сообщение в Telegram** с прямой ссылкой на APK.
