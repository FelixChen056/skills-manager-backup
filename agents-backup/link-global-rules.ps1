#Requires -Version 7.0
param(
    [switch]$CheckOnly
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$sourceDir = $PSScriptRoot
$backupRoot = 'C:\Users\admin\.cc-switch\backups'

$links = @(
    @{
        Name       = 'Claude 全局规则'
        Source     = (Join-Path $sourceDir 'CLAUDE-zh.md')
        Target     = 'C:\Users\admin\.claude\CLAUDE.md'
        BackupName = 'claude__CLAUDE.md'
    }
    @{
        Name       = 'Codex 全局规则'
        Source     = (Join-Path $sourceDir 'AGENTS.zh.md')
        Target     = 'C:\Users\admin\.codex\AGENTS.md'
        BackupName = 'codex__AGENTS.md'
    }
    @{
        Name       = 'Antigravity (Gemini) 全局规则'
        Source     = (Join-Path $sourceDir 'AGENTS.zh.md')
        Target     = 'C:\Users\admin\.gemini\config\AGENTS.md'
        BackupName = 'gemini-config__AGENTS.md'
    }
)

function Get-NormalizedTargetPath {
    param(
        [Parameter(Mandatory)] [System.IO.FileSystemInfo]$Item
    )
    $rawTarget = @($Item.Target) | Select-Object -First 1
    if ([string]::IsNullOrWhiteSpace($rawTarget)) {
        return $null
    }
    if ([System.IO.Path]::IsPathRooted($rawTarget)) {
        return [System.IO.Path]::GetFullPath($rawTarget)
    }
    return [System.IO.Path]::GetFullPath((Join-Path (Split-Path -Parent $Item.FullName) $rawTarget))
}

function Get-LinkStatus {
    param(
        [Parameter(Mandatory)] [hashtable]$Entry
    )
    $expectedSource = [System.IO.Path]::GetFullPath($Entry.Source)
    if (-not (Test-Path -LiteralPath $Entry.Target)) {
        return @{ State = 'Missing'; Detail = '目标不存在，需新建软链接' }
    }
    $item = Get-Item -LiteralPath $Entry.Target -Force
    if ($item.PSIsContainer) {
        return @{ State = 'DirectoryConflict'; Detail = '目标路径是目录，无法替换为文件软链接' }
    }
    if ($item.LinkType -eq 'SymbolicLink') {
        $resolved = Get-NormalizedTargetPath -Item $item
        if ($resolved -ieq $expectedSource) {
            return @{ State = 'Ready'; Detail = "已是正确软链接 -> $resolved" }
        }
        return @{ State = 'WrongSymlink'; Detail = "现有软链接指向其他路径：$resolved" }
    }
    $linkTypeDesc = if ($item.LinkType) { $item.LinkType } else { '普通文件' }
    return @{ State = 'ExistingFile'; Detail = "现有$linkTypeDesc（$($item.Length) 字节），需先备份再替换" }
}

function Test-CanCreateSymlink {
    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator
    )
    $devModeProp = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock' -Name 'AllowDevelopmentWithoutDevLicense' -ErrorAction SilentlyContinue
    $devModeValue = if ($null -ne $devModeProp -and $null -ne $devModeProp.PSObject.Properties['AllowDevelopmentWithoutDevLicense']) {
        $devModeProp.AllowDevelopmentWithoutDevLicense
    } else {
        0
    }
    $hasPriv = [bool](whoami /priv 2>$null | Select-String -Pattern 'SeCreateSymbolicLinkPrivilege')
    return ($isAdmin -or ($devModeValue -eq 1) -or $hasPriv)
}

Write-Output '=== 1. 校验源文件 ==='
foreach ($entry in $links) {
    if (-not (Test-Path -LiteralPath $entry.Source -PathType Leaf)) {
        throw "源文件不存在：$($entry.Source)"
    }
    $srcHash = (Get-FileHash -LiteralPath $entry.Source -Algorithm SHA256).Hash
    Write-Output "[OK] $($entry.Name) 源：$($entry.Source) (SHA256=$($srcHash.Substring(0, 12))...)"
}

