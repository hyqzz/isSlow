# isSlow 技术文档

> 适用版本：工作区当前版本 **3.2.1**（`$script:AppVersion`）
> 产品名：**isSlow**；命令名：**`isslow`**；机器可读标识统一使用小写 `isslow`。
> 本文以源码为准，重点解释“它为什么这样设计、数据从哪里来、界面如何被算出来”。

---

## 目录

- [0. 一页速览](#0-一页速览)
- [1. 仓库结构与文件职责](#1-仓库结构与文件职责)
- [2. 总体架构](#2-总体架构)
- [3. 启动流程与运行模式](#3-启动流程与运行模式)
- [4. 原生桥接层](#4-原生桥接层)
- [5. 数据采集与指标口径](#5-数据采集与指标口径)
- [6. 采样调度与时序](#6-采样调度与时序)
- [7. 快照数据模型与 JSON](#7-快照数据模型与-json)
- [8. 渲染系统](#8-渲染系统)
- [9. 实时交互与控制台](#9-实时交互与控制台)
- [10. 安装、启动与分发](#10-安装启动与分发)
- [11. 测试与质量保障](#11-测试与质量保障)
- [12. 性能分析](#12-性能分析)
- [13. 安全与隐私](#13-安全与隐私)
- [14. 已知限制与扩展指南](#14-已知限制与扩展指南)
- [15. 调试与排障手册](#15-调试与排障手册)
- [16. 关键代码地图](#16-关键代码地图)
- [17. 术语表](#17-术语表)

---

## 0. 一页速览

### 0.1 它解决什么问题

任务管理器只能告诉你 CPU “很忙”，但无法直接回答“为什么慢”。同样是 90% 占用：

| 现象 | 真实原因 |
|---|---|
| `90% @ 1.10 GHz · 96°C` | 被温度墙/功耗墙限制，机器在降频 |
| `90% @ 4.60 GHz · 70°C` | 任务确实重，机器正常 |
| `90% @ 1.10 GHz · 60°C` | 可能是功耗策略、驱动或调度问题 |

isSlow 把**占用率、实时频率、最大睿频、温度、显存、提交量、进程表**放在同一屏，让人一眼区分“任务重”与“机器被限流”。

### 0.2 关键事实

| 维度 | 事实 |
|---|---|
| 形态 | 单文件 PowerShell 脚本 + 一个 `.cmd` 启动器 |
| 版本 | 3.2.1 |
| 平台 | Windows 10 1709+ / Windows 11 |
| 运行时 | Windows PowerShell 5.1 或 PowerShell 7 |
| 依赖 | 零第三方模块；GPU 扩展依赖驱动自带的 `nvidia-smi`；可选 LibreHardwareMonitor |
| 权限 | 不需要管理员 |
| 网络 | 运行时**不联网、无遥测** |
| 写入 | 仅 `%LOCALAPPDATA%\isslow`（DLL 缓存、日志、探测缓存）；`-Profile` 写 `%TEMP%` |
| 输出 | 实时 TUI / `-Once` 单帧文本 / `-Json` 快照 |
| 渲染 | 单色 ASCII；优先直写 Win32 控制台缓冲区，其次清屏重绘，最后纯文本输出 |
| 数据源 | PDH、Win32 API、WMI/CIM、`nvidia-smi`、可选 LHM |
| 可移植性 | Windows Terminal、conhost、SSH、手机 Termux 均可显示 |

### 0.3 核心设计哲学

1. **只读**：不修改系统状态、不装服务、不加载内核驱动、不联网。
2. **零依赖**：只用 Windows 自带的 .NET、PDH、WMI；没有 Python、Node、驱动或模块。
3. **单一脚本**：所有逻辑集中在 [isslow.ps1](isslow.ps1)，便于审计和二次修改。
4. **终端优先**：单色 ASCII，不依赖 ANSI、字体宽度、块字符和颜色解析。
5. **口径对齐任务管理器**：CPU 使用率、CPU Speed、GPU 使用率、进程 GPU% 都尽量采用与 Windows 11 24H2+ 任务管理器一致的定义，并在文档中明确差异。
6. **自适应布局**：从 20 列到 200 列、从很矮到很高的窗口，逐级降级而不是截断数值。

---

## 1. 仓库结构与文件职责

### 1.1 目录树

```text
isSlow/
├─ isslow.ps1                  # 核心：2309 行，全部采集、计算、渲染、交互逻辑
├─ isslow.cmd                  # Windows 启动器：定位脚本并绕过执行策略
├─ install.ps1                 # 安装器：复制文件、写入用户 PATH
├─ uninstall.ps1               # 卸载器：移除 PATH 条目与安装目录
├─ cpu-turbo.json              # 253 个 Intel/AMD 移动 CPU 的最大睿频静态库
├─ README.md / README.en.md    # 中文 / 英文说明
├─ FAQ.md / ROADMAP.md         # 常见问题 / 路线图
├─ CONTRIBUTING.md             # 贡献指南（测试、版本号同步）
├─ SUPPORT.md / SECURITY.md    # 支持与安全说明
├─ CHANGELOG.md                # 版本历史
├─ tests/
│  └─ isslow.Tests.ps1         # 自定义断言测试：布局、JSON、CLI
├─ .github/
│  ├─ workflows/ci.yml         # CI：解析、冒烟、测试、安装器、静态分析
│  ├─ workflows/release.yml    # Release：打 tag 后构建 zip + SHA256
│  └─ ISSUE_TEMPLATE/          # Issue 表单
├─ assets/                     # 演示 SVG/TXT、社交预览图
└─ vendor/lhm/                 # 可选 LibreHardwareMonitor 二进制（.gitignore 忽略）
```

### 1.2 文件职责

| 文件 | 职责 | 关键点 |
|---|---|---|
| [isslow.ps1](isslow.ps1) | 全部核心逻辑 | 参数、原生桥接、采集、快照、渲染、交互、JSON |
| [isslow.cmd](isslow.cmd) | 启动器 | 先找 `pwsh`，再退回 `powershell`；`-ExecutionPolicy Bypass` |
| [install.ps1](install.ps1) | 安装 | 本地克隆或从 codeload 下载；`bin\` 进 PATH，`lib\` 放脚本 |
| [uninstall.ps1](uninstall.ps1) | 卸载 | 先移除 PATH 条目，再删安装目录 |
| [cpu-turbo.json](cpu-turbo.json) | 睿频库 | `cpus` 映射；未知型号显示 `--`，可用参数覆盖 |
| [tests/isslow.Tests.ps1](tests/isslow.Tests.ps1) | 自动化测试 | 无 Pester，纯断言；覆盖 20–200 列 |
| [.github/workflows/ci.yml](.github/workflows/ci.yml) | CI | PS 5.1/7 解析、冒烟、测试、安装器、PSScriptAnalyzer |
| [.github/workflows/release.yml](.github/workflows/release.yml) | 发布 | tag `v*` 触发；zip + `.sha256` + GitHub Release |

### 1.3 关于 `vendor/lhm`

`vendor/` 被 [.gitignore](.gitignore#L1-L5) 忽略，体积大且可从上游重新下载。

这带来一个重要的实际差异：

- **源码克隆**且本地存在 `vendor/lhm/LibreHardwareMonitorLib.dll` 时，才可能启用 LHM 温度后端。
- **安装器/Release 包不会携带 `vendor/`**，因此常规安装版通常只能使用 ACPI 温度。
- 代码对此是优雅降级的：找不到 DLL 就跳过 LHM，继续使用 ACPI。

### 1.4 三个入口的关系

```mermaid
flowchart LR
    U["用户命令 isslow"] --> C["isslow.cmd 启动器"]
    C -->|"优先 pwsh"| P1["pwsh -File isslow.ps1"]
    C -->|"无 pwsh 时"| P2["powershell -File isslow.ps1"]
    P1 --> S["isslow.ps1"]
    P2 --> S
    I["install.ps1"] -->|"复制"| B["安装目录 bin/isslow.cmd"]
    I -->|"复制"| L["安装目录 lib/isslow.ps1"]
    B -->|"调用"| L
```

---

## 2. 总体架构

### 2.1 分层架构

```mermaid
flowchart TB
    subgraph L1["入口层"]
        CMD["isslow.cmd"]
        PARAM["PowerShell 参数与模式分发"]
        HELP["-Help / -Version"]
    end

    subgraph L2["初始化层"]
        WMI["WMI 基础信息 Win32_Processor / PhysicalMemory"]
        TOPO["CPU 拓扑与 P/E 识别"]
        TURBO["睿频库 cpu-turbo.json"]
        PROBE["LHM 探测 / ACPI 温度"]
        NV["nvidia-smi 探测"]
        PDHINIT["PDH 查询与计数器创建"]
    end

    subgraph L3["原生桥接层"]
        PDH["SysMonPdh"]
        MEMAPI["SysMonMem"]
        TOPOAPI["SysMonTopo"]
        CON["SysMonOut"]
        CACHE["SysMonNative DLL 缓存"]
    end

    subgraph L4["采集与状态层"]
        COLLECT["Invoke-Collect / PDH 采样"]
        GPU["Update-Gpu / WDDM"]
        TEMP["Update-Temperature"]
        PROC["Update-ProcessList"]
        HIST["24 点 CPU 历史"]
        STATE["script 作用域状态"]
    end

    subgraph L5["快照层"]
        SNAP["Get-Snapshot 组装不可变快照对象"]
    end

    subgraph L6["渲染与输出层"]
        TIER["Select-Tier 选择布局档位"]
        FRAME["Build-Frame 生成字符串行"]
        JSON["-Json 序列化"]
        BUF["Write-FrameBuffer 直写控制台"]
        CLEAR["Write-FrameClear 清屏重绘"]
        PLAIN["Write-Output 纯文本"]
    end

    CMD --> PARAM
    PARAM --> HELP
    PARAM --> WMI
    WMI --> TOPO
    WMI --> TURBO
    TOPO --> PDHINIT
    TURBO --> PDHINIT
    PROBE --> STATE
    NV --> STATE
    PDHINIT --> PDH
    PDHINIT --> MEMAPI
    TOPO --> TOPOAPI
    CON --> CACHE
    PDHINIT --> COLLECT
    COLLECT --> STATE
    GPU --> STATE
    TEMP --> STATE
    PROC --> STATE
    HIST --> STATE
    STATE --> SNAP
    SNAP --> JSON
    SNAP --> TIER
    TIER --> FRAME
    FRAME --> BUF
    FRAME --> CLEAR
    FRAME --> PLAIN
```

### 2.2 一次采样的数据流

```mermaid
flowchart LR
    subgraph SRC["数据源"]
        PDHC["PDH 计数器"]
        WDDM["WDDM GPU 计数器"]
        NVSM["nvidia-smi 子进程"]
        API["GlobalMemoryStatusEx"]
        ACPI["MSAcpi_ThermalZoneTemperature"]
        LHM["LibreHardwareMonitor 可选"]
        CIM["Win32_Processor / Win32_PhysicalMemory"]
    end

    subgraph COLLECT["采集"]
        C1["CPU 使用率 / 每核频率"]
        C2["GPU 使用率 / 时钟 / 温度 / 功耗 / 显存"]
        C3["内存 / 提交量"]
        C4["温度"]
        C5["进程 CPU / 内存 / 优先级 / GPU / VRAM"]
        C6["静态规格：型号、核心数、内存类型"]
    end

    subgraph STATE["script 状态"]
        S1["CoreList / TurboLib / MaxTurbo"]
        S2["Gpu / Temp / TempSource"]
        S3["Procs / History"]
        S4["SortKey / SortDesc / Scroll"]
    end

    SNAP["Snapshot 对象"]
    FRAME["Build-Frame"]
    OUT1["实时控制台"]
    OUT2["-Once 文本"]
    OUT3["-Json"]

    PDHC --> C1
    PDHC --> C5
    WDDM --> C2
    WDDM --> C5
    NVSM --> C2
    API --> C3
    ACPI --> C4
    LHM --> C4
    CIM --> C6

    C1 --> S1
    C2 --> S2
    C3 --> SNAP
    C4 --> S2
    C5 --> S3
    C6 --> S1
    S1 --> SNAP
    S2 --> SNAP
    S3 --> SNAP
    S4 --> FRAME

    SNAP --> FRAME
    SNAP --> OUT3
    FRAME --> OUT1
    FRAME --> OUT2
```

### 2.3 关键全局状态

脚本大量使用 `$script:` 作用域保存跨帧状态。理解这些变量是理解整个程序的关键。

| 变量 | 含义 |
|---|---|
| `$script:AppVersion` | 版本号，当前 `3.2.1` |
| `$script:Root` | 脚本所在目录，用于找 `cpu-turbo.json` 和 `vendor\lhm` |
| `$script:CpuName` / `CpuShort` / `CpuModelKey` | CPU 完整名、短名、归一化型号键 |
| `$script:NominalP` | P 核/标称基频，来自 `Win32_Processor.MaxClockSpeed` |
| `$script:CoreCount` / `ThreadCount` | 物理核心数、逻辑处理器数（多路 CPU 求和） |
| `$script:EffMap` | 逻辑 CPU 索引 → EfficiencyClass（0 表示 E 核） |
| `$script:CoreList` | 每逻辑处理器的 PDH 实例名、索引、显示标签、效率类 |
| `$script:Hybrid` | 是否检测到 P+E 混合拓扑 |
| `$script:EBase` | E 核估算基频，默认 `0.75 × NominalP` |
| `$script:TurboLib` / `MaxTurbo` | 睿频库与当前生效的最大睿频 |
| `$script:Query` + `Ctr*` | PDH 查询句柄与各计数器句柄 |
| `$script:LastCollect` / `Primed` | PDH 采样节流与首帧预热标记 |
| `$script:Lhm` / `Temp` / `TempSource` | 可选 LHM 实例、温度值、来源 |
| `$script:NvSmi` / `Gpu` / `GpuAt` | nvidia-smi 路径、GPU 状态、上次采样时间 |
| `$script:TempAt` / `ProcAt` | 温度、进程表的上次采样时间 |
| `$script:History` / `HistoryMax` | CPU 总使用率历史，最多 24 点 |
| `$script:Procs` / `SortKey` / `SortDesc` / `Scroll` / `ProcPage` | 进程列表与交互状态 |
| `$script:Prof` | 各阶段耗时累计，供 `-Profile` 输出 |
| `$script:PadLines` / `SingleFrameMode` | 实时模式补齐行宽 / 单帧模式限制进程行数 |
| `$script:CanRedraw` / `VtCapable` / `AltScreenActive` | 控制台能力与备用屏幕状态 |

---

## 3. 启动流程与运行模式

### 3.1 模式决策

```mermaid
flowchart TD
    A["进程启动"] --> B{"-Version ?"}
    B -->|是| B1["输出 isSlow 3.2.1 并退出"]
    B -->|否| C{"-Help ?"}
    C -->|是| C1["输出帮助并退出"]
    C -->|否| D["初始化原生 DLL / 终端能力 / 传感器 / PDH"]
    D --> E{"-Json ?"}
    E -->|是| E1["Get-Snapshot → 序列化 JSON → 退出"]
    E -->|否| F{"-Once 或 输出被重定向 ?"}
    F -->|是| F1["单帧文本模式"]
    F -->|否| G{"CanRedraw ?"}
    G -->|否| G1["单帧文本 + 提示宿主无法原地重绘"]
    G -->|是| H["实时 TUI 模式"]

    F1 --> F2["宽度：-Cols 或控制台/120；高度：-Rows 或 999"]
    F2 --> F3["Build-Frame，进程行最多 25"]
    F3 --> F4["逐行 Write-Output 后退出"]
```

### 3.2 运行模式对照

| 模式 | 触发条件 | 渲染方式 | 是否交互 | 备注 |
|---|---|---|---|---|
| 实时 TUI | 有真实控制台且未重定向 | 直写控制台缓冲区，失败时清屏重绘 | 是 | 默认 |
| 单帧文本 | `-Once` 或输出重定向 | `Write-Output` 逐行输出 | 否 | 进程行最多 25 |
| JSON | `-Json` | `ConvertTo-Json` | 否 | 优先于单帧模式 |
| 无控制台回退 | `CanRedraw == false` | 单帧文本 + 一行提示 | 否 | 例如 IDE 输出窗口 |
| 帮助/版本 | `-Help` / `-Version` | 纯文本 | 否 | 不初始化传感器 |

> `-ForceInteractive` 会在能力判断前把“输出/输入已重定向”强制改为 `false`，用于在特殊宿主中尝试实时模式。
> `-NoVt` 只禁用备用屏幕，不影响实时刷新。
> `-ForceClear` 把渲染方式从“缓冲区直写”切换为“清屏 + 整帧输出”。

### 3.3 参数与内部效果

| 参数 | 默认 | 内部效果 |
|---|---|---|
| `-Interval <ms>` | 1000 | 主循环目标刷新间隔；PDH 仍有最小采样间隔 |
| `-Once` | 关 | 进入单帧文本模式 |
| `-Duration <sec>` | 0 | 实时模式下运行 N 秒后退出；单帧模式无效 |
| `-NoColor` | 关 | 兼容参数；输出始终单色 |
| `-Ascii` | 关 | 兼容参数；输出始终 ASCII |
| `-Compact` | 关 | 禁用 `full` 档位，只使用 compact/tiny |
| `-Cols <n>` | 0 | 覆盖宽度，但不会超过真实窗口宽度 |
| `-Rows <n>` | 0 | 覆盖高度，但不会超过真实窗口高度 |
| `-GpuInterval <ms>` | 1000 | GPU 子进程最小采样间隔，最小 250 |
| `-ECoreBaseMHz <m>` | 0 | 覆盖 E 核估算基频；0 表示 `0.75 × NominalP` |
| `-MaxTurboMHz <m>` | 0 | 覆盖最大睿频，并用于钳制每核/Speed |
| `-Sort <key>` | cpu | 初始排序：name/pid/prio/cpu/gpu/mem/vram |
| `-Ascending` | 关 | 初始升序 |
| `-ScrollTo <n>` | 0 | 初始进程滚动行 |
| `-NoHybrid` | 关 | 禁用 P/E 识别，所有核心走 P 核路径并使用 `C<idx>` 标签 |
| `-NoLhm` | 关 | 跳过 LHM 探测 |
| `-ForceInteractive` | 关 | 强制尝试实时模式 |
| `-NoVt` | 关 | 禁用备用屏幕 |
| `-ForceClear` | 关 | 使用清屏重绘模式 |
| `-Log` | 关 | 追加诊断日志 |
| `-Profile` | 关 | 实时退出时写 `%TEMP%\isslow-profile.json` |
| `-Json` | 关 | 输出一帧 JSON 后退出 |
| `-Version` | 关 | 输出版本后退出 |
| `-Help` | 关 | 输出帮助后退出 |

别名：`-i` = `-Interval`，`-t` = `-Duration`，`-gi` = `-GpuInterval`。

### 3.4 资源清理

实时模式在 `try/finally` 中保证：

1. 恢复光标可见。
2. 退出备用屏幕；若未使用备用屏幕，则把光标移到最后一帧之后并换行。
3. `Close-Resources`：关闭 PDH 查询、关闭 LHM Computer。
4. 可选写性能剖析文件。

单帧/JSON 模式在返回前显式调用 `Close-Resources`。

---

## 4. 原生桥接层

### 4.1 为什么需要 C# 桥接

PowerShell 无法直接、高效地调用 PDH 的“计数器数组”接口，也不方便逐行写控制台缓冲区。因此脚本把必要的 Win32/.NET 调用内嵌为一段 C# 源码，通过 `Add-Type` 编译。

### 4.2 DLL 编译缓存

```mermaid
flowchart TD
    A["加载 isslow.ps1"] --> B{"SysMonOut 类型已存在 ?"}
    B -->|是| Z["直接使用"]
    B -->|否| C["计算 C# 源码 SHA256 前 8 位"]
    C --> D["路径 LOCALAPPDATA/isslow/SysMonNative-<PSEdition>-<hash>.dll"]
    D --> E{"DLL 存在 ?"}
    E -->|是| F["Assembly.LoadFrom"]
    F --> G{"类型可用 ?"}
    G -->|是| Z
    G -->|否| H["删除旧 DLL"]
    E -->|否| H
    H --> I["Add-Type -OutputAssembly 编译"]
    I -->|失败| J["回退为内存编译 Add-Type"]
    I -->|成功| Z
    J --> Z
```

设计要点：

- 按 `PSEdition`（Desktop / Core）分别缓存，避免 .NET Framework 与 .NET Core 程序集混用。
- 文件名带源码哈希，C# 一改就生成新 DLL，不会误用旧缓存。
- 首次编译约需 2 秒，之后启动直接加载。
- 编译失败时回退到内存编译，保证功能仍可用。

源码位置：[isslow.ps1:184–506](isslow.ps1#L184-L506)。

### 4.3 五个原生类

| 类 | 作用 | 关键 API |
|---|---|---|
| `SysMonPdh` | PDH 查询、计数器添加、采样、读取计数器数组 | `PdhOpenQueryW`、`PdhAddEnglishCounterW`、`PdhCollectQueryData`、`PdhGetFormattedCounterArrayW` |
| `SysMonMem` | 读取物理内存与提交量 | `GlobalMemoryStatusEx` |
| `SysMonTopo` | 读取逻辑处理器效率类 | `GetLogicalProcessorInformationEx(RelationProcessorCore)` |
| `SysMonCon` | 控制台模式辅助 | `GetConsoleMode` / `SetConsoleMode`；当前主流程未使用 |
| `SysMonOut` | 控制台尺寸、整行读写、光标、备用屏幕 | `GetConsoleScreenBufferInfo`、`WriteConsoleOutputCharacterW`、`FillConsoleOutputCharacterW`、`SetConsoleCursorPosition` |

### 4.4 PDH 计数器数组读取

`PdhGetFormattedCounterArrayW` 需要“两次调用”：

1. 第一次传入空缓冲区，得到所需字节数 `size`，返回 `PDH_MORE_DATA`。
2. 分配非托管内存，第二次读取 `CounterItem` 数组。
3. 每项包含实例名和 `double` 值；只接受 `CStatus <= 1` 的有效项。
4. 结果放入 `Dictionary<string,double>`，键是实例名。

```mermaid
sequenceDiagram
    participant PS as PowerShell
    participant P as SysMonPdh
    participant W as pdh.dll
    PS->>P: Read(counter)
    P->>W: PdhGetFormattedCounterArrayW(size=0)
    W-->>P: MORE_DATA + size + count
    P->>P: AllocHGlobal(size)
    P->>W: PdhGetFormattedCounterArrayW(buffer)
    W-->>P: 计数器数组
    P->>P: 遍历 CounterItem，过滤 CStatus
    P-->>PS: Dictionary 实例名 → 值
```

### 4.5 使用的 PDH 计数器

| 句柄 | 计数器路径 | 用途 |
|---|---|---|
| `CtrTime` | `\Processor Information(*)\% Processor Time` | 每逻辑处理器与 `_Total` 使用率 |
| `CtrPerf` | `\Processor Information(*)\% Processor Performance` | 频率百分比，用于算 MHz |
| `CtrFreq` | `\Processor Information(*)\Processor Frequency` | 每实例基频（P 核优先） |
| `CtrProcCpu` | `\Process V2(*)\% Processor Time` | 进程 CPU 时间百分比 |
| `CtrProcWs` | `\Process V2(*)\Working Set` | 进程工作集 |
| `CtrProcPrio` | `\Process V2(*)\Priority Base` | 进程基础优先级 |
| `CtrGpuEng` | `\GPU Engine(*)\Utilization Percentage` | WDDM 每引擎 GPU 使用率 |
| `CtrGpuMem` | `\GPU Process Memory(*)\Dedicated Usage` | 每进程专用显存 |
| `CtrGpuAdapterMem` | `\GPU Adapter Memory(*)\Dedicated Usage` | 每适配器专用显存，用于选卡 |

所有进程/GPU 计数器都是“可选”的：添加失败时句柄为 `$null`，功能降级但不崩溃。

### 4.6 控制台直写

`SysMonOut` 的核心思路是**不经过字符串编码、不经过换行、不依赖 ANSI**：

- `Info()` 读取当前可见窗口的宽高与窗口顶部在缓冲区中的行号 `_top`。
- `Row(row, text)` 调用 `WriteConsoleOutputCharacterW`，把整行写到 `_top + row`。
- `BlankRow(row, width)` 先用空格填充整行，再写内容，避免残留旧字符。
- 因为是“定位覆盖”而不是“输出换行”，所以不会产生滚动，滚轮也不会把仪表盘推走。
- 备用屏幕通过 VT 序列 `ESC[?1049h` / `ESC[?1049l` 实现。

---

## 5. 数据采集与指标口径

这是项目最需要“搞懂”的部分。isSlow 的价值主要来自指标口径的准确性。

### 5.1 CPU 拓扑与 P/E 核心识别

#### 5.1.1 初始化步骤

1. `Get-CimInstance Win32_Processor` 读取 CPU 名称、`MaxClockSpeed`、物理核心数、逻辑处理器数；多路 CPU 求和。
2. `GetLogicalProcessorInformationEx(RelationProcessorCore)` 遍历 `SYSTEM_LOGICAL_PROCESSOR_INFORMATION_EX`：
   - `EfficiencyClass` 偏移 +9；
   - `GroupCount` 偏移 +30；
   - 每个 `GROUP_AFFINITY` 16 字节：8 字节掩码 + 2 字节组号；
   - 逻辑 CPU 索引 = `group * 64 + bit`。
3. 枚举 PDH `Processor Information` 实例，实例名形如 `0,0`、`0,1`，按 `group*64 + index` 排序。
4. 建立 `CoreList`：每个逻辑处理器一个对象，包含 PDH 实例名、索引、标签、效率类。

```mermaid
flowchart TD
    A["Win32_Processor"] --> B["CPU 名称 / 基频 / 核心数 / 线程数"]
    C["GetLogicalProcessorInformationEx"] --> D["EffMap: 逻辑索引 → EfficiencyClass"]
    E["PDH Processor Information 实例"] --> F["实例名 0,x 排序"]
    B --> G["建立 CoreList"]
    D --> G
    F --> G
    G --> H{"同时存在 eff=0 与 eff>0 ?"}
    H -->|是| I["Hybrid = true，标签 P0.. / E0.."]
    H -->|否| J["Hybrid = false，标签 C<idx>"]
```

#### 5.1.2 标签规则

- 混合 CPU：`EfficiencyClass == 0` 的是 E 核，标 `E0..En`；其余是 P 核，标 `P0..Pn`。
- 非混合或 `-NoHybrid`：所有核心标 `C<index>`。
- P 标签表示**逻辑线程**，不是物理核。例如 8P+8E 的机器会出现 `P0–P15`（16 个 P 核逻辑线程）和 `E0–E7`。

#### 5.1.3 列优先排列

核心网格不是“从左到右、再换行”，而是**从上到下、再从左到右**：

```text
索引计算：idx = column * rows + row
```

这样同一列内的核心编号连续，便于纵向比较。示例：

```text
P0   ...   P8   ...   E0
P1   ...   P9   ...   E1
...
P7   ...   P15  ...   E7
```

### 5.2 CPU 使用率

#### 5.2.1 总使用率

- 读取 `\Processor Information(*)\% Processor Time`。
- 优先取 `_Total`，其次 `0,_Total`。
- 若首帧拿不到 `_Total`，但每核数据有效，则用每核均值兜底。
- 范围钳制到 `[0, 100]`。
- 每帧把总值追加到 `History`，最多保留 24 点。

#### 5.2.2 进程 CPU%

- 读取 `\Process V2(*)\% Processor Time`。
- 该计数器对多核机器可能超过 100%（一个进程可以吃满多个核）。
- 除以逻辑处理器数，得到“占整机比例”，与任务管理器 Processes 页一致：

```text
进程 CPU% = Process V2 % Processor Time / ThreadCount
```

#### 5.2.3 IDLE 伪进程

任务管理器会显示 IDLE。isSlow 也合成一个：

```text
IDLE CPU% = clamp(100 - 总 CPU 使用率, 0, 100)
IDLE 的 PID = 0，优先级 = IDLE
```

### 5.3 CPU 频率与 Speed

#### 5.3.1 每逻辑处理器频率

```text
MHz = % Processor Performance × 基频 / 100
```

基频的取值顺序：

| 核心类型 | 基频来源 |
|---|---|
| P 核 / 非混合 | 优先该实例的 PDH `Processor Frequency`（>0）；否则 `NominalP` |
| E 核 | 始终使用 `EBase`，默认 `0.75 × NominalP`，可用 `-ECoreBaseMHz` 覆盖 |

E 核为什么必须估算：

> 在混合 Intel CPU 上，Windows 的每实例 `Processor Frequency` 对 E 核也返回封装标称值，不能代表 E 核真实基频。因此 isSlow 统一用 `EBase` 估算，并在 UI 的频率前加 `~`。

每核频率还会被 `MaxTurbo` 钳制，避免出现超过型号最大睿频的异常值。

#### 5.3.2 汇总 CPU Speed

任务管理器的 Speed 不是“所有逻辑处理器频率的算术平均”，因为 E 核会拉低平均值。isSlow 采用：

```text
Speed = _Total % Processor Performance × 总基频 / 100
```

其中总基频优先取 `_Total` 的 `Processor Frequency`，否则用 `NominalP`。取不到 `_Total Processor Performance` 时，才回退为每核平均频率。

这解释了一个常见现象：**混合 CPU 上 Speed 会高于每逻辑处理器频率的算术平均**。

#### 5.3.3 最大睿频

- 若传了 `-MaxTurboMHz`，直接使用。
- 否则用 CPU 型号归一化键查 `cpu-turbo.json`：
  - `i[3579]-[0-9]{4,5}[A-Za-z]{0,2}`
  - `Ultra [3579] [0-9]{3}[A-Za-z]{0,2}`
  - `Ryzen [3579] [0-9]{4}[A-Za-z]{0,3}`
- 查不到则 `MaxTurbo = null`，标题会提示 `MAX TURBO N/A (-MaxTurboMHz)`，界面显示 `--`。

### 5.4 温度

```mermaid
flowchart TD
    A["启动"] --> B{"-NoLhm ?"}
    B -->|是| F1["直接使用 ACPI"]
    B -->|否| C{"temp-probe.json 显示 24h 内失败 ?"}
    C -->|是| F1
    C -->|否| D{"vendor/lhm DLL 存在且加载成功 ?"}
    D -->|是| E["LHM：优先 CPU Package，否则最高温传感器"]
    D -->|否| F["ACPI：MSAcpi_ThermalZoneTemperature"]
    E --> G["TempSource = LHM"]
    F --> H["TempSource = ACPI 或 N/A"]
    F1 --> H
    G --> I["每 1 秒更新；失败会自动回退 ACPI"]
    H --> I
```

细节：

- **LHM**：`LibreHardwareMonitorLib.dll` 通过 `Assembly.LoadFrom` 加载，并注册 `AssemblyResolve` 处理依赖；只启用 CPU；优先 `CPU Package*`，否则取所有温度传感器的最大值。
- **探测缓存**：若 LHM 初始化失败，写 `%LOCALAPPDATA%\isslow\temp-probe.json`（`lhmOk=false` + 时间），24 小时内跳过重试。
- **ACPI**：读取 `root/WMI:MSAcpi_ThermalZoneTemperature`，值除以 10 再减 273.15；过滤 `-40..150°C`；多个热区取最大值。
- **来源标注**：ACPI 温度在界面上会附加 `ACPI`；LHM 不附加。每 1 秒重新计算来源，避免 LHM 恢复后仍卡在 ACPI。
- **ASCII 输出**：`DegChar` 为空，所以界面实际是 `96.0C`，而不是 `96.0°C`。

### 5.5 GPU

GPU 数据来自两条完全不同的链路：

```mermaid
flowchart LR
    subgraph NV["nvidia-smi 链路"]
        N1["name"]
        N2["utilization.gpu"]
        N3["temperature.gpu"]
        N4["clocks.current.graphics / memory"]
        N5["memory.used / total"]
        N6["power.draw"]
        N7["clocks.max.graphics / memory"]
    end

    subgraph WDDM["WDDM PDH 链路"]
        W1["GPU Engine Utilization Percentage"]
        W2["GPU Adapter Memory Dedicated Usage"]
        W3["GPU Process Memory Dedicated Usage"]
    end

    N1 --> T["标题 GPU 型号"]
    N3 --> S["汇总 GPU 温度"]
    N4 --> S
    N6 --> S
    N7 --> S
    N5 --> S
    W1 --> S2["汇总 GPU 使用率"]
    W2 --> S3["汇总 VRAM 已用"]
    W3 --> P["每进程 VRAM"]
    W1 --> P2["每进程 GPU 最忙引擎"]
```

#### 5.5.1 nvidia-smi

命令字段：

```text
name, utilization.gpu, temperature.gpu,
clocks.current.graphics, clocks.current.memory,
memory.used, memory.total, power.draw,
clocks.max.graphics, clocks.max.memory
--format=csv,noheader,nounits
```

- 通过 `ProcessStartInfo` 启动，重定向 stdout/stderr，**2 秒超时**。
- 只取第一行（多卡时第一块 NVIDIA GPU）。
- 字段数少于 10 或解析失败时调用 `Reset-Gpu`，界面显示 `--` 或 `NO NVIDIA SENSOR`。
- `nvidia-smi` 路径在初始化时用 `Get-Command` 解析一次。

#### 5.5.2 WDDM 覆盖

任务管理器的 GPU 使用率和专用显存来自 WDDM，不是 nvidia-smi。因此 isSlow 在拿到 nvidia-smi 数据后，会尽量用 WDDM 覆盖：

1. 从 `GPU Adapter Memory(*)\Dedicated Usage` 的键中提取 LUID：`luid_(0x..._0x...)_phys`。
2. 选择专用显存最大的适配器；若都为 0，则选择使用率最高的适配器。
3. 对该适配器的所有引擎取最大 `Utilization Percentage` 作为 GPU 使用率（任务管理器口径）。
4. 用该适配器的 `Dedicated Usage` 覆盖 VRAM 已用量（字节转 MB）。

#### 5.5.3 每进程 GPU% 与 VRAM

- `GPU Engine(*)\Utilization Percentage` 的实例名包含 `pid_<pid>`。
- 同一 PID 可能有多个引擎；取**最忙引擎**，不是求和。
- `GPU Process Memory(*)\Dedicated Usage` 的实例名也包含 `pid_<pid>`；同一 PID 的多个条目**求和**。
- GPU% 钳制到 `[0, 100]`。

> 因此：**NVIDIA 显卡能拿到完整的时钟/温度/功耗；AMD/Intel 仍能拿到 WDDM 的每进程 GPU/VRAM，但汇总时钟/温度可能为 `--`。**

### 5.6 内存与提交量

`GlobalMemoryStatusEx` 返回：

| 字段 | 用法 |
|---|---|
| `ullTotalPhys` | 物理内存总量 |
| `ullAvailPhys` | 可用物理内存；已用 = 总量 - 可用 |
| `ullTotalPageFile` | 提交上限（提交限制） |
| `ullAvailPageFile` | 可用提交量；已用 = 上限 - 可用 |
| `dwMemoryLoad` | 系统给出的负载百分比（界面会自行按已用/总量计算） |

```text
MEM%    = 物理已用 / 物理总量 × 100
COMMIT% = 提交已用 / 提交上限 × 100
```

内存规格：

- `Win32_PhysicalMemory.ConfiguredClockSpeed`：取出现次数最多且数值最大的频率作为代表。
- `Win32_PhysicalMemory.SMBIOSMemoryType`：映射 `20 DDR / 21 DDR2 / 24 DDR3 / 26 DDR4 / 34 DDR5`。
- 界面显示 `DDR5-5400` 或 `5400 MT/s`。

### 5.7 进程表

`Update-ProcessList` 的流程：

```mermaid
flowchart TD
    A["读取 Process V2 CPU / WorkingSet / PriorityBase"] --> B["读取 GPU Engine / GPU Process Memory"]
    B --> C["按 pid 聚合：GPU 取最忙引擎，VRAM 求和"]
    C --> D["遍历 CPU 键 name:pid"]
    D --> E{"pid <= 0 或 Idle 或 _Total ?"}
    E -->|是| F["跳过"]
    E -->|否| G["组装进程对象"]
    G --> H["CPU = 值 / ThreadCount"]
    H --> I["加入列表"]
    I --> J["追加 IDLE 伪进程"]
    J --> K["等待排序/渲染"]
```

进程字段：

| 字段 | 来源 | 说明 |
|---|---|---|
| `Name` | PDH 实例名 `name:pid` 的前半部分 | 显示时补 `.exe` |
| `Pid` | 实例名后半部分 | 用于 GPU/VRAM 关联 |
| `PrioBase` | `Priority Base` | 默认 8（NORMAL） |
| `Cpu` | `Process V2 % Processor Time / ThreadCount` | 占整机比例 |
| `Mem` | `Working Set` | 私有 + 共享 |
| `Gpu` | WDDM 最忙引擎 | 0–100 |
| `Vram` | WDDM 专用显存求和 | 字节 |

显示名规则：

- 已带 `.exe` 的原样返回。
- 系统伪进程保持原名：`IDLE`、`System`、`Registry`、`Memory Compression`、`MemCompression`、`Secure System`、`vmmem`、`vmmemWSL`。
- 其余追加 `.exe`。

优先级映射：

| Priority Base | 完整标签 | 短标签 |
|---|---|---|
| ≥ 24 | `RT` | `RT` |
| ≥ 13 | `HIGH` | `HI` |
| ≥ 10 | `ABOVE` | `AB` |
| ≥ 8 | `NORM` | `NM` |
| ≥ 6 | `BELOW` | `BL` |
| 其他 | `IDLE` | `ID` |

> 当前列宽策略下，只要能显示 PRIO 列，宽度就是 5，因此通常显示完整标签；短标签是预留的紧凑路径。

### 5.8 指标口径总表

| 指标 | 数据源 | 计算/口径 | 与任务管理器的关系 |
|---|---|---|---|
| 总 CPU% | PDH `% Processor Time` | `_Total` 直接读取 | Windows 11 24H2+ 同口径：CPU 时间 /（经过时间 × 逻辑处理器数） |
| 每逻辑处理器% | PDH `% Processor Time` | 每实例直接读取 | 同 Task Manager 逻辑处理器视图 |
| 每逻辑处理器 MHz | PDH `% Processor Performance` × 基频 | P 核优先 `Processor Frequency`；E 核用 `EBase` 估算并标 `~` | 任务管理器不显示，属于扩展指标 |
| CPU Speed | `_Total % Processor Performance` × 总基频 | 不是每核算术平均 | 对齐任务管理器 Speed |
| 最大睿频 | `cpu-turbo.json` / `-MaxTurboMHz` | 静态型号库 | 任务管理器不显示 |
| CPU 温度 | LHM / ACPI | 优先封装温度，否则 ACPI 热区最大值 | 扩展指标 |
| GPU% | WDDM 最忙引擎 | 每适配器最大引擎；每进程最大引擎；汇总路径需 `nvidia-smi` 触发 | 对齐任务管理器 GPU 列 |
| GPU 当前/最大时钟 | `nvidia-smi` | 第一块 NVIDIA GPU | 任务管理器能力有限 |
| GPU 温度/功耗 | `nvidia-smi` | 第一块 NVIDIA GPU | 扩展指标 |
| VRAM | WDDM 专用显存 / nvidia-smi 总量 | 已用覆盖为 WDDM；总量来自 nvidia-smi | 对齐任务管理器专用 GPU 内存 |
| MEM | `GlobalMemoryStatusEx` | 已用 / 总量 | 系统口径 |
| COMMIT | `GlobalMemoryStatusEx` | 提交已用 / 提交上限 | 任务管理器“提交大小” |
| 进程 CPU% | `Process V2 % Processor Time` | 除以逻辑处理器数 | 占整机比例 |
| 进程 MEM | `Working Set` | 私有 + 共享 | **有意**不同于任务管理器默认的“私有工作集” |
| 进程 GPU% | WDDM | 最忙引擎 | 对齐任务管理器 |
| 进程 VRAM | WDDM | 专用显存求和 | 对齐任务管理器 |

### 5.9 降级行为

| 缺失项 | 行为 |
|---|---|
| 无 `nvidia-smi` | GPU 汇总使用率/时钟/温度/功耗/名称为空；显示 `NO NVIDIA SENSOR` 或 `--`；**每进程** GPU/VRAM 仍可来自 WDDM |
| 温度传感器不可用 | 显示 `--C`，`TempSource = N/A` |
| LHM 失败 | 自动回退 ACPI，并缓存 24 小时避免反复探测 |
| 进程计数器不可用 | 进程表只显示合成的 IDLE |
| GPU 计数器不可用 | 进程 GPU/VRAM 为 0 |
| 未知 CPU 型号 | 最大睿频 `--`，标题提示可用 `-MaxTurboMHz` |
| 无真实控制台 | 只输出一帧并提示 |

---

## 6. 采样调度与时序

### 6.1 首帧预热

PDH 的瞬时计数器需要至少一个采样间隔。脚本在初始化阶段：

```text
Invoke-Collect
sleep 1000 ms
Invoke-Collect
Primed = true
```

随后第一次 `Get-Snapshot` 看到 `Primed` 为真，会跳过再次采样，直接使用预热数据。这样 `-Once` / `-Json` 首帧不会出现 CPU 0%。

### 6.2 采样节流

| 数据 | 最小间隔 | 实现 |
|---|---|---|
| PDH 采样 | `max(250, min(1000, Interval))` ms | `Invoke-Collect` 内比较 `LastCollect`，不足则 sleep |
| GPU | `GpuInterval`，最小 250 ms | `GpuAt` 时间戳 |
| 温度 | 1000 ms | `TempAt` 时间戳 |
| 进程表 | `max(1000, Interval)` ms | `ProcAt` 时间戳 |
| CPU 历史 | 每个快照 | 最多 24 点 |
| 主循环刷新 | `Interval`，最小 100 ms | 计算本帧耗时后 sleep 剩余时间 |

> 即使 `-Interval 100`，PDH 实际采样也不会快于 250 ms；界面可能以 100 ms 刷新，但数据是节流后的。

### 6.3 一帧的时序

```mermaid
sequenceDiagram
    participant U as 用户
    participant M as 主循环
    participant S as Get-Snapshot
    participant P as PDH
    participant G as GPU
    participant T as 温度
    participant R as Build-Frame
    participant W as 控制台

    U->>M: 按键 / 等待
    M->>S: 请求快照
    S->>P: Invoke-Collect（若未预热且达到最小间隔）
    S->>P: Read CPU Time / Performance / Frequency
    alt 距上次 GPU 采样 >= GpuInterval
        S->>G: Update-Gpu
        G->>G: nvidia-smi 子进程（2s 超时）
        G->>G: WDDM 覆盖使用率/VRAM
    end
    alt 距上次温度 >= 1s
        S->>T: Update-Temperature
        T-->>S: LHM 或 ACPI
    end
    S->>S: 读取内存/提交量
    alt 距上次进程 >= max(1s, Interval)
        S->>P: Read 进程 CPU/WS/优先级/GPU/VRAM
        S->>S: 聚合 + 追加 IDLE
    end
    S-->>M: Snapshot
    M->>R: Select-Tier + Build-Frame
    R-->>M: 字符串行
    M->>W: 缓冲区直写或清屏重绘
    M->>M: Duration 检查 + sleep 到 Interval
```

### 6.4 性能剖析

`$script:Prof` 累计以下阶段耗时：

| 字段 | 阶段 |
|---|---|
| `collect` | PDH 采样 |
| `reads` | CPU 计数器读取 |
| `gpu` | GPU 采样 |
| `temp` | 温度采样 |
| `mem` | 内存读取 |
| `procs` | 进程表采样 |
| `build` | 帧构建 |
| `write` | 控制台写出 |
| `frames` | 帧数 |

`-Profile` 在实时模式退出时把结果写到 `%TEMP%\isslow-profile.json`，并附带 `renderMode`。

---

## 7. 快照数据模型与 JSON

### 7.1 快照对象

`Get-Snapshot` 返回一个 PowerShell 自定义对象，字段如下：

| 字段 | 类型 | 说明 |
|---|---|---|
| `Time` | DateTime | 采样时间 |
| `TotalUsage` | double | 总 CPU% |
| `Cores` | array | 每逻辑处理器：`Label`、`Usage`、`Mhz`、`Est` |
| `AvgMhz` | double | 每核频率算术平均 |
| `SpeedMhz` | double | 任务管理器口径 Speed |
| `PeakMhz` | double | 当前最高单核频率 |
| `Temp` | double/null | 温度 |
| `MemTotal` / `MemUsed` | double | 物理内存字节 |
| `CommitTotal` / `CommitUsed` | double | 提交量字节 |
| `MemLoad` | double | 系统内存负载 |
| `Gpu` | hashtable | GPU 状态 |
| `History` | array | 最近 24 个 CPU 总使用率 |
| `Procs` | array | 进程列表 |
| `MaxTurbo` | double/null | 最大睿频 |
| `RamType` / `RamSpeed` | string/int | 内存类型与频率 |

### 7.2 JSON 模型

```mermaid
erDiagram
    SNAPSHOT ||--|| CPU : contains
    SNAPSHOT ||--|| GPU : contains
    SNAPSHOT ||--|| MEMORY : contains
    SNAPSHOT ||--|| COMMIT : contains
    SNAPSHOT ||--o{ PROCESS : processes
    CPU ||--o{ CORE : perCore

    SNAPSHOT {
        string schema
        string name
        string version
        string timestamp
    }
    CPU {
        string name
        int cores
        int threads
        double usagePercent
        double avgMhz
        double speedMhz
        double maxTurboMhz
        double tempC
        string tempSource
    }
    CORE {
        string label
        double usagePercent
        double mhz
        bool estimated
    }
    GPU {
        string name
        bool active
        double usagePercent
        double clockMhz
        double maxClockMhz
        double tempC
        double powerW
        double memoryUsedMB
        double memoryTotalMB
        double memoryClockMhz
        double maxMemoryClockMhz
    }
    MEMORY {
        double usedGB
        double totalGB
        double percent
        string ramType
        int ramSpeed
    }
    COMMIT {
        double usedGB
        double totalGB
        double percent
    }
    PROCESS {
        string name
        int pid
        string priority
        double cpuPercent
        double memoryMB
        double gpuPercent
        double vramMB
    }
```

### 7.3 JSON 生成规则

- 顶层固定：`schema = "isslow.snapshot.v1"`、`name = "isSlow"`、`version = 3.2.1`、`timestamp = ISO 8601`。
- `cpu.avgMhz` 是每核频率算术平均；`cpu.speedMhz` 是任务管理器口径；两者都保留。
- 缺失值输出 `null`，而不是 0（例如未知睿频、无温度、无 GPU）。
- 数值四舍五入：百分比 1 位小数，MHz 0 位，内存 MB 1 位，GB 1 位。
- `processes` 遵循当前 `-Sort` / `-Ascending`。
- `processes` 输出**完整**排序列表，不受终端可视行数或滚动位置影响，并包含合成的 `IDLE`。
- `-Json` 不使用 `-Cols` / `-Rows`，输出的是结构化数据而不是布局。
- 进程名同样补 `.exe`，`IDLE` 不补。
- E 核 `estimated = true`。

示例：

```json
{
  "schema": "isslow.snapshot.v1",
  "name": "isSlow",
  "version": "3.2.1",
  "timestamp": "2026-11-28T12:38:01.4633924+08:00",
  "cpu": {
    "name": "12th Gen Intel(R) Core(TM) i7-12800HX",
    "cores": 16,
    "threads": 24,
    "usagePercent": 42.1,
    "avgMhz": 3120,
    "speedMhz": 4180,
    "maxTurboMhz": 4800,
    "tempC": 68.4,
    "tempSource": "ACPI",
    "perCore": [
      { "label": "P0", "usagePercent": 51.2, "mhz": 4100, "estimated": false },
      { "label": "E0", "usagePercent": 12.0, "mhz": 2200, "estimated": true }
    ]
  },
  "gpu": {
    "name": "NVIDIA GeForce RTX 4070 Laptop GPU",
    "active": true,
    "usagePercent": 99,
    "clockMhz": 210,
    "maxClockMhz": 3105,
    "tempC": 82,
    "powerW": 45,
    "memoryUsedMB": 7900,
    "memoryTotalMB": 8188,
    "memoryClockMhz": 405,
    "maxMemoryClockMhz": 8001
  },
  "memory": { "usedGB": 14.4, "totalGB": 31.7, "percent": 45.4, "ramType": "DDR5", "ramSpeed": 5400 },
  "commit": { "usedGB": 34.5, "totalGB": 36.5, "percent": 94.5 },
  "processes": [
    {
      "name": "ffmpeg.exe",
      "pid": 5180,
      "priority": "NORM",
      "cpuPercent": 88.4,
      "memoryMB": 640,
      "gpuPercent": 99,
      "vramMB": 6963
    }
  ]
}
```

### 7.4 Schema 演进约定

- 非破坏性新增字段：保持 `isslow.snapshot.v1`。
- 删除字段、改语义、改类型：必须升级 `schema` 版本。
- 版本号需要同步：`$script:AppVersion`、`CHANGELOG.md`、测试中的版本断言、README 示例。

---

## 8. 渲染系统

渲染是项目最复杂的部分。核心目标：**在任意宽度/高度下都不丢数值、不破排版**。

### 8.1 帧结构

```text
┌─────────────────────────────────────────────────────────────┐
│ 标题：isSlow  CPU 短名  核/线程  GPU 名  时间               │ 1 行
├─────────────────────────────────────────────────────────────┤
│ 空行                                                        │ 1 行
│ 每逻辑处理器网格（列优先，按档位 full/compact/tiny）        │ R 行
├─────────────────────────────────────────────────────────────┤
│ 分隔线 _ * W                                                │ 1 行
│ 空行                                                        │ 1 行
│ 汇总：CPU / GPU / VRAM / MEM / COMMIT                       │ 5 行
├─────────────────────────────────────────────────────────────┤
│ 分隔线 _ * W                                                │ 1 行
│ 空行                                                        │ 1 行
│ 进程表头 NAME PID ...                                       │ 1 行
│ 进程行 ...                                                  │ P 行
├─────────────────────────────────────────────────────────────┤
│ 分隔线 _ * W                                                │ 1 行
│ 页脚：按键帮助 + 右侧进程范围                               │ F 行
└─────────────────────────────────────────────────────────────┘
```

#### 8.1.1 标题栏规则

| 条件 | 内容 |
|---|---|
| `W < 30` | `isSlow` + `核心数C/线程数T`，省略 CPU 全名 |
| `W >= 30` | `isSlow` + CPU 短名 + `核心数C/线程数T` |
| `W >= 44` 且有 GPU 名 | 追加去掉 `NVIDIA` / `GeForce` 前缀的 GPU 名，最多 36 列 |
| 档位不是 `tiny` 且 `W >= 50` | 追加 `HH:mm:ss` |
| 最大睿频未知 | 追加 `MAX TURBO N/A (-MaxTurboMHz)`（宽度允许时） |

### 8.2 高度预算

设：

- `W` = 宽度，`H` = 高度；
- `R` = 核心网格行数；
- `F` = 页脚行数（随宽度和进程范围动态变化）；
- 表头之前固定为 `11 + R` 行：标题 1 + 空行 1 + 核心 R + 分隔线/空行 2 + 汇总 5 + 分隔线/空行 2。

构建进程区时：

```text
room     = H - (11 + R) - 1 - F
procRows = room - 1        # 再减去表底分隔线
总行数   = 11 + R + 1(表头) + 1(分隔线) + procRows + F = H
```

因此帧高度严格等于窗口高度。若窗口极矮，`Build-Frame` 末尾会做一次裁剪：保留标题、尽量多的正文、以及页脚。

`Select-Tier` 使用自己的固定开销：

```text
fixed = 1(标题) + 1(空行) + 4(两段分隔线及空行) + 5(汇总) + 1(表头) + F
       = 12 + F
要求：H - fixed - rows >= 5
```

即至少给进程区留 5 行预算（表底分隔线再占 1 行）。

### 8.3 布局档位选择

```mermaid
flowchart TD
    A["开始 Select-Tier"] --> B["tiers = full / compact / tiny"]
    B --> C{"-Compact ?"}
    C -->|是| D["只保留 compact / tiny"]
    C -->|否| E["保留全部"]
    D --> F["计算 fixed 与页脚行数"]
    E --> F
    F --> G["遍历 tiers"]
    G --> H{"cellW > W ?"}
    H -->|是| I["跳过"]
    H -->|否| J{"每行核心数 < 2 ?"}
    J -->|是| I
    J -->|否| K["rows = ceil(N / perRow)"]
    K --> L{"H - fixed - rows >= 5 ?"}
    L -->|是| M["选中该档位"]
    L -->|否| I
    I --> N{"还有档位 ?"}
    N -->|是| G
    N -->|否| O["退回最后一个档位 tiny"]
```

### 8.4 核心网格

| 档位 | 单元格式 | 宽度 | 说明 |
|---|---|---|---|
| `full` | `P0  ########## 100%  4.80G` | 26 | 10 格条 + 百分比 + 频率 |
| `compact` | `P0  100%  4.80G` | 15 | 无条 |
| `tiny` | `P0  100%` | 8 | 只有标签和百分比 |

细节：

- 标签统一左对齐 4 列。
- 频率格式：≥1000 MHz 显示 `4.80G`，否则 `916M`；E 核在首位显示 `~`。
- 百分比右对齐 3 位加 `%`。
- 进度条固定 10 格：`round(pct * 10 / 100)` 个 `#`，其余 `-`。
- 列优先：`idx = col * rows + row`。
- 高度不足时，只保留前面若干整行，最后一行替换为 ` ... +N CORES`。
- 每行至少放 2 个核心，避免窄屏下每核独占一行。

### 8.5 汇总区

汇总固定 5 行：CPU / GPU / VRAM / MEM / COMMIT。

列结构：

```text
空格 + 标签(7) + 进度条(10) + 空格 + 百分比(4) + 两个空格 + 主值 + 两个空格 + 附加信息
```

| 行 | 百分比 | 主值 | 附加信息 |
|---|---|---|---|
| CPU | 总使用率 | CPU Speed | `Max 4.80 GHz` + 温度 |
| GPU | WDDM 使用率 | 当前核心频率 | `Max 3105 MHz` + 温度 + 功耗 |
| VRAM | 显存使用率 | `已用/总量 MB` | 当前/最大显存频率 |
| MEM | 物理内存% | `已用/总量 GB` | `DDR5-5400` |
| COMMIT | 提交% | `已用/总量 GB` | 无 |

宽度分级：

| 宽度 | 行为 |
|---|---|
| `W >= 70` | 使用完整单位：`GHz`、`MHz`、`GB`、`W` |
| `53 <= W < 70` | 使用紧凑单位：`G`、`M`、`W` |
| `W < 53` | 超窄布局：没有进度条，仍然是 5 行，逐行裁掉附加信息 |
| `W < 30` | 进一步去掉 CPU/GPU 的附加信息 |

对齐规则：

- 主值列宽按五行中最长的值动态计算，避免固定 20 格留下大空白。
- CPU/GPU 主值左对齐；VRAM/MEM/COMMIT 主值右对齐。
- 如果某行加上附加信息后超宽，会先尝试只保留温度；仍超宽则去掉附加信息。
- ACPI 温度会在温度后追加 ` ACPI`。

### 8.6 进程表

#### 8.6.1 列宽降级

始终保留 `NAME`、`PID`、`CPU%`。其余列按优先级依次删除：`VRAM` → `GPU%` → `PRIO` → `MEM`。

| 宽度 | NAME | PID | PRIO | CPU% | MEM | GPU% | VRAM |
|---|---:|---:|---:|---:|---:|---:|---:|
| `>= 43` | `W-38` | 6 | 5 | 6 | 5 | 5 | 5 |
| `37–42` | `W-32` | 6 | 5 | 6 | 5 | 5 | — |
| `31–36` | `W-26` | 6 | 5 | 6 | 5 | — | — |
| `25–30` | `W-20` | 6 | — | 6 | 5 | — | — |
| `< 25` | `W-14` | 6 | — | 6 | — | — | — |

各列之间用一个空格分隔，因此总宽度精确等于 `W`。

排序使用“主排序键 → 名称升序 → PID 升序”的稳定顺序；同一主键值下不会因刷新而乱序。

#### 8.6.2 表头与排序箭头

- 当前排序列的表头追加箭头：降序 `v`，升序 `^`。
- 例：`CPU%v`、`MEM^`。
- 表头同样参与宽度约束；测试会检查窄屏下 `VRAM` 不被截断。

#### 8.6.3 进程行格式

| 列 | 格式 | 对齐 |
|---|---|---|
| NAME | `.exe` 名，超宽用 `~` 截断 | 左 |
| PID | 整数 | 右 |
| PRIO | `RT/HIGH/ABOVE/NORM/BELOW/IDLE` | 左 |
| CPU% | 一位小数 + `%` | 右 |
| MEM | `G` / `M` 缩写 | 右 |
| GPU% | 整数 + `%` | 右 |
| VRAM | `G` / `M` 缩写 | 右 |

MEM/VRAM 缩写规则：

```text
>= 100 GB → 整数 G
>= 1 GB   → 一位小数 G
其余      → 整数 M
```

#### 8.6.4 滚动与范围

- `Scroll` 表示从排序后列表的第几行开始显示。
- 每帧构建时把 `Scroll` 钳制到 `[0, max(0, count - procRows)]`。
- 进程范围 `start-end/total` 固定右对齐在**页脚第 1 行最右侧**。
- 页脚第 1 行的左侧帮助文本会在必要时被截断（以 `~` 结尾），保证范围完整显示。

### 8.7 页脚

`Get-FooterLines` 按宽度选择不同的帮助片段：

| 宽度 | 片段 |
|---|---|
| `< 22` | 拆成 7 段：`SORT[N/I/P]`、`[C/G/M/V]`、`SCROLL[Up/Dn]` 等 |
| `< 32` | 5 段：`SORT[N/I/P/C/G/M/V]`、`SCROLL...`、`PAUSE`、`QUIT` |
| `>= 32` | 4 段：完整帮助 |

拼接规则：

- 第 1 行可用宽度要减去进程范围预留（范围文本长度 + 2）。
- 放不下就换行；片段本身不会被拆开。
- 页脚直接位于表底分隔线下方，不再额外加空行。
- 暂停时，最后一行的内容会被替换为 `[PAUSED] ...`。

### 8.8 宽度、截断与 Unicode

虽然输出默认是 ASCII，但进程名可能包含 CJK。为此提供了：

| 函数 | 作用 |
|---|---|
| `Get-DisplayWidth` | 计算显示宽度；CJK/全角字符按 2 列 |
| `Pad-Right` / `Pad-Left` | 按显示宽度补空格 |
| `Trunc-Display` | 按显示宽度截断并追加 `~` |
| `Limit-Line` | 最终行处理：ASCII 快路径、超宽截断、可选补齐 |

CJK 判定区间包括：`0x1100–0x115F`、`0x2E80–0xA4CF`、`0xAC00–0xD7A3`、`0xF900–0xFAFF`、`0xFE30–0xFE6F`、`0xFF00–0xFF60`、`0xFFE0–0xFFE6`。

> 颜色/ANSI 代码路径仍然存在（`Esc`、`$script:UseAnsi`），但当前固定为关闭。`-NoColor` / `-Ascii` 只是兼容参数。

### 8.9 三种输出路径

```mermaid
flowchart TD
    A["Build-Frame 得到字符串行"] --> B{"输出模式"}
    B -->|"实时 + buffer"| C["Write-FrameBuffer"]
    B -->|"实时 + clear"| D["Write-FrameClear"]
    B -->|"单帧 / 重定向"| E["Write-Output 逐行"]
    C --> C1["逐行 BlankRow + Row"]
    C1 --> C2["清掉上一帧多出的行"]
    D --> D1["Console.Clear"]
    D1 --> D2["整帧 join CRLF 输出"]
    E --> E1["按行输出，末尾按需 TrimEnd"]
```

- **buffer**：默认实时模式；每行先填空格再写内容，定位在窗口顶部，不产生滚动。
- **clear**：`-ForceClear` 或缓冲区写入不可用时的降级；会闪屏，但兼容性最好。
- **plain**：`-Once` / 重定向；不补齐行宽（页脚第 1 行因范围右对齐而补齐）。

---

## 9. 实时交互与控制台

### 9.1 交互状态

```mermaid
stateDiagram-v2
    [*] --> Running
    Running --> Running: 排序键 N/I/P/C/G/M/V
    Running --> Running: 滚动 Up/Down/PgUp/PgDn/Home/End
    Running --> Paused: Space
    Paused --> Running: Space
    Paused --> Paused: 排序/滚动
    Running --> [*]: q / Esc
    Paused --> [*]: q / Esc
```

### 9.2 按键

| 按键 | 行为 | 内部动作 |
|---|---|---|
| `N` | 按名称排序 | `Set-SortKey name` |
| `I` | 按 PID 排序 | `Set-SortKey pid` |
| `P` | 按优先级排序 | `Set-SortKey prio` |
| `C` | 按 CPU 排序 | `Set-SortKey cpu` |
| `G` | 按 GPU 排序 | `Set-SortKey gpu` |
| `M` | 按内存排序 | `Set-SortKey mem` |
| `V` | 按 VRAM 排序 | `Set-SortKey vram` |
| `Up` / `Down` | 逐行滚动 | `Scroll-- / Scroll++` |
| `PgUp` / `PgDn` | 翻页 | 使用 `ProcPage`（上一帧的进程行数） |
| `Home` / `End` | 跳到开头/结尾 | `Scroll = 0 / MaxValue`，下一帧钳制 |
| `Space` | 暂停/继续 | 暂停时冻结快照，但仍重绘 |
| `q` / `Esc` | 退出 | 跳出主循环并清理 |

同一排序键再次按下会切换升降序；切换到新键时默认降序，并把 `Scroll` 重置为 0。

> 如果输入被重定向（`IsInputRedirected`），实时模式仍会按 `-Interval` 刷新画面，但不会读取按键；此时可以用 `-Duration` 限时退出。

### 9.3 主循环伪代码

```text
进入备用屏幕（若可用）
隐藏光标
while not quit:
    读取控制台尺寸
    如果尺寸变化：清空屏幕，记录日志
    如果可交互：处理所有待处理按键
    如果未暂停或还没有快照：获取新快照
    选择布局档位
    构建帧
    如果暂停：把最后一行替换为 [PAUSED]
    写出帧（buffer 或 clear）
    如果 Duration 到期：退出
    sleep(max(0, Interval - 本帧耗时))
恢复光标
退出备用屏幕或下移一行
关闭 PDH / LHM
可选写 profile
```

### 9.4 备用屏幕与退出行为

- 进入：`ESC[?1049h`，清屏并把光标移到左上角。
- 退出：`ESC[?1049l`，终端恢复原来的 shell 内容。
- 没有备用屏幕时：把光标移动到最后一帧之后并换行，避免覆盖提示符。
- 备用屏幕能力判断：
  1. 先尝试 `SetConsoleMode` 打开 `ENABLE_VIRTUAL_TERMINAL_PROCESSING`；
  2. 失败则根据 `WT_SESSION` 或 `TERM`（xterm/screen/tmux/vt100/...）判断；
  3. `-NoVt` 强制关闭。

### 9.5 尺寸变化

- 每帧调用 `Get-ConsoleSize`。
- 宽高变化时：
  - buffer 模式：逐行填空格，重置 `PrevLines`；
  - clear 模式：`Console.Clear()`。
- `-Cols` / `-Rows` 只会缩小，不会超过真实窗口。

---

## 10. 安装、启动与分发

### 10.1 安装布局

```text
%LOCALAPPDATA%\Programs\isslow\
├─ bin\
│  └─ isslow.cmd          # 只有 bin 加入用户 PATH
├─ lib\
│  ├─ isslow.ps1
│  └─ cpu-turbo.json
├─ README.md / README.en.md / FAQ.md / ROADMAP.md / ...
```

为什么把脚本放在 `lib\`：

- 用户 PATH 里只有 `.cmd`，不会直接解析到 `.ps1`。
- `.cmd` 显式使用 `-ExecutionPolicy Bypass` 启动子进程，绕过默认执行策略限制。

### 10.2 安装流程

```mermaid
flowchart TD
    A["install.ps1 启动"] --> B{"Windows_NT ?"}
    B -->|否| X["抛错退出"]
    B -->|是| C{"本地存在 isslow.ps1 ?"}
    C -->|是| D["使用本地克隆作为源"]
    C -->|否| E["从 codeload 下载 main 分支 zip"]
    E --> F["解压到临时目录，查找 isslow.ps1"]
    F --> G["得到源目录"]
    D --> H["创建 bin 与 lib 目录"]
    G --> H
    H --> I["复制 isslow.cmd 到 bin"]
    H --> J["复制脚本与数据到 lib"]
    H --> K["复制文档到安装根目录"]
    I --> L{"-NoPath ?"}
    J --> L
    K --> L
    L -->|否| M["规范化并检查用户 PATH"]
    M --> N{"已包含 bin 路径 ?"}
    N -->|是| O["跳过"]
    N -->|否| P["备份原 PATH 到 LOCALAPPDATA/isslow"]
    P --> Q["追加 bin 到用户 PATH"]
    L -->|是| R["完成"]
    O --> R
    Q --> R
    R --> S["清理临时 zip / 解压目录"]
```

PATH 规范化会展开环境变量、去掉首尾引号和尾部反斜杠，并转小写比较，避免重复添加。

### 10.3 启动器解析顺序

[isslow.cmd](isslow.cmd#L1-L13) 依次尝试：

| 顺序 | 路径 | 适用布局 |
|---|---|---|
| 1 | `%~dp0lib\isslow.ps1` | Release zip 根目录 / 安装目录 `bin\` 的上一级 |
| 2 | `%~dp0..\lib\isslow.ps1` | 安装后 `bin\isslow.cmd` → `lib\isslow.ps1` |
| 3 | `%~dp0isslow.ps1` | 源码扁平目录 |

然后：

- 如果存在 `pwsh.exe`，用 PowerShell 7；
- 否则退回 `powershell.exe`；
- 统一参数：`-NoLogo -NoProfile -ExecutionPolicy Bypass -File`。

### 10.4 卸载

1. 读取用户 PATH；
2. 规范化后过滤掉 `...\bin`；
3. 如有变化则写回；
4. 删除整个安装目录；
5. 提示重开终端。

注意：卸载器不会删除 `%LOCALAPPDATA%\isslow`（DLL 缓存、日志、探测缓存、PATH 备份）。

### 10.5 Release 流水线

```mermaid
flowchart LR
    A["push tag v*"] --> B["release.yml"]
    B --> C["解析 isslow.ps1"]
    C --> D["运行 tests/isslow.Tests.ps1"]
    D --> E["准备 stage 目录"]
    E --> F["复制文档 / 安装器 / assets"]
    E --> G["复制 isslow.ps1 / cpu-turbo.json 到 lib"]
    F --> H["Compress-Archive"]
    G --> H
    H --> I["生成 .sha256"]
    I --> J["gh release create"]
```

Release zip 不包含：

- `vendor/`（LHM 二进制）；
- `.github/`、`tests/`；
- 开发用文件。

### 10.6 CI 流水线

```mermaid
flowchart TD
    A["push / pull_request / 手动"] --> B["ci.yml"]
    B --> C["Windows PowerShell 5.1 解析"]
    B --> D["PowerShell 7 解析"]
    B --> E["冒烟测试 -Once -Cols 100"]
    B --> F["布局 / JSON / CLI 测试"]
    B --> G["安装器到临时目录 + 启动 + 卸载"]
    B --> H["PSScriptAnalyzer（仅 Error）"]
```

CI 使用 `windows-latest`，没有多版本 Windows 矩阵；兼容性主要依赖 PS 5.1/7 双解析与测试。

---

## 11. 测试与质量保障

### 11.1 测试方式

没有 Pester，使用自定义 `Assert-True`。测试脚本本身也是 PowerShell，直接调用 `isslow.ps1` 并检查输出。

### 11.2 覆盖矩阵

| 类别 | 检查内容 |
|---|---|
| 版本 | `-Version` 输出 `isSlow 3.2.1` |
| 宽度 | 20/30/40/51/52/53/60/70/80/100/120/160/200 列，行数 30 |
| 高度 | 10/12/16 行，帧高严格等于请求高度，页脚不被裁掉 |
| 布局 | 标题、标题后空行、至少两条分隔线、分隔线铺满宽度 |
| 进程表 | 表头存在；PRIO < CPU% < MEM < GPU% < VRAM 的顺序 |
| 列降级 | 20 列无 VRAM 但有 PID/CPU%；37 列有 GPU 无 VRAM；43 列有 VRAM |
| 页脚 | 进程范围右对齐在第 1 行末尾；第 1 行长度等于宽度 |
| 翻页 | 200 列下第二页从第一页之后开始，页大小一致 |
| 排序 | `-Sort gpu/prio/vram` 下表头 VRAM 不被截断 |
| 无 GPU | 伪造一个返回 0 的 `nvidia-smi.cmd`，界面必须显示 `NO NVIDIA SENSOR` 且不显示假 0% |
| JSON | schema/name/version；`speedMhz > 0`；核心数；进程数；IDLE 不补 `.exe` |
| 一致性 | 每核数量等于线程数；E 核全部 `estimated=true`；总 CPU 与每核均值差 ≤ 3 |
| 温度标注 | ACPI 来源时 CPU 行必须出现 `ACPI` |
| 排序参数 | `-Json -Sort pid -Ascending` 的 PID 必须升序 |

### 11.3 测试的边界

- 硬件相关数值（频率、温度、GPU）无法做精确断言，只检查结构与范围。
- 不测试真实 TUI 的按键交互与备用屏幕（需要真实控制台）。
- 不测试 LHM 路径（依赖 `vendor/` 和机器权限）。
- 不测试 AMD/Intel GPU 的扩展时钟。

---

## 12. 性能分析

### 12.1 启动成本

| 阶段 | 成本 | 优化 |
|---|---|---|
| C# 首次编译 | 约 2 秒 | 编译为 DLL 缓存，按源码哈希命名 |
| 后续加载 DLL | 很低 | `Assembly.LoadFrom` |
| WMI 查询 | 数十到数百毫秒 | 只查一次 |
| PDH 预热 | 固定 1 秒 | 保证首帧数据有效 |
| LHM 探测 | 可能较慢 | 失败缓存 24 小时 |
| 首次 nvidia-smi | 子进程启动 | 之后按 `GpuInterval` 节流 |

### 12.2 稳态成本

| 操作 | 频率 | 控制手段 |
|---|---|---|
| PDH `Collect` | `max(250, min(1000, Interval))` ms | 默认 1000ms 时 1 次/秒；`-Interval 100` 时最快 4 次/秒 |
| CPU 计数器读取 | 每帧 | 轻量，仅字典读取 |
| 进程计数器读取 | ≤ 1 次/秒 | `max(1000, Interval)` |
| GPU 子进程 | 默认 ≤ 1 次/秒 | `GpuInterval` 可降到 250ms；2 秒超时 |
| 温度 | ≤ 1 次/秒 | `TempAt` |
| 内存 | 每帧 | `GlobalMemoryStatusEx` 很轻 |
| 帧构建 | 每帧 | 纯字符串；宽度降级避免溢出 |
| 控制台写出 | 每帧 | 每行一次 Win32 调用 |

### 12.3 为什么用“每帧重建整帧”

- 实现简单，布局完全确定，不依赖增量更新。
- 终端行数通常只有几十行，字符串构建成本远低于一次 PDH/子进程调用。
- 直写缓冲区避免滚动和换行，兼容性更好。

### 12.4 可观测性

- `-Log`：记录启动环境、控制台信息、模式、尺寸、每 30 帧的布局摘要、退出统计。
- `-Profile`：记录各阶段累计耗时和帧数。
- 日志是追加写入，没有自动轮转；长期使用需要手动清理。

---

## 13. 安全与隐私

### 13.1 运行时

- **只读**：不修改注册表、服务、驱动、系统设置。
- **不联网**：运行时不发起任何网络请求。
- **无遥测**：不收集、不上传数据。
- **无需管理员**：所有数据源都可在普通用户权限下读取。
- **子进程**：仅启动 `nvidia-smi`，并设置 2 秒超时。
- **可选 LHM**：加载本地 .NET 程序集；`vendor/` 不在发布包中。

### 13.2 写入位置

| 路径 | 内容 |
|---|---|
| `%LOCALAPPDATA%\isslow\SysMonNative-*.dll` | 原生桥接缓存 |
| `%LOCALAPPDATA%\isslow\isslow.log` | `-Log` 诊断日志 |
| `%LOCALAPPDATA%\isslow\temp-probe.json` | LHM 失败探测缓存 |
| `%LOCALAPPDATA%\isslow\path-backup-*.txt` | 安装器备份的用户 PATH |
| `%TEMP%\isslow-profile.json` | `-Profile` 输出 |
| `%TEMP%\isslow-*` | 安装器临时下载/解压，完成后删除 |

### 13.3 安装信任边界

- 一键安装是 `irm ... | iex`，执行的是远程脚本；建议先下载审阅，或使用 Release zip + SHA256。
- 安装器只修改**用户级** PATH，不碰系统级 PATH。
- 安装器会备份原 PATH，便于恢复。
- 卸载器只删除自己的 PATH 条目和安装目录。

---

## 14. 已知限制与扩展指南

### 14.1 已知限制

| 限制 | 原因 | 影响 |
|---|---|---|
| 仅 Windows | 依赖 PDH/Win32 | Linux/macOS 不可用 |
| CPU 封装温度可能读不到 | 需要内核驱动；HVCI 会阻止 | 退化为 ACPI 热区温度 |
| E 核频率是估算 | Windows 对 E 核不暴露可靠基频 | 标 `~`，可用 `-ECoreBaseMHz` |
| GPU 扩展时钟仅 NVIDIA | 依赖 `nvidia-smi` | AMD/Intel 汇总时钟/温度可能 `--` |
| 最大睿频是静态库 | 型号库有限 | 未知型号显示 `--` |
| 进程 MEM 是工作集 | 设计选择 | 与任务管理器默认私有工作集不同 |
| 无历史持久化 | 只在内存保留 24 点 | 无法回看 |
| 无告警/退出码 | Roadmap | 不适合直接做 CI 阈值判断 |
| ACPI 温度不是封装温度 | 数据源限制 | 只能作为参考 |
| LHM 不在发布包 | `vendor/` 被忽略 | 安装版通常使用 ACPI |

### 14.2 如何新增一个 CPU 型号

1. 在 [cpu-turbo.json](cpu-turbo.json) 的 `cpus` 中增加键值对，键必须能匹配代码里的型号正则。
2. 值单位为 MHz。
3. 确保型号归一化后与 `CpuModelKey` 一致：
   - `i5-1240P`
   - `Ultra 7 155H`
   - `Ryzen 7 7840U`
4. 运行 `isslow -Once` 验证标题/汇总显示 `Max x.xx GHz`。

### 14.3 如何新增一个指标

建议按以下顺序修改：

1. **初始化**：在初始化段创建 PDH/API 句柄（[isslow.ps1:816–1033](isslow.ps1#L816-L1033)）。
2. **采样**：在 `Get-Snapshot` 中读取并计算（[isslow.ps1:1181–1307](isslow.ps1#L1181-L1307)）。
3. **快照字段**：加入返回对象。
4. **渲染**：在 `Build-Frame` 的汇总/进程区加入显示（[isslow.ps1:1579–2018](isslow.ps1#L1579-L2018)）。
5. **JSON**：在 JSON 段加入字段（[isslow.ps1:2047–2116](isslow.ps1#L2047-L2116)），必要时升级 schema。
6. **测试**：在 [tests/isslow.Tests.ps1](tests/isslow.Tests.ps1) 增加结构断言。
7. **文档**：更新 README、FAQ、CHANGELOG。

### 14.4 如何扩展 GPU 厂商

当前数据流是“nvidia-smi + WDDM”。扩展建议：

1. 保持 WDDM 的 GPU 使用率/VRAM 路径不变（跨厂商）。
2. 为 AMD/Intel 增加一个可选的本地 CLI 后端，抽象出与 `Update-Gpu` 相同的字段。
3. 在初始化阶段检测厂商，设置统一的 `Gpu` 状态结构。
4. 找不到扩展后端时保持 `null`，界面显示 `--`，不要伪造 0。
5. 更新 FAQ、README 的“已知限制”。

### 14.5 如何新增布局档位

1. 在 `New-CoreCell` 增加单元格式。
2. 在 `Select-Tier` 的 `tiers` 列表中加入档位（宽度、间距）。
3. 在 `Build-Frame` 的核心网格分支处理新档位。
4. 在测试中增加对应宽度的断言。

### 14.6 Roadmap 摘要

- `-Check` / 阈值退出码，便于 CI 和散热验证。
- AMD/Intel GPU 时钟、温度。
- Linux/macOS 后端。
- 历史数据、告警、CSV 导出。
- 更多语言/本地化。
- 代码签名。

详见 [ROADMAP.md](ROADMAP.md)。

---

## 15. 调试与排障手册

### 15.1 常用命令

```powershell
isslow -Version
isslow -Once -Cols 100
isslow -Once -Cols 80 -Rows 30
isslow -Json | ConvertFrom-Json
isslow -Log
isslow -Profile
isslow -ForceClear
isslow -NoVt
isslow -ForceInteractive
```

### 15.2 诊断文件

| 文件 | 用途 |
|---|---|
| `%LOCALAPPDATA%\isslow\isslow.log` | 启动环境、控制台信息、尺寸、模式、帧摘要 |
| `%LOCALAPPDATA%\isslow\temp-probe.json` | LHM 是否失败的 24 小时缓存 |
| `%TEMP%\isslow-profile.json` | 各阶段耗时 |
| `%LOCALAPPDATA%\isslow\SysMonNative-*.dll` | 原生桥接缓存；可删除以强制重编译 |

### 15.3 常见症状

| 症状 | 可能原因 | 处理 |
|---|---|---|
| 界面不刷新，只输出一帧 | 输出被重定向或宿主不支持原地重绘 | 用真实终端；或 `-ForceInteractive` |
| 整屏被推走/滚轮异常 | 备用屏幕不可用 | 检查 `TERM` / `WT_SESSION`；或 `-NoVt` |
| 数字错位/缺字 | 使用了不支持的控制台/字体 | 已固定 ASCII；可 `-ForceClear` |
| GPU 显示 `NO NVIDIA SENSOR` | 无 `nvidia-smi` 或非 NVIDIA | 安装 NVIDIA 驱动；AMD/Intel 属已知限制 |
| 温度一直 ACPI | LHM 不可用或 HVCI 阻止 | 关闭内存完整性；或接受 ACPI 参考值 |
| E 核频率带 `~` | 设计如此 | 可用 `-ECoreBaseMHz` 调整估算 |
| CPU 温度 `--C` | 无 LHM 且 ACPI 不可用 | 检查 WMI 热区 |
| 进程 MEM 与任务管理器不同 | 口径不同（工作集 vs 私有工作集） | 属预期 |
| 安装后找不到 `isslow` | PATH 未生效 | 新开终端；检查 `%LOCALAPPDATA%\Programs\isslow\bin` |
| 日志过大 | 追加写入、无轮转 | 手动清理 `isslow.log` |

### 15.4 复现问题时建议提供

- `isslow -Version`
- `isslow -Once -Cols 100`
- `isslow -Log` 生成的日志相关片段
- Windows 版本、PowerShell 版本
- 终端/SSH 客户端
- CPU/GPU 型号
- 是否开启 HVCI / 内存完整性

---

## 16. 关键代码地图

| 主题 | 位置 |
|---|---|
| 参数定义 | [isslow.ps1:73–99](isslow.ps1#L73-L99) |
| 版本/日志路径 | [isslow.ps1:101–119](isslow.ps1#L101-L119) |
| `-Help` 文本 | [isslow.ps1:121–179](isslow.ps1#L121-L179) |
| C# 原生桥接源码 | [isslow.ps1:184–475](isslow.ps1#L184-L475) |
| DLL 缓存与编译 | [isslow.ps1:477–506](isslow.ps1#L477-L506) |
| 终端能力/字符集 | [isslow.ps1:508–616](isslow.ps1#L508-L616) |
| LHM / ACPI 温度 | [isslow.ps1:621–705](isslow.ps1#L621-L705) |
| nvidia-smi / WDDM | [isslow.ps1:710–814](isslow.ps1#L710-L814) |
| 初始化（CPU/拓扑/PDH/内存规格） | [isslow.ps1:816–1033](isslow.ps1#L816-L1033) |
| 排序与性能计数 | [isslow.ps1:1035–1061](isslow.ps1#L1035-L1061) |
| 进程采样 | [isslow.ps1:1063–1179](isslow.ps1#L1063-L1179) |
| `Get-Snapshot` | [isslow.ps1:1181–1307](isslow.ps1#L1181-L1307) |
| 渲染辅助/布局档位 | [isslow.ps1:1309–1577](isslow.ps1#L1309-L1577) |
| `Build-Frame` | [isslow.ps1:1579–2018](isslow.ps1#L1579-L2018) |
| JSON 输出 | [isslow.ps1:2047–2116](isslow.ps1#L2047-L2116) |
| 单帧/控制台写出 | [isslow.ps1:2118–2176](isslow.ps1#L2118-L2176) |
| 实时主循环 | [isslow.ps1:2178–2307](isslow.ps1#L2178-L2307) |
| 安装器 | [install.ps1:44–114](install.ps1#L44-L114) |
| 启动器 | [isslow.cmd:1–13](isslow.cmd#L1-L13) |
| 测试 | [tests/isslow.Tests.ps1:11–162](tests/isslow.Tests.ps1#L11-L162) |
| CI | [.github/workflows/ci.yml:15–65](.github/workflows/ci.yml#L15-L65) |
| Release | [.github/workflows/release.yml:11–51](.github/workflows/release.yml#L11-L51) |

---

## 17. 术语表

| 术语 | 含义 |
|---|---|
| **PDH** | Performance Data Helper，Windows 性能计数器 API |
| **WDDM** | Windows Display Driver Model；任务管理器的 GPU 使用率/专用显存来自这里 |
| **LUID** | 本地唯一标识符，WDDM 计数器用它区分 GPU 适配器 |
| **HVCI** | Hypervisor-Protected Code Integrity / 内存完整性；会阻止未签名驱动 |
| **LHM** | LibreHardwareMonitor，可选的硬件传感器库 |
| **ACPI 热区** | 主板/固件暴露的热区温度，不等于 CPU 封装温度 |
| **P 核 / E 核** | Performance core / Efficient core，Intel 混合架构 |
| **EfficiencyClass** | Windows 拓扑中的效率类；0 表示 E 核 |
| **Processor Performance** | PDH 的处理器性能百分比，用于换算实际频率 |
| **工作集** | 进程当前驻留在物理内存中的页面集合（私有 + 共享） |
| **提交量** | 系统承诺可用的虚拟内存总量，包含物理内存与页面文件 |
| **Tier** | 布局档位：full / compact / tiny |
| **备用屏幕** | 终端的 1049 屏幕缓冲区，不进入滚动历史 |
| **快照** | 某一时刻所有指标的结构化对象，供渲染或 JSON 使用 |

---

## 附：一句话总结

isSlow 的本质是：

> **用 Windows 自带的 PDH/Win32/WMI 采集“任务管理器看不到的频率与温度”，再用一套严格的 ASCII 布局算法，把“占用率 + 频率 + 温度 + 进程”压缩到一屏，最后通过控制台缓冲区原地刷新。**

它不追求传感器数量，而追求在终端/SSH/手机上用最短时间回答一个问题：**这台机器是任务重，还是被限流了。**
