<#
.SYNOPSIS
    Full Clash Verge controller: proxy on/off, node switch, latency test, mode switch.
.DESCRIPTION
    Uses Mihomo REST API (port 9097) for advanced operations.
    ON/OFF still works without API (registry-level system proxy control).
.PARAMETER Action
    on      = start core + enable system proxy
    off     = disable system proxy
    status  = proxy state + current node info
    list    = show all groups and nodes
    groups  = show group names only
    switch  = change a group to a specific node  (-Group "GLOBAL" -Node "🇭🇰香港 01")
    test    = test node latency (-Node "🇭🇰香港 01") or all nodes (omit -Node)
    mode    = set proxy mode (-Mode rule|global|direct)
.PARAMETER SafeSecs
    Auto-restore proxy after N seconds (on/off only).
.EXAMPLE
    .\toggle-clash.ps1 status
    .\toggle-clash.ps1 list
    .\toggle-clash.ps1 switch -Group "GLOBAL" -Node "🇯🇵日本 01"
    .\toggle-clash.ps1 test
    .\toggle-clash.ps1 mode -Mode global
#>

param(
    [ValidateSet("on", "off", "status", "list", "groups", "switch", "test", "mode")]
    [string]$Action = "status",

    [string]$Group,
    [string]$Node,
    [string]$Mode,
    [string]$Url = "https://www.gstatic.com/generate_204",
    [int]$Timeout = 5000,
    [int]$SafeSecs = 0
)

# ===================== Configuration =====================

$installDir  = "C:\Program Files\Clash Verge"
$clashGui    = "$installDir\clash-verge.exe"
$mihomoCore  = "$installDir\verge-mihomo.exe"
$mihomoAlpha = "$installDir\verge-mihomo-alpha.exe"
$sysproxy    = "$installDir\resources\sysproxy.exe"
$configDir   = "$env:APPDATA\io.github.clash-verge-rev.clash-verge-rev"
$proxyServer = "127.0.0.1:7897"
$apiBase     = "http://127.0.0.1:9097"
$apiSecret   = "1"
$bypassList  = "localhost;127.*;192.168.*;10.*;172.16.*;172.17.*;172.18.*;172.19.*;172.20.*;172.21.*;172.22.*;172.23.*;172.24.*;172.25.*;172.26.*;172.27.*;172.28.*;172.29.*;172.30.*;172.31.*;<local>"
$backupFile  = "$env:TEMP\clash-proxy-backup.json"

# ===================== Mihomo API helpers =====================

function Get-Utf8Json {
    param([string]$Url, [string]$Method = "GET", $Body = $null)
    try {
        $wc = New-Object System.Net.WebClient
        $wc.Encoding = [System.Text.Encoding]::UTF8
        $wc.Headers.Add("Authorization", "Bearer $apiSecret")
        if ($Body) {
            $wc.Headers.Add("Content-Type", "application/json")
            $bodyJson = ($Body | ConvertTo-Json -Compress -Depth 3)
            return $wc.UploadString($Url, $Method, $bodyJson)
        }
        return $wc.DownloadString($Url)
    } catch {
        Write-Host "[API] ERROR: $_"
        return $null
    }
}

function Invoke-ApiVoid {
    param([string]$Url, [string]$Method = "PUT", $Body = $null)
    try {
        $wc = New-Object System.Net.WebClient
        $wc.Encoding = [System.Text.Encoding]::UTF8
        $wc.Headers.Add("Authorization", "Bearer $apiSecret")
        if ($Body) {
            $wc.Headers.Add("Content-Type", "application/json")
            $bodyJson = ($Body | ConvertTo-Json -Compress -Depth 2)
            $wc.UploadString($Url, $Method, $bodyJson) | Out-Null
        }
        return $true
    } catch {
        Write-Host "[API] ERROR: $_"
        return $false
    }
}

function Get-Proxies {
    $json = Get-Utf8Json -Url "$apiBase/proxies"
    if (-not $json) { return $null }
    return $json | ConvertFrom-Json
}

function Get-ProxyGroups {
    $proxies = Get-Proxies
    if (-not $proxies) { return @() }
    $groups = @()
    foreach ($p in $proxies.proxies.PSObject.Properties) {
        if ($p.Value.type -in @("Selector","URLTest","Fallback","LoadBalance")) {
            $groups += [PSCustomObject]@{
                Name  = $p.Name
                Type  = $p.Value.type
                Now   = $p.Value.now
                Nodes = $p.Value.all -join ', '
            }
        }
    }
    return $groups
}

function Switch-Proxy {
    param([string]$GroupName, [string]$NodeName)
    $encoded = [Uri]::EscapeDataString($GroupName)
    $body = @{ name = $NodeName }
    return (Invoke-ApiVoid -Url "$apiBase/proxies/$encoded" -Method "PUT" -Body $body)
}