Write-Output ''
Write-Output '=== 2. 检查当前目标状态 ==='
$pending = @()
foreach ($entry in $links) {
    $status = Get-LinkStatus -Entry $entry
    Write-Output ("[{0}] {1}：{2} | {3}" -f $status.State, $entry.Name, $entry.Target, $status.Detail)
    if ($status.State -eq 'DirectoryConflict') {
        throw "目标路径是目录，已中止：$($entry.Target)"
    }
    if ($status.State -ne 'Ready') {
        $pending += @{ Entry = $entry; Status = $status }
    }
}

$canSymlink = Test-CanCreateSymlink
Write-Output ''
Write-Output "当前会话是否可直接创建软链接：$canSymlink"

if ($pending.Count -eq 0) {
    Write-Output '所有目标均已是正确的软链接，无需修改。'
    exit 0
}

if ($CheckOnly) {
    Write-Output "预检完成（-CheckOnly 未执行任何修改）：共 $($pending.Count) 项待处理。"
    exit 0
}

if (-not $canSymlink) {
    $pwshPath = (Get-Command pwsh -ErrorAction Stop).Source
    Write-Output '当前终端无创建软链接权限，正在申请管理员权限（UAC 弹窗）并在新窗口继续执行...'
    $quotedScript = '"' + $PSCommandPath + '"'
    Start-Process -FilePath $pwshPath -Verb RunAs -ArgumentList @('-NoProfile', '-NoExit', '-File', $quotedScript)
    exit 0
}

Write-Output ''
Write-Output '=== 3. 备份现有文件并建立软链接 ==='
$backupDir = $null
foreach ($task in $pending) {
    $entry = $task.Entry
    $status = $task.Status
    $target = $entry.Target
    $source = [System.IO.Path]::GetFullPath($entry.Source)

    $parent = Split-Path -Parent $target
    if (-not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
        Write-Output "已创建目录：$parent"
    }

    if ($status.State -eq 'ExistingFile') {
        if (-not $backupDir) {
            $backupDir = Join-Path $backupRoot ("agents-rules-pre-link-" + (Get-Date -Format 'yyyyMMdd-HHmmss'))
            New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
        }
        $backupPath = Join-Path $backupDir $entry.BackupName
        $origHash = (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash
        Copy-Item -LiteralPath $target -Destination $backupPath -Force
        $backupHash = (Get-FileHash -LiteralPath $backupPath -Algorithm SHA256).Hash
        if ($backupHash -ne $origHash) {
            throw "备份校验失败（SHA256 不一致），已中止：$target -> $backupPath"
        }
        Write-Output "已备份：$target -> $backupPath"
        Remove-Item -LiteralPath $target -Force
    }
    elseif ($status.State -eq 'WrongSymlink') {
        Write-Output "已移除旧软链接：$target（$($status.Detail)）"
        Remove-Item -LiteralPath $target -Force
    }

    New-Item -ItemType SymbolicLink -Path $target -Target $source | Out-Null
    Write-Output "已建软链接：$target -> $source"
}

Write-Output ''
Write-Output '=== 4. 最终校验 ==='
foreach ($entry in $links) {
    $item = Get-Item -LiteralPath $entry.Target -Force
    if ($item.LinkType -ne 'SymbolicLink') {
        throw "校验失败：目标不是软链接：$($entry.Target)"
    }
    $resolved = Get-NormalizedTargetPath -Item $item
    $expected = [System.IO.Path]::GetFullPath($entry.Source)
    if ($resolved -ine $expected) {
        throw "校验失败：软链接指向不符（实际=$resolved，预期=$expected）"
    }
    $srcHash = (Get-FileHash -LiteralPath $expected -Algorithm SHA256).Hash
    $dstHash = (Get-FileHash -LiteralPath $entry.Target -Algorithm SHA256).Hash
    if ($srcHash -ne $dstHash) {
        throw "校验失败：通过软链接读取到的 SHA256 与源文件不一致：$($entry.Target)"
    }
    $firstLine = Get-Content -LiteralPath $entry.Target -Encoding UTF8 -TotalCount 1
    Write-Output "[PASS] $($entry.Name)：$($entry.Target) -> $resolved | 首行：$firstLine"
}

if ($backupDir) {
    Write-Output ''
    Write-Output "原文件备份目录：$backupDir"
    Write-Output '如需回滚：先 Remove-Item 删除对应软链接，再将备份文件复制回原路径。'
}
Write-Output ''
Write-Output '全部软链接创建并校验通过。'
