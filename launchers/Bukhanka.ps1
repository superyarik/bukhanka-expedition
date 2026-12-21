# Bukhanka Expedition updater for Windows (Windows PowerShell 5.1 or PowerShell 7).
# Same release channel, checks and folder layout as Bukhanka.command for macOS.
# Start it through Bukhanka.cmd. Switches: -Offline (no update) or -Previous.
# Keep this file saved as UTF-8 with BOM: Windows PowerShell 5.1 reads files
# without BOM in the ANSI code page and would break the Russian messages.
param([switch]$Offline, [switch]$Previous)
Set-StrictMode -Version 2
# Not 'Stop': in Windows PowerShell 5.1 that turns any stderr output of
# Godot into a terminating error. Failures are checked explicitly below.
$ErrorActionPreference = 'Continue'
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false } catch { }
# The repository is public: plain HTTPS, no GitHub account or CLI.
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }
$ProgressPreference = 'SilentlyContinue'   # Windows PowerShell 5.1 downloads far slower with the progress bar

$Repo = 'superyarik/bukhanka-expedition'
function Under([string]$Base, [string]$Child) { if ($Base) { return (Join-Path $Base $Child) } return '' }
if ($env:BUKHANKA_ROOT) { $Root = $env:BUKHANKA_ROOT } else { $Root = Under $env:LOCALAPPDATA 'Bukhanka Expedition Launcher' }
$Api = "https://api.github.com/repos/$Repo/releases/latest"
$Versions = Join-Path $Root 'versions'
$Lock = Join-Path $Root 'launch.lock'
$script:Stage = ''
$script:Locked = $false
$script:Current = ''

function Say([string]$Text) { Write-Host $Text }

function Close-Launcher([int]$Code) {
    if ($script:Stage -and (Test-Path -LiteralPath $script:Stage)) {
        Remove-Item -LiteralPath $script:Stage -Recurse -Force -ErrorAction SilentlyContinue
    }
    if ($script:Locked) { Remove-Item -LiteralPath $Lock -Recurse -Force -ErrorAction SilentlyContinue }
    exit $Code
}

function Stop-Launcher([string]$Text) {
    Say $Text
    $interactive = $false
    try { $interactive = [Environment]::UserInteractive -and -not [Console]::IsInputRedirected } catch { }
    if ($interactive) { [void](Read-Host 'Нажми Enter, чтобы закрыть окно') }
    Close-Launcher 1
}

function Test-Tag([string]$Tag) { return $Tag -match '^v[0-9]{1,6}\.[0-9]{1,6}\.[0-9]{1,6}$' }

function Test-Installed([string]$Tag) {
    if (-not (Test-Tag $Tag)) { return $false }
    $dir = Join-Path $Versions $Tag
    return (Test-Path -LiteralPath (Join-Path $dir '.ready') -PathType Leaf) -and
           (Test-Path -LiteralPath (Join-Path (Join-Path $dir 'project') 'project.godot') -PathType Leaf)
}

function Read-Version([string]$Name) {
    $file = Join-Path $Root $Name
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { return '' }
    $value = [string](Get-Content -LiteralPath $file -TotalCount 1 -ErrorAction SilentlyContinue)
    $value = $value.Trim()
    if (Test-Installed $value) { return $value }
    return ''
}

function Write-TextFile([string]$Path, [string]$Text) {
    [IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding $false))
}

# Write next to the target, then swap, so a crash never leaves a half-written file.
function Write-Version([string]$Name, [string]$Value) {
    $target = Join-Path $Root $Name
    $temp = Join-Path $Root ('state.' + [IO.Path]::GetRandomFileName())
    try {
        Write-TextFile $temp ($Value + "`n")
        # [NullString]::Value, not $null: PowerShell would pass $null as "" and Replace would throw.
        if (Test-Path -LiteralPath $target) { [IO.File]::Replace($temp, $target, [NullString]::Value) } else { [IO.File]::Move($temp, $target) }
        return $true
    } catch {
        Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
        return $false
    }
}

function Set-Active([string]$Tag) {
    if ($script:Current -and $script:Current -ne $Tag) {
        if (-not (Write-Version 'previous' $script:Current)) { return $false }
    }
    if (-not (Write-Version 'current' $Tag)) { return $false }
    $script:Current = $Tag
    return $true
}

function Get-GodotVersion([string]$Exe) {
    try { return [string]((& $Exe --version 2>$null | Select-Object -First 1)) } catch { return '' }
}

# Godot for Windows ships as two files: the windowed Godot_v4.8-stable_win64.exe
# and Godot_v4.8-stable_win64_console.exe, which reliably prints its log.
function Get-ConsoleExe([string]$Exe) {
    if ($Exe -match '_console\.exe$') { return $Exe }
    $console = $Exe -replace '\.exe$', '_console.exe'
    if (($console -ne $Exe) -and (Test-Path -LiteralPath $console -PathType Leaf)) { return $console }
    return $Exe
}

function Get-WindowedExe([string]$Exe) {
    $windowed = $Exe -replace '_console\.exe$', '.exe'
    if (($windowed -ne $Exe) -and (Test-Path -LiteralPath $windowed -PathType Leaf)) { return $windowed }
    return $Exe
}

