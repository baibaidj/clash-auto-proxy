# Auto-sync CLI proxy environment variables with Clash Verge
# - When Clash Verge is running (local proxy port listening): set HTTP_PROXY / HTTPS_PROXY / NO_PROXY
# - When Clash Verge is closed: clear proxy env vars to fall back to system/direct connection

$script:ClashProxyManualOverride = $false
$script:ClashDefaultHost = '127.0.0.1'
$script:ClashDefaultPort = 7897
$script:ClashNoProxy = 'localhost,127.0.0.1,::1,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16'

function Get-ClashProxyTarget {
    $proxyHost = $script:ClashDefaultHost
    $proxyPort = $script:ClashDefaultPort

    try {
        $reg = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -ErrorAction SilentlyContinue
        if ($reg -and $reg.ProxyEnable -eq 1 -and $reg.ProxyServer) {
            $server = [string]$reg.ProxyServer
            if ($server -match 'http=([^;]+)') {
                $server = $Matches[1]
            }
            $server = $server -replace '^https?://', ''
            if ($server -match '^([^:]+):(\d+)$') {
                $proxyHost = $Matches[1]
                $proxyPort = [int]$Matches[2]
            }
        }
    } catch {
        # Fallback to default Clash Verge host/port
    }

    return [PSCustomObject]@{
        Host = $proxyHost
        Port = $proxyPort
        Url  = "http://${proxyHost}:${proxyPort}"
    }
}

function Test-LocalPortListening {
    param([int]$Port)
    try {
        $listeners = [System.Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners()
        foreach ($ep in $listeners) {
            if ($ep.Port -eq $Port) {
                return $true
            }
        }
    } catch {
        return $false
    }
    return $false
}

function Set-ProxyEnv {
    param([string]$Url)
    $env:HTTP_PROXY  = $Url
    $env:HTTPS_PROXY = $Url
    $env:NO_PROXY    = $script:ClashNoProxy
}

function Clear-ProxyEnv {
    foreach ($name in @('HTTP_PROXY', 'HTTPS_PROXY', 'ALL_PROXY', 'NO_PROXY', 'http_proxy', 'https_proxy', 'all_proxy', 'no_proxy')) {
        Remove-Item -Path "Env:$name" -ErrorAction SilentlyContinue
    }
}

function Sync-ClashProxy {
    param([switch]$Force)
    if ($script:ClashProxyManualOverride -and -not $Force) {
        return
    }
    if ($Force) {
        $script:ClashProxyManualOverride = $false
    }

    $target = Get-ClashProxyTarget
    $isLocal = ($target.Host -eq '127.0.0.1' -or $target.Host -eq 'localhost')

    if ($isLocal) {
        if (Test-LocalPortListening -Port $target.Port) {
            Set-ProxyEnv -Url $target.Url
        } else {
            Clear-ProxyEnv
        }
    } else {
        # Non-local system proxy configured in Windows settings
        Set-ProxyEnv -Url $target.Url
    }
}

function proxy-on {
    param([string]$Url)
    $script:ClashProxyManualOverride = $true
    if (-not $Url) {
        $Url = (Get-ClashProxyTarget).Url
    }
    Set-ProxyEnv -Url $Url
    Write-Host "[Proxy] Manually enabled: $Url" -ForegroundColor Green
}

function proxy-off {
    $script:ClashProxyManualOverride = $true
    Clear-ProxyEnv
    Write-Host "[Proxy] Manually disabled (direct)" -ForegroundColor Yellow
}

function proxy-sync {
    Sync-ClashProxy -Force
    proxy-status
}

function proxy-status {
    $target = Get-ClashProxyTarget
    $listening = Test-LocalPortListening -Port $target.Port
    [PSCustomObject]@{
        ClashListening = $listening
        TargetProxy    = $target.Url
        HTTP_PROXY     = $env:HTTP_PROXY
        HTTPS_PROXY    = $env:HTTPS_PROXY
        NO_PROXY       = $env:NO_PROXY
        AutoSync       = (-not $script:ClashProxyManualOverride)
    } | Format-List
}

# Initial sync on shell startup
Sync-ClashProxy

# Keep proxy state synced dynamically when Clash Verge is opened or closed mid-session
if (-not (Test-Path Function:\_OriginalPrompt)) {
    Copy-Item Function:\prompt Function:\_OriginalPrompt
    function global:prompt {
        Sync-ClashProxy
        _OriginalPrompt
    }
}