function Test-NodeDelay {
    param([string]$NodeName, [string]$TestUrl = "https://www.gstatic.com/generate_204", [int]$TimeoutMs = 5000)
    $encoded = [Uri]::EscapeDataString($NodeName)
    $encUrl = [Uri]::EscapeDataString($TestUrl)
    $json = Get-Utf8Json -Url "$apiBase/proxies/$encoded/delay?url=$encUrl&timeout=$TimeoutMs"
    if ($json) { return $json | ConvertFrom-Json } else { return $null }
}

function Set-ProxyMode {
    param([ValidateSet("rule","global","direct")][string]$NewMode)
    $body = @{ mode = $NewMode }
    return (Invoke-ApiVoid -Url "$apiBase/configs" -Method "PATCH" -Body $body)
}

function Get-CurrentMode {
    $json = Get-Utf8Json -Url "$apiBase/configs"
    if ($json) { return ($json | ConvertFrom-Json).mode } else { return "unknown" }
}

# ===================== Proxy helpers =====================

function Get-ProxyStatus {
    try {
        $r = Get-ItemProperty "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings" -Name ProxyEnable, ProxyServer -ErrorAction Stop
        [PSCustomObject]@{ ProxyEnabled = [bool]$r.ProxyEnable; ProxyServer = $r.ProxyServer }
    } catch {
        [PSCustomObject]@{ ProxyEnabled = $false; ProxyServer = "" }
    }
}

function Enable-Proxy {
    Write-Host "[PROXY] Enabling -> $proxyServer"
    if (Test-Path $sysproxy) { & $sysproxy global $proxyServer $bypassList 2>&1 | Out-Null }
    Set-ItemProperty "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings" -Name ProxyEnable -Value 1 -Type DWord
    Set-ItemProperty "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings" -Name ProxyServer -Value $proxyServer -Type String
}

function Disable-Proxy {
    Write-Host "[PROXY] Disabling"
    if (Test-Path $sysproxy) { & $sysproxy set 1 2>&1 | Out-Null }
    Set-ItemProperty "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings" -Name ProxyEnable -Value 0 -Type DWord
}

function Test-Connectivity {
    try { $null = Invoke-WebRequest "http://www.baidu.com" -TimeoutSec 5 -UseBasicParsing; return $true } catch { return $false }
}

# ===================== Core process helpers =====================

function Get-ClashProcesses {
    Get-Process -Name "clash-verge","verge-mihomo","verge-mihomo-alpha" -ErrorAction SilentlyContinue
}

function Start-ClashCore {
    $running = Get-ClashProcesses
    if ($running) {
        Write-Host "[CORE] Already running: $(($running | ForEach-Object { "$($_.ProcessName):$($_.Id)" }) -join ', ')"
    } else {
        if (-not (Test-Path $clashGui)) {
            Write-Host "[CORE] ERROR: $clashGui not found"
            return $false
        }
        Write-Host "[CORE] Launching $clashGui ..."
        Start-Process $clashGui -WorkingDirectory $installDir -WindowStyle Minimized | Out-Null
    }

    Write-Host "[CORE] Waiting for port $proxyServer ..."
    $attempts = 0
    while ($attempts -lt 20) {
        Start-Sleep -Milliseconds 500
        if (netstat -ano 2>$null | Select-String "127.0.0.1:7897.*LISTENING") {
            Write-Host "[CORE] Ready (took $($attempts*0.5)s)"
            return $true
        }
        $attempts++
    }
    Write-Host "[CORE] Timeout waiting for port"
    return $false
}

function Stop-ClashCore {
    $gui = Get-Process -Name "clash-verge" -ErrorAction SilentlyContinue
    if ($gui) {
        Write-Host "[CORE] Closing GUI gracefully..."
        $gui.CloseMainWindow() | Out-Null
        Start-Sleep -Milliseconds 1500
        if (-not $gui.HasExited) {
            Write-Host "[CORE] GUI didn't close, leaving core (managed by service)"
        } else {
            Write-Host "[CORE] GUI closed"
        }
    }
    $core = Get-Process -Name "verge-mihomo","verge-mihomo-alpha" -ErrorAction SilentlyContinue
    if ($core) {
        Write-Host "[CORE] Core still running (managed by service, will idle)"
    } else {
        Write-Host "[CORE] Core not running"
    }
}

# ===================== Safety net =====================

function Backup-ProxyState {
    $s = Get-ProxyStatus
    @{ ProxyEnable = [int]$s.ProxyEnabled; ProxyServer = $s.ProxyServer } | ConvertTo-Json | Set-Content $backupFile -Force
    Write-Host "[BACKUP] ProxyEnable=$($s.ProxyEnabled) Server=$($s.ProxyServer)"
}

