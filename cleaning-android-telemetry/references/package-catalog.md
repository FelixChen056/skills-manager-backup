# 运营商遥测与自注册组件包名清单

> 来源说明：以下 15 项运营商组件包名与厂商差异整理自开源仓库 `Eynnzerr/TelemetryCleaner`（`README.md` 与 `docs/user-feedback.md`，截至 `2026-12-16`）。其中已在本机真机直接验证的细节限于两台设备：`iQOO 3`（OriginOS 3 / Android 13：`com.mobiletools.systemhelper` `1.2-20221110` 与 `com.vivo.devicereg` `5.1.5.2`）和 `iQOO 11 Pro`（OriginOS 6 / Android 16，构建号 `PD2254D_A_16.3.12.7.W10`：`com.mobiletools.systemhelper` `3.0.1-20250515` 与 `com.vivo.devicereg` `5.4.0.0`）；其余厂商的卸载结果与风险个案均属外部社区反馈，实操前须在目标机上做只读排查。

## 一、15 项核心运营商组件清单

| 序号 | 厂商 | 运营商 | 包名 | 仓库验证标注 |
| --- | --- | --- | --- | --- |
| 1 | 跨厂商 | 中国联通 | `com.mobiletools.systemhelper` | 已实测 |
| 2 | OPPO / 一加 / realme | 中国电信 | `com.oppo.ctautoregist` | 已实测 |
| 3 | OPPO / 一加 / realme | 中国移动 | `com.coloros.regservice` | 已实测 |
| 4 | 小米 / Redmi / POCO | 中国电信 | `com.xiaomi.registration` | 已实测 |
| 5 | 小米 / Redmi / POCO | 中国移动 | `com.miui.dmregservice` | 已实测 |
| 6 | vivo / iQOO | 中国移动 / 中国电信 | `com.vivo.devicereg` | 已实测（需 Dhizuku 增强或 Root） |
| 7 | 华为 | 中国移动 | `com.huawei.regservice` | 已实测 |
| 8 | 华为及旧荣耀 | 中国电信 / 中国联通（数据） | `com.huawei.android.UEInfoCheck` | 已实测 |
| 9 | 华为及旧荣耀 | 中国电信（短信） | `com.huawei.android.AutoRegSms` | 已实测 |
| 10 | 荣耀 | 中国电信 / 中国联通（数据） | `com.hihonor.android.UEInfoCheck` | 已实测 |
| 11 | 荣耀 | 中国电信（短信） | `com.hihonor.android.AutoRegSms` | 已实测 |
| 12 | 荣耀 | 中国移动 | `com.hihonor.regservice` | 已实测 |
| 13 | 魅族 / Flyme | 中国移动 | `com.meizu.regservice` | 已实测 |
| 14 | 摩托罗拉 / 联想 | 中国移动 / 中国电信 | `com.motorola.regservice` | 未验证（已拆包核实） |
| 15 | 初代红魔 | 中国电信 | `cn.nubia.register` | 未验证 |

## 二、PowerShell 快速匹配代码片段

```powershell
$targets = @(
  "com.mobiletools.systemhelper",
  "com.oppo.ctautoregist",
  "com.coloros.regservice",
  "com.xiaomi.registration",
  "com.miui.dmregservice",
  "com.vivo.devicereg",
  "com.huawei.regservice",
  "com.huawei.android.UEInfoCheck",
  "com.huawei.android.AutoRegSms",
  "com.hihonor.android.UEInfoCheck",
  "com.hihonor.android.AutoRegSms",
  "com.hihonor.regservice",
  "com.meizu.regservice",
  "com.motorola.regservice",
  "cn.nubia.register"
)

# 额外关键词扫描（用于发现清单外可能存在的同名/近名运营商组件，结果须人工确认勿直接删除）
$extraKeywordRegex = "systemhelper|mobiletools|devicereg|regservice|autoregist|autoregsms|ueinfo|dmreg|dmservice|cmcc|ctcc|cucc|telemetry|registration|richinfo|dmyk"
```

## 三、关键差异与已知注意点

1. **vivo / iQOO 版本差异（双机实测）**：
   - **OriginOS 3 / Android 13（`iQOO 3`，`com.vivo.devicereg` `5.1.5.2`）**：运行于**共享用户 `android.uid.phone`（`UID 1001`）**，与 `com.android.phone`、`com.android.providers.telephony` 等共 17 个核心通信包共享权限池（但其自身在独立进程中运行，`oom adj=800`，无 `PERSISTENT` 标志）。**切勿撤销 `UID 1001` 权限或改其 UID 级网络策略。**
   - **OriginOS 6 / Android 16（`iQOO 11 Pro`，`com.vivo.devicereg` `5.4.0.0`）**：**已真机实测确认改为独立 `appId=10372`（无 `sharedUser`，不共享 `UID 1001`）**；自身申请 40 项权限（29 项安装权限已授、1 项 `android.permission.READ_SETTINGS` 未授、10 项运行时权限中 9 项已授，且**均无 `SYSTEM_FIXED` 锁定**）；仍为无 `PERSISTENT` 标志的独立后台进程（`oom adj=800`）。由于不同系统版本 UID 隔离策略变化很大，**每台设备都必须以本机 `dumpsys package` 为准**。
   - **OriginOS 6 / Android 16（`com.mobiletools.systemhelper` `3.0.1-20250515`）**：独占 `com.mobiletools.systemhelper.uid`（`appId=10068`），申请 17 项权限（12 项安装权限已授、5 项运行时权限中仅 1 项已授），标准 `pm uninstall -k --user 0` 可直接卸载成功。
   - **纯 `shell`（`uid=2000`）对 `com.vivo.devicereg` 的拦截**：两台真机均实测失败——`pm disable-user` 报 `no root permission`（OriginOS 3 见 `PackageManagerService.java:4392`，OriginOS 6 见 `PackageManagerService.java:4695`），`pm uninstall -k --user 0` 报 `DELETE_FAILED_USER_RESTRICTED`；据仓库说明，Android 17 常见报错 `only root can delete system app for a particular user`。
2. **厂商自带遥测不属于本清单**：
   - 例如小米 `com.miui.analytics`、ColorOS `com.oplus.olc` / `com.oplus.statistics.rom`、vivo `com.vivo.aiengine` / `com.vivo.abe` / `com.vivo.vms` 等属于厂商自身组件，与运营商组件不同源。尤其是 `android.uid.system`（`UID 1000`）核心枢纽，切勿擅自卸载。
3. **社区已知个案风险（源自外部反馈）**：
   - 多数反馈卸载后通话、`VoLTE`（高清语音通话）与上网正常，但存在极少数个案（如个别 OPPO/realme 机型卸载后流量变卡或电信卡约 3 日后无法识别，恢复并重启后正常）。
