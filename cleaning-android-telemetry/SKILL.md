---
name: cleaning-android-telemetry
description: >-
  Use when auditing, uninstalling, or verifying preinstalled Chinese-carrier telemetry packages
  (e.g., SystemHelper, com.vivo.devicereg) on Android phones via ADB, when pm disable-user or
  pm uninstall fails with DELETE_FAILED_USER_RESTRICTED or no root permission, when restricting
  permissions or background networking on a daily-driver phone that cannot clear accounts or
  secondary/privacy users, or when cleaning up Dhizuku/Shizuku afterward. 适用于国行安卓/vivo/iQOO/OriginOS 运营商遥测组件排查、卸载、主力机权限与联网收紧，或解除 Dhizuku 设备所有者。
---

# 清理国行安卓运营商遥测组件

## 概述

本技能用于通过 `adb`（Android Debug Bridge，安卓调试桥）对国行安卓手机预置的运营商遥测/自注册组件执行**只读排查 → 正规处理 → 核验 → 清理**的标准流程。对于被 ROM（厂商定制系统）保护的组件（如 vivo/iQOO 的 `com.vivo.devicereg`），根据设备状态分流为两条免 `Root`（系统最高管理权限）正规路径：
- **路径 A（完整卸载）**：当设备满足无账号、仅 `User 0`（如备用机或刚恢复出厂设置的设备）时，使用本目录内置官方工具链（`Dhizuku` + `Shizuku` + `TelemetryCleaner`）走 Android 官方 `dpm`（Device Policy Manager，设备策略管理器）设备所有者通道卸载。
- **路径 B（主力机保守收紧）**：当设备存在隐私空间、应用分身或已登录账号而不宜清空，且目标包为**独立 UID（用户身份编号）且无 `SYSTEM_FIXED`（系统锁定）**时，不安装任何辅助软件，仅撤销敏感运行时权限并可选收紧计费网络后台联网策略。

**核心原则**：先只读摸清再修改；优先标准 `adb` 卸载；绝不触碰共享系统 UID 的权限池与网络策略；绝不盲目诱导主力机删除分身/隐私空间；所有屏幕授权均由用户本人点击；走路径 A 时必须完成“卸载后 + 重启后”双轮核验再清理辅助工具。

## 适用范围与安全红线

- **适用与实测边界**：已开启开发者模式与 USB 调试、通过 USB 连接 Windows（PowerShell 7.3+）的国行安卓手机（Android 9+）。
  - **路径 A（`Dhizuku` + `TelemetryCleaner` 卸载与清理）**：已在 `iQOO 3`（OriginOS 3 / Android 13）真机走通；**在 OriginOS 6 / Android 16 上尚未实测**（受限于测试机为多用户多账号主力机）。
  - **路径 B（独立 UID 运行时权限撤销 + `netpolicy` 后台黑名单）**：已在 `iQOO 11 Pro`（OriginOS 6 / Android 16，`PD2254D_A_16.3.12.7.W10`）真机实测生效；**重启持久性与实际通话/短信业务影响尚未实测**。
- **不适用**：
  - 未获机主明确授权的设备。
  - 需要修改只读系统分区（`/system`、`/system_ext`）或彻底物理删除 APK 的场景（免 Root 仅按用户卸载，系统分区原始 APK 仍保留）。
  - 系统分身/隐私空间等非主空间（`User != 0`）内的受保护组件（`Device Owner` 仅作用于主空间 `User 0`）。
- **强制红线（即使用户口头“授权绕过”也不得突破）**：
  1. **只走有文档记录的正规路径**：严禁使用系统漏洞、提权利用、身份伪造，严禁使用未文档化的原始 Binder 编号调用（如 `service call package <数字>`），也**严禁改写未文档化的 ROM 私有 `settings` 键**（如 `system:firewall_reject_wifi_uids`、`system:firewall_reject_3g_uids`）或内部数据库来绕过系统界面限制。
  2. **严禁修改共享 UID 权限或网络策略**：若目标包与核心系统应用共享 UID（如 `android.uid.phone` / `UID 1001`），严禁撤销运行时权限、修改 UID 级 `AppOps`（应用行为细分控制）模式或 `netpolicy`（网络策略），否则会连带破坏通话、短信与 SIM 卡功能。
  3. **严禁代点授权弹窗或代删用户空间**：严禁使用 `adb shell input tap` 替用户点击 USB 安装、Shizuku/Dhizuku 授权或设备所有者确认弹窗；严禁代执行 `pm remove-user` 删除隐私空间（`User 666`）、应用分身（`User 999`）或访客（删除会清空对应空间数据，须由用户自行评估并在系统设置操作）。
  4. **严禁输出敏感隐私数据**：查询账户时必须脱敏用户名/邮箱（汇报时仅给总数与必要系统账号，不额外罗列第三方账号明细）；查询定位时必须屏蔽具体经纬度；查询网络策略时**严禁打印真实 Wi-Fi `SSID` 名称**或无关应用的禁网 UID 列表；不打印 `IMEI`/`IMSI`/`ICCID`/手机号/MAC/密码/令牌。
  5. **严禁将 `pm suspend` 当作有效清理**：`pm suspend` 仅限制前台交互，不拦截后台 `Service`/`Broadcast`/`Alarm`/`Job`/`ContentProvider`。

## 内置文件与参考

