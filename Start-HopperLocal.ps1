$ErrorActionPreference = 'Stop'
$python = Join-Path $env:USERPROFILE '.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe'
if (-not (Test-Path -LiteralPath $python)) {
    $python = (Get-Command python -ErrorAction Stop).Source
}
Start-Process -FilePath $python -ArgumentList @(('"' + (Join-Path $PSScriptRoot 'roblox_error_watchdog.py') + '"')) -WorkingDirectory $PSScriptRoot -WindowStyle Hidden
& $python (Join-Path $PSScriptRoot 'hopper_local_server.py')
