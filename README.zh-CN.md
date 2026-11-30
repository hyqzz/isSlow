# isSlow — Windows / Linux 终端系统监视器

[官方网站](https://icodestar.net/cases/isslow/) · [文档](https://hyqzz.github.io/isSlow/) · [English](README.md)

[![CI](https://github.com/hyqzz/isSlow/actions/workflows/ci.yml/badge.svg)](https://github.com/hyqzz/isSlow/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/hyqzz/isSlow)](https://github.com/hyqzz/isSlow/releases)
[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![Windows](https://img.shields.io/badge/Windows-10%20%2F%2011-0078D4)](#windows)
[![Linux](https://img.shields.io/badge/Linux-PowerShell%207-5391FE)](#linux)

> **任务慢吗？电脑慢吗？打开 isSlow。**

![isSlow 在同一终端界面中展示负载、频率、温度和进程](assets/demo.png)

isSlow 在 Windows 和 Linux 的终端里，把**每核负载与频率、CPU/GPU 温度、内存、提交量和进程**放在同一屏。它帮助你判断一项任务只是本身很重，还是频率、温度或内存读数表明机器没有发挥出应有性能。

界面刻意保持**单色、对齐、紧凑**：没有颜色告警和装饰性图表，支持 SSH，也支持用单帧文本或 JSON 快照供脚本使用。

> 产品名是 **isSlow**，命令是 **`isslow`**。核心监视器是可审计的 PowerShell 脚本；Windows 支持 Windows PowerShell 5.1 / PowerShell 7，Linux 需要 PowerShell 7。

## 安装

### Windows

Windows 10 1709+ / Windows 11，PowerShell 5.1 或 PowerShell 7。标准安装不需要管理员权限。

```powershell
irm https://raw.githubusercontent.com/hyqzz/isSlow/main/install.ps1 | iex
```

新开终端后运行：

```powershell
isslow
```

<details>
<summary>Windows 安装细节</summary>

默认安装到 `%LOCALAPPDATA%\Programs\isslow`，只把其中的 `bin\` 加入用户 PATH。如果找不到命令，请新开终端，或直接运行 `%LOCALAPPDATA%\Programs\isslow\bin\isslow.cmd`。

Scoop：

```powershell
scoop bucket add hyqzz https://github.com/hyqzz/scoop-bucket
scoop install isslow
```

更新：`scoop update isslow`。

手动安装：从 [Releases](https://github.com/hyqzz/isSlow/releases) 下载 `isslow-v*.zip`，解压后运行 `isslow.cmd`。核对 Release 公布的 SHA256：

```powershell
Get-FileHash isslow-v*.zip -Algorithm SHA256
```

卸载：

```powershell
irm https://raw.githubusercontent.com/hyqzz/isSlow/main/uninstall.ps1 | iex
```

</details>

### Linux

需要 Linux、PowerShell 7（`pwsh`）以及 `curl` 或 `wget`。

```bash
curl -fsSL https://raw.githubusercontent.com/hyqzz/isSlow/main/install.sh | sh
```

如果尚未安装 PowerShell，可以让安装器下载并校验便携运行时：

```bash
curl -fsSL https://raw.githubusercontent.com/hyqzz/isSlow/main/install.sh | sh -s -- --with-pwsh
```

然后运行：

```bash
isslow
```

<details>
<summary>Linux 安装细节</summary>

默认应用目录为 `${XDG_DATA_HOME:-$HOME/.local/share}/isslow`，命令链接到 `${XDG_BIN_HOME:-$HOME/.local/bin}`；必要时请把该目录加入 PATH。

Linux Homebrew：

```bash
brew install hyqzz/tap/isslow
```

更新：`brew update && brew upgrade isslow`。

手动安装：从 [Releases](https://github.com/hyqzz/isSlow/releases) 下载 Linux `isslow-v*-linux-x86_64.tar.gz`，核对 SHA256，解压后在 PowerShell 7 可用的情况下运行包内 `isslow` 启动器。

卸载默认目录安装：

```bash
curl -fsSL https://raw.githubusercontent.com/hyqzz/isSlow/main/uninstall.sh | sh
```

如果使用过 `--add-path` 或手动编辑 `~/.profile`，请手动移除标记的 PATH 块。自定义路径可使用 `--install-dir` 和 `--bin-dir`，详见 `install.sh -h` 与 `uninstall.sh -h`。

</details>

> 如需先审阅安装脚本，也可以从 Releases 下载压缩包并核对 SHA256。

## 它能帮助你对照什么

| 看到的组合 | 可能的含义 |
|---|---|
| 高负载，频率接近预期范围 | 任务本身较重；如果吞吐仍低，继续检查其他资源和具体进程。 |
| 高负载、异常低频，同时温度较高 | 检查散热、功耗限制和当前工作负载。 |
| 高负载、频率偏低，但温度正常 | 检查电源策略、调度、驱动、配额和虚拟化环境。 |
| 提交量或显存压力较高 | 内存压力可能影响分页、分配或吞吐。 |

isSlow 把这些信号放在一起，帮助你决定下一步检查什么；它和性能分析器、基准测试及硬件传感器工具是互补关系。

## 功能

- **默认清晰** — 不依赖颜色告警，通过位置、标签和对齐的列组织信息。
- **Windows 与 Linux 相同界面** — 相同的每核区域、汇总、进程表、按键、`-Once` 输出和带版本的 JSON schema。
- **进程上下文** — 在平台支持时显示 CPU、内存、优先级、GPU 和显存；支持 `N`/`I`/`P`/`C`/`G`/`M`/`V` 排序。
- **终端与 SSH 友好** — 备用屏幕、窗口缩放、全高度进程表，最低支持 20 列布局。
- **可脚本化** — `isslow -Once` 输出文本，`isslow -Json` 供脚本、CI 和自动化使用，并包含明确的 `platform` 字段。

## 平台支持

<details>
<summary>Windows 与 Linux 数据来源</summary>

| 能力 | Windows | Linux |
|---|---|---|
| 总体与每核 CPU | PDH；Windows 11 24H2+ 任务管理器时间口径 | `/proc/stat` 时间差 |
| 当前核心频率 | PDH；E 核估算标 `~` | `cpufreq`，再回退 `/proc/cpuinfo` |
| 汇总 CPU Speed | 任务管理器 `_Total` 性能 × 基频 | 平均当前核心频率 |
| 混合拓扑 | Windows 拓扑 | `cpu_core`/`cpu_atom`，并提供容量与频率回退 |
| CPU 温度 | 可用时 LHM，否则显示标注的 ACPI 区域温度 | hwmon / thermal |
| NVIDIA GPU | `nvidia-smi` + WDDM | `nvidia-smi` |
| AMD / Intel GPU | WDDM 使用率与进程数据；扩展汇总时钟/温度/功耗需要 NVIDIA | 驱动提供的 sysfs/hwmon；支持的 DRM `fdinfo` |
| 进程内存 | 工作集（私有 + 共享） | RSS |
| 内存与提交量 | Windows 内存和页面文件计数器 | `/proc/meminfo`，含 `Committed_AS` 和 `CommitLimit` |
| 终端渲染 | Win32 控制台 | ANSI 终端 |

不可用的传感器会显示为不可用，JSON 在适当字段返回 `null`。WSL、虚拟机和容器可能无法暴露物理主机的完整数据。

</details>

## 使用

```bash
isslow                    # 实时界面，默认 1000ms
isslow -Interval 500      # 每 500ms 刷新
isslow -Once              # 输出一帧纯文本
isslow -Json              # 输出一次 JSON 快照
isslow -Version           # 输出版本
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

<details>
<summary>全部参数</summary>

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

`-NoColor` 和 `-Ascii` 为兼容保留；输出始终是单色 ASCII。完整帮助：`isslow -Help`。

</details>

### JSON

```bash
isslow -Json
```

结构示例；数值仅用于说明 schema，不是性能测试数据：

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

字段名相同，但平台语义不同：Windows 的 `speedMhz` 对齐任务管理器 Speed，Linux 的 `speedMhz` 是平均当前核心频率；进程内存在 Windows 是工作集，在 Linux 是 RSS。

## 什么时候选择其他工具

- **任务管理器**：需要 Windows 自带 GUI 和通用系统视图。
- **HWiNFO**：需要详细的硬件传感器覆盖。
- **htop、btop 或 bottom**：需要丰富的进程管理、树、历史、插件或平台原生工作流。
- **`nvidia-smi`**：需要 NVIDIA 专属控制和脚本接口。

isSlow 聚焦 Windows 与 Linux 上同一块紧凑界面里的负载、频率、温度和进程，尤其适合终端和 SSH 场景。

## 适用场景

- 编译、渲染和转码比预期慢。
- 通过终端或手机 SSH 客户端查看 Windows / Linux 主机。
- 笔记本和小型服务器可能受到功耗或温度限制。
- GPU 和本地 AI 任务需要对照时钟、显存与进程活动。
- 脚本和 CI 需要带明确 `platform` 字段的版本化快照。

## 已知限制

- 支持 Windows 和 Linux，不支持 macOS。
- 传感器可用性取决于硬件、驱动、权限和虚拟化环境；缺失值不会当作 0。
- Windows CPU 封装温度可能需要驱动；HVCI 下可能显示标注的 ACPI 区域温度。
- Windows E 核频率是估算值并标 `~`。
- Windows 扩展 GPU 时钟、温度和功耗需要 NVIDIA；Linux AMD/Intel 数据取决于驱动暴露的 sysfs/hwmon 和 DRM 接口。
- WSL、虚拟机和容器可能无法代表物理主机。
- 请结合实际系统上下文使用界面数值；单次快照不是完整性能分析。
- isSlow 与 [pretix/slowtop](https://github.com/pretix/slowtop)（PostgreSQL 慢查询工具）无关。

## 安全与隐私

- 监视器只读：不修改电源设置、不安装服务、不加载驱动、不发起网络请求。
- 它读取 OS 和驱动计数器，只写缓存、状态或日志。Windows 使用 `%LOCALAPPDATA%\isslow`；Linux 可选日志使用 `${XDG_STATE_HOME:-$HOME/.local/state}/isslow`。
- 安装器需要联网下载文件，只把文件复制到文档说明的用户目录，并进行文档说明的 PATH/运行时设置。
- Release 提供压缩包和 SHA256；执行远程内容前请先审阅脚本。

详见 [SECURITY.md](SECURITY.md)、[FAQ.md](FAQ.md) 和 [SUPPORT.md](SUPPORT.md)。

## 贡献

欢迎 Issue、硬件报告和 PR。Windows 请运行 `.\tests\isslow.Tests.ps1`，Linux 请运行 `pwsh ./tests/isslow.Tests.ps1`，并检查 20–200 列布局和单色 ASCII 输出。详见 [CONTRIBUTING.md](CONTRIBUTING.md)。

如果 isSlow 帮你节省了时间，欢迎 Star，让更多用户发现它。问题和建议请进入 Issues 或 Discussions。

## 更新日志

完整历史见 [CHANGELOG.md](CHANGELOG.md)，包括 v3.3.0 的 Linux 支持和 v3.3.1 的 Linux Intel GPU/安装器改进。

## License

MIT © 2026 hyqzz · 由 hyqzz 开发 · [ICodeStar](https://icodestar.net/) 开源项目。