- 15 项运营商组件包名清单、额外关键词与厂商说明：[package-catalog.md](./references/package-catalog.md)
- 内置 3 个官方 APK 的版本、字节大小、SHA-256 与校验命令：[bundled-apks.md](./references/bundled-apks.md)
- 安装包目录：`resources/`（含 `Dhizuku_v2.13.1.apk`、`shizuku-v13.6.0.r1086.2650830c-release.apk`、`TelemetryCleaner-v1.7.apk`）

> 若需要将本技能接入自动发现，将整个 `cleaning-android-telemetry` 目录复制或移入 `.agents/skills/`（Antigravity）、`.claude/skills/`（Claude Code）或 `~/.gemini/config/skills/`（全局）。

## 快速流程总览

| 阶段 | 目标 | 关键通过标准 |
| --- | --- | --- |
| 1 | 工具与连接核验 | `adb` 可用、设备状态为 `device`、只读 `getprop` 成功 |
| 2 | 只读基线排查 | 明确命中包、`User 0` 精确包总数、`sharedUser`、多用户与脱敏账号数、`device_policy`、进程/Alarm/定位与 SIM/通话状态 |
| 3 | 标准 `adb` 卸载 | 确认全卡槽无通话后，常规包 `pm uninstall -k --user 0` 返回 `Success`；受保护包记录原始报错 |
| 4 | 受保护组件分流处理（可选） | **4A 完整卸载**（仅 `User 0` 且 `Accounts: 0` → `Dhizuku` + `Shizuku` + `TelemetryCleaner` → 等 ≥15 秒）；**4B 主力机保守收紧**（不满足 4A 且独立 UID 无 `SYSTEM_FIXED` → `pm revoke` + 可选 `netpolicy`）；共享 UID 则停止 |
| 5 | 核验 | 4A 须完成卸载后 + 重启后双轮核验；3/4B 核验 `installed=false`（`-k` 保留 `ceDataInode` 原值）或权限/`netpolicy` 生效、核心进程与通信/多用户完好 |
| 6 | 清理辅助工具（仅 4A） | `TelemetryCleaner`/`Shizuku` 卸载 → 用户在 `Dhizuku` 内点「取消激活」→ 卸载 `Dhizuku` → 零残留（未走 4A 时跳过） |

---

## 执行步骤

### 阶段 1：工具与连接核验（PowerShell 7.3+）

所有命令均须在 PowerShell 7.3+ 开头显式设置 UTF-8 输出编码（避免 7.0–7.2 的 `Legacy` 参数传递模式剥离单引号内嵌的双引号）。**注意**：纯远端命令含 `$(...)` 或 `$var` 时，外层使用**单引号 `'...'`**；若需混用本机变量与远端 `$`，外层改用双引号，并用反引号 `` `$ ``（**非** `\$`）转义远端 `$`（如 `` `$? ``），或将正则过滤移回 PowerShell 侧执行。

```powershell
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Get-Command adb | Select-Object -ExpandProperty Source
adb version
adb devices -l
```

确认仅 1 台目标设备且状态为 `device`（记下序列号 `$serial`），再做只读属性核验（避免使用 `shell` `sleep` 等待；若每次独立命令都看到 `daemon started successfully`，说明 `adb` 后台守护进程跨命令未常驻，属环境现象，只需留意不影响单次命令）：

```powershell
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$serial = "<DEVICE_SERIAL>"
adb -s $serial shell 'echo "brand=$(getprop ro.product.brand)"; echo "model=$(getprop ro.product.model)"; echo "market=$(getprop ro.vivo.market.name)"; echo "android=$(getprop ro.build.version.release)"; echo "os=$(getprop ro.vivo.os.build.display.id)"; echo "build=$(getprop ro.build.display.id)"; echo "sim=$(getprop gsm.sim.state)"; id'
```

### 阶段 2：只读基线排查

1. 读取 [package-catalog.md](./references/package-catalog.md) 获取 15 项清单与额外关键词正则。
2. 采集用户数、**脱敏账号数**、`device_policy`（设备策略）与 `User 0` 精确包总数（含 `-u` 已卸载系统包记录；如需细分 `-e`/`-d`/`-s` 同理追加参数），再用 [package-catalog.md](./references/package-catalog.md) 的 `$targets` 与 `$extraKeywordRegex` 匹配命中结果。提前采集用户数与账号数，可在汇报阶段直接判断应走阶段 4A 还是 4B。

> **多用户计数注意**：在存在 `User 666`（vivo 隐私空间 `XSpace User`）等受限用户的 Android 16 上，不带 `--user 0` 或不过滤 `^package:` 会把 `Error: Shell does not have permission to access user 666`（以及 `adb` 守护进程启动提示）多算成包。以下计数**必须**加 `--user 0`、先用 `.ToString().Trim()` 兼容 `stderr`（避免 `ErrorRecord` 抛错）、校验 `$LASTEXITCODE` 并按 `^package:` 过滤；要确认目标包是否安装在 `User 666` / `User 999`，改看第 4 步 `dumpsys package <pkg>` 的各 `User <id>:` 行。

