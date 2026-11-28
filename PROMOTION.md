# isSlow 推广操作手册

这份文档只包含 **仓库外部、需要人工操作** 的事项。仓库内能自动化的部分已经完成：

- 英文默认 README + `README.zh-CN.md`
- 当前 UI 的演示 PNG / GIF / 社交预览图
- `docs/` GitHub Pages 落地页，已上线：<https://hyqzz.github.io/isSlow/>
- 仓库 homepage 已指向落地页
- 最近三个 Release 已补写说明
- 仓库 description/topics 已优化
- Release workflow 已改为从 CHANGELOG 生成说明

以下是剩余的人工步骤，按优先级执行。

---

## 0. 今天必须做的 4 件事

### 0.1 上传 GitHub 社交预览

文件：`assets/social-preview.png`（1280×640，已更新到当前 3.2.2 UI）

1. 打开 <https://github.com/hyqzz/isSlow/settings>
2. 找到 **Social preview**
3. 点击 **Edit** → **Upload an image**
4. 上传 `assets/social-preview.png`
5. 保存

验收：GraphQL 查询 `usesCustomOpenGraphImage` 应为 `true`；在 Slack/X/微信里粘贴仓库链接应显示新图。

### 0.2 Pin 仓库到个人 Profile

1. 打开 <https://github.com/hyqzz>
2. 右侧 **Pinned** → **Customize your pins**
3. 勾选 `hyqzz/isSlow`，保存
4. 建议同时 pin `hyqzz/scoop-bucket`（可选）

验收：Profile 首屏能看到 isSlow。

### 0.3 Pin 欢迎 Discussion

1. 打开 <https://github.com/hyqzz/isSlow/discussions/1>
2. 右上角 `...` → **Pin discussion**
3. 保存

验收：Discussions 列表顶部有 “Welcome to isSlow — start here”。

### 0.4 检查落地页

- <https://hyqzz.github.io/isSlow/> 返回 200
- Hero GIF 能循环播放
- “Install in one line” 和 “Star on GitHub” 可点击
- 手机宽度下无横向滚动

---

## 1. 发布/Release 运营

### 1.1 未来发版

Release workflow 已改为读取 `CHANGELOG.md`：

1. 在 `CHANGELOG.md` 顶部新增 `## vX.Y.Z - YYYY-MM-DD`
2. 写 Highlights / Fixed / Changed
3. `git tag -a vX.Y.Z -m "isSlow vX.Y.Z"` + `git push origin vX.Y.Z`
4. workflow 会自动把该段 + Install + Checksum 写入 Release

如果自动说明仍不理想，用：

```powershell
gh release edit vX.Y.Z --notes-file .\release-notes.md
```

### 1.2 每个 Release 建议结构

```markdown
## isSlow vX.Y.Z

### Highlights
- ...

### Fixed
- ...

### Install
（一行安装 + Scoop）

### Checksum
（zip SHA256）

### Known limitations
（可选）
```

不要只留 “Full Changelog”。

---

## 2. winget 发布（最高优先级的剩余分发渠道）

当前 `winget search islow` 没有包。建议用官方 `wingetcreate` 生成，而不是手写 manifest。

### 2.1 安装工具

```powershell
winget install Microsoft.WingetCreate
wingetcreate --version
```

### 2.2 生成 manifest

```powershell
wingetcreate new https://github.com/hyqzz/isSlow/releases/download/v3.2.2/isslow-v3.2.2.zip
```

按提示填写：

- PackageIdentifier：`hyqzz.isSlow`
- PackageName：`isSlow`
- Publisher：`hyqzz`
- License：`MIT`
- ShortDescription：`Task Manager alternative for the Windows terminal: CPU/GPU clocks, temperatures, throttling, VRAM and processes.`
- InstallerType：`zip`
- NestedInstallerType：`portable`
- NestedInstallerFile：`isslow.cmd`
- PortableCommandAlias：`isslow`
- Architecture：`x64`
- InstallerSha256：`181965ae989a5fc6eaa9608c129a4b57b8f5eb17c28a43b4d999f0a4355f21a4`

### 2.3 本地验证

