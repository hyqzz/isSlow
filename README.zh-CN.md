# isSlow

**Windows / Linux 终端性能排查工具**

[官方网站](https://icodestar.net/cases/isslow/) · [使用文档](https://hyqzz.github.io/isSlow/zh-CN.html) · [English](README.md)

[![CI](https://github.com/hyqzz/isSlow/actions/workflows/ci.yml/badge.svg)](https://github.com/hyqzz/isSlow/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/hyqzz/isSlow)](https://github.com/hyqzz/isSlow/releases)
[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)

> **任务慢不慢？机器慢不慢？打开 isSlow。**

![isSlow 在终端中同屏展示负载、频率、内存和活动进程](assets/demo.png)

isSlow 帮你看清渲染、编译等计算密集型任务是在正常利用机器性能，还是有资源没有利用起来、有性能没有发挥出来。它把**每核负载与当前频率读数、CPU/GPU 温度、内存、提交量和活动进程**放在同一屏。Windows E 核频率为估算值，标 `~`。

用它发现资源闲置和性能限制，做一次针对性调整，再运行同一项任务对照。最终看完成时间是否缩短、吞吐是否提高。

**Windows / Linux · 本机或 SSH · 一条命令安装 · 无需单独安装依赖**

## 快速开始

### Windows

支持 Windows 10 1709+ / Windows 11，使用系统自带 Windows PowerShell 5.1 或 PowerShell 7，无需另装运行时。标准安装不需要管理员权限。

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

也可以通过 Windows Scoop 渠道安装。手动安装时，从 [Releases](https://github.com/hyqzz/isSlow/releases) 下载 `isslow-v*.zip`，解压后运行 `isslow.cmd`。核对 Release 公布的 SHA256：

```powershell
Get-FileHash isslow-v*.zip -Algorithm SHA256
```

卸载：

```powershell
irm https://raw.githubusercontent.com/hyqzz/isSlow/main/uninstall.ps1 | iex
```

</details>

### Linux

```bash
curl -fsSL https://raw.githubusercontent.com/hyqzz/isSlow/main/install.sh | sh
```

然后运行：

```bash
isslow
```

系统已有 PowerShell 7（`pwsh`）时，安装器会直接使用；没有时会自动下载并校验便携 PowerShell 7，安装到应用目录。无需单独安装运行时，标准安装也不需要 root。

<details>
<summary>Linux 安装细节</summary>

默认应用目录为 `${XDG_DATA_HOME:-$HOME/.local/share}/isslow`，命令链接到 `${XDG_BIN_HOME:-$HOME/.local/bin}`；必要时请把该目录加入 PATH。上面的在线安装命令使用 `curl`；下载安装脚本后，脚本也支持通过 `wget` 下载文件。

也可以通过 Linux Homebrew 渠道安装。手动安装时，从 [Releases](https://github.com/hyqzz/isSlow/releases) 下载 Linux `isslow-v*-linux-x86_64.tar.gz`，核对 SHA256，解压后运行包内安装器或启动器。

卸载默认目录安装：

```bash
curl -fsSL https://raw.githubusercontent.com/hyqzz/isSlow/main/uninstall.sh | sh
```

如果使用过 `--add-path` 或手动编辑 `~/.profile`，请手动移除标记的 PATH 块。自定义路径可使用 `--install-dir` 和 `--bin-dir`，详见 `install.sh -h` 与 `uninstall.sh -h`。

</details>

> 如需先审阅安装脚本，也可以从 Releases 下载压缩包并核对 SHA256。

## 看清性能损失在哪里

| 看到的组合 | 建议检查 |
|---|---|
| 高负载、频率处于预期范围，实际吞吐也正常 | 任务本身确实繁重；调整系统前先记录完成时间作为对照。 |
| 核心很忙，当前频率读数却异常偏低 | 检查电源策略、进程节流、温度、配额和虚拟化环境。 |
| 负载集中在 E 核，P 核没有充分利用 | 在支持的混合架构系统上检查调度、电源模式和进程策略。 |
| 提交量或显存压力较高 | 检查内存压力是否导致分页、分配受限或吞吐下降。 |

每次只调整一个变量，再运行同一项任务进行对照。CPU 占满本身并不能证明任务完成得更快。

## 功能

- **关键信号放在一起** — 每核负载旁边就是当前频率读数，下方是系统汇总和可排序进程表。
- **Windows 与 Linux 同一套操作** — 相同布局、按键、`-Once` 输出和带版本的 JSON schema，同时明确各平台的指标口径。
- **适合本机与 SSH 终端** — 支持窗口缩放、全高度进程表和最低 20 列布局。
- **运行简单，也便于自动化** — 核心监控不需要第三方 PowerShell 模块、数据库或后台服务；`isslow -Once` 输出单帧文本，`isslow -Json` 供脚本使用。

## 使用

```bash
isslow                    # 实时界面，默认 1000ms
isslow -Interval 500      # 每 500ms 刷新
isslow -Once              # 输出一帧文本
isslow -Json              # 输出一次 JSON 快照
isslow -Version           # 输出版本
```

| 按键 | 操作 |
|---|---|
| `N` `I` `P` `C` `G` `M` `V` | 按名称 / PID / 优先级 / CPU / GPU / 内存 / 显存排序；再次按下切换方向 |
| `↑` `↓` `PgUp` `PgDn` | 滚动或翻页 |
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
| `-GpuInterval <ms>` | 最小 GPU 采样间隔 |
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
| `-Profile` | 把计时诊断写入平台临时目录 |
| `-Version` | 输出版本 |

完整帮助：`isslow -Help`。

</details>

<details>
<summary>平台数据来源与指标口径</summary>

| 能力 | Windows | Linux |
|---|---|---|
| 总体与每核 CPU | PDH；Windows 11 24H2+ 任务管理器时间口径 | `/proc/stat` 时间差 |
| 当前核心频率 | PDH；E 核估算标 `~` | `cpufreq`，再回退 `/proc/cpuinfo` |
| 汇总 CPU Speed | 任务管理器 `_Total` 性能 × 基频 | 平均当前核心频率 |
| 混合拓扑 | Windows 拓扑 | `cpu_core`/`cpu_atom`，并提供容量与频率回退 |
| CPU 温度 | 可用时 LHM，否则显示标注的 ACPI 区域温度 | hwmon / thermal |
| NVIDIA GPU | 汇总用 `nvidia-smi`；进程 `GPU%` 用 WDDM + `pmon`；进程显存用 WDDM | `nvidia-smi` |
| AMD / Intel GPU | WDDM 使用率与进程数据；扩展汇总时钟/温度/功耗目前仅 NVIDIA 提供 | 驱动提供的 sysfs/hwmon；支持的 DRM `fdinfo` |
| 进程内存 | 工作集（私有 + 共享） | RSS |
| 内存与提交量 | Windows 内存和页面文件计数器 | `/proc/meminfo`，含 `Committed_AS` 和 `CommitLimit` |
| 终端渲染 | Win32 控制台 | ANSI 终端 |

不可用的传感器会显示为不可用，JSON 在适当字段返回 `null`。Windows 上 NVIDIA 的汇总值（使用率、时钟、温度、功耗、显存）只从 `nvidia-smi` 读取；AMD、Intel 及其他 WDDM 适配器的汇总使用率取 WDDM 最忙引擎（同一引擎先汇总各进程），显存来自 WDDM 适配器计数器；专用显存池很小的核显显示共享 GPU 显存。进程 `GPU%` 取 WDDM 引擎利用率与 `nvidia-smi pmon` SM 利用率中的较大值；进程显存来自 WDDM，因为 `nvidia-smi` 在 Windows 不提供该值。检测到的每一块显卡都会单独列出：多显卡时各占 `GPU1`/`VRAM1`、`GPU2`/`VRAM2` 等行，JSON 同时提供主 `gpu` 对象和 `gpus` 数组。WSL、虚拟机和容器可能无法暴露物理主机的完整数据。

</details>

<details>
<summary>JSON 快照示例</summary>

```json
{
  "schema": "isslow.snapshot.v1",
  "name": "isSlow",
  "version": "3.3.4",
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

数值仅用于说明 schema，不是性能测试数据。Windows 的 `speedMhz` 对齐任务管理器 Speed，Linux 的 `speedMhz` 是平均当前核心频率；进程内存在 Windows 是工作集，在 Linux 是 RSS。

</details>

## 项目起源

我通过 SSH 连接到一台机器，在 AI TUI 编程工具里做视频渲染。任务运行后，我想确认渲染到底快不快，却找不到一个适合当时工作流、能把渲染进程、每核负载、当前频率和温度放在一起看的 TUI 工具，于是写了 isSlow。

[阅读渲染与性能排查故事](https://hyqzz.github.io/isSlow/case-ssh-rendering.zh-CN.html)。

## 已知限制、安全与隐私

- 支持平台：Windows 和 Linux。传感器可用性因硬件、驱动、权限和虚拟化环境而异，缺失值保持不可用。Windows E 核频率为估算值，标 `~`；扩展 GPU 时钟、温度和功耗仅 NVIDIA 提供。
- 将快照与完成时间或吞吐结合使用；它提供排查证据，不自动给出根因分析。
- 安全、写入的文件以及安装器网络/PATH 行为见 [SECURITY.md](SECURITY.md)。

详见 [FAQ](FAQ.md) 和 [SUPPORT.md](SUPPORT.md)。

## 贡献与许可证

欢迎 Issue、硬件报告和 PR。详见 [CONTRIBUTING.md](CONTRIBUTING.md) 和 [CHANGELOG.md](CHANGELOG.md)。

MIT © 2026 hyqzz · [ICodeStar](https://icodestar.net/) 开源项目。