```powershell
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$serial = "<DEVICE_SERIAL>"
adb -s $serial shell 'pm list users'
adb -s $serial shell 'dumpsys account | grep -E "^User UserInfo|Accounts:"'
adb -s $serial shell 'dumpsys device_policy | grep -E "Device Owner|Profile Owner|Enabled Device Admins|provisioningState" -A 2 | head -n 25'
$rawI = adb -s $serial shell 'pm list packages --user 0' 2>&1
if ($LASTEXITCODE -ne 0) { throw "读取已安装包列表失败" }
$rawU = adb -s $serial shell 'pm list packages -u --user 0' 2>&1
if ($LASTEXITCODE -ne 0) { throw "读取全部包记录失败" }
$allI = @($rawI | ForEach-Object { $_.ToString().Trim() } | Where-Object { $_ -match '^package:' } | ForEach-Object { $_ -replace '^package:', '' })
$allU = @($rawU | ForEach-Object { $_.ToString().Trim() } | Where-Object { $_ -match '^package:' } | ForEach-Object { $_ -replace '^package:', '' })
Write-Output "BASELINE installed=$($allI.Count) allU=$($allU.Count)"
```

3. 对每个命中包执行只读深查（**必须**用 `dumpsys appops --package <pkg>` 而非仅用 `cmd appops get`，并用 `awk` 仅截取 `User 0` 段避免多用户重复输出或尾部策略段导致截断）：

```powershell
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$serial = "<DEVICE_SERIAL>"
$pkg = "<PACKAGE_NAME>"
adb -s $serial shell "pm path $pkg"
adb -s $serial shell 'ps -A -o USER,PID,PPID,RSS,S,NAME | grep -E "USER|systemhelper|devicereg|com\.android\.phone$"'
adb -s $serial shell "dumpsys activity services $pkg"
adb -s $serial shell "dumpsys appops --package $pkg | awk '/^[ \t]*Uid (u0a|radio|system|1000|1001)/{f=1} /^[ \t]*Uid u[1-9]|AppOps policy/{f=0} f'"
adb -s $serial shell 'dumpsys alarm | grep -i -E "devicereg|richinfo|dmyk|systemhelper" | grep -v "reason=" | head -n 30'
adb -s $serial shell 'dumpsys location | grep -i -E "devicereg|systemhelper" | sed -E "s/-?[0-9]+\.[0-9]+/[NUM_REDACTED]/g" | head -n 30'
adb -s $serial shell 'dumpsys telephony.registry | grep -E "mCallState=|mDataConnectionState=" | head -n 6'
```

4. 读取 `adb -s $serial shell dumpsys package <pkg>`，重点核对以下 4 项（输出较长时保存到临时文件或分段解析，切勿靠目测计数）：
   - `sharedUser=` 与下方 `Shared users -> Packages` 成员列表：若为 `android.uid.phone`（`UID 1001`）等共享 UID，必须把**本包自身 `requested permissions`** 与 **UID 共享权限池**分开报告，并记录 `com.android.phone` 当前 PID 以便后续对比是否重启。
   - `flags=` 与进程 `oom adj`（`dumpsys activity processes <pkg>`）：区分包自身是否 `PERSISTENT` 还是仅因共享 UID 继承了常驻/前台状态。
   - 各用户行（`User 0:`、`User 666:`、`User 999:` 等）的 `installed`、`hidden`、`suspended`、`stopped`、`notLaunched`、`enabled`、`ceDataInode`。
   - `runtime permissions` 是否含 `SYSTEM_FIXED`（系统锁定，无法通过常规开关撤销）。

向用户汇报只读排查结果并确认后再进入写入阶段。

### 阶段 3：标准 ADB 卸载（先易后难）

在确认**所有卡槽均无通话**（`dumpsys telephony.registry` 中全部 `mCallState=0`）时，优先尝试按用户卸载（加 `-k` 保留系统分区 APK 与数据，降低初期回滚风险）：

```powershell
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$serial = "<DEVICE_SERIAL>"
$calls = adb -s $serial shell 'dumpsys telephony.registry | grep -E "mCallState=" | head -n 6'
if (@($calls | Where-Object { $_ -match 'mCallState=[12]' }).Count -gt 0) { throw "检测到正在通话，中止写操作" }
if ($LASTEXITCODE -ne 0 -or @($calls | Where-Object { $_ -match 'mCallState=0' }).Count -eq 0) { throw "未能读取有效通话状态，中止写操作" }
adb -s $serial shell 'pm uninstall -k --user 0 <PACKAGE_NAME> 2>&1; echo "RC=$?"'
```

- **返回 `Success`（`RC=0`）**：如 `com.mobiletools.systemhelper`，直接记录并进入阶段 5。
- **返回 `DELETE_FAILED_USER_RESTRICTED` 或 `only root can delete system app for a particular user`**：说明命中 ROM 针对 `shell`（`uid=2000`）的保护规则（例如 `com.vivo.devicereg`），先停止使用 `pm suspend` 充数，也不要撤销共享 UID 权限或使用未文档化调用；转入**阶段 4 分流**。

### 阶段 4：受保护组件分流处理

根据阶段 2 核验到的**用户空间数、账号数、UID 隔离性与 `SYSTEM_FIXED`**，二选一或停止：

| 仅 `User 0` 且 `Accounts: 0` 且无 `Device Owner` / `Profile Owner`？ | 目标包 UID 与权限锁定 | 对应路线 |
| :---: | --- | --- |
| **是** | 任意 | **阶段 4A**：`Dhizuku` + `Shizuku` + `TelemetryCleaner` 完整卸载 |
| **否**（存在 `User 666` 隐私空间、`User 999` 应用分身、访客、已登录账号或已有 `Device Owner` / `Profile Owner`） | **独立 UID** 且敏感运行时权限**无 `SYSTEM_FIXED`** | 向用户说明删分身/隐私空间会**清空对应空间数据**（完整卸载建议留到恢复出厂设置初始化前）；若用户希望低风险保守处理，走 **阶段 4B**（不装辅助软件） |
| **否** | **共享系统 UID**（如 `UID 1001`）或权限均被 `SYSTEM_FIXED` 锁定 | **到此为止**，如实告知风险与前置条件，切勿修改共享 UID 权限 |