function Find-Godot {
    $candidates = New-Object System.Collections.Generic.List[string]
    if ($env:BUKHANKA_GODOT) { $candidates.Add($env:BUKHANKA_GODOT) }
    foreach ($name in @('godot', 'godot4')) {
        foreach ($cmd in @(Get-Command $name -CommandType Application -ErrorAction SilentlyContinue)) { $candidates.Add($cmd.Path) }
    }
    $folders = @(
        $PSScriptRoot,
        (Under $env:LOCALAPPDATA 'Programs\Godot'),
        (Under $env:LOCALAPPDATA 'Godot'),
        (Under $env:ProgramFiles 'Godot'),
        (Under $env:USERPROFILE 'Godot'),
        (Under $env:USERPROFILE 'Desktop'),
        (Under $env:USERPROFILE 'Downloads'),
        (Under $env:USERPROFILE 'scoop\apps\godot\current')
    )
    $winget = Under $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'
    if ($winget -and (Test-Path -LiteralPath $winget)) {
        foreach ($dir in @(Get-ChildItem -LiteralPath $winget -Directory -Filter 'GodotEngine.GodotEngine*' -ErrorAction SilentlyContinue)) { $folders += $dir.FullName }
    }
    foreach ($folder in $folders) {
        if (-not $folder -or -not (Test-Path -LiteralPath $folder -PathType Container)) { continue }
        foreach ($exe in @(Get-ChildItem -LiteralPath $folder -File -Filter 'Godot*.exe' -ErrorAction SilentlyContinue | Sort-Object Name -Descending)) {
            $candidates.Add($exe.FullName)
        }
    }
    foreach ($candidate in $candidates) {
        if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) { continue }
        $console = Get-ConsoleExe $candidate
        if ((Get-GodotVersion $console) -like '4.8.*') { return $candidate }
        # A lone windowed exe may print nothing to a pipe; trust its official file name.
        if ($console -eq $candidate -and (Split-Path -Leaf $candidate) -like 'Godot_v4.8*.exe') { return $candidate }
    }
    return ''
}

# Runs Godot with stdout and stderr in one log; returns the exit code.
function Invoke-Logged([string]$Exe, [string]$Arguments, [string]$Log) {
    $errors = $Log + '.err'
    $process = Start-Process -FilePath $Exe -ArgumentList $Arguments -NoNewWindow -Wait -PassThru `
        -RedirectStandardOutput $Log -RedirectStandardError $errors
    if (Test-Path -LiteralPath $errors) {
        Get-Content -LiteralPath $errors -Encoding UTF8 | Add-Content -LiteralPath $Log -Encoding UTF8
        Remove-Item -LiteralPath $errors -Force
    }
    return $process.ExitCode
}

function Test-CleanLog([string]$Log) {
    return -not (Select-String -LiteralPath $Log -Pattern '(^|\s)(SCRIPT ERROR|ERROR|Parse Error):' -Quiet)
}

function Update-Game([string]$GodotConsole) {
    try {
        $release = Invoke-RestMethod -Uri $Api -TimeoutSec 30 -Headers @{ Accept = 'application/vnd.github+json' }
    } catch {
        Say 'Не удалось получить сведения о последнем релизе.'
        return $false
    }
    $tag = [string]$release.tag_name
    if (-not (Test-Tag $tag)) { Say 'В последнем релизе нет ZIP проекта нужного формата.'; return $false }
    $asset = 'Bukhanka-Expedition-' + $tag.Substring(1) + '-Godot.zip'
    $found = @($release.assets | Where-Object { $_.state -eq 'uploaded' -and $_.name -eq $asset })
    $digest = ''
    $url = ''
    if ($found.Count -eq 1 -and $found[0].PSObject.Properties['digest']) {
        $digest = [string]$found[0].digest
        $url = [string]$found[0].browser_download_url
    }
    if ($digest -cnotmatch '^sha256:[0-9a-f]{64}$' -or $url -ne "https://github.com/$Repo/releases/download/$tag/$asset") {
        Say 'GitHub не вернул имя ZIP или его контрольную сумму.'
        return $false
    }

    if (Test-Installed $tag) {
        $ready = ([string](Get-Content -LiteralPath (Join-Path (Join-Path $Versions $tag) '.ready') -TotalCount 1)).Trim()
        if ($ready -ne $digest) { Say 'ZIP у существующего тега поменялся. Нужен новый номер версии.'; return $false }
        if ($script:Current -ne $tag) { return (Set-Active $tag) }
        return $true
    }

    $script:Stage = Join-Path $Versions ('.install.' + [IO.Path]::GetRandomFileName())
    [void](New-Item -ItemType Directory -Path $script:Stage)
    $zip = Join-Path $script:Stage 'game.zip'
    Say "Скачиваю ${tag}…"
    try { Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing -TimeoutSec 900 } catch { Say "Не удалось скачать ZIP: $($_.Exception.Message)"; return $false }
    if (-not (Test-Path -LiteralPath $zip -PathType Leaf)) { return $false }
    $actual = 'sha256:' + (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actual -ne $digest) { Say 'Контрольная сумма ZIP не совпала.'; return $false }

    $project = Join-Path $script:Stage 'project'
    try {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        # .NET refuses entries that would land outside the target folder.
        [IO.Compression.ZipFile]::ExtractToDirectory($zip, $project)
    } catch {
        Say "Не удалось распаковать ZIP: $($_.Exception.Message)"
        return $false
    }
    $godotFile = Join-Path $project 'project.godot'
    if (-not (Test-Path -LiteralPath $godotFile -PathType Leaf)) { return $false }
    if ((Get-Item -LiteralPath $godotFile).Attributes -band [IO.FileAttributes]::ReparsePoint) { return $false }

    Say "Импортирую $tag в Godot…"
    $importLog = Join-Path $script:Stage 'import.log'
    $code = Invoke-Logged $GodotConsole "--headless --editor --path `"$project`" --import" $importLog
    if ($code -ne 0 -or -not (Test-CleanLog $importLog)) {
        Copy-Item -LiteralPath $importLog -Destination (Join-Path $Root 'last-error.log') -Force
        return $false
    }
    $startupLog = Join-Path $script:Stage 'startup.log'
    $code = Invoke-Logged $GodotConsole "--headless --path `"$project`" --quit-after 10" $startupLog
    if ($code -ne 0 -or -not (Test-CleanLog $startupLog)) {
        Copy-Item -LiteralPath $startupLog -Destination (Join-Path $Root 'last-error.log') -Force
        return $false
    }

    Remove-Item -LiteralPath $zip -Force
    Write-TextFile (Join-Path $script:Stage '.ready') ($digest + "`n")
    $target = Join-Path $Versions $tag
    if (Test-Path -LiteralPath $target) { return $false }
    try { [IO.Directory]::Move($script:Stage, $target) } catch { return $false }
    $script:Stage = ''
    return (Set-Active $tag)
}

