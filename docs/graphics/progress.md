# Графика 0.40–0.45: ход работ

План — [docs/superpowers/plans/2026-12-29-graphics-0.40-0.45.md](../superpowers/plans/2026-12-29-graphics-0.40-0.45.md), спецификация — [docs/superpowers/specs/2026-12-28-graphics-0.40-0.45-design.md](../superpowers/specs/2026-12-28-graphics-0.40-0.45-design.md).

## Task 1: стенд и база v0.39.0 — 29.12.2026

- Исходный SHA `1f77cbb`, ветка `feat/gfx-0.40`. Игровой код не менялся.
- Добавлено: `tools/perf/graphics_stand.gd` и `.tscn`, `graphics_route.gd`, `graphics_views.json`, `phone.sh`.
- Замеры и результаты тестов — [baseline.md](baseline.md). Два телефона и Mac.
- Вне репозитория: `check_graphics.py` (приложение спецификации, добавлены `--jobs` и набор `suite` из раздела 4 `AGENTS.md`).
- На телефоны ставится только обычная установка (`apksigner --v4-signing-enabled false`, `adb install --no-incremental`): инкрементальная дважды перезапустила Android на S21 FE. Все принятые замеры сняты после этого изменения.
- Параметры `--gfx-disable` и `--gfx-profile` пока только помечают строки CSV: модулей, которые их читают, ещё нет.
- После ревью: `phone.sh` убирает за собой при прерывании замера и сверяет число строк CSV с `GFX_DONE`; в `notes` пишутся `nodes=` и ревизия стенда `stand=`; добавлена точка `B_hood`. `full` остаётся 3 × 60 с.
- Следующий шаг: Task 2.
