# isSlow — Windows / Linux 终端系统监视器

[English](README.md) · 中文

[![CI](https://github.com/hyqzz/isSlow/actions/workflows/ci.yml/badge.svg)](https://github.com/hyqzz/isSlow/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/hyqzz/isSlow)](https://github.com/hyqzz/isSlow/releases)
[![Downloads](https://img.shields.io/github/downloads/hyqzz/isSlow/total)](https://github.com/hyqzz/isSlow/releases)
[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![Windows](https://img.shields.io/badge/Windows-10%20%2F%2011-0078D4)](#windows)
[![Linux](https://img.shields.io/badge/Linux-PowerShell%207-5391FE)](#linux)
[![Website](https://img.shields.io/badge/website-hyqzz.github.io%2FisSlow-58a6ff)](https://hyqzz.github.io/isSlow/)

> **任务慢吗？电脑慢吗？打开 isSlow。**

![isSlow 在 Windows 和 Linux 上使用相同的单色界面](assets/demo.gif)

isSlow 把**每逻辑处理器负载与频率、CPU/GPU 时钟和温度、显存、内存、提交量及进程**放在同一终端屏幕，为判断“任务较重，还是机器可能受到功耗、温度或其他资源限制”提供线索。它不会仅凭一个指标，宣称能够诊断所有卡顿。

界面刻意保持**单色、对齐、紧凑**：没有颜色告警，没有装饰性图表，监视器不安装驱动或服务。本机、SSH、交互界面和 JSON 都可以使用。**不用颜色，也能一眼看清。**

> **isSlow** 是产品名，命令是 **`isslow`**。核心监视器是可审计的 PowerShell 脚本；Windows 支持 Windows PowerShell 5.1 / PowerShell 7，Linux 需要 PowerShell 7。

## 为什么需要它

只看占用率，无法完整解释性能：

- **高负载 + 合理频率**：任务确实较重；这些 CPU 读数本身没有显示频率限制，但其他瓶颈仍可能存在。
- **高负载 + 异常低频 + 高温**：任务较重，同时机器也可能受到温度或功耗限制。
- **高负载 + 异常低频但温度不高**：继续检查电源策略、调度、驱动、虚拟化和其他限制。
- **COMMIT 或显存压力较高**：内存压力可能导致更多分页、分配失败或吞吐下降。

这些是**诊断线索，不是适用于所有场景的最终结论**。isSlow 让它们在一个纯终端或 SSH 画面里更容易对照。

## 平台支持

| 能力 | Windows | Linux |
|---|---|---|
| 总体与每逻辑处理器 CPU | PDH / Windows 11 24H2+ 任务管理器 CPU 时间口径 | `/proc/stat` 时间差 |
| 每核当前频率 | PDH；Windows E 核估算标 `~` | `cpufreq`，不可用时回退 `/proc/cpuinfo` |
| 汇总 CPU Speed | 任务管理器 `_Total` 性能百分比 × 基频 | 平均当前核心频率，不冒充任务管理器数值 |
| 混合拓扑 | Windows 拓扑 P/E 标签 | 内核 `cpu_core`/`cpu_atom`，并提供 capacity/frequency 回退 |
| CPU 温度 | 可用时取 LHM，否则显示标注的 ACPI 区域温度 | hwmon / thermal |
| NVIDIA GPU | `nvidia-smi` + WDDM | `nvidia-smi`，包括其支持的进程数据 |
| AMD / Intel GPU | WDDM 使用率和进程数据；扩展汇总时钟/温度/功耗目前仅 NVIDIA | 驱动暴露的 sysfs/hwmon；支持的 DRM `fdinfo` 使用率与进程数据 |
| 进程内存 | 工作集（私有 + 共享） | 常驻内存集（RSS） |
| 内存与提交量 | Windows 内存与页面文件计数器 | `/proc/meminfo`，含 `Committed_AS` 与 `CommitLimit` |
| 交互界面 | Win32 控制台 | ANSI 终端 |
| `-Once` / `-Json` / 相同按键和布局 | 支持 | 支持 |

缺失或无权访问的传感器会显示 `--` 或明确的不可用状态，JSON 在适当字段返回 `null`。实际可用性取决于硬件、驱动、权限和虚拟化环境。WSL 可以运行界面，但可能无法暴露物理主机的频率、温度或 GPU。

## 功能

- **一目了然**：每核网格、汇总和进程表层级固定；当前频率贴近负载，最大频率以 `Max` 对齐显示。
- **跨平台、相同体验**：Windows 和 Linux 使用相同单色 ASCII 布局、排序按键、滚动、`-Once` 和带版本的 JSON schema。
- **进程线索**：在平台支持时显示 CPU%、内存、优先级、GPU% 和显存；N/I/P/C/G/M/V 排序、方向切换、滚动和翻页。
- **GPU 细节**：驱动和平台暴露时显示利用率、显存、当前/最大频率、温度和功耗。进程 GPU% 取支持的最忙引擎，而不是把各引擎相加。
- **终端和 SSH 友好**：备用屏幕、窗口缩放、全高度进程表，最低 20 列紧凑布局。手机上可通过终端/SSH 客户端查看 Windows 或 Linux 主机。
- **自动化就绪**：`isslow -Once` 输出纯文本，`isslow -Json` 供脚本、CI 和 AI Agent 使用，快照包含 `"platform": "windows" | "linux"`。
- **只读监控**：无遥测，监视器运行时不联网，不安装服务或驱动。安装器只复制文件，并进行文档说明的 PATH/运行时设置。

## 安装

### Windows

要求：Windows 10 1709+ / Windows 11；Windows PowerShell 5.1 或 PowerShell 7。标准安装不需要管理员权限。

一行安装：

```powershell
irm https://raw.githubusercontent.com/hyqzz/isSlow/main/install.ps1 | iex
```

新开终端运行：

```powershell
isslow
```

默认安装到 `%LOCALAPPDATA%\Programs\isslow`，只把其中的 `bin\` 加入用户 PATH。如果找不到命令，请新开终端，或直接运行 `%LOCALAPPDATA%\Programs\isslow\bin\isslow.cmd`。

Scoop：

```powershell
scoop bucket add hyqzz https://github.com/hyqzz/scoop-bucket
scoop install isslow
```

更新：`scoop update isslow`。

手动安装：从 [Releases](https://github.com/hyqzz/isSlow/releases) 下载 `isslow-v*.zip`，解压后运行 `isslow.cmd`，并核对 Release 公布的 SHA256：

```powershell
Get-FileHash isslow-v*.zip -Algorithm SHA256
```

卸载：

```powershell
irm https://raw.githubusercontent.com/hyqzz/isSlow/main/uninstall.ps1 | iex
```

### Linux

要求：Linux 和 PowerShell 7（`pwsh`）。安装器支持 `curl` 或 `wget`。常见计数器通常不需要 root；部分进程、内存规格和传感器数据可能受系统权限限制。

一行安装：

```bash
curl -fsSL https://raw.githubusercontent.com/hyqzz/isSlow/main/install.sh | sh
```

如果没有 `pwsh`，可让安装器下载并校验便携 PowerShell 7：

```bash
curl -fsSL https://raw.githubusercontent.com/hyqzz/isSlow/main/install.sh | sh -s -- --with-pwsh
```

默认应用目录是 `${XDG_DATA_HOME:-$HOME/.local/share}/isslow`，命令链接到 `${XDG_BIN_HOME:-$HOME/.local/bin}`；必要时请把该 bin 目录加入 PATH。

Linux Homebrew（formula 会处理 PowerShell 依赖）：

```bash
brew install hyqzz/tap/isslow
```

升级：`brew update && brew upgrade isslow`。

手动安装：从 [Releases](https://github.com/hyqzz/isSlow/releases) 下载 Linux `isslow-v*-linux-x86_64.tar.gz`，核对 Release SHA256，解压后在 PowerShell 7 可用的情况下运行包内 `isslow` 启动器。

默认目录安装的卸载：

```bash
curl -fsSL https://raw.githubusercontent.com/hyqzz/isSlow/main/uninstall.sh | sh
```

如果使用过 `--add-path` 或手动编辑 `~/.profile`，请手动移除标记的 PATH 块。自定义安装可用 `--install-dir` 和 `--bin-dir`，详见 `install.sh -h` 与 `uninstall.sh -h`。

> 在把远程脚本传给 shell 前，建议先审阅。也可以选择 Release 压缩包并核对公布的 SHA256。

## 使用

```bash
isslow                    # 实时界面，默认 1000ms
isslow -Interval 500      # 每 500ms 刷新
isslow -Once              # 输出一帧纯文本
isslow -Json              # 输出一次 JSON 快照
isslow -Version           # 输出版本
isslow -Help              # 完整内置帮助
```

### 按键

| 按键 | 操作 |
|---|---|
| `N` `I` `P` `C` `G` `M` `V` | 按名称 / PID / 优先级 / CPU / GPU / 内存 / 显存排序；再次按下切换方向 |
| `↑` `↓` | 滚动进程表 |
| `PgUp` `PgDn` | 翻页 |
| `Home` `End` | 到开头 / 结尾 |
| `空格` | 暂停 / 继续 |
| `q` / `Esc` | 退出 |

### 参数

| 参数 | 含义 |
|---|---|
| `-Interval <ms>` | 刷新间隔，默认 1000，最低 100 |
| `-Once` | 输出一帧并退出 |
| `-Json` | 输出一次 JSON 快照并退出 |
| `-Duration <sec>` | N 秒后退出；0 表示持续运行 |
| `-Cols <n>` / `-Rows <n>` | 覆盖宽高 |
| `-Sort name\|pid\|prio\|cpu\|gpu\|mem\|vram` | 初始进程排序 |
| `-Ascending` | 初始升序 |
| `-ScrollTo <n>` | 初始进程行 |
| `-GpuInterval <ms>` | GPU 最小采样间隔 |
| `-NoGpu` | 禁用 GPU 采集 |
| `-MaxTurboMHz <m>` | 覆盖 CPU 最大频率 |
| `-ECoreBaseMHz <m>` | Windows E 核基频覆盖 |
| `-NoHybrid` | 按非混合 CPU 处理 |
| `-NoLhm` | 跳过 Windows LibreHardwareMonitor 探测 |
| `-NoVt` | 禁用备用屏幕 |
| `-ForceInteractive` | 重定向时尝试实时模式 |
| `-ForceClear` | 强制清屏渲染 |
| `-Compact` | 无进度条紧凑核心布局 |
| `-Log` | 把诊断写入平台数据目录 |
| `-Version` | 输出版本 |

`-NoColor` 和 `-Ascii` 为兼容保留；输出始终是单色 ASCII。

### JSON

```bash
isslow -Json
```

结构示例（仅说明 schema，不是性能测试数据）：

```json
{
  "schema": "isslow.snapshot.v1",
  "name": "isSlow",
  "version": "3.3.1",
  "platform": "linux",
  "timestamp": "2026-11-30T12:00:00.0000000+08:00",
  "cpu": {
    "name": "Example CPU",
    "cores": 8,
    "threads": 16,
    "usagePercent": 42.1,
    "avgMhz": 3120,
    "speedMhz": 3120,
    "maxTurboMhz": 4800,
    "tempC": 68.4,
    "tempSource": "hwmon",
    "perCore": [
      { "label": "C0", "usagePercent": 51.2, "mhz": 4100, "estimated": false }
    ]
  },
  "memory": { "usedGB": 14.4, "totalGB": 31.7, "percent": 45.4, "ramType": "", "ramSpeed": null },
  "commit": { "usedGB": 20.1, "totalGB": 36.5, "percent": 55.1 },
  "processes": [
    { "name": "ffmpeg", "pid": 5180, "priority": "NORM", "cpuPercent": 88.4, "memoryMB": 640, "gpuPercent": null, "vramMB": null }
  ]
}
```

不要因为字段同名，就认为不同操作系统的指标语义完全一致。特别是：Windows `speedMhz` 对齐任务管理器 Speed，Linux `speedMhz` 是平均当前核心频率；进程内存在 Windows 是工作集，在 Linux 是 RSS。

## 界面与数据来源

```text
顶栏      CPU 型号 + 可选 GPU 型号 + 核心/线程数 + 时间
每核区    列优先排列的每逻辑处理器负载和当前频率
汇总区    CPU / GPU / VRAM / MEM / COMMIT，逐列对齐
进程表    NAME PID PRIO CPU% MEM GPU% VRAM，取决于传感器和宽度
底栏      排序/滚动/暂停/退出帮助及当前进程范围
```

- Windows CPU 使用率和进程 CPU 使用 CPU 时间 /（经过时间 × 逻辑处理器数），对齐 Windows 11 24H2+ 任务管理器；旧版任务管理器总体 CPU 使用 `Processor Utility`。
- Linux CPU 使用率使用 `/proc/stat` 差值，忙碌时间排除 idle 和 iowait；进程 CPU 使用 `/proc/<pid>/stat` 并按整机逻辑处理器归一化。
- Windows 汇总 Speed 为 `_Total % Processor Performance × 基频`；Linux 汇总 Speed 为平均当前核心频率。每核值单独显示。
- Windows E 核频率使用 EBase 估算并标 `~`。Linux 非混合 CPU 标为 `C0...`；混合标签优先使用内核拓扑，无法取得时使用 capacity/frequency 回退。
- Windows GPU 使用率/专用显存来自 WDDM，扩展时钟/温度/功耗来自 `nvidia-smi`。Linux 使用 `nvidia-smi` 或 AMD/Intel sysfs/hwmon；支持的 DRM `fdinfo` 按 DRM client 去重，进程 GPU% 取最忙引擎。
- CPU 最大频率优先取 OS 频率表，无法取得时使用 `cpu-turbo.json` 回退；未知值显示 `--`。
- Linux 内存类型/速度为可选项，可能需要 root 和 `dmidecode`；不可用时留空。

## 什么时候选择其他工具

| 工具 | 什么时候优先选择 | isSlow 的位置 |
|---|---|---|
| 任务管理器 | 需要 Windows 自带 GUI 和通用系统视图 | isSlow 聚焦终端/SSH，把每核频率和温度放到负载旁边 |
| HWiNFO | 需要深度传感器覆盖 | isSlow 不是传感器数据库，也不替代完整硬件诊断 |
| htop / btop / bottom 等 TUI | 需要丰富进程管理、树、历史、插件或平台原生工具 | isSlow 聚焦单色紧凑的负载、频率、温度与进程，并保持 Windows/Linux 相同体验 |
| `nvidia-smi` | 只需要 NVIDIA 专属数据和控制 | isSlow 把支持的 NVIDIA 数据与 CPU、内存和进程放在同一上下文 |

没有一种监控器适合所有任务。isSlow 的目标是更快看清性能线索，而不是变成完整系统管理套件。

## 适用场景

- 编译、渲染和转码比预期慢。
- 通过 SSH 管理 Windows 或 Linux 主机，包括从手机终端查看。
- 笔记本和小型服务器可能受到功耗或温度限制。
- 本地 AI、GPU 计算等需要同时查看时钟、显存和进程活动的任务。
- 脚本、CI 和 AI Agent 需要带明确 `platform` 字段的版本化 JSON 快照。

## 已知限制

- 当前支持 Windows 和 Linux，不支持 macOS。
- 传感器和进程 GPU 数据取决于 OS、硬件、驱动和权限。缺失值不代表活动量为零。
- Windows CPU 封装温度可能需要驱动；HVCI 下可能只能显示标注的 ACPI 区域温度。
- Windows E 核频率是估算值（`~`）。Linux 拓扑和频率可用性随内核和硬件变化。
- Windows 扩展 GPU 时钟/温度/功耗目前需要 NVIDIA；Linux AMD/Intel 扩展数据只有在驱动暴露对应 sysfs/hwmon 文件时可用。
- 虚拟机、容器和 WSL 暴露的资源可能与物理主机不同或不完整。
- 一屏快照提供线索，不证明唯一根因。网络、磁盘、软件和调度问题可能需要其他工具。
- isSlow 与 [pretix/slowtop](https://github.com/pretix/slowtop)（PostgreSQL 慢查询工具）无关。

## 安全与隐私

- 监视器不联网、不修改电源设置、不安装服务、不加载驱动。
- 监视器读取 OS/驱动计数器，只写文档说明的缓存、状态和日志。Windows 使用 `%LOCALAPPDATA%\isslow`；Linux 可选日志使用 `${XDG_STATE_HOME:-$HOME/.local/state}/isslow`。
- 安装器需要联网下载文件。Windows 安装会复制到 `%LOCALAPPDATA%\Programs\isslow` 并更新用户 PATH；Linux 安装会复制到 XDG 目录，可选下载 PowerShell，且只有显式使用 `--add-path` 才编辑 `~/.profile`。
- 建议优先使用 Release 压缩包并核对 SHA256；执行远程内容前先审阅脚本。

详见 [SECURITY.md](SECURITY.md)、[FAQ.md](FAQ.md) 和 [SUPPORT.md](SUPPORT.md)。

## Roadmap

近期聚焦阈值检查、JSON 文档和更多硬件兼容性报告。Linux 支持及 AMD/Intel 驱动 GPU 路径已在 v3.3.x 发布。详见 [ROADMAP.md](ROADMAP.md)。

## 贡献

欢迎 Issue、硬件报告和 PR。提交前请在 Windows 运行 `.\tests\isslow.Tests.ps1`，在 Linux 运行 `pwsh ./tests/isslow.Tests.ps1`，并检查 20–200 列布局和 ASCII 输出。详见 [CONTRIBUTING.md](CONTRIBUTING.md)。

如果 isSlow 帮你节省了时间，欢迎 Star，让更多用户发现它。问题和建议请进入 Issues 或 Discussions。

## 更新日志

完整历史见 [CHANGELOG.md](CHANGELOG.md)，包括 v3.3.0 的 Linux 支持和 v3.3.1 的 Linux Intel GPU/安装器改进。

## License

MIT © 2026 hyqzz · **由 hyqzz 开发 · [ICodeStar](https://icodestar.net/) 开源项目。**