---

#### 阶段 4A：完整卸载（`Dhizuku` + `Shizuku` + `TelemetryCleaner`）

> 原理简述：通过 Android 官方 `dpm set-device-owner` 将开源应用 `Dhizuku` 设为主空间设备所有者后，配合 `Shizuku` 与 `TelemetryCleaner` 的「Dhizuku 增强」调用系统 `PackageInstaller` 卸载接口完成主空间 `User 0` 卸载（结果为 `installed=false`，而非仅 `hidden=true`）。

##### 4A.1 复核 Device Owner 前置条件（账号必须脱敏）

```powershell
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$serial = "<DEVICE_SERIAL>"
adb -s $serial shell 'pm list users'
adb -s $serial shell 'dumpsys account | grep -E "^User UserInfo|Accounts:|Account \{" | sed -E "s/name=[^,}]+/name=[REDACTED]/g"'
adb -s $serial shell 'dumpsys device_policy | grep -E "Device Owner|Profile Owner|Enabled Device Admins|provisioningState" -A 2 | head -n 20'
```

必须同时满足 **3 个条件**：
1. 仅存在 `User 0`（若存在应用分身 `user 999`、隐私空间 `user 666` 或访客，**删除会清空对应空间数据**，须由用户自行评估并先在系统设置移除；**严禁由助手代执行 `pm remove-user`**）。
2. `Accounts: 0`（若存在 vivo 账号 `BBKOnLineService` / `com.bbk.account` 或其他账号，需用户先在「设置 → 账号与同步」全部退出，完成后可重新登录）。
3. 无现有 `Device Owner` / `Profile Owner`（`provisioningState: 0`）。

若任一条件不满足，停止 4A 并按上方分流表处理（勿强行诱导主力机清空数据）。

##### 4A.2 校验并安装内置 3 个 APK

先按 [bundled-apks.md](./references/bundled-apks.md) 校验 `resources/` 下 3 个 APK 的大小与 SHA-256（确保使用的是正式签名版 `Dhizuku_v2.13.1.apk`，非 `testkey` 版），再依次安装（提醒用户留意手机屏幕可能弹出的 USB 安装确认）：

```powershell
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$serial = "<DEVICE_SERIAL>"
$res = "<SKILL_DIR>\resources"
foreach ($name in @("Dhizuku_v2.13.1.apk", "shizuku-v13.6.0.r1086.2650830c-release.apk", "TelemetryCleaner-v1.7.apk")) {
  adb -s $serial install -r (Join-Path $res $name) 2>&1
  Write-Output "$name EXIT=$LASTEXITCODE"
}
```

##### 4A.3 按固定顺序激活：`Dhizuku` 先于 `Shizuku`

先激活 `Dhizuku` 设备所有者，**再**启动 `Shizuku`（避免部分 OriginOS 版本下先启 Shizuku 干扰 `dpm`）：

```powershell
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$serial = "<DEVICE_SERIAL>"

# 1. 激活 Dhizuku（Device Owner，仅主空间 User 0）
adb -s $serial shell 'dpm set-device-owner --user 0 com.rosan.dhizuku/.server.DhizukuDAReceiver 2>&1; echo "RC_DPM=$?"'
adb -s $serial shell 'dumpsys device_policy | grep -E "Device Owner|admin=ComponentInfo|provisioningState|testOnlyAdmin" -A 2 | head -n 20'

# 2. 启动 Shizuku（v13.6.0+ 官方 libshizuku.so 命令，父进程为 1，脱离 adb 存活）
adb -s $serial shell 'pm_path=$(pm path moe.shizuku.privileged.api | head -n 1); apk_path=${pm_path#package:}; bin=$(ls $(dirname "$apk_path")/lib/*/libshizuku.so 2>/dev/null | head -n 1); if [ -n "$bin" ]; then "$bin" 2>&1; echo "RC_SHI=$?"; else echo "NO_BIN"; fi'
adb -s $serial shell 'ps -A | grep -i -E "shizuku|dhizuku" || echo NONE'

# 3. 打开 TelemetryCleaner
adb -s $serial shell 'am start -n com.eynnzerr.telemetrycleaner/.MainActivity'
```

若 `dpm set-device-owner` 失败，保留原始报错并停止，不要尝试规避。

##### 4A.4 引导用户在手机屏幕亲自操作

请用户直接在手机上完成以下点击（**严禁代点**）：
1. 若弹出 **Shizuku** 授权弹窗，点击允许，确认首页显示 `Shizuku 已连接`。
2. 点击左上角 **「设置」** → **「权限来源」** → 开启 **「Dhizuku 增强」**。
3. 若弹出 **Dhizuku** 授权弹窗，点击 **允许**。
4. 返回首页，找到目标组件（如 `Device Management` / `com.vivo.devicereg`），点击右侧 **「卸载」** 并确认（**不要勾选「仅冻结」**）。
5. **等待至少 15 秒后再重启**（`PackageManagerService` 异步落盘默认约 10 秒，立刻重启可能导致包状态回滚复活）。

---

#### 阶段 4B：主力机低风险保守收紧（无需辅助软件）

仅在**独立 UID 且无 `SYSTEM_FIXED` 锁定**、且用户明确确认后执行。以下以 `com.vivo.devicereg`（`uid:10372`）为例，实操时替换为目标包实际 UID（3 个辅助软件 `Dhizuku`、`Shizuku`、`TelemetryCleaner` 均无需安装）。