```powershell
winget validate .\manifests\h\hyqzz\isSlow\3.2.2
winget install --manifest .\manifests\h\hyqzz\isSlow\3.2.2
isslow -Version
winget uninstall hyqzz.isSlow
```

### 2.4 提交 PR

1. Fork <https://github.com/microsoft/winget-pkgs>
2. 把 manifest 放到：
   `manifests/h/hyqzz/isSlow/3.2.2/`
3. 提交 PR，标题：
   `New package: hyqzz.isSlow version 3.2.2`
4. 等待 Microsoft 社区审核；按评论修正

验收：`winget search islow` 能找到；`winget install hyqzz.isSlow` 成功；`isslow -Version` 为 3.2.2。

---

## 3. Chocolatey（可选，第二分发渠道）

如果 winget 已通过，再考虑 Chocolatey。包需要 nuspec、install script、checksum 和 shim。

建议流程：

1. `choco new isslow`
2. 修改 `isslow.nuspec`：id `isslow`，version `3.2.2`，projectUrl、licenseUrl、tags
3. `tools/chocolateyinstall.ps1` 下载 Release zip，校验 SHA256，解压到 `$toolsDir`，创建 `isslow.cmd` shim
4. `choco pack`
5. 在干净 Windows 上 `choco install isslow -s .`
6. 注册 Chocolatey 账号、获取 API key，`choco push`；等待 moderation

不要在未测试的情况下直接 push 到 community repository。

---

## 4. 自定义域名（可选但推荐）

当前落地页已经可用：

`https://hyqzz.github.io/isSlow/`

如果希望品牌更强：

1. 在 DNS 增加：
   - 类型 `CNAME`
   - 名称 `isslow`
   - 值 `hyqzz.github.io`
2. GitHub 仓库 Settings → Pages → Custom domain：`isslow.icodestar.net`
3. 等待 DNS 检查，勾选 **Enforce HTTPS**
4. 更新 repo homepage 为 `https://isslow.icodestar.net/`
5. 在 `docs/CNAME` 写入 `isslow.icodestar.net` 并提交

注意：DNS 生效和证书签发可能需要几分钟到几小时。若 DNSSEC/CAA 配置严格，先检查。

---

## 5. 从 iCodeStar 官网导流

当前 `https://icodestar.net` 没有任何 isSlow 提及。建议：

1. 在官网主导航/案例/开源项目区域增加 “isSlow” 链接
2. 链接到 `https://hyqzz.github.io/isSlow/`（或自定义域名）
3. 加一句：

   > isSlow：用终端快速判断 Windows 是任务重还是被热/功耗限制。MIT 开源。

4. 在官网 sitemap/结构化数据中加入项目页
5. 如果官网有博客，发布一篇中文案例文章并回链 GitHub

验收：`curl https://icodestar.net` 能搜索到 `isSlow`；官网点击可到落地页。

---

## 6. Profile README（可选，低成本导流）

创建仓库 `hyqzz/hyqzz`，在 `README.md` 中放：

```markdown
### Open source

- [isSlow](https://github.com/hyqzz/isSlow) — Task Manager alternative for the Windows terminal. CPU/GPU clocks, temperatures, throttling, VRAM, processes. Zero dependencies.
- [Solar-Wanderer](https://github.com/hyqzz/Solar-Wanderer) — ...
```

并 pin `isSlow`。Profile README 对所有访客可见。

---

## 7. Launch：外部渠道

### 7.1 准备素材

- Hero GIF：`assets/demo.gif`
- 社交图：`assets/social-preview.png`
- 落地页：`https://hyqzz.github.io/isSlow/`
- 安装命令：

```powershell
irm https://raw.githubusercontent.com/hyqzz/isSlow/main/install.ps1 | iex
```

- Scoop：

```powershell
scoop bucket add hyqzz https://github.com/hyqzz/scoop-bucket
scoop install isslow
```

### 7.2 Hacker News（Show HN）

标题建议：

```text
Show HN: isSlow – a zero-dependency Windows terminal monitor that explains throttling
```

正文：

