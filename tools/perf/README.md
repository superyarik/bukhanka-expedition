# Замеры производительности

Скрипты запускаются с настоящим рендером, не headless. На macOS запускай с отдельным `HOME`, чтобы не трогать данные игры:

```sh
HOME=/tmp/bukhanka-perf godot --path . --resolution 1600x720 --script res://tools/perf/compare_probe.gd                      # профиль ПК
HOME=/tmp/bukhanka-perf godot --path . --resolution 1600x720 --script res://tools/perf/compare_probe.gd -- --mobile-quality  # профиль телефона
HOME=/tmp/bukhanka-perf godot --path . --resolution 1600x720 --script res://tools/perf/perf_probe.gd                        # полный обзор: ноды, тени, масштаб, места, зима, ночь, полёт
TPS=120 HOME=/tmp/bukhanka-perf godot --headless --fixed-fps 120 --path . --script res://tools/perf/cpu_probe.gd             # стоимость симуляции на CPU
```

Снимки экрана сохраняются в `user://`. Результаты и выводы — в [docs/performance-android.md](../../docs/performance-android.md).