function Start-SafetyNet {
    param([int]$Secs)
    Backup-ProxyState

    $code = 'param($bf) $b=Get-Content $bf -Raw|ConvertFrom-Json;Set-ItemProperty "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings" -Name ProxyEnable -Value ([int]$b.ProxyEnable) -Type DWord;Set-ItemProperty "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings" -Name ProxyServer -Value ([string]$b.ProxyServer) -Type String;Remove-Item $bf -Force -ErrorAction SilentlyContinue'
    $scriptPath = "$env:TEMP\clash-restore-safety.ps1"
    $code | Set-Content $scriptPath -Force

    $watcher = Start-Process powershell -ArgumentList "-NoProfile -WindowStyle Hidden -Command Start-Sleep -Seconds $Secs; & `"$scriptPath`" -bf `"$backupFile`"; Remove-Item `"$scriptPath`" -Force" -PassThru
    Write-Host "[SAFETY] Watcher PID=$($watcher.Id) will restore in ${Secs}s"
    return @{ Watcher=$watcher; Script=$scriptPath }
}

function Stop-SafetyNet {
    param($Info)
    if ($Info.Watcher) { Stop-Process -Id $Info.Watcher.Id -Force -ErrorAction SilentlyContinue }
    if ($Info.Script)  { Remove-Item $Info.Script -Force -ErrorAction SilentlyContinue }
    Remove-Item $backupFile -Force -ErrorAction SilentlyContinue
    Write-Host "[SAFETY] Removed"
}

# ===================== Main =====================

