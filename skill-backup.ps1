#Requires -Version 7.0
param(
    [switch]$CheckOnly,
    [switch]$NoPause
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

function Get-RegistryPropertyValue {
    param(
        [Parameter(Mandatory)] [string]$Path,
        [Parameter(Mandatory)] [string]$Name
    )
    $item = Get-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue
    if ($null -ne $item -and $null -ne $item.PSObject.Properties[$Name]) {
        return $item.$Name
    }
    return $null
}

function Get-WindowsProxyUrl {
    $regPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
    $enabled = Get-RegistryPropertyValue -Path $regPath -Name 'ProxyEnable'
    if ($enabled -ne 1) {
        return $null
    }
    $raw = [string](Get-RegistryPropertyValue -Path $regPath -Name 'ProxyServer')
    $raw = $raw.Trim()
    if ([string]::IsNullOrEmpty($raw)) {
        return $null
    }

    if ($raw.Contains('=')) {
        $map = @{}
        foreach ($part in $raw.Split(';', [System.StringSplitOptions]::RemoveEmptyEntries)) {
            $kv = $part.Split('=', 2)
            if ($kv.Count -eq 2) {
                $map[$kv[0].Trim().ToLowerInvariant()] = $kv[1].Trim()
            }
        }
        $selected = if ($map.ContainsKey('https')) {
            $map['https']
        } elseif ($map.ContainsKey('http')) {
            $map['http']
        } elseif ($map.ContainsKey('socks')) {
            "socks5h://$($map['socks'])"
        } else {
            return $null
        }
        $raw = $selected
    }

    if ($raw -match '^[a-zA-Z][a-zA-Z0-9+.-]*://') {
        return $raw
    }
    return "http://$raw"
}

function Test-ProxyPort {
    param(
        [Parameter(Mandatory)] [string]$ProxyUrl,
        [int]$TimeoutMs = 2000
    )
    $uri = [System.Uri]$ProxyUrl
    $client = [System.Net.Sockets.TcpClient]::new()
    try {
        $connectTask = $client.ConnectAsync($uri.Host, $uri.Port)
        if (-not $connectTask.Wait($TimeoutMs)) {
            return $false
        }
        $null = $connectTask.GetAwaiter().GetResult()
        return $client.Connected
    } catch {
        return $false
    } finally {
        $client.Dispose()
    }
}

$exitCode = 0
$repoDir = $PSScriptRoot
Push-Location -LiteralPath $repoDir

try {
    git rev-parse --is-inside-work-tree *> $null
    if ($LASTEXITCODE -ne 0) {
        throw "当前目录不是有效的 Git 仓库：$repoDir"
    }

    $proxyUrl = Get-WindowsProxyUrl
    $gitProxyArgs = @()
    if ($proxyUrl) {
        if (Test-ProxyPort -ProxyUrl $proxyUrl) {
            $gitProxyArgs = @('-c', "http.proxy=$proxyUrl", '-c', "https.proxy=$proxyUrl")
            $proxyDisplay = "临时代理（仅本次 Git 联网命令生效）：$proxyUrl"
        } else {
            $proxyDisplay = "未启用（检测到系统代理 $proxyUrl 但端口不可达，本次尝试直连）"
        }
    } else {
        $proxyDisplay = '未启用（未检测到已开启的系统代理，本次尝试直连）'
    }

    $backupMsg = "skill-backup-$(Get-Date -Format 'yyyyMMdd-HHmmss')"

    Write-Output ''
    Write-Output '============================================================'
    Write-Output '  Skills Backup'
    Write-Output "  Commit: $backupMsg"
    Write-Output "  Proxy : $proxyDisplay"
    Write-Output '============================================================'

    if ($CheckOnly) {
        Write-Output ''
        Write-Output '[CheckOnly] 验证连通性（git ls-remote --heads origin，不拉取、不提交、不推送）'
        Write-Output '------------------------------------------------------------'
        git @gitProxyArgs ls-remote --heads origin
        if ($LASTEXITCODE -ne 0) {
            throw "GitHub 连通性校验失败（退出码 $LASTEXITCODE）。"
        }
        Write-Output ''
        Write-Output '[CheckOnly] 校验通过。'
    } else {
        Write-Output ''
        Write-Output '[1/6] Pull remote updates'
        Write-Output '------------------------------------------------------------'
        git @gitProxyArgs pull
        if ($LASTEXITCODE -ne 0) {
            throw "git pull 失败（退出码 $LASTEXITCODE）。"
        }

        Write-Output ''
        Write-Output '[2/6] Show working tree status'
        Write-Output '------------------------------------------------------------'
        git status
        if ($LASTEXITCODE -ne 0) {
            throw "git status 失败（退出码 $LASTEXITCODE）。"
        }

        Write-Output ''
        Write-Output '[3/6] Stage local changes'
        Write-Output '------------------------------------------------------------'
        git add --all -- .
        if ($LASTEXITCODE -ne 0) {
            throw "git add 失败（退出码 $LASTEXITCODE）。"
        }

        Write-Output ''
        Write-Output '[4/6] Check for staged changes'
        Write-Output '------------------------------------------------------------'
        git diff --cached --quiet
        $diffCode = $LASTEXITCODE
        if ($diffCode -ge 2) {
            throw "git diff --cached --quiet 失败（退出码 $diffCode）。"
        }
        if ($diffCode -eq 0) {
            Write-Output ''
            Write-Output '[NO CHANGES] Nothing to commit. Finished.'
        } else {
            Write-Output ''
            Write-Output '[5/6] Create local commit'
            Write-Output '------------------------------------------------------------'
            git commit -m $backupMsg
            if ($LASTEXITCODE -ne 0) {
                throw "git commit 失败（退出码 $LASTEXITCODE）。"
            }
            Write-Output ''
            Write-Output "[COMMITTED] $backupMsg"

            Write-Output ''
            Write-Output '[6/6] Push to remote'
            Write-Output '------------------------------------------------------------'
            git @gitProxyArgs push
            if ($LASTEXITCODE -ne 0) {
                throw "git push 失败（退出码 $LASTEXITCODE）。"
            }

            Write-Output ''
            Write-Output '============================================================'
            Write-Output '  Finished. Pull, commit, and push all succeeded.'
            Write-Output '============================================================'
        }
    }
} catch {
    $exitCode = 1
    Write-Output ''
    Write-Output '============================================================'
    Write-Output "  [STOPPED] 备份未完成：$($_.Exception.Message)"
    Write-Output '============================================================'
} finally {
    Pop-Location
}

if (-not $NoPause) {
    Write-Output ''
    Read-Host '按回车键退出' | Out-Null
}

exit $exitCode
