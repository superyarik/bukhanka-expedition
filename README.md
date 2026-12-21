# Буханка: Экспедиция

Симулятор езды на «Буханке» для Godot 4.8. Главный режим — свободная езда по открытой карте и бездорожью. Такси, заезд на время, полёт Кибербуханки, прицепы и машины 8×8 включаются по желанию. Этот репозиторий — приватный канал сборок.

В ветке main нет кода игры. Здесь лежат запускатели, документация и workflow подписи Android. Полный проект — в Assets каждого [релиза](https://github.com/superyarik/bukhanka-expedition/releases/latest):

| Asset | Для чего |
| --- | --- |
| `Bukhanka-Expedition-X.Y.Z-Godot.zip` | Mac и Windows через запускатель, разработка в Godot 4.8 |
| `Bukhanka-Expedition-X.Y.Z-Android-arm64.apk` | Android ARM64, ставится поверх предыдущей версии |

Автоматический архив **Source code** не запускается в Godot: в нём только содержимое этой ветки.

## Играть на Mac или Windows

Запускатели в папке [launchers/](launchers) сами скачивают последний ZIP из Releases, сверяют SHA-256 с GitHub, импортируют проект и запускают игру во весь экран. Каждая версия ставится в отдельную папку. Предыдущая сохраняется для отката. Godot сам ничего не обновляет: обновление выполняет только запускатель.

Перед первым запуском нужны:

1. **Godot 4.8** — с [godotengine.org](https://godotengine.org/download).
2. **GitHub CLI** с входом под аккаунтом, у которого есть доступ к этому приватному репозиторию. После установки выполни `gh auth login` один раз.

### macOS

- Положи `Godot.app` в `/Applications`. Установи gh: `brew install gh`.
- Скачай [launchers/Bukhanka.command](launchers/Bukhanka.command) и сделай его исполняемым: `chmod +x Bukhanka.command`.
- Запускай двойным щелчком. При первом запуске macOS может спросить разрешение: открой файл через контекстное меню «Открыть». Gatekeeper целиком не отключай.
- Версии лежат в `~/Library/Application Support/Bukhanka Expedition Launcher`.

### Windows 10 и 11

- Скачай Godot 4.8 для Windows. Распакуй **оба** файла (`Godot_v4.8-stable_win64.exe` и `Godot_v4.8-stable_win64_console.exe`) в `%LOCALAPPDATA%\Programs\Godot` или в папку запускателя. Подойдёт и установка через winget или scoop. Другое место можно указать в переменной окружения `BUKHANKA_GODOT`.
- Установи gh: `winget install --id GitHub.cli`.
- Скачай [launchers/Bukhanka.cmd](launchers/Bukhanka.cmd) и [launchers/Bukhanka.ps1](launchers/Bukhanka.ps1) в одну папку.
- Запускай двойным щелчком по `Bukhanka.cmd`. Если Windows покажет «Система Windows защитила ваш компьютер», нажми «Подробнее» → «Выполнить в любом случае». Можно заранее снять блокировку: «Свойства» файла → «Разблокировать».
- Версии лежат в `%LOCALAPPDATA%\Bukhanka Expedition Launcher`.

### Параметры запускателя

| macOS | Windows | Что делает |
| --- | --- | --- |
| `./Bukhanka.command` | `Bukhanka.cmd` | обновить до последнего релиза и запустить |
| `./Bukhanka.command --offline` | `Bukhanka.cmd -offline` | запустить уже установленную версию без сети |
| `./Bukhanka.command --previous` | `Bukhanka.cmd -previous` | запустить предыдущую версию, если новая не работает |

Если обновление не удалось, запускатель сообщит причину и запустит уже установленную версию. Лог неудачного импорта сохраняется в `last-error.log` в папке версий.

## Android

Скачай `Bukhanka-Expedition-X.Y.Z-Android-arm64.apk` из последнего релиза и установи поверх предыдущей версии, без удаления. Сохранения при этом остаются. Небольшие обновления игровых данных приходят по OTA при запуске, их не нужно ставить вручную. Код, модели и эффекты обновляются только новым APK.

## Разработка

Начни с [AGENTS.md](AGENTS.md). Там: как скачать и распаковать проект, карта кода, правила игры, тесты, выпуск подписанного APK и ограничения OTA.