```text
I built isSlow because Task Manager tells me a machine is busy, but not whether it is busy because the task is heavy or because it is thermally/power limited.

It is a single PowerShell script. No Python, no driver, no admin, no service. It shows per-logical-processor clocks, CPU/GPU temperatures, VRAM, commit charge and a process table in one screen. It works over SSH and on a phone, and has -Json for scripts/agents.

The hard part was keeping the metrics honest: CPU usage follows the Windows 11 24H2+ Task Manager time formula, summary Speed uses _Total Processor Performance × base, and process GPU% uses the busiest WDDM engine. Limits: CPU package temperature needs a driver (ACPI fallback is labelled), E-core clocks are estimated, GPU clocks/temp/power are NVIDIA-only.

Feedback and hardware reports are welcome:
https://hyqzz.github.io/isSlow/
```

规则：不要刷票、不要 fake star、不要重复发帖；在评论里认真回答。

### 7.3 Reddit

按 subreddit 规则，分别用不同角度，不要同一天复制粘贴：

- `r/Windows11` / `r/Windows10`：日常卡顿、热降频、任务管理器替代
- `r/sysadmin`：SSH 远程 Windows、无管理员、JSON
- `r/commandline` / `r/PowerShell`：单脚本、终端 UI、PowerShell 实现
- `r/WindowsTerminal` / `r/TUI`：布局、混合 P/E、Termux

标题示例：

```text
I made a zero-dependency terminal monitor that shows whether Windows is slow because it's busy or throttled
```

先看版规；有些版禁止自我推广，改为在相关讨论中回答并附链接。

### 7.4 中文渠道

- V2EX：分享创造 / 程序员
- 少数派：工具推荐/效率
- 知乎：Windows 卡顿、任务管理器、降频
- B 站：15–30 秒终端录屏
- 微信公众号/小红书（可选）

中文标题：

```text
任务管理器说“很忙”，isSlow 说“为什么慢”：一个零依赖 Windows 终端监控
```

内容结构：

1. 问题：只看占用率分不清“任务重”还是“被限流”
2. 演示 GIF：降频 vs 健康
3. 3 个真实场景：编译、视频转码、本地 LLM
4. 安装：一行 / Scoop / winget
5. 和 Task Manager/HWiNFO/htop 类工具的边界
6. 已知限制
7. GitHub/落地页 CTA

### 7.5 目录站/社区

- Terminal Trove：提交 isSlow
- awesome-tuis、awesome-windows、awesome-powershell、awesome-windows-terminal（按各仓库规则提 PR）
- Product Hunt（可选，准备单独文案）
- X/Bluesky/LinkedIn：GIF + 一句话 + 链接

---

## 8. 追踪与迭代

### 8.1 每周看

- GitHub Insights → Traffic：views / clones / referrers
- Release 下载量
- Stars / forks / watchers
- Discussions / Issues 数量和质量
- winget 安装/下载反馈
- 落地页来源（需加隐私友好的 analytics，如 Plausible/Umami）

### 8.2 建议首月目标（不作为承诺）

- 3 个有效渠道（HN + 一个 Reddit + 一个中文渠道）
- 5 个真实外链
- 10 份硬件报告/反馈
- 20–50 stars（自然增长）
- 100+ release downloads

如果流量有但 star 少，优先改首屏、GIF、Release notes 和安装路径；如果 star 有但下载少，优先改安装体验和 winget。

---

## 9. 不要再做的事

- 不买 star、不刷下载、不群发垃圾广告
- 不重复发相同内容到多个 subreddit
- 不为“看起来功能多”继续堆功能；当前产品已经足够回答“慢不慢”
- 不在未验证的情况下宣称“比 Task Manager 更准”；两者口径不同，文档已说明

---

## 10. 完成标准

- [ ] `usesCustomOpenGraphImage=true`
- [ ] Profile 已 pin isSlow
- [ ] 欢迎 Discussion 已 pin
- [ ] `https://hyqzz.github.io/isSlow/` 200，GIF 和安装按钮正常
- [ ] Release v3.2.2 有完整说明
- [ ] `winget search islow` 有结果
- [ ] icodestar.net 有 isSlow 链接
- [ ] 至少 3 个外部渠道已发布
- [ ] 有 5 个以上真实外链
- [ ] 收集到 10 份硬件报告/反馈

完成这些后，再决定是否做自定义域名、Chocolatey、Profile README 和更多语言。
