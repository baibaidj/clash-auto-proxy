<#
.SYNOPSIS
    Install Clash Verge auto-proxy sync for Windows PowerShell and optionally WSL2.
#>
param(
    [switch]$SkipWSL,
    [string]$WslDistro = 'Ubuntu'
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path

# 1. PowerShell setup
$psSource = Join-Path $repoRoot 'powershell\clash-proxy.ps1'
$psTargetDir = Split-Path -Parent $PROFILE
$psInstalledScript = Join-Path $psTargetDir 'clash-proxy.ps1'

if (-not (Test-Path $psTargetDir)) {
    New-Item -ItemType Directory -Path $psTargetDir -Force | Out-Null
}
Copy-Item -Path $psSource -Destination $psInstalledScript -Force

if (-not (Test-Path $PROFILE)) {
    New-Item -ItemType File -Path $PROFILE -Force | Out-Null
}

$profileContent = Get-Content -Path $PROFILE -Raw -ErrorAction SilentlyContinue
$hookLine = '. "$PSScriptRoot\clash-proxy.ps1"'
if ($profileContent -notmatch 'clash-proxy\.ps1') {
    Add-Content -Path $PROFILE -Value "`n# Auto-sync Clash Verge proxy`n$hookLine`n"
    Write-Host "[PowerShell] Added hook to $PROFILE" -ForegroundColor Green
} else {
    Write-Host "[PowerShell] Hook already exists in $PROFILE" -ForegroundColor Cyan
}

if ((Get-ExecutionPolicy -Scope CurrentUser) -eq 'Undefined') {
    Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned -Force
    Write-Host "[PowerShell] Set CurrentUser ExecutionPolicy to RemoteSigned" -ForegroundColor Green
}

# 2. WSL2 setup (optional)
if (-not $SkipWSL) {
    $wslConfigPath = Join-Path $env:USERPROFILE '.wslconfig'
    if (-not (Test-Path $wslConfigPath)) {
        Copy-Item -Path (Join-Path $repoRoot 'wsl\.wslconfig.example') -Destination $wslConfigPath
        Write-Host "[WSL] Created $wslConfigPath (run 'wsl --shutdown' to apply mirrored networking)" -ForegroundColor Yellow
    } else {
        Write-Host "[WSL] $wslConfigPath already exists; ensure networkingMode=mirrored is set." -ForegroundColor Cyan
    }

    $wslScriptSrc = Join-Path $repoRoot 'wsl\.clash-proxy.sh'
    $wslScriptBytes = [System.IO.File]::ReadAllBytes($wslScriptSrc)
    $b64 = [Convert]::ToBase64String($wslScriptBytes)

    wsl -d $WslDistro -- bash -c "echo '$b64' | base64 -d > ~/.clash-proxy.sh && chmod 644 ~/.clash-proxy.sh && if ! grep -qF '.clash-proxy.sh' ~/.bashrc; then printf '\n# Auto-sync Clash Verge proxy\n[ -f \"\$HOME/.clash-proxy.sh\" ] && source \"\$HOME/.clash-proxy.sh\"\n' >> ~/.bashrc; fi"
    if ($LASTEXITCODE -eq 0) {
        Write-Host "[WSL] Installed ~/.clash-proxy.sh and hooked into ~/.bashrc ($WslDistro)" -ForegroundColor Green
    } else {
        Write-Warning "[WSL] Failed to configure distro '$WslDistro'. Check 'wsl -l -v'."
    }
}