switch ($Action) {
    "status" {
        $proxy = Get-ProxyStatus
        $core  = Get-ClashProcesses
        $gui   = Get-Process -Name "clash-verge" -ErrorAction SilentlyContinue
        $mihomoProc = Get-Process -Name "verge-mihomo","verge-mihomo-alpha" -ErrorAction SilentlyContinue

        if ($proxy.ProxyEnabled) {
            Write-Host "VPN: ON  (proxy active -> $($proxy.ProxyServer))"
        } else {
            Write-Host "VPN: OFF (direct connection)"
        }
        if ($gui)   { Write-Host "  GUI   : PID $($gui.Id)" }
        if ($mihomoProc) { Write-Host "  Core  : PID $($mihomoProc.Id) [listening]" } else { Write-Host "  Core  : not running" }

        # API info if available
        $mode = Get-CurrentMode
        if ($mode) { Write-Host "  Mode  : $mode" }

        $groups = Get-ProxyGroups
        if ($groups) {
            Write-Host "`n  Current proxy selections:"
            foreach ($g in $groups) {
                $icon = switch ($g.Type) {
                    "Selector"  { "[MAN]" }
                    "URLTest"   { "[AUTO]" }
                    "Fallback"  { "[FAIL]" }
                    "LoadBalance" { "[BAL]" }
                    default     { "[?]" }
                }
                Write-Host "    $icon [$($g.Type)] $($g.Name) -> $($g.Now)"
            }
        } else {
            Write-Host "  API   : unreachable (check external controller setting)"
        }
    }

    "on" {
        $safety = $null
        if ($SafeSecs -gt 0) { $safety = Start-SafetyNet -Secs $SafeSecs }

        $coreOk = Start-ClashCore
        if (-not $coreOk) {
            Write-Host "[ERROR] Failed to start Clash core"
            if ($safety) { Stop-SafetyNet $safety }
            exit 1
        }

        Enable-Proxy
        Write-Host "[DONE] VPN ON"

        if ($safety) {
            Start-Sleep -Seconds 3
            if (Test-Connectivity) {
                Write-Host "[TEST] Internet OK - keeping changes"
                Stop-SafetyNet $safety
            } else {
                Write-Host "[TEST] Internet FAILED! Auto-restore pending..."
            }
        }
    }

    "off" {
        $safety = $null
        if ($SafeSecs -gt 0) { $safety = Start-SafetyNet -Secs $SafeSecs }

        Disable-Proxy
        Write-Host "[DONE] VPN OFF"

        if ($safety) {
            Start-Sleep -Seconds 3
            if (Test-Connectivity) {
                Write-Host "[TEST] Internet OK - keeping changes"
                Stop-SafetyNet $safety
            } else {
                Write-Host "[TEST] Internet FAILED! Auto-restore pending..."
            }
        }
    }

    "list" {
        $groups = Get-ProxyGroups
        if (-not $groups) { Write-Host "[ERROR] Cannot connect to Mihomo API"; exit 1 }

        $mode = Get-CurrentMode
        Write-Host "Mode: $mode`n"

        foreach ($g in $groups) {
            $icon = switch ($g.Type) {
                "Selector"  { "[MAN]" }
                "URLTest"   { "[AUTO]" }
                "Fallback"  { "[FAIL]" }
                "LoadBalance" { "[BAL]" }
                default     { "[?]" }
            }
            Write-Host "$icon [$($g.Type)] $($g.Name)"
            Write-Host "   Now : $($g.Now)"
            Write-Host "   Nodes:"
            $nodes = $g.Nodes -split ', '
            foreach ($n in $nodes) {
                $marker = if ($n -eq $g.Now) { " ← current" } else { "" }
                Write-Host "     - $n$marker"
            }
            Write-Host ""
        }
    }

    "groups" {
        $groups = Get-ProxyGroups
        if (-not $groups) { Write-Host "[ERROR] Cannot connect to Mihomo API"; exit 1 }

        Write-Host "Proxy groups:"
        foreach ($g in $groups) {
            Write-Host "  $($g.Name) [$($g.Type)]"
        }
    }

    "switch" {
        if (-not $Group) {
            Write-Host "[ERROR] -Group is required. Usage: .\toggle-clash.ps1 switch -Group 'GLOBAL' -Node '🇭🇰香港 01'"
            exit 1
        }
        if (-not $Node) {
            Write-Host "[ERROR] -Node is required. Usage: .\toggle-clash.ps1 switch -Group 'GLOBAL' -Node '🇭🇰香港 01'"
            exit 1
        }

        Write-Host "[SWITCH] Setting [$Group] -> [$Node]"
        $result = Switch-Proxy -GroupName $Group -NodeName $Node
        if ($result) {
            Write-Host "[DONE] Switched successfully"
            # Verify
            Start-Sleep -Milliseconds 500
            $updated = Get-Proxies
            if ($updated) {
                $current = $updated.proxies.$Group.now
                Write-Host "  Confirmed: [$Group] is now -> $current"
            }
        } else {
            Write-Host "[ERROR] Switch failed. Check group/node name and API connectivity."
            Write-Host "  Hint: use 'list' to see exact group/node names"
            exit 1
        }
    }

    "test" {
        if ($Node) {
            # Test single node
            Write-Host "[TEST] Testing $Node ..."
            $result = Test-NodeDelay -NodeName $Node -TestUrl $Url -TimeoutMs $Timeout
            if ($result) {
                Write-Host "  $Node : $($result.delay)ms"
            } else {
                Write-Host "  $Node : TIMEOUT / FAILED"
            }
        } else {
            # Test all nodes in all groups
            $groups = Get-ProxyGroups
            if (-not $groups) { Write-Host "[ERROR] Cannot connect to Mihomo API"; exit 1 }

            $allNodes = @{}
            foreach ($g in $groups) {
                $nodes = $g.Nodes -split ', '
                foreach ($n in $nodes) {
                    if ($n -notin @("DIRECT","REJECT") -and -not $allNodes.ContainsKey($n)) {
                        $allNodes[$n] = $true
                    }
                }
            }

            Write-Host "[TEST] Testing $($allNodes.Count) nodes (URL: $Url, timeout: ${Timeout}ms)...`n"

            $tested = 0
            $results = @{}
            foreach ($n in $allNodes.Keys) {
                Write-Host -NoNewline "  $($tested+1)/$($allNodes.Count) $n ... "
                $r = Test-NodeDelay -NodeName $n -TestUrl $Url -TimeoutMs $Timeout
                if ($r -and $r.delay) {
                    Write-Host "$($r.delay)ms"
                    $results[$n] = $r.delay
                } else {
                    Write-Host "TIMEOUT"
                    $results[$n] = 99999
                }
                $tested++
            }

            Write-Host "`n=== Ranked by latency ==="
            $rank = 1
            $results.GetEnumerator() | Sort-Object Value | ForEach-Object {
                $val = if ($_.Value -ge 99999) { "TIMEOUT" } else { "$($_.Value)ms" }
                Write-Host "  $rank. $($_.Key) : $val"
                $rank++
            }
        }
    }

    "mode" {
        if (-not $Mode) {
            Write-Host "[ERROR] -Mode is required. Usage: .\toggle-clash.ps1 mode -Mode rule|global|direct"
            $current = Get-CurrentMode
            Write-Host "  Current mode: $current"
            exit 1
        }

        if ($Mode -notin @("rule","global","direct")) {
            Write-Host "[ERROR] Invalid mode '$Mode'. Valid: rule, global, direct"
            exit 1
        }

        Write-Host "[MODE] Switching to $Mode ..."
        $result = Set-ProxyMode -NewMode $Mode
        if ($result) {
            Write-Host "[DONE] Mode set to: $Mode"
        } else {
            Write-Host "[ERROR] Mode switch failed"
            exit 1
        }
    }
}
