# Windows entry point: runs setup.sh (or restore.sh with -Restore) in Git Bash.
# Usage:  .\setup.ps1 [-TvHost 192.168.1.50] [-Restore]
# Needs Git for Windows (https://git-scm.com/download/win) and Python 3.11+ (https://python.org).
param(
    [string]$TvHost = "",
    [switch]$Restore
)
$ErrorActionPreference = "Stop"

# Find Git Bash: next to git.exe first, then the default install folders.
$candidates = @()
$git = Get-Command git -ErrorAction SilentlyContinue
if ($git) { $candidates += (Join-Path (Split-Path (Split-Path $git.Source)) "bin\bash.exe") }
$candidates += "$env:ProgramFiles\Git\bin\bash.exe", "${env:ProgramFiles(x86)}\Git\bin\bash.exe", "$env:LOCALAPPDATA\Programs\Git\bin\bash.exe"
$bash = $candidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $bash) {
    Write-Error "Git Bash was not found. Install Git for Windows from https://git-scm.com/download/win and run this again."
}

$script = if ($Restore) { "restore.sh" } else { "setup.sh" }
Push-Location $PSScriptRoot
try {
    if ($TvHost) { & $bash $script $TvHost } else { & $bash $script }
    exit $LASTEXITCODE
} finally {
    Pop-Location
}