##### 4B.1 二次确认 UID 独占性与无通话，并保存基线快照

```powershell
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$serial = "<DEVICE_SERIAL>"
$pkg = "<PACKAGE_NAME>"
$uid = "<UID_NUMBER>"   # 例如 10372
$calls = adb -s $serial shell 'dumpsys telephony.registry | grep -E "mCallState=" | head -n 6'
if (@($calls | Where-Object { $_ -match 'mCallState=[12]' }).Count -gt 0) { throw "检测到正在通话，中止写操作" }
if ($LASTEXITCODE -ne 0 -or @($calls | Where-Object { $_ -match 'mCallState=0' }).Count -eq 0) { throw "未能读取有效通话状态，中止写操作" }

# 在 PowerShell 侧精确校验 UID 独占性（避免远端 grep 引号/转义偏差）
$rawU = adb -s $serial shell 'pm list packages -U --user 0'
if ($LASTEXITCODE -ne 0) { throw "读取包 UID 列表失败，中止写操作" }
$owners = @($rawU | ForEach-Object { $_.ToString().Trim() } | Where-Object { $_ -match ("uid:" + [regex]::Escape($uid) + '$') })
$owners
if ($owners.Count -ne 1 -or $owners[0] -ne "package:$pkg uid:$uid") { throw "UID=${uid} 非唯一归属 ${pkg}，立即中止！" }

# 保存完整回滚基线到临时目录（带时间戳避免复跑覆盖；回滚以最早一份为准；不打印无关 UID）
$snap = Join-Path $env:TEMP ("{0}_baseline_{1}.txt" -f $pkg, (Get-Date -Format 'yyyyMMdd_HHmmss'))
$wlRaw = adb -s $serial shell 'cmd netpolicy list restrict-background-whitelist'
if ($LASTEXITCODE -ne 0) { throw "读取 netpolicy 白名单失败，中止写操作" }
$inWl = @(($wlRaw -join ' ') -split '\s+' | Where-Object { $_ -eq $uid }).Count -gt 0
$rtSnap = adb -s $serial shell "dumpsys package $pkg | awk '/User 0: ceDataInode/{u=1} /User [1-9]/{u=0;r=0} u && /runtime permissions:/{r=1;print;next} u && r && !/granted=/{r=0} u && r'"
if ($LASTEXITCODE -ne 0 -or @($rtSnap).Count -eq 0) { throw "读取运行时权限快照失败，中止写操作" }
$aoSnap = adb -s $serial shell "dumpsys appops --package $pkg | awk '/^[ \t]*Uid u0a/{f=1} /^[ \t]*Uid u[1-9]|AppOps policy/{f=0} f'"
if ($LASTEXITCODE -ne 0 -or @($aoSnap).Count -eq 0) { throw "读取 AppOps 快照失败，中止写操作" }
$rbSnap = adb -s $serial shell 'echo -n "restrict-bg="; cmd netpolicy get restrict-background'
if ($LASTEXITCODE -ne 0 -or @($rbSnap).Count -eq 0) { throw "读取 restrict-background 状态失败，中止写操作" }
$npSnap = adb -s $serial shell "dumpsys netpolicy 2>&1 | grep -E 'UID=${uid} |UID=1001 ' | head -n 10"
if ($LASTEXITCODE -ne 0 -or @($npSnap).Count -eq 0) { throw "读取 netpolicy 基线失败，中止写操作" }
@(
  "=== RUNTIME_PERMS_U0 ==="
  $rtSnap
  "=== APPOPS_DUMPSYS_U0 ==="
  $aoSnap
  "=== NETPOLICY_BEFORE ==="
  ("in_restrict_bg_whitelist=$inWl")
  $rbSnap
  $npSnap
) | Set-Content -Encoding UTF8 $snap
Write-Output "SAVED=$snap in_whitelist=$inWl"
```

##### 4B.2 撤销敏感运行时权限（仅 `User 0`）

先撤后台定位，再撤精确/粗略定位及短信、蓝牙、电话状态、存储（按需保留 `POST_NOTIFICATIONS`）：

