#!/bin/bash
# Bukhanka Expedition updater for macOS (works with the system Bash).
set -u
set -o pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH"
export GH_HOST=github.com GH_PROMPT_DISABLED=1
umask 077
REPO=superyarik/bukhanka-expedition
ROOT="$HOME/Library/Application Support/Bukhanka Expedition Launcher"
GODOT="${BUKHANKA_GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
GH="${BUKHANKA_GH:-gh}"
mode="${1:-}"
stage=''
say() { printf '%s\n' "$*"; }
die() {
  say "$*"
  if [[ -t 0 ]]; then read -r -p "Нажми Enter, чтобы закрыть окно. " _; fi
  exit 1
}
valid_tag() { [[ $1 =~ ^v[0-9]{1,6}\.[0-9]{1,6}\.[0-9]{1,6}$ ]]; }
installed() {
  valid_tag "$1" && [[ -f "$ROOT/versions/$1/.ready" && -f "$ROOT/versions/$1/project/project.godot" ]]
}
read_version() {
  local v=''
  if [[ -f "$ROOT/$1" ]]; then IFS= read -r v < "$ROOT/$1" || true; fi
  if installed "$v"; then printf '%s' "$v"; fi
}
write_version() {
  local p
  p=$(mktemp "$ROOT/state.XXXXXXXX") || return 1
  printf '%s\n' "$2" > "$p" && mv -f "$p" "$ROOT/$1"
}
cleanup() {
  if [[ -n "$stage" ]]; then rm -rf "$stage"; fi
  rm -f "$ROOT/launch.lock/pid"
  rmdir "$ROOT/launch.lock" 2>/dev/null || true
}
[[ -x "$GODOT" ]] || die 'Не нашёл Godot.app в /Applications. Перемести туда Godot 4.8 (приложение должно называться Godot.app).'
case "$mode" in ''|--offline|--previous) ;; *) die 'Параметры: --offline или --previous.' ;; esac
mkdir -p "$ROOT/versions" || die 'Не удалось создать папку для версий.'
mkdir "$ROOT/launch.lock" 2>/dev/null || die "Запускатель уже работает. Если предыдущий процесс аварийно завершился, проверь, что игра и запускатель закрыты, и удали пустую папку launch.lock в $ROOT."
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP
current=$(read_version current)
previous=$(read_version previous)
if [[ "$mode" == --previous ]]; then
  [[ -n "$previous" ]] || die 'Предыдущая версия ещё не установлена.'
  current="$previous"
fi
clean_log() {
  ! grep -Eq '(^|[[:space:]])(SCRIPT ERROR|ERROR|Parse Error):' "$1"
}
activate() {
  local v="$1"
  if [[ -n "$current" && "$current" != "$v" ]]; then
    write_version previous "$current" || return 1
  fi
  write_version current "$v" || return 1
  current="$v"
}
update() {
  local record tag asset digest extra actual project
  command -v "$GH" >/dev/null 2>&1 || { say 'Нужен GitHub CLI: brew install gh'; return 1; }
  record=$("$GH" api --hostname github.com "repos/$REPO/releases/latest" --jq '.tag_name as $v | .assets[] | select(.state == "uploaded" and .name == ("Bukhanka-Expedition-" + ($v | ltrimstr("v")) + "-Godot.zip")) | [$v, .name, .digest] | @tsv') || return 1
  [[ "$record" != *$'\n'* ]] || return 1
  IFS=$'\t' read -r tag asset digest extra <<< "$record"
  valid_tag "$tag" || { say 'В последнем релизе нет ZIP проекта нужного формата.'; return 1; }
  [[ "$asset" == "Bukhanka-Expedition-${tag#v}-Godot.zip" && "$digest" =~ ^sha256:[0-9a-f]{64}$ && -z "$extra" ]] || { say 'GitHub не вернул имя ZIP или его контрольную сумму.'; return 1; }
  if installed "$tag"; then
    [[ "$(cat "$ROOT/versions/$tag/.ready")" == "$digest" ]] || { say 'ZIP у существующего тега поменялся. Нужен новый номер версии.'; return 1; }
    if [[ "$current" != "$tag" ]]; then activate "$tag" || return 1; fi
    return 0
  fi
  stage=$(mktemp -d "$ROOT/versions/.install.XXXXXXXX") || return 1
  say "Скачиваю ${tag}…"
  "$GH" release download "$tag" --repo "$REPO" --pattern "$asset" --output "$stage/game.zip" || return 1
  actual=$(shasum -a 256 "$stage/game.zip") || return 1
  [[ "sha256:${actual%% *}" == "$digest" ]] || { say 'Контрольная сумма ZIP не совпала.'; return 1; }
  project="$stage/project"
  mkdir "$project" && unzip -q "$stage/game.zip" -d "$project" || return 1
  [[ -f "$project/project.godot" && ! -L "$project/project.godot" ]] || return 1
  say "Импортирую $tag в Godot…"
  if ! "$GODOT" --headless --editor --path "$project" --import > "$stage/import.log" 2>&1 || ! clean_log "$stage/import.log"; then
    cp "$stage/import.log" "$ROOT/last-error.log"
    return 1
  fi
  if ! "$GODOT" --headless --path "$project" --quit-after 10 > "$stage/startup.log" 2>&1 || ! clean_log "$stage/startup.log"; then
    cp "$stage/startup.log" "$ROOT/last-error.log"
    return 1
  fi
  rm "$stage/game.zip" || return 1
  printf '%s\n' "$digest" > "$stage/.ready" || return 1
  [[ ! -e "$ROOT/versions/$tag" ]] || return 1
  mv "$stage" "$ROOT/versions/$tag" || return 1
  stage=''
  activate "$tag"
}
if [[ -z "$mode" ]] && ! update; then
  say 'Обновление не установлено. Уже скачанные версии сохранены.'
  [[ -n "$current" ]] || die 'Нет скачанной версии. Проверь интернет, выполни gh auth login в Терминале под аккаунтом superyarik и попробуй снова.'
fi
[[ -n "$current" ]] || die 'Сначала запусти обновление без параметров.'
say "Запускаю $current во весь экран."
if ! "$GODOT" --path "$ROOT/versions/$current/project" --fullscreen; then
  die 'Godot завершился с ошибкой. Для запуска предыдущей сборки используй --previous.'
fi
