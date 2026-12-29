# Замеры производительности

Скрипты запускаются с настоящим рендером, не headless. На macOS запускай с отдельным `HOME`, чтобы не трогать данные игры:

```sh
HOME=/tmp/bukhanka-perf godot --path . --resolution 1600x720 --script res://tools/perf/compare_probe.gd                      # профиль ПК
HOME=/tmp/bukhanka-perf godot --path . --resolution 1600x720 --script res://tools/perf/compare_probe.gd -- --mobile-quality  # профиль телефона
HOME=/tmp/bukhanka-perf godot --path . --resolution 1600x720 --script res://tools/perf/perf_probe.gd                        # полный обзор: ноды, тени, масштаб, места, зима, ночь, полёт
TPS=120 HOME=/tmp/bukhanka-perf godot --headless --fixed-fps 120 --path . --script res://tools/perf/cpu_probe.gd             # стоимость симуляции на CPU
```

Снимки экрана сохраняются в `user://`. Результаты и выводы — в [docs/performance-android.md](../../docs/performance-android.md).

## Стенд графики: кадры и замеры по контрольным точкам

`graphics_stand.gd` ставит машину в точки из `graphics_views.json` (A–J и отдельные ракурсы ночи, храма, ангара) и пишет CSV: интервалы кадров, вызовы отрисовки, память. Во время замера машину держат на месте, расчёт физики продолжается. В `notes` пишутся число узлов (`nodes=`) и ревизия стенда (`stand=`, короткий хеш его файлов). Базовые числа — в [docs/graphics/baseline.md](../../docs/graphics/baseline.md).

На ПК (режимы `capture`, `quick`, `full`, `still`, `cold`; `--gfx-view=A,F` выбирает точки):

```sh
HOME=$(mktemp -d) godot --path . --resolution 1600x900 --script res://tools/perf/graphics_route.gd -- --gfx-mode=capture --gfx-out=<папка>
```

На телефонах, сразу на всех подключённых по `adb` (`PHONE=<модель>` — только на одном):

```sh
tools/perf/phone.sh quick <коммит>                 # все точки по 3 с
tools/perf/phone.sh full <база> <кандидат> <база>  # A–B–A, около 20 минут на сборку
tools/perf/phone.sh cold <коммит>                  # первый и повторный запуск после pm clear
```

`cold` меряет старт и восемь первых включений: езду, ночь, зиму, колеи в траве и в снегу (`first_grass_tracks`, `first_snow_tracks`), брод с мокрой глиной (`first_ford`), дым шин (`first_smoke`), езду снежной ночью (`first_winter_night`). Каждый кадр длиннее 200 мс пишется строкой `GFX_LONG`: где была машина и что появилось за два кадра до него. В `notes` каждой строки `stall_ms=` — сумма по кадрам длиннее 100 мс того, на сколько кадр длиннее медианы события; `drops=`, `clods=`, `foam=`, `smoke_frames=` показывают, что эффект был.

Скрипт собирает `git archive` коммита со стендом из текущего дерева под отдельным пакетом `com.superyarik.bukhankalab.perf`, после замера удаляет его и кладёт CSV и журналы в `../gfx-runs/`. Экран телефона должен быть включён и разблокирован. Строка с пометкой `INVALID` (кадры не рисовались) в сравнение не идёт.

Последний столбец `mean_ms` — средний интервал кадров. Интервалы в CSV меряет процессор, а рядом `phone.sh` пишет `*.shown.csv` — когда кадры реально показаны на экране: раз в секунду читает `dumpsys SurfaceFlinger --latency` слоя игры (только чтение) и берёт кадры внутри окна замера (`GFX_WINDOW` в журнале). Столбцы: медиана и p95 интервалов показа, `long_pct` — доля интервалов длиннее медианы больше чем на период экрана (на кратной периоду шкале это два шага и больше), `covered` — доля окна, за которую есть кадры, `holes` — сколько раз буфер переполнился между опросами.

`still` ставит мир на паузу и снимает предел кадров: это цена одной отрисовки.