```powershell
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$serial = "<DEVICE_SERIAL>"
$pkg = "<PACKAGE_NAME>"
$perms = @(
  "android.permission.ACCESS_BACKGROUND_LOCATION",
  "android.permission.ACCESS_FINE_LOCATION",
  "android.permission.ACCESS_COARSE_LOCATION",
  "android.permission.SEND_SMS",
  "android.permission.BLUETOOTH_CONNECT",
  "android.permission.READ_PHONE_STATE",
  "android.permission.READ_EXTERNAL_STORAGE",
  "android.permission.WRITE_EXTERNAL_STORAGE"
)
foreach ($p in $perms) {
  $out = adb -s $serial shell "pm revoke --user 0 $pkg $p 2>&1; echo RC=`$?"
  Write-Output "$p => $($out -join ' | ')"
}
adb -s $serial shell "dumpsys package $pkg | awk '/User 0: ceDataInode/{u=1} /User [1-9]/{u=0;r=0} u && /runtime permissions:/{r=1;print;next} u && r && !/granted=/{r=0} u && r'"
adb -s $serial shell "dumpsys appops --package $pkg | awk '/^[ \t]*Uid u0a/{f=1} /^[ \t]*Uid u[1-9]|AppOps policy/{f=0} f' | grep -E 'COARSE_LOCATION|FINE_LOCATION|SEND_SMS|BLUETOOTH_CONNECT|READ_PHONE_STATE|READ_EXTERNAL_STORAGE|WRITE_EXTERNAL_STORAGE|Uid u0a|Package '"
```

> **Android 16 实测说明**：`pm revoke` 成功（`RC=0`）后，系统会**自动**把对应 `Uid u0a<id>` 级 7 项 `AppOps` 切为 `mode=ignore`。**无需**再对这 7 项额外执行 `cmd appops set --user 0 <pkg> <op> ignore`——实测该命令虽返 `RC=0`，但 `Package` 级仍维持 `(allow)`（仅多出无时间戳空行），实际拦截以 `Uid` 级 `mode=ignore` 为准。此外，撤销权限后目标进程可能自动重启（PID 变化正常），且 `flags` 仍保持 `GRANTED_BY_DEFAULT`（不含 `USER_SET`），重启或 `OTA`（在线升级）后是否重置尚未实测。

##### 4B.3 可选：限制计费网络后台联网（`cmd netpolicy`）

若用户同时希望收紧联网，且手机自带「联网管理」已锁定该组件，可在确认 `UID` 独占后执行：

```powershell
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$serial = "<DEVICE_SERIAL>"
$uid = "<UID_NUMBER>"
$sbUid = [int]$uid + 10000   # SDK 沙盒 UID = uid + 10000（即 20000 + (appId - 10000)，如 10372 -> 20372）
adb -s $serial shell "cmd netpolicy remove restrict-background-whitelist $uid 2>&1; echo RC_RM_WL=`$?"
adb -s $serial shell "cmd netpolicy add restrict-background-blacklist $uid 2>&1; echo RC_ADD_BL=`$?"
adb -s $serial shell "echo -n 'restrict-bg='; cmd netpolicy get restrict-background; dumpsys netpolicy | grep -E 'UID=${uid} |UID=1001 ' | head -n 10"
# 仅提取目标 UID 与沙盒 UID，避免整行打印泄露无关应用的禁网 UID
$nmDeny = adb -s $serial shell "dumpsys network_management | grep -E 'metered_deny_user rule:'"
if ($LASTEXITCODE -ne 0) { throw "未能读取 metered_deny_user 规则" }
$matchedDeny = @([regex]::Matches(($nmDeny -join "`n"), "\b($([regex]::Escape($uid))|$sbUid):[0-9]+") | ForEach-Object { $_.Value })
Write-Output "metered_deny_user(target)=$(if ($matchedDeny.Count -gt 0) { $matchedDeny -join ', ' } else { 'NONE' })"
```

- **严禁开启全局省流量**（`cmd netpolicy set restrict-background true` 会波及全机其他应用）；依赖系统常开的 `metered deny_user chain`（`always-on: true`）。
- **生效标志**：`UID=<uid>` 变为 `policy=1 (REJECT_METERED_BACKGROUND)`、`effective=METERED_USER_RESTRICTED`；`metered_deny_user(target)` 出现 `<uid>:2, <uid+10000>:2`（如 `10372:2, 20372:2`，系统自动联动对应的 `SDK` 沙盒 UID，即 `20000 + (appId - 10000)`）。
- **联网限制边界（务必向用户如实说明）**：
  - `android.permission.INTERNET` 属安装权限（`gid 3003`），**不能**通过 `pm revoke` 撤销。
  - `netpolicy` **仅拦截计费网络（主要是移动数据）下的后台流量，不挡普通 Wi-Fi**（切勿在主力机把常用 Wi-Fi 强行标为按流量计费，会连带暂停全机更新与云同步）。
  - `cmd wifi` 无按 UID 禁网命令；`cmd network_management` 无 shell 实现；`cmd connectivity` 的 `FIREWALL_CHAIN_OEM_DENY_3`（`chain3`）虽为官方文档化命令且可同时拦流量与 Wi-Fi，但标注 `for debugging`（通常重启重置，本机仅测只读查询，写入未实测）。
  - 免 Root 下若需**持久**拦截普通 Wi-Fi，只能考虑开源本地 `VPN`（虚拟专用网络）防火墙（会占用唯一 VPN 槽位）或路由器侧域名拦截（均未在本机实测）。**严禁**改写未文档化私有 `settings` 键绕过系统界面。

### 阶段 5：核验（4A 须做双轮核验）

**顺序要求**：走阶段 4A 时，先在**未清理 `Dhizuku`** 的情况下完成“卸载后核验 → 请用户重启手机 → 重启后核验”。若仅走阶段 3 或 4B（未安装辅助软件），先完成变更后核验，并提醒用户重启后可复查持久性。

```powershell
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$serial = "<DEVICE_SERIAL>"
adb -s $serial shell 'date; uptime'
$rawI = adb -s $serial shell 'pm list packages --user 0' 2>&1
if ($LASTEXITCODE -ne 0) { throw "读取已安装包列表失败" }
$rawU = adb -s $serial shell 'pm list packages -u --user 0' 2>&1
if ($LASTEXITCODE -ne 0) { throw "读取全部包记录失败" }
$allI = @($rawI | ForEach-Object { $_.ToString().Trim() } | Where-Object { $_ -match '^package:' } | ForEach-Object { $_ -replace '^package:', '' })
$allU = @($rawU | ForEach-Object { $_.ToString().Trim() } | Where-Object { $_ -match '^package:' } | ForEach-Object { $_ -replace '^package:', '' })
Write-Output "COUNTS installed=$($allI.Count) allU=$($allU.Count)"
# 将下方包名替换为实际命中包
adb -s $serial shell 'dumpsys package com.mobiletools.systemhelper | grep -E "User [0-9]+: ceDataInode"'
adb -s $serial shell 'dumpsys package com.vivo.devicereg | grep -E "User [0-9]+: ceDataInode"'
adb -s $serial shell 'ps -A -o USER,PID,PPID,RSS,S,NAME | grep -E "USER|systemhelper|devicereg|com\.android\.phone$|shizuku|dhizuku|telemetrycleaner"'
adb -s $serial shell 'dumpsys activity services com.mobiletools.systemhelper; dumpsys activity services com.vivo.devicereg | head -n 25'
adb -s $serial shell 'dumpsys alarm | grep -i -E "devicereg|richinfo|dmyk|systemhelper" | grep -v "reason=" | head -n 15'
adb -s $serial shell 'dumpsys location | grep -i -E "devicereg|systemhelper" | sed -E "s/-?[0-9]+\.[0-9]+/[NUM_REDACTED]/g" | tail -n 15'
adb -s $serial shell 'echo "sim=$(getprop gsm.sim.state)"; dumpsys telephony.registry | grep -E "mCallState=|mDataConnectionState=" | head -n 6'
adb -s $serial shell 'pm list users; dumpsys account | grep -E "^User UserInfo|Accounts:"; dumpsys device_policy | grep -E "Device Owner Type:|provisioningState" | head -n 10'
```

**通过标准**：
- **已卸载包（阶段 3 / 4A）**：不再出现在 `pm list packages --user 0`；`User 0` 均为 **`installed=false`**、`stopped=true`、`notLaunched=true`。
  - 注：使用 `pm uninstall -k` 保留数据时，`ceDataInode` **仍保留原值（非 `0`）**；不带 `-k` 或 `TelemetryCleaner` 卸载时为 `0`。未安装记录里的 `enabled` 字段可能显示 `0` 或 `1`，核心判定依据为 `installed=false`。
  - 进程、活跃服务、待触发 `Alarm` 均为空；被动定位在卸载后出现 `-registration`，重启后完全无新注册。
- **保守收紧包（阶段 4B）**：复跑 4B.2 / 4B.3 末尾的只读查询命令，确认目标运行时权限均为 `granted=false`、`Uid` 级对应 `AppOps` 均为 `mode=ignore`；若启用 `netpolicy`，`policy=1` 且 `effective=METERED_USER_RESTRICTED`；同时用 `dumpsys appops --package com.android.phone`（截取 `Uid radio` / `Uid 1001` 段）抽查确认未被波及（注意该包进程与安装权限仍在，属预期）。
- **核心与隔离核验**：`com.android.phone` 正常运行（变更前后 PID 应保持不变；重启后为新 PID 正常存活）；多用户与账号数完好。
- **明确标注未核验项**：
  - 若双卡为 `ABSENT,ABSENT`，说明插卡后的通话、短信、`VoLTE`（高清语音通话）、通话录音及 `APN`（接入点配置）尚未验证（若走 4A 且计划先插卡测试，建议测试无异常后再解除 `Dhizuku`）。
  - 若双卡在位但未实际发起业务测试，同样标注通话、短信、`VoLTE`、运营商自注册及抓包拦截尚未实测；若走 4B 且未重启，额外标注重启/`OTA` 后权限与 `netpolicy` 是否保留尚未实测。

### 阶段 6：清理辅助软件与解除设备所有者（仅走过阶段 4A 时执行）

确认重启后组件未复活且用户同意清理后执行：

1. 先卸载 `TelemetryCleaner` 与 `Shizuku`，并把 `Dhizuku` 切到前台：

```powershell
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$serial = "<DEVICE_SERIAL>"
adb -s $serial uninstall com.eynnzerr.telemetrycleaner
adb -s $serial uninstall moe.shizuku.privileged.api
adb -s $serial shell 'am start -n com.rosan.dhizuku/.ui.activity.SettingsActivity'
```

2. `Dhizuku` 正式版为 `testOnlyAdmin=false`，直接 `adb uninstall` 会返回 `Failure [DELETE_FAILED_INTERNAL_ERROR]`，且 `dpm remove-active-admin` 也会被系统拒绝。请用户在手机上的 `Dhizuku` 主界面点击：
   - **「取消激活」**（**不要点「关闭」**，后者仅尝试停用服务，不会清除设备所有者）
   - 确认弹窗中点击 **「确认」**
3. 核验设备所有者已清空后卸载 `Dhizuku`，并做最终全量对账：

```powershell
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$serial = "<DEVICE_SERIAL>"
adb -s $serial shell 'dumpsys device_policy | grep -E "Device Owner|Profile Owner|Enabled Device Admins|provisioningState" -A 2 | head -n 15'
adb -s $serial uninstall com.rosan.dhizuku
adb -s $serial shell 'pm list packages -u --user 0 2>/dev/null | grep -E "shizuku|dhizuku|telemetrycleaner" || echo NONE'
$rawI = adb -s $serial shell 'pm list packages --user 0' 2>&1
if ($LASTEXITCODE -ne 0) { throw "读取已安装包列表失败" }
$rawU = adb -s $serial shell 'pm list packages -u --user 0' 2>&1
if ($LASTEXITCODE -ne 0) { throw "读取全部包记录失败" }
$allI = @($rawI | ForEach-Object { $_.ToString().Trim() } | Where-Object { $_ -match '^package:' } | ForEach-Object { $_ -replace '^package:', '' })
$allU = @($rawU | ForEach-Object { $_.ToString().Trim() } | Where-Object { $_ -match '^package:' } | ForEach-Object { $_ -replace '^package:', '' })
Write-Output "FINAL installed=$($allI.Count) allU=$($allU.Count)"
```

最终确认：`Device Owner` 为空（`provisioningState: 0`）、3 个辅助软件在 `pm list packages -u --user 0` 中返回 `NONE`、`installed` 等于 `初始 installed - 本次卸载数`、`allU` 等于初始 `allU`（系统预置包仍保留在原系统分区，如 `/system/app/`，以阶段 2 `pm path` 为准）。

---

## 恢复说明（重要）

- **常规包（如 `com.mobiletools.systemhelper`）**：可执行 `adb -s $serial shell "cmd package install-existing --user 0 $pkg"`（若卸载时带 `-k`，可连同原数据无损恢复）。
- **受保护包（阶段 4A，如 `com.vivo.devicereg`）**：系统分区原始 APK 仍保留在原路径（如 `/system/app/DeviceReg/DeviceReg.apk`，以阶段 2 `pm path` 为准）；但在解除 `Dhizuku` 后，普通 `adb` 的 `install-existing` 是否能单独恢复受保护包**尚未实测**，稳妥方式是通过 `TelemetryCleaner` + `Dhizuku` 的恢复入口（`DevicePolicyManager.installExistingPackage`）。
- **保守收紧（阶段 4B）回滚**：
  - **运行时权限**：对照 4B.1 快照，**仅恢复变更前原为 `granted=true` 的已撤项**；定位权限须先授 `ACCESS_FINE_LOCATION` / `ACCESS_COARSE_LOCATION`，再授 `ACCESS_BACKGROUND_LOCATION`。命令：`adb -s $serial shell "pm grant --user 0 $pkg $p"`（同步恢复对应 `Uid` 级 `AppOps`）。
  - **`netpolicy` 后台联网策略**：默认仅移出黑名单：`adb -s $serial shell "cmd netpolicy remove restrict-background-blacklist $uid"`。**仅当 4B.1 快照显示 `in_restrict_bg_whitelist=True`（`policy=4`）时**，再补执行 `adb -s $serial shell "cmd netpolicy add restrict-background-whitelist $uid"`，避免反向赋予豁免。

## 常见报错与坑点

| 现象 / 报错 | 原因 | 正确处理 |
| --- | --- | --- |
| `getprop: 术语不会被识别为 cmdlet` | PowerShell 双引号把 `$(...)` 在本机提前展开 | 纯远端命令外层改用**单引号 `'...'`** |
| 双引号内 `grep -E 'uid:${uid}\$'` 必返 0 行 | PowerShell 转义符为反引号 `` ` ``，非 `\`；`\$` 会匹配字面 `$` | 远端 `$` 改用 `` `$ `` 转义，或改在 PowerShell 侧用 `Where-Object` 过滤 |
| `Error: Shell does not have permission to access user 666` | Android 16 存在隐私空间（`XSpace User`），`shell` 无权列举其包列表 | 包计数统一加 `--user 0` 并按 `^package:` 过滤；用 `dumpsys package <pkg>` 查看 `User 666:` 行 |
| `Failure [DELETE_FAILED_USER_RESTRICTED]` | ROM 拦截 `uid=2000` 卸载受保护系统包 | 按阶段 4 分流表走 4A（`Dhizuku`）或 4B（独立 UID 保守收紧） |
| `SecurityException: Cannot disable ... no root permission` | ROM 拦截 `uid=2000` 停用/暂停 | 同上；勿改用 `pm suspend` 充数 |
| `dpm set-device-owner` 报已存在账号 | 设备有已登录账号（含 vivo 账号 `BBKOnLineService` / `com.bbk.account`） | 由用户在「设置 → 账号与同步」全部退出后再试，或主力机改走阶段 4B |
| `dpm set-device-owner` 报已存在多用户 | 存在隐私空间（`user 666`）、应用分身（`user 999`）或访客 | 删除会**清空对应空间数据**，勿盲目操作；主力机改走阶段 4B 或留到恢复出厂后 |
| `pm uninstall -k` 后 `ceDataInode` 非 `0` | `-k` 刻意保留了应用数据目录的 inode | 属正常现象，以 `installed=false` 作为卸载成功判定依据 |
| `cmd appops set` 返 `RC=0` 但 `Package` 级仍显示 `(allow)` | Android 16 将运行时权限关联的 `AppOps` 统一交由 `Uid` 级生效 | 无需重复设置 `Package` 级，检查 `Uid u0a<id>` 级为 `mode=ignore` 即可 |
| `netpolicy` 黑名单后普通 Wi-Fi 仍能联网 | `netpolicy` 仅拦截计费网络（主要是移动数据）后台流量 | 属 Android 原生设计；勿在主力机把常用 Wi-Fi 标为计费网络，亦勿改写私有 `settings` 键 |
| 卸载后立刻重启组件复活 | `PackageManagerService` 异步落盘（约 10 秒）未完成 | 卸载后等待至少 15 秒再重启 |
| `adb uninstall com.rosan.dhizuku` 报 `DELETE_FAILED_INTERNAL_ERROR` | `Dhizuku` 仍为 `testOnlyAdmin=false` 的设备所有者 | 在 `Dhizuku` 应用内点「取消激活」→「确认」，核验清空后再卸载 |
