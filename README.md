# 慢吗? (slowtop)

[English](README.en.md)

> **SLOWTOP** — a zero-dependency Windows system monitor that answers one question: **is it slow?**
> Per-core clocks, GPU clocks, temperatures, VRAM and processes in one terminal screen — even over SSH.

[![Windows](https://img.shields.io/badge/Windows-10%20%2F%2011-0078D4)](#)
[![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-5391FE)](#)
[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![Release](https://img.shields.io/github/v/release/hyqzz/slowtop)](https://github.com/hyqzz/slowtop/releases)
[![CI](https://github.com/hyqzz/slowtop/actions/workflows/ci.yml/badge.svg)](https://github.com/hyqzz/slowtop/actions/workflows/ci.yml)

![SLOWTOP - why is it slow](assets/demo-slow.svg)

**利用率告诉你「忙不忙」，频率和温度告诉你「为什么慢」。**

任务管理器只能看到 CPU 90%。slowtop 还能看到它是在 4.6 GHz 正常跑，还是被压到 1.1 GHz、96°C——后者不是任务重，而是被限制了。

---

## 30 秒安装

```powershell
irm https://raw.githubusercontent.com/hyqzz/slowtop/main/install.ps1 | iex
```

新开一个终端，输入：

```powershell
slowtop
```

如果提示找不到 `slowtop`，请新开一个终端让 PATH 生效；也可以直接运行安装目录下的 `slowtop.cmd`（它会绕过 PowerShell 执行策略）。

也可以下载 Release 里的 zip 手动解压，目录加入 PATH 即可。卸载：`uninstall.ps1`。

---

## 3 秒读懂

| 你看到的 | 说明 |
|---|---|
| `CPU 96% @ 1.10 GHz · Max 4.80 GHz · 96°C` | 不是单纯忙，是被**功耗/温度限制**了 |
| `CPU 94% @ 4.42 GHz · Max 4.80 GHz · 68°C` | 正常满载，任务只是重 |
| `GPU 99% @ 210 MHz · Max 3105 MHz` | 显卡没跑到该有的时钟，检查驱动/功耗墙 |
| `COMMIT 95%` | 提交量接近上限，系统开始吃页面文件 |
| 每核网格 | 从上到下、从左到右竖排；百分比条统一 10 格 |

正常满载与降频的对比：

![SLOWTOP - healthy](assets/demo-healthy.svg)

---

## 它为什么不一样

- **零依赖**：单个 `.ps1`，不需要安装 Python、驱动或内核组件，不要求管理员。
- **每核频率 + 最大睿频**：P/E 核分别标注，E 核估算值用 `~` 标出。
- **GPU 时钟/温度/显存/功耗**：NVIDIA 免管理员读取（`nvidia-smi`）。
- **每进程 GPU% 与显存**：基于 WDDM 计数器，和任务管理器同源。
- **终端/SSH 友好**：直写 Win32 控制台缓冲区，不依赖 ANSI/字体宽度；手机 Termux SSH 也能看。
- **全高度渲染**：进程表填满窗口，不会只显示一半。
- **整屏不滚走**：使用终端备用屏幕，滚轮/向上滚动不会把标题推走；只有进程表随按键滚动，退出后恢复原来的终端内容。
- **空闲进程**：仿任务管理器显示 `IDLE`，参与排序。
- **睿频型号库**：内置 253 个 Intel/AMD 主流型号，未收录显示 `--`。

---

## 界面与缩写

```
顶栏   CPU 型号 + GPU 型号 + 核心/线程 + 时间 + 进程范围
（空行）
每核（最上面，竖排：从上到下，再从左到右）
汇总   CPU / GPU / VRAM / MEM / COMMIT：标签、条、百分比、主值、附加信息逐列对齐
       CPU    当前频率   最大频率   温度
       GPU    当前核心频率   最大频率   温度   功耗
       VRAM   使用量 / 总量   当前/最大显存频率
       MEM    使用量 / 总量   DDR5-5400
       COMMIT 提交量 / 上限
进程表 NAME PID PRIO CPU% MEM GPU% VRAM
```

| 缩写 | 含义 |
|---|---|
| `CPU` / `GPU` | 处理器 / 显卡 |
| `VRAM` | 显存 |
| `MEM` | 物理内存（工作集） |
| `COMMIT` | 提交量（虚拟内存压力） |
| `PRIO` | 基础优先级：`RT` `HIGH` `ABOVE` `NORM` `BELOW` `IDLE` |
| `IDLE` | 空闲进程（PID 0） |
| `SORT` / `SCROLL` / `PAUSE` / `QUIT` | 排序 / 滚动 / 暂停 / 退出 |

## 按键

| 按键 | 作用 |
|---|---|
| `N` `I` `P` `C` `G` `M` `V` | 按 名称 / PID / 优先级 / CPU / GPU / 内存 / 显存 排序，同键再按切换升降序 |
| `↑` `↓` | 逐行滚动 |
| `PgUp` `PgDn` | 翻页 |
| `Home` `End` | 跳到开头 / 结尾 |
| `空格` | 暂停 / 继续 |
| `q` / `Esc` | 退出 |

命令行参数：`-Interval`（毫秒）、`-Once`（一帧）、`-Sort`、`-Ascending`、`-Cols`、`-Rows`、`-MaxTurboMHz`、`-Log` 等，见 `slowtop -Help`。

---

## 数据口径与限制

- 每核使用率/频率来自 PDH，与任务管理器同源。
- 最大睿频来自 `cpu-turbo.json`（Notebookcheck 数据，已用 Intel ARK 抽检）；未收录显示 `--`。
- E 核频率为估算（标 `~`）。
- 进程 CPU% 是占整机比例；`MEM` 是工作集（专用 + 共享）。
- NVIDIA GPU 时钟/温度/显存/功耗来自 `nvidia-smi`；无 NVIDIA 驱动时 GPU 汇总降级，但每进程 GPU/显存仍可用。
- CPU 封装温度需要内核驱动；HVCI 开启时读取不到，只能显示 ACPI 区域温度（会明确标注来源）。
- 支持 Windows 10 1709+ / Windows 11，PowerShell 5.1 / 7。

## 卸载

```powershell
irm https://raw.githubusercontent.com/hyqzz/slowtop/main/uninstall.ps1 | iex
```

## 路线图

- AMD / Intel GPU 时钟与温度
- Linux / macOS 适配（同一界面与诊断语义）
- JSON 输出，方便脚本与 AI agent 调用
- 轻量诊断提示（高占用 + 低频率 → 限流）

## 贡献

欢迎 Issue / PR。请先看 [CONTRIBUTING.md](CONTRIBUTING.md)。

## License

MIT © 2026 hyqzz
