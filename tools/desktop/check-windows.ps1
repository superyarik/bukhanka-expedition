param([Parameter(Mandatory)][string]$Exe, [string]$SignerSHA256)
$ErrorActionPreference = 'Stop'
$file = Get-Item -LiteralPath $Exe
if ($PSBoundParameters.ContainsKey('SignerSHA256')) {
    if ($SignerSHA256 -notmatch '^[a-f0-9]{64}$') { throw 'Set the expected signing certificate SHA-256.' }
    $signature = Get-AuthenticodeSignature -LiteralPath $file.FullName
    if ($signature.Status -ne 'Valid' -or !$signature.TimeStamperCertificate) {
        throw "Invalid or untimestamped Authenticode signature: $($signature.StatusMessage)"
    }
    if ($signature.SignerCertificate.GetCertHashString('SHA256') -ne $SignerSHA256) {
        throw 'Unexpected signing certificate.'
    }
}
# Run away from the editor project so a missing embedded PCK cannot go unnoticed.
$work = New-Item -ItemType Directory -Path (Join-Path $env:TEMP ([guid]::NewGuid().ToString()))
Copy-Item -LiteralPath $file.FullName -Destination "$work\game.exe"
$proc = Start-Process -FilePath "$work\game.exe" -WorkingDirectory $work.FullName -PassThru `
    -ArgumentList ('--headless --quit-after 30 --log-file "{0}\boot.log"' -f $work.FullName)
if (!$proc.WaitForExit(120000)) {
    $proc.Kill()
    throw 'Game did not exit after 30 frames.'
}
$log = Get-Content -LiteralPath "$work\boot.log" -Raw
if ($proc.ExitCode -ne 0 -or $log -notmatch 'Godot Engine' -or $log -match 'ERROR:|Failed to load|Cannot open') {
    throw "Game failed to start: $log"
}
Get-FileHash -Algorithm SHA256 -LiteralPath $file.FullName
