# 慢吗? (isSlow)

[English](README.md) · 中文

[![CI](https://github.com/hyqzz/isSlow/actions/workflows/ci.yml/badge.svg)](https://github.com/hyqzz/isSlow/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/hyqzz/isSlow)](https://github.com/hyqzz/isSlow/releases)
[![Downloads](https://img.shields.io/github/downloads/hyqzz/isSlow/total)](https://github.com/hyqzz/isSlow/releases)
[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-5391FE)](#)
[![Windows](https://img.shields.io/badge/Windows-10%20%2F%2011-0078D4)](#)
[![Website](https://img.shields.io/badge/website-hyqzz.github.io%2FisSlow-58a6ff)](https://hyqzz.github.io/isSlow/)

> **Task Manager tells you it's busy. isSlow tells you it's slow.**
>
> 任务管理器告诉你「很忙」，isSlow 告诉你「为什么慢」。

![isSlow 演示：热/功耗限制 vs 健康满载](assets/demo.gif)

一个零依赖的 Windows 终端系统监视器：把**每逻辑处理器频率、CPU/GPU 时钟、温度、显存、提交量和进程表**放在同一屏，专门回答一个问题——**这台机器/这个任务，是任务重，还是被限流了？**

单 PowerShell 脚本，不需要 Python、驱动、管理员，也不需要安装服务；本机终端、Windows Terminal、SSH、手机 Termux 都能用。

> **isSlow** 是产品名；命令是 **`isslow`**。文件名、路径、URL 和 Release 资产使用小写，保证跨平台稳定。

如果它帮你省了时间，欢迎 Star，让更多 Windows 用户看到。

## 目录

- [30 秒判断](#30-秒判断)
- [为什么需要它](#为什么需要它)
- [功能](#功能)
- [安装](#安装)
- [使用](#使用)
- [界面](#界面)
- [与其它工具对比](#与其它工具对比)
- [适用场景](#适用场景)
- [已知限制](#已知限制)
- [FAQ](#faq)
- [安全与隐私](#安全与隐私)
- [Roadmap](#roadmap)
- [贡献](#贡献)
- [更新日志](#更新日志)
- [License](#license)

## 3.2.2 更新

- 删除宽屏 CPU 行尾部看起来像噪声的 `. : - = + * # @` 火花线。
- 进程范围 `1-x/y` 固定右对齐在按键帮助第 1 行；按键放不下时自动换行。
- 指标对齐任务管理器：CPU 时间使用率、Task Manager Speed、WDDM GPU/显存、最忙引擎进程 GPU%、进程工作集。
- 完整历史见 [CHANGELOG.md](CHANGELOG.md)。

---

## 30 秒判断

| 你看到 | 说明 |
|---|---|
| `CPU 96% 1.10 GHz Max 4.80 GHz 96C` | 不是单纯忙，是被**功耗/温度限制**了 |
| `CPU 94% 4.42 GHz Max 4.80 GHz 68C` | 正常满载，任务只是重 |
| `GPU 99% 210 MHz Max 3105 MHz` | GPU 没跑到该有的时钟，检查驱动/功耗墙 |
| `COMMIT 95%` | 提交量接近上限，系统开始吃页面文件 |
| 每个逻辑处理器（例如本机 `P0..P15` / `E0..E7`）一列 | 列优先排列，方便纵向比较；P0–P15 是 8 个 P 核的 16 个逻辑线程，不同机型的数量不同 |

正常满载与降频的对比：

![isSlow 终端界面：CPU 高占用、高频率、温度正常，属于健康满载](assets/demo-healthy.png)

---

## 为什么需要它

任务管理器只告诉你 CPU 90%。但在编译、渲染、转码、跑本地大模型时，真正的问题是：

- **90% + 4.6 GHz + 70°C**：任务确实重，机器正常。
- **90% + 1.1 GHz + 96°C**：任务不重，是机器被热/功耗墙压住了。
- **90% + 1.1 GHz + 60°C**：可能是功耗墙、驱动、电源策略或调度问题。

只看占用率，这三种情况长得一模一样。isSlow 把**频率和温度**放在占用率旁边，让你一眼区分。

---

## 功能

- **每逻辑处理器使用率 + 当前频率**：P/E 标签数量随 CPU 拓扑变化（本机示例为 8P+8E，P0–P15 是 P 核的 16 个逻辑线程）；E 核始终用 EBase/`-ECoreBaseMHz` 估算并标 `~`。
- **CPU Speed（任务管理器口径）/ 最大睿频 / 温度**：最大睿频来自内置 253 个 Intel/AMD 型号库，也可 `-MaxTurboMHz` 覆盖。
- **GPU**：使用率/专用显存来自 WDDM（Task Manager 口径）；当前/最大核心频率、温度、功耗、显存频率来自 `nvidia-smi`。
- **每进程 GPU% 与显存**：GPU% 取 WDDM 最忙引擎（Task Manager 口径），VRAM 为专用显存。
- **进程表**：CPU%、工作集（私有+共享）、优先级、GPU%、VRAM；N/I/P/C/G/M/V 排序，方向切换，Up/Down、PgUp/PgDn、Home/End 滚动。
- **10 格进度条**：每逻辑处理器和汇总统一 10 格，窄屏也有紧凑布局。
- **汇总列对齐**：CPU Speed/GPU 当前频率贴近使用量，最大频率带 `Max` 标签放在下一列首位。
- **进程名带 `.exe` 后缀**：`chrome.exe`、`ffmpeg.exe`；`IDLE`、`System` 等系统伪进程保持原样。
- **备用屏幕渲染**：滚轮不会把整屏推走，只有进程表随按键滚动，退出恢复原终端。
- **全高度填充**：进程表填满窗口，不会只显示一半。
- **JSON 输出**：`isslow -Json` 给脚本、CI、AI agent 使用。
- **只读、无网络、无遥测**：不修改系统状态，不上传数据。
- **SSH/手机友好**：直写 Win32 控制台缓冲区，不依赖 ANSI/字体宽度。

---

## 安装

### 一行安装（推荐）

```powershell
irm https://raw.githubusercontent.com/hyqzz/isSlow/main/install.ps1 | iex
```

新开一个终端，输入：

```powershell
isslow
```

如果提示找不到 `isslow`，请新开终端让 PATH 生效；也可以直接运行 `%LOCALAPPDATA%\Programs\isslow\bin\isslow.cmd`。

默认安装到 `%LOCALAPPDATA%\Programs\isslow`：命令在 `bin\`，脚本和数据在 `lib\`，只有 `bin\` 会加入用户 PATH。

### Scoop

```powershell
scoop bucket add hyqzz https://github.com/hyqzz/scoop-bucket
scoop install isslow
```

更新：`scoop update isslow`。

### 手动安装

1. 从 [Releases](https://github.com/hyqzz/isSlow/releases) 下载 `isslow-v*.zip`。
2. 解压到任意目录。
3. 运行 `isslow.cmd`，或把目录加入 PATH 后运行 `isslow`。
4. 校验 SHA256：`Get-FileHash isslow-v*.zip -Algorithm SHA256`。

### 要求

- Windows 10 1709+ / Windows 11
- PowerShell 5.1 或 PowerShell 7
- 不需要管理员；NVIDIA GPU 时钟/温度需要 `nvidia-smi`（驱动自带）

### 卸载

```powershell
irm https://raw.githubusercontent.com/hyqzz/isSlow/main/uninstall.ps1 | iex
```

---

## 使用

```powershell
isslow                 # 实时刷新，默认 1000ms
isslow -Interval 500   # 500ms 刷新
isslow -Once           # 输出一帧，适合管道/日志
isslow -Json           # 输出一帧 JSON，适合脚本/CI/AI agent
isslow -Version        # 版本
```

### 按键

| 按键 | 作用 |
|---|---|
| `N` `I` `P` `C` `G` `M` `V` | 按 名称 / PID / 优先级 / CPU / GPU / 内存 / 显存 排序；同键再按切换升降序 |
| `↑` `↓` | 逐行滚动（只滚动进程表） |
| `PgUp` `PgDn` | 翻页 |
| `Home` `End` | 跳到开头 / 结尾 |
| `空格` | 暂停 / 继续 |
| `q` / `Esc` | 退出 |

### 参数

| 参数 | 说明 |
|---|---|
| `-Interval <ms>` | 刷新间隔，默认 1000，最小 100 |
| `-Once` | 输出一帧纯文本后退出 |
| `-Json` | 输出一帧 JSON 后退出 |
| `-Duration <sec>` | 运行 N 秒后退出 |
| `-Cols <n>` / `-Rows <n>` | 覆盖宽高（调试/截图） |
| `-Sort name\|pid\|prio\|cpu\|gpu\|mem\|vram` | 初始排序 |
| `-Ascending` | 升序 |
| `-MaxTurboMHz <m>` | 覆盖 CPU 最大睿频 |
| `-ECoreBaseMHz <m>` | E 核基准频率覆盖 |
| `-NoHybrid` | 全部按 P 核显示 |
| `-NoLhm` | 跳过 LibreHardwareMonitor 探测 |
| `-Log` | 写入诊断日志 `%LOCALAPPDATA%\isslow\isslow.log` |
| `-Version` | 版本 |

完整帮助：`isslow -Help`。

### JSON 示例

```powershell
isslow -Json | ConvertFrom-Json
```

结构（节选）：

```json
{
  "schema": "isslow.snapshot.v1",
  "name": "isSlow",
  "version": "3.2.2",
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
      { "label": "P0", "usagePercent": 51.2, "mhz": 4100, "estimated": false }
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
    "memoryTotalMB": 8188
  },
  "memory": { "usedGB": 14.4, "totalGB": 31.7, "percent": 45.4, "ramType": "DDR5", "ramSpeed": 5400 },
  "commit": { "usedGB": 34.5, "totalGB": 36.5, "percent": 94.5 },
  "processes": [
    { "name": "ffmpeg.exe", "pid": 5180, "priority": "NORM", "cpuPercent": 88.4, "memoryMB": 640, "gpuPercent": 99, "vramMB": 6963 }
  ]
}
```

---

## 界面

```
顶栏   CPU 型号 + GPU 型号 + 核心/线程 + 时间 + 进程范围
（空行）
每逻辑处理器（最上面，标签随拓扑变化；本机为 P0–P15 / E0–E7，竖排：从上到下，再从左到右）
汇总   CPU / GPU / VRAM / MEM / COMMIT：标签、条、百分比、主值、附加信息逐列对齐
       CPU    Speed（任务管理器口径）   最大频率   温度
       GPU    当前核心频率   最大频率   温度   功耗
       VRAM   使用量 / 总量   当前/最大显存频率
       MEM    使用量 / 总量   DDR5-5400
       COMMIT 提交量 / 上限
进程表 NAME PID PRIO CPU% MEM GPU% VRAM（窄屏按优先级逐列减少，NAME/PID/CPU% 始终保留）
```

窄屏下汇总也会省略放不下的次要字段（如 GPU 功耗/显存频率）；表格列按宽度逐级降级，不会把数值从中间截断。

进程范围（如 `1-10/410`）固定在按键帮助第 1 行最右端；按键信息放不下时自动换到后续行。

### 数据口径

- CPU 使用率与进程 CPU 采用 Windows 11 24H2+ Task Manager 同口径：CPU 时间 /（经过时间 × 逻辑处理器数）；旧版 Task Manager 的 `Processor Utility` 口径不同。
- 汇总 CPU Speed = `_Total % Processor Performance × 基频`，对齐 Task Manager 的 Speed；每逻辑处理器频率是另一项数据，混合 CPU 上 Speed 会高于所有逻辑处理器的算术平均。
- 频率 = `% Processor Performance × 基准频率`；P 核/非混合优先取 PDH 每实例 `Processor Frequency`，E 核始终用 `EBase`（默认 0.75×P 基频或 `-ECoreBaseMHz`）估算并标 `~`。
- 进程 CPU% 是占整机比例；`MEM` 是工作集（私有 + 共享），这是项目既定口径，和 Task Manager Processes 默认的私有工作集列会不同。
- 每进程 GPU% 取 WDDM 各引擎中的最忙引擎（Task Manager 口径）；VRAM 为 WDDM 专用显存。
- GPU 使用率/专用显存来自 WDDM（Task Manager 口径）；GPU 时钟/温度/功耗来自 `nvidia-smi`（多卡时取第一块 NVIDIA GPU）。
- CPU 温度优先 LHM（如可用），否则 ACPI 区域温度。
- 最大睿频来自 `cpu-turbo.json`（Notebookcheck 数据，已用 Intel ARK 抽检）。
- 任务管理器没有对应项的数据（CPU 温度、每逻辑处理器频率、GPU 时钟/功耗/显存频率）保留为扩展指标，不冒充 Task Manager 字段。

---

## 与其它工具对比

| | 任务管理器 | HWiNFO | nvidia-smi | isSlow |
|---|---|---|---|---|
| 终端 / SSH | ❌ | ❌ | ✅（仅 GPU） | ✅ |
| 免安装 / 免管理员 | 内置 | 需安装 | 需驱动 | ✅ 单脚本 |
| 逻辑处理器频率 | ❌ | ✅ | ❌ | ✅ |
| CPU 温度 | ❌ | ✅（驱动） | ❌ | ✅（LHM/ACPI） |
| GPU 时钟/温度 | 有限 | ✅ | ✅ | ✅（NVIDIA） |
| 进程表 | ✅ | ❌ | ❌ | ✅ |
| JSON 输出 | ❌ | ❌ | 有限 | ✅ |

不是替代 HWiNFO 的深度传感器；isSlow 的定位是**终端里最快看清“慢不慢”**，尤其是在 SSH/手机上。

### 与终端监控器对比

`pstop`、`wttop`、`htop-win`、`rstop`、`rtop` 等都是很好的 htop 风格监控器；需要丰富进程管理、树形视图、颜色或历史图时优先选它们。isSlow 刻意保持聚焦：Task Manager 口径的 CPU/GPU 使用率、时钟、温度/降频、混合 P/E、零依赖、SSH/手机和 JSON。两者可以并用。

---

## 适用场景

- 编译、渲染、转码时判断是任务重还是降频。
- 跑 Ollama / LM Studio / 本地大模型时观察 GPU 时钟、温度、功耗。
- 笔记本/游戏本/Windows 掌机怀疑热墙、功耗墙。
- 通过 SSH/手机看 Windows 机器，不想开 RDP。
- 脚本/CI/AI agent 通过 `-Json` 读取快照。

---

## 已知限制

- **Windows only**：当前实现依赖 PDH/Win32。
- **CPU 封装温度**需要内核驱动；HVCI 开启时读不到，只能显示 ACPI 区域温度（会标注来源）。
- **E 核频率是估算**（标 `~`）。
- **GPU 时钟/温度/功耗目前只完整支持 NVIDIA**；AMD/Intel 的每进程 GPU/VRAM 仍可用，但汇总时钟/温度可能显示 `--`。
- 最大睿频是静态型号库；未知型号显示 `--`，可用 `-MaxTurboMHz` 覆盖。
- 进程名显示为 `.exe` 形式；`IDLE`、`System` 等系统伪进程不带后缀。
- `isSlow` 与 [pretix/slowtop](https://github.com/pretix/slowtop)（PostgreSQL 慢查询工具）无关。

---

## FAQ

**它安全吗？**
只读。不修改系统状态、不装服务、不加载驱动、不联网、不收集遥测；只写 `%LOCALAPPDATA%\isslow` 的缓存/日志。

**需要管理员吗？**
不需要。NVIDIA 时钟/温度通过 `nvidia-smi` 读取，也不需要管理员。

**为什么 CPU 温度显示 ACPI？**
HVCI/驱动限制下读不到封装温度；ACPI 区域温度不是封装温度，界面会标注。关闭内存完整性并允许 LHM 后可能读到封装温度。

**为什么不支持 AMD/Intel GPU 时钟？**
目前依赖 `nvidia-smi`；AMD/Intel 在 Windows 缺少统一免安装 CLI，正在调研。

**为什么进程名带 `.exe`？**
和任务管理器/资源管理器一致，便于识别；系统伪进程保持原名。

**和 pretix/slowtop 是同一个吗？**
不是。那是 PostgreSQL 慢查询分析工具；isSlow 是 Windows 系统监视器。

**为什么用 PowerShell？**
零依赖、系统自带、便于审计和二次修改；`.cmd` 启动器会绕过执行策略。

---

## 安全与隐私

- 监视器本身不发起网络请求。
- 只读系统计数器；不修改注册表、服务、驱动。
- 安装器只把文件复制到 `%LOCALAPPDATA%\Programs\isslow`，并只把其 `bin\` 加入用户 PATH。
- 建议从 Release 下载并校验 SHA256；`irm | iex` 只用于安装脚本，运行前可先下载审阅。

---

## Roadmap

- `-Check` / 阈值退出码，便于 CI 和散热验证
- AMD / Intel GPU 时钟、温度
- Linux / macOS 适配
- 历史数据、告警、导出 CSV
- 更多语言/本地化

见 [ROADMAP.md](ROADMAP.md)。

---

## 贡献

欢迎 Issue / PR。提交前请运行：

```powershell
.\tests\isslow.Tests.ps1
```

并确认 PowerShell 5.1 / 7、20–200 列布局、ASCII 输出正常。详见 [CONTRIBUTING.md](CONTRIBUTING.md)。

如果这个工具帮你省了时间，欢迎 Star；问题和建议请开 Issue 或 Discussion。

## 更新日志

见 [CHANGELOG.md](CHANGELOG.md)。

## License

MIT © 2026 hyqzz · [iCodeStar](https://icodestar.net) 项目