$godot = Find-Godot
if (-not $godot) {
    Stop-Launcher ('Не нашёл Godot 4.8. Скачай Godot 4.8 для Windows с godotengine.org, распакуй обе программы ' +
        '(Godot_v4.8-stable_win64.exe и ..._console.exe) в папку %LOCALAPPDATA%\Programs\Godot или рядом с этим ' +
        'запускателем. Можно указать путь в переменной BUKHANKA_GODOT.')
}
$godotConsole = Get-ConsoleExe $godot
$godotWindowed = Get-WindowedExe $godot

if ($Offline -and $Previous) { Stop-Launcher 'Укажи только один параметр: -offline или -previous.' }
$Mode = ''
if ($Offline) { $Mode = 'offline' }
if ($Previous) { $Mode = 'previous' }

try { [void](New-Item -ItemType Directory -Path $Versions -Force -ErrorAction Stop) } catch { Stop-Launcher 'Не удалось создать папку для версий.' }
try {
    [void](New-Item -ItemType Directory -Path $Lock -ErrorAction Stop)
    $script:Locked = $true
} catch {
    Stop-Launcher "Запускатель уже работает. Если предыдущий процесс аварийно завершился, проверь, что игра и запускатель закрыты, и удали пустую папку launch.lock в $Root."
}

try {
    $script:Current = Read-Version 'current'
    # Not $previous: PowerShell names are case-insensitive and -Previous is a switch.
    $previousTag = Read-Version 'previous'
    if ($Mode -eq 'previous') {
        if (-not $previousTag) { Stop-Launcher 'Предыдущая версия ещё не установлена.' }
        $script:Current = $previousTag
    }
    if ($Mode -eq '') {
        $updated = $false
        try { $updated = [bool](Update-Game $godotConsole) } catch { Say $_.Exception.Message }
        if (-not $updated) {
            Say 'Обновление не установлено. Уже скачанные версии сохранены.'
            if (-not $script:Current) {
                Stop-Launcher 'Нет скачанной версии. Проверь интернет и попробуй снова.'
            }
        }
    }
    if (-not $script:Current) { Stop-Launcher 'Сначала запусти обновление без параметров.' }
    Say "Запускаю $($script:Current) во весь экран."
    $project = Join-Path (Join-Path $Versions $script:Current) 'project'
    $game = Start-Process -FilePath $godotWindowed -ArgumentList "--path `"$project`" --fullscreen" -Wait -PassThru
    if ($game.ExitCode -ne 0) {
        Stop-Launcher 'Godot завершился с ошибкой. Для запуска предыдущей сборки используй Bukhanka.cmd -previous.'
    }
    Close-Launcher 0
} catch {
    Stop-Launcher "Ошибка запускателя: $($_.Exception.Message)"
} finally {
    if ($script:Stage -and (Test-Path -LiteralPath $script:Stage)) {
        Remove-Item -LiteralPath $script:Stage -Recurse -Force -ErrorAction SilentlyContinue
    }
    if ($script:Locked) { Remove-Item -LiteralPath $Lock -Recurse -Force -ErrorAction SilentlyContinue }
}
