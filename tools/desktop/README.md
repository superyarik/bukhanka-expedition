# Сборки для компьютеров

Godot 4.8 с шаблонами экспорта нужен только при сборке. Используй чистую копию проекта и пустую выходную папку вне проекта. В примере для macOS редактор установлен в /Applications. Если шаблоны находятся в отдельном HOME, задай его для вызовов Godot.

```bash
set -e
G=/Applications/Godot.app/Contents/MacOS/Godot
OUT=$(mktemp -d)
echo "$OUT"
"$G" --headless --editor --import
mkdir "$OUT/web"
"$G" --headless --export-release "Web Offline" "$OUT/web/index.html"
python3 tools/web/page_pictures.py "$OUT/web"
node tools/web/shader_list.cjs "$OUT/web"
python3 tools/desktop/offline.py "$OUT/web" "$OUT/Bukhanka.html"
"$G" --headless --export-release "Windows Desktop" "$OUT/Bukhanka.exe"
"$G" --headless --export-release macOS "$OUT/Bukhanka.app"
tools/desktop/macos.sh "$OUT/Bukhanka.app" "$OUT/mac"
```

## Скачать и запустить без установки

Для этого сценария раздавай один файл Bukhanka.html. Открой его двойным щелчком в современном браузере с WebGL 2 и DecompressionStream. Для полного экрана нажми Enter. Файл содержит движок, игровые данные и звуковые модули. В отличие от PWA, для первого запуска не требуется интернет. Сохранения зависят от того, разрешает ли браузер постоянное хранилище для локальных файлов.

`page_pictures.py` ставит в страницу лёгкие заставку и значок из `tools/web/pictures`: файл становится на 2 МБ меньше.

`shader_list.cjs` вписывает в страницу список шейдеров игры, чтобы при первом запуске картинка не замирала (раздел «Веб-сборка» в [AGENTS.md](../../AGENTS.md)). Нужны Node.js и Playwright с Chromium: `NODE_PATH` — папка `node_modules`, `CHROMIUM_EXE` — браузер, если он лежит отдельно. Запись идёт около пяти минут. Страницу с тяжёлыми картинками, без списка или со списком другой сборки `offline.py` не упакует.

Пресет Web Offline отдельный. Обычный Web оставь для GitHub Pages. После обновления Godot повтори проверку без сети из пустой папки, в том числе газ и поворот. Упаковщик проверяет структуру загрузчика версии 4.8 и останавливается, если она изменилась.

## Нативная сборка macOS для локальных тестов

Скрипт проверяет идентификатор приложения и исходную подпись, подписывает копию локально (ad hoc), создаёт ZIP с памяткой, неподписанный PKG и контрольные суммы. Для игроков предпочтителен ZIP. Подпись ad hoc позволяет проверить целостность приложения, но не подтверждает издателя. Apple не проводит нотарификацию. При первом запуске после скачивания возможна [проверка Gatekeeper](https://support.apple.com/ru-ru/102445).

Проверка из выходной папки mac выполняется командами `shasum -a 256 -c SHA256SUMS.txt` и `codesign --verify --deep --strict Bukhanka.app`. Перед распространением также проверь распакованную копию на другом Mac.

## Windows x64

[SignPath Foundation](https://signpath.org/apply) принимает заявки открытых проектов. Проверь [требования фонда](https://signpath.org/terms), включая репутацию, двухфакторную аутентификацию и публикацию правил подписи. До одобрения EXE остаётся без подписи издателя.

В GitHub Actions вручную запусти **Build and verify Windows x64** из main от имени владельца. По умолчанию он создаёт Windows-x64-UNSIGNED и проверяет запуск в отдельной папке. Workflow ничего не публикует в Releases.

После одобрения фонда выполни три шага.

1. Привяжи проект к [GitHub.com Trusted Build System](https://docs.signpath.io/trusted-build-systems/github). Настрой подпись Authenticode с меткой времени для Bukhanka.exe в корне ZIP, подтверждение выпуска и ограничение на main.
2. Создай окружение windows-signing только для main. В нём задай секрет SIGNPATH_API_TOKEN и переменные SIGNPATH_ORGANIZATION_ID, SIGNPATH_PROJECT_SLUG, SIGNPATH_POLICY_SLUG, SIGNPATH_CERT_SHA256. Последняя содержит 64 шестнадцатеричные цифры отпечатка сертификата издателя, подтверждённого фондом. При смене сертификата заново сверь отпечаток.
3. Запусти workflow с флагом sign и подтверди запрос в SignPath. Только после проверки доверия Windows, отпечатка, метки времени и запуска игры появится Windows-x64-SIGNED. Проверка запуска выполняется без графики. Перед выпуском проверь управление и графику на реальном ПК.

Подпись Android хранится отдельно и для настольных сборок не используется.
