# 内置 APK 清单与完整性校验

本目录 `../resources/` 下随技能内置了 3 个从 GitHub 官方 Releases 下载的开源正式签名版 APK，用于在无网络或避免临时查找链接时离线安装。安装前应先校验字节大小与 SHA-256；若需更新版本，请直接从对应官方仓库 Releases 页面下载，切勿使用来源不明的第三方改包。

## 一、APK 明细

| 文件名（位于 `resources/`） | 用途与包名 | 官方仓库与版本 | 发布日期（UTC） | 字节大小 | SHA-256 |
| --- | --- | --- | --- | ---: | --- |
| `Dhizuku_v2.13.1.apk` | 设备所有者（Device Owner）权限共享；`com.rosan.dhizuku`（正式签名版，非 `testkey`） | `iamr0s/Dhizuku` `v2.13.1` | `2026-11-27` | `3241511` | `E7195BE62A1FF3DE26ED61ACF448C7AB62C9718DA2F9C6A065294AD2537CC3EB` |
| `shizuku-v13.6.0.r1086.2650830c-release.apk` | 免 Root ADB Binder 代理；`moe.shizuku.privileged.api` | `RikkaApps/Shizuku` `v13.6.0` | `2025-05-25` | `2571773` | `6E273AB0E991C4E79BC8B1BBB9B9DD739CCAC1A8712A541A214078886B7B790F` |
| `TelemetryCleaner-v1.7.apk` | 运营商组件扫描、卸载与恢复；`com.eynnzerr.telemetrycleaner` | `Eynnzerr/TelemetryCleaner` `v1.7` | `2026-12-16` | `6668182` | `04EEFC57C6C13F1D6BCBE93D3D0B7AB0131DAB7CDEDE052682CDC02448E3C287` |

## 二、官方 Release 链接

- Dhizuku：`https://github.com/iamr0s/Dhizuku/releases/tag/v2.13.1`
- Shizuku：`https://github.com/RikkaApps/Shizuku/releases/tag/v13.6.0`
- TelemetryCleaner：`https://github.com/Eynnzerr/TelemetryCleaner/releases/tag/v1.7`

## 三、关键组件名速查

- `Dhizuku` 设备管理员接收器：`com.rosan.dhizuku/.server.DhizukuDAReceiver`
- `Dhizuku` 主界面：`com.rosan.dhizuku/.ui.activity.SettingsActivity`
- `TelemetryCleaner` 主界面：`com.eynnzerr.telemetrycleaner/.MainActivity`

## 四、PowerShell 7 完整性校验命令

将 `<SKILL_DIR>` 替换为本技能根目录后执行：

```powershell
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$res = "<SKILL_DIR>\resources"
$expected = @(
  @{ name = "Dhizuku_v2.13.1.apk"; size = 3241511; sha256 = "E7195BE62A1FF3DE26ED61ACF448C7AB62C9718DA2F9C6A065294AD2537CC3EB" },
  @{ name = "shizuku-v13.6.0.r1086.2650830c-release.apk"; size = 2571773; sha256 = "6E273AB0E991C4E79BC8B1BBB9B9DD739CCAC1A8712A541A214078886B7B790F" },
  @{ name = "TelemetryCleaner-v1.7.apk"; size = 6668182; sha256 = "04EEFC57C6C13F1D6BCBE93D3D0B7AB0131DAB7CDEDE052682CDC02448E3C287" }
)
foreach ($e in $expected) {
  $p = Join-Path $res $e.name
  if (-not (Test-Path $p)) { Write-Output "MISSING: $($e.name)"; continue }
  $size = (Get-Item $p).Length
  $hash = (Get-FileHash -Path $p -Algorithm SHA256).Hash
  Write-Output "$($e.name) | sizeOK=$($size -eq $e.size) | sha256OK=$($hash -eq $e.sha256)"
}
```
