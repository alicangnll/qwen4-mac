# qwen4-mac (Turbo Edition)

[English](README.md) | [Türkçe](README.tr-TR.md) | **简体中文**

一条命令在 **16 GB Apple Silicon Mac、Linux 或 Windows** 上本地运行 **Qwen4-35B-A3B**（Unsloth `UD-IQ2_XXS` + 可选 190 MB **Heretic-v3 LoRA**，单模型 5ms 在线切换审查/无审查，另可选 `qwen4-atomic`）、**Inkling-2-Mini-Uncensored** 与 **Bilge-9B-Talimat**（土耳其语稠密聊天模型）：默认内置 **TurboQuant+（`turbo4/turbo3` KV）** 引擎，开箱即享 **160K–256K 上下文窗口**（Heretic-v3 开启 **160K 实测 37.2–38.9 tok/s**、**73–78% MTP**、仅占 **12.6–12.8 GB** RSS，**128K 大海捞针 100% 召回**；5 分钟空闲缓存 + `--cache-reuse 256` 让多轮对话续写 Prefill 降至 **<0.4 秒**）——自带局域网 OpenAI `/v1` API、**按需休眠（空闲 ~7 GB 内存）** 与零 OOM。

实测环境：**Apple M4 Mac mini（10 核 CPU / 10 核 GPU / 16 GB 统一内存）**，使用预编译 [`alicangnll/turboquant_plus`](https://github.com/alicangnll/turboquant_plus/releases)（`llama.cpp` `b13494`）+ Unsloth `UD-IQ2_XXS` 与 190 MB Heretic-v3 LoRA（0/40 MoE 专家与 0/30 MTP 头未被改动），全 40 层 Metal GPU 卸载（`-ngl 99` + 硬件 `fused top-k mask`），20.5B Engram 嵌入表放到 NVMe SSD 按需懒加载。

![Apple M4 16GB Turbo 模式实测数据](assets/benchmark.png)

## 一条命令安装并启动（macOS、Linux & Windows）

### Homebrew（macOS Apple Silicon & Linuxbrew）
```bash
# 一键从 Tap 安装 qwen4 启动器：
brew install alicangnll/tap/qwen4

# 或先添加 Tap 再安装：
brew tap alicangnll/tap
brew install qwen4

# 首次运行（16 GB Mac 建议先执行一次 boost 解锁 Metal 显存上限）：
qwen4 boost                # 仅 16 GB Mac 需要（设置 iogpu.wired_limit_mb=14336）
qwen4 engine turboquant    # 自动下载预编译 TurboQuant+ llama-server 到 ~/.local/lib/turboquant/
qwen4 start -d             # 后台启动网关（http://0.0.0.0:8080）

# 随时升级（同时升级 Homebrew CLI 与 TurboQuant+ 预编译包）：
qwen4 upgrade              # 自动执行 'brew upgrade alicangnll/tap/qwen4' 并更新引擎
# 或直接通过 Homebrew 升级：
brew upgrade qwen4

# 卸载：
qwen4-uninstall            # 停止服务并按需清理配置与模型
brew uninstall qwen4
```
Formula 仅安装 ~170 KB 的轻量 `qwen4` 启动器（附带 `qwen4-uninstall`）；TurboQuant+ 引擎（`~/.local/lib/turboquant/`）、GGUF 权重（`~/models/`）和配置（`~/.config/qwen4-mac/`）均按需自动下载管理。

### macOS & Linux
```bash
# 首次运行：弹出系统原生 GUI 选择器（macOS osascript / Linux zenity|kdialog；SSH 下自动切换终端菜单）
# 并在 ~/.config/qwen4-mac/installer.env 中记住你的选择
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | bash

# 随时通过 --change（或 CHANGE=1）重新选择模型：
./install.sh --change
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | CHANGE=1 bash

# 或直接指定模型（qwen4 | inkling | bilge | both）：
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | MODEL=inkling bash
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | MODEL=both bash
```

### Windows（PowerShell 5.1 / 7 — 原生 GUI + CUDA / Vulkan / CPU）

**一行安装（复制到 PowerShell 中运行）：**

```powershell
irm https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.ps1 | iex
```

```powershell
# 首次运行：弹出 Windows 原生 GUI 选择器并在 %USERPROFILE%\.config\qwen4-mac\installer.env 记住选择

# 随时修改模型选择：
.\install.ps1 -Change
$env:CHANGE="1"; irm https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.ps1 | iex

# 或直接指定安装（qwen4 | inkling | bilge | both）：
$env:MODEL="inkling"; irm https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.ps1 | iex
$env:MODEL="both"; irm https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.ps1 | iex
```

> **16 GB 机器多模型（`MODEL=both`）：** 将两个高速 MoE 模型（`qwen4-35b-a3b` + `inkling-2-mini-uncensored`）同时下载到磁盘。`/v1/models` 会暴露所有已安装模型，网关按请求自动卸载空闲模型并唤醒目标模型（通过 `mmap` 约 2–4 秒），始终只保留 **1 个模型常驻内存**，16 GB Mac mini 绝不 OOM。

下载器会自动测速对比 `huggingface.co` 与 `hf-mirror.com` 并择优下载。中国大陆用户也可直接固定镜像，或加 `USE_ARIA2=1` 开启 `aria2c` 16 线程加速：

```bash
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | HF_ENDPOINT=https://hf-mirror.com bash
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | HF_ENDPOINT=https://hf-mirror.com MODEL=qwen4 bash
```

### 支持的模型

| 模型（`MODEL=...`） | Hugging Face 仓库 | 架构 | 按内存自动选量化 | Model ID（`ALIAS`） |
|---|---|---|---|---|
| `qwen4` *(默认 — 审查版 + 190 MB Heretic-v3 LoRA)* | [`unsloth/Qwen4-35B-A3B-GGUF`](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF) | 35B MoE（激活 3B）+ 20.5B Engram + MTP（Heretic-v3 **160K 实测 37–39 tok/s**，MTP 73–78%，单模型 5ms 切换 `qwen4 censored` / `qwen4 uncensored on`） | 16GB: `UD-IQ2_XXS`, 24GB: `UD-IQ3_XXS`, 32GB+: `UD-IQ4_XS` | `qwen4-35b-a3b` |
| `qwen4-atomic` *(可选原生去审查)* | [`AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF`](https://huggingface.co/AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF) | 35B MoE（激活 3B）原生去审查（无 LoRA **196K 33.9–41.1 tok/s**） | 16GB: `AD-IQ2_XXS` (23.1 GB), 24GB: `AD-IQ2_XS` (24.2 GB), 32GB: `AD-IQ3_S` (31.1 GB), 36GB+: `AD-IQ4_XS` | `qwen4-35b-a3b` |
| `qwen4-29b` *(512K 上下文剪枝版 Qwen4)* | [`barozp/Qwen4-29B-A3B-Pruned-GGUF`](https://huggingface.co/barozp/Qwen4-29B-A3B-Pruned-GGUF) | 29.3B 专家剪枝 MoE（保留 205/256 专家，激活 3B，**9.03 GB** 主干 + `--ple` Engram 懒加载 + MTP）；默认 **`524,288`（512K）** 上下文 + `turbo4/turbo3` KV（Apache-2.0） | `IQ1_M`（9.03 GB + 11.52 GB `IQ4_NL` engram，或 `--engram q2_0` 5.77 GB） | `qwen4-29b-a3b-pruned` |
| `inkling` *(原生无审查 MoE — 推荐 M4 Pro/Max)* | [`AtomicChat/Inkling-2-Mini-Uncensored-GGUF`](https://huggingface.co/AtomicChat/Inkling-2-Mini-Uncensored-GGUF) | 26.4B MoE（激活 3.4B，循环核心 + DSpark MTP，原生无审查，0.64 GB 视觉；**推荐 M4 Pro / M4 Max** 以获得 35–40+ tok/s，基础版 M4 16GB 实测 ~12–19 tok/s） | 16GB: `AD-IQ2_M` (8.67 GB + 0.50 GB DSpark), 24GB: `AD-IQ4_XS` (15.1 GB), 32GB: `AD-Q5_K` (19.2 GB), 48GB+: `AD-Q6_K` | `inkling-2-mini-uncensored` |
| `bilge` *(土耳其语稠密聊天 — TÜBİTAK Bilge-9B-base 衍生，第三方)* | [`DenizDius/Bilge-9B-Talimat-GGUF`](https://huggingface.co/DenizDius/Bilge-9B-Talimat-GGUF) | 9B 稠密 Qwen3 架构（36 层，144K 词表，ChatML；SFT+DPO+GRPO，`/think` 推理，JSON `<tool_call>`；Wave 2 TurboQuant+ `f16/turbo4` 原生 40K 上下文实测 **18.8–19.0 tok/s**，8.92 GiB RSS）。Bilge Community License：必须注明 "Built with Bilge — https://bilge.gov.tr/license" | 16GB: `Q4_K_M` (5.53 GB), 32GB+: `Q6_K` (7.42 GB) | `bilge-9b` |
| `qwen3-next-80b` *(80B MoE 混合注意力 — 扩展目录)* | [`unsloth/Qwen3-Next-80B-A3B-Instruct-GGUF`](https://huggingface.co/unsloth/Qwen3-Next-80B-A3B-Instruct-GGUF) | 80B MoE（激活 3B，linear attention + gated delta net 混合；131K ctx；`qwen3_next` 架构 — 需要 llama.cpp b13663+） | 32GB: `UD-IQ2_XXS` (26.2 GB), 48GB+: `UD-IQ3_XXS` (33.1 GB) | `qwen3-next-80b-a3b` |
| `gemma4` *(高速多模态 MoE)* | [`unsloth/gemma-4-26B-A4B-it-GGUF`](https://huggingface.co/unsloth/gemma-4-26B-A4B-it-GGUF) | 26B MoE（激活 4B），256K 原生上下文 + 可选视觉（`--vision`），16 GB 内存轻松运行 | 16GB: `UD-IQ2_M` (10.0 GB), 24GB: `UD-IQ3_S` (11.3 GB), 32GB+: `UD-IQ4_XS` (13.6 GB) | `gemma-4-26b-a4b` |
| `qwen38` *(稠密代码/推理)* | [`unsloth/Qwen3.8-27B-GGUF`](https://huggingface.co/unsloth/Qwen3.8-27B-GGUF) | 27B 稠密 + 可选视觉（`--vision`） | 16GB: `UD-IQ2_XXS` (7.2 GB), 24GB: `UD-IQ3_S` (12.0 GB), 32GB+: `UD-Q4_K_XL` | `qwen3.8-27b` |

#### 工作站 / 专业级模型（32–128 GB 内存；较小内存支持 LLMTuning 换页）

| 模型（`qwen4 model <id>`） | Hugging Face 仓库 | 体积（默认量化） | 推荐内存 | Model ID（`ALIAS`） |
|---|---|---|---|---|
| `nemotron` | [`unsloth/NemoChonk-Nano-95B-A7B-Preview-GGUF`](https://huggingface.co/unsloth/NemoChonk-Nano-95B-A7B-Preview-GGUF) | **26.8 GB**（`UD-IQ2_XXS`）– 53.4 GB + 1.6 MB Hierophant LoRA（`qwen4 uncensored on`） | **36 GB+**（**16 GB M4 实测：200K 上下文、0 swap、20–25 tok/s**，Zero-Blit MoE 缓存 + MTP） | `nemochonk-nano-95b` |
| `qwen38-flash` | [`unsloth/Qwen3.8-Flash-Next-GGUF`](https://huggingface.co/unsloth/Qwen3.8-Flash-Next-GGUF) | **66.4 GB**（`UD-IQ1_S`）– 93.7 GB | **96–128 GB+**（24 GB+ 可用 LLMTuning） | `qwen3.8-flash-next` |

#### 超大 / 前沿模型（256–512 GB+ Mac Studio Ultra / 多卡服务器）

| 模型（`qwen4 model <id>`） | Hugging Face 仓库 | 架构与体积 | 推荐内存 | Model ID（`ALIAS`） |
|---|---|---|---|---|
| `deepseek-v3.2` | [`unsloth/DeepSeek-V3.2-GGUF`](https://huggingface.co/unsloth/DeepSeek-V3.2-GGUF) | ~685B MoE（`deepseek32`），**161 GB**（`UD-TQ1_0`）– 247 GB | **256 GB+** | `deepseek-v3.2` |
| `glm-5.4` | [`AtomicChat/GLM-5.4-Uncensored-GSQ-RCO-GGUF`](https://huggingface.co/AtomicChat/GLM-5.4-Uncensored-GSQ-RCO-GGUF) | `glm-loop` 原生无审查，**185 GB**（`IQ1_M`）– 211 GB（`IQ2_XXS`） | **256 GB+** | `glm-5.4-uncensored` |
| `glm-5.3` | [`unsloth/GLM-5.3-GGUF`](https://huggingface.co/unsloth/GLM-5.3-GGUF) | `glm_dsa` / `glm5_next`，**217 GB**（`UD-IQ1_S`）– 365 GB | **256–384 GB+** | `glm-5.3` |
| `deepseek-v4.1` | [`unsloth/DeepSeek-V4.1-Flash-1214-GGUF`](https://huggingface.co/unsloth/DeepSeek-V4.1-Flash-1214-GGUF) | `deepseek41` + 8 GB DSpark MTP，**233 GB**（`UD-IQ1_S`）– 507 GB | **256–384 GB+** | `deepseek-v4.1-flash` |
| `kimi-k3` | [`unsloth/Kimi-K3-GGUF`](https://huggingface.co/unsloth/Kimi-K3-GGUF) | ~1T+ MoE（`kimi_k3`）+ 视觉，**466 GB**（`UD-Q1_0`）– 711 GB | **512 GB+** | `kimi-k3` |

> **跨平台硬件保护（macOS / Linux / Windows）：** `qwen4 model list` 会自动检测当前内存、GPU 显存与可用磁盘空间并标注 `[OK]`、`[LLMTuning / needs XGB]` 或 `[! Requires XGB+ RAM]`；硬件不足时执行 `qwen4 model <id>` 会在下载前弹出明确警告并请求确认（`[y/N]`，可用 `--force` 或 `FORCE_LARGE=1` 跳过）。

安装后随时切换模型，无需重新运行安装脚本：

```bash
qwen4 model list                             # 查看当前与已下载模型
qwen4 uncensored on                          # 单模型 5ms 在线开启 Heretic-v3 无审查 LoRA
qwen4 censored                               # 单模型 5ms 在线切回标准审查版（scale=0.0）
qwen4 model use qwen4-atomic                 # 可选：切换至 AtomicChat 原生去审查 AD-IQ2_XXS（196K）
qwen4 model use inkling                      # 自动下载（如需）并切换至 Inkling-2-Mini-Uncensored
qwen4 model use inkling --vision             # 同时下载并启用轻量 0.64 GB 视觉投影器（mmproj）
qwen4 model use bilge                        # 自动下载（如需）并切换至 Bilge-9B-Talimat 土耳其语聊天模型
qwen4 model use qwen3-next-80b               # 自动下载（如需）并切换至 Qwen3-Next-80B-A3B-Instruct（80B MoE / 3B 激活，~26 GB IQ2_XXS，32 GB RAM）
qwen4 prompt security                        # （默认）安全系统提示：阻止命令执行与敏感文件读取 — 实时生效，无需重启
qwen4 prompt assistant                       # 乐于助人的通用助手系统提示
qwen4 prompt "在此输入自定义指令"              # 任意自定义系统提示（实时生效）
qwen4 prompt none                            # 完全禁用系统提示
qwen4 prompt status                          # 显示当前预设与文本
qwen4 model use qwen4                        # 切回默认 Qwen4-35B-A3B（Unsloth）
```

`install.sh` 会自动完成以下 5 步：
1. 自动识别芯片/系统与统一内存容量（`16 GB` → `UD-IQ2_XXS`，`24 GB` → `UD-IQ3_XXS`，`32 GB+` → `UD-IQ4_XS`）。
2. 在 16 GB Mac 上解锁 macOS Metal 固定显存上限（`iogpu.wired_limit_mb=14336`，通过 `/Library/LaunchDaemons/local.iogpu.wired_limit.plist` 重启持久化），让 **全 40 层 MoE + 硬件 `fused top-k mask`** 运行在 Metal GPU（`-ngl 99`），搭配 TurboQuant+ 实现最高 **196K（`196,608`）** 上下文。
3. 自动下载对应操作系统的预编译 **TurboQuant+** `llama-server`（默认 `ENGINE=turboquant`，基于 `llama.cpp` `b13494`）至 `~/.local/lib/turboquant/`；也可随时通过 `qwen4 engine default` 切回 Homebrew/系统 `llama-server`。
4. 断点续传下载 GGUF 权重（默认 `curl -C -`，可选 `USE_ARIA2=1`）到 `~/models/<MODEL>-<QUANT>/`。
5. 安装管理命令 `qwen4` 到 `~/.local/bin/qwen4`，并在后台启动网关与 `llama-server`（`http://0.0.0.0:8080`，支持本机与局域网访问）。

## 为什么 16 GB 内存能从 ~18 tok/s 飙升到 ~49 tok/s 并跑出 196K 上下文？

Qwen4-35B-A3B 结合了 35B MoE 主干（每次激活 3B 参数）、一张 **20.5B 的 per-layer n-gram 嵌入表（Engram / PLE，Q4 约 11.52 GB）** 以及 2B MTP 投机头。

macOS 在 16 GB Mac 上默认将 Metal 固定显存限制在 **~11.84 GiB**。为了不超限而降到 `-ngl 30/35` 时，部分层退回 CPU **并导致 `llama.cpp` 关闭硬件 `fused top-k mask`**，每层都要 CPU↔GPU 同步。将 `iogpu.wired_limit_mb` 提升至 `14336`（`14.0 GB`）后，**全部 40 层 MoE + MTP 投机头常驻 Metal GPU（`-ngl 99`）**，仅将 11.52 GB Engram 表留在 NVMe SSD 通过 `mmap` 按需读取；再配合 **TurboQuant+ `turbo4/turbo3` KV 压缩**，16 GB 机器即可轻松容纳 **196,608（~200K）** 上下文。

## 实测基准数据（16 GB 统一内存）

| 硬件与配置 | 上下文 | 物理内存（RSS） | Prefill | 生成速度（Decode） |
|---|---|---|---|---|
| Apple M4 (16 GB) — `-ngl 30`, `MTP max=2`（未解锁上限） | `44,000` | ~9.1 GB（换页） | `15.4 tok/s` | `18.7 tok/s` |
| Apple M2 Pro (16 GB) — `-ngl 35`, `MTP max=2` | `8,192` | 9.01 GB (56.3%) | `21.0 tok/s` | `22.5 tok/s` |
| **Apple M4 (16 GB) — Turbo 80K (`-ngl 99`, `wired=13824`, `MTP max=3`)** | **`81,920`** | **12.15 GB (75.9%)** | **`105.5 tok/s`** | **`47.60 tok/s`**（MTP 78.2%） |
| **Apple M4 (16 GB) — TurboQuant+ `v1.2.6+` `max16`, Unsloth `UD-IQ2_XXS`（State-Only MTP + AutoDV `65K/Full` + 自适应 MTP，`KV=turbo4/turbo3`）** | **`163,840`** | **12.5–12.8 GB（0 swap）** | **`324.1 t/s` `pp512` / `307.4 t/s` `pp4096` / `272.3 t/s` @ 19.3K**（128K `216.6`，100% 召回） | **`42.54 t/s` 均值（`MTP max=2`，6/6 逐位一致：代码 `49.3` / JSON `51.1` / 数学 `52.5`）/ `43.5–48.1 t/s`（`MTP max=3`，峰值 `57.1 t/s`）** |
| **Apple M4 (16 GB) — NemoChonk-Nano-95B-A7B `UD-IQ2_XXS`（26.8 GB MoE — Zero-Blit MoE 缓存 `5.4–5.6 GiB` + 周期软偏置 Warm-Lock + `r=3` `rs_replay` MTP + `163K` 草稿词表，`KV=turbo4/turbo3`）** | **`200,000`** | **12.51 GB wired（0.0 MB swap）** | **`33.5–34.1 t/s` @ 2.25K** *(0 OOM, `-ub 32`)* | **`20.0–24.9 t/s`**（200K 均值 `21.40 t/s`，JSON `24.2–24.9 t/s`，0 死循环；对比原版 `~0.3 t/s` / 基线 `-cmoe` `10.9 t/s`） |
| **Apple M4 (16 GB) — TurboQuant+ `max16`, Unsloth `UD-IQ2_XXS` 审查版（`KV=turbo4/turbo3`, `MTP max=2`）** | **`196,608`** | **12.5–12.7 GB (78%)** | **`264.2 tok/s` @ 11K** *(100% 召回)* | **`33.8–39.7 tok/s`**（MTP 74.6%） |
| **Apple M4 (16 GB) — TurboQuant+ `max16`, 可选 `qwen4-atomic`（`AD-IQ2_XXS`, `KV=turbo4/turbo3`）** | **`196,608`** | **12.54 GB (78.4%)** | **`264–275 tok/s`**（131.8K 召回 `215.6`） | **`33.9–41.1 tok/s`** *(无 LoRA)* |
| **Apple M4 (16 GB) — Inkling-2-Mini `AD-IQ2_M`（`KV=turbo4/turbo3`，循环核心 MoE + DSpark MTP；*推荐 M4 Pro/Max*）** | **`204,800` / `262,144`** | **10.78 GB（含 DSpark）/ 9.88–10.28 GB** | **`84.6 tok/s` @ 15.3K** *(召回命中)* | **`16.7–18.65 tok/s` 代码**（DSpark 58–66%，无 DSpark `12.4–12.8`） |
| **Apple M4 (16 GB) — Bilge-9B-Talimat `compat-Q4_K_M`（TurboQuant+ Wave 2/3，默认 `KV=f16/turbo4`，`-ngl 99`，`--jinja`，无 MTP）** | **`40,960`** *(原生)* | **8.92 GiB RSS** | **`197.9 tok/s` 服务器 / `138.71 tok/s` `pp16384`** *(略快于 f16/f16 `136.65`)* | **`18.95 tok/s`（`tg64`）** — 达 **`f16/f16`（`19.20`）的 98.7%**，KV 减半 + 原生 `<tool_call>` |
| **Apple M4 (16 GB) — Bilge-9B-Talimat `compat-Q4_K_M`（TurboQuant+ Wave 2/3，`KV=turbo4/turbo4` — KV 压缩 4×）** | **`40,960`** *(原生)* | **~7.1 GiB RSS** | **`136.81 tok/s` `pp16384`** *(较 Wave 2 前 `109.8` 提升 +24.6%，追平 `f16/f16`)* | **`18.78 tok/s`（`tg64`）** *(较 Wave 2 前 `16.26` 提升 +15.5%，达 **`f16/f16` 的 97.8%**)* |
| **Apple M4 (16 GB) — Bilge-9B-Talimat `compat-Q4_K_M` 原版 `f16/f16` KV（`-fa on` 基线）** | **`40,960`** | **~10.9 GiB RSS** | **`187.10 tok/s` `pp4096` / `136.65 tok/s` `pp16384`** | **`19.20 tok/s`（`tg64`）** — 稠密 9B 内存带宽上限（~120 GB/s），Wave 2 TurboQuant+ 仅差 1.3–2.2% |
| **Apple M4 (16 GB) — LLMTuning CPU 换页（`-ngl 0`, `--turbo-async`, `KV=turbo4/turbo3`）** | **`8,192`** | **~1.93 GB 峰值（0 swap）** | **`25.6 tok/s`** | **`16.2 tok/s`** |
| **工作站（RTX A4500 16 GB + 64 GB RAM）— Ultra（`--lazy-mode off`, `MTP max=4`）** | **`262,144` / `131,072`** | **Engram 常驻内存** | **—** | **`65.53 tok/s` @ 256K / `72.88 tok/s` @ 128K** |

## Benchmark Prompt

可直接复制以下 4 条英文提示词到 Web UI 或 OpenAI 兼容客户端，在不同负载下复现并对比真实生成速度。为获得准确的稳态 `tok/s`，建议优先观察输出 **300–500+ token** 的提示词（Prompt 1–3），避免短回复受首字延迟和思考段落切换的波动影响。

### 1. Code Generation（高 MTP 接受率 — 真实上限速度）
*Apple M4 16 GB 预期（`Qwen4-35B-A3B-UD-IQ2_XXS`, `KV=turbo4/turbo3`, `MTP max=2`）：**40–46 tok/s**（~75–90% MTP 接受率）*

```text
Write a production-quality async Token Bucket + Sliding Window rate limiter class in Python using only the standard library (asyncio, collections, time, dataclasses). Include an in-memory Redis-like TTL cache, per-key rate limits, burst support, an async context manager (`async with limiter.acquire(key):`), and at least 6 thorough unit tests using `unittest.IsolatedAsyncioTestCase`. Output only clean, well-documented, complete code.
```

### 2. Structured JSON Generation（MTP 峰值吞吐）
*Apple M4 16 GB 预期：**44–52 tok/s**（~85–95% MTP 接受率 — 接近 120 GB/s 内存带宽实用上限）*

```text
Generate a valid JSON array of 25 products for an e-commerce REST API. Every product must contain the exact fields: `id` (formatted as `PRD-001`), `sku`, `name`, `category`, `price_usd`, `stock`, `rating`, `tags` (array of 3 strings), `dimensions_cm` (`width`, `height`, `depth`), and `is_active`. Output only valid JSON with no extra explanation.
```

### 3. Long-Form Technical Prose（长文本稳态解码）
*Apple M4 16 GB 预期：**35–40 tok/s**（~55–70% MTP 接受率 — 600+ token 稳态自然语言速度）*

```text
Write a comprehensive technical guide explaining KV cache compression, FlashAttention, Mixture-of-Experts (MoE) routing, and Multi-Token Prediction (MTP) in modern large language models. In each section, contrast memory-bandwidth-bound decode with compute-bound prefill, explain why these techniques are critical on 16 GB unified-memory Apple Silicon devices, and walk through long-context (128K+) bottlenecks with concrete numbers. Make it at least 800 words.
```

### 4. Compact Reasoning + Hardware Math（推理与结构化总结均衡）
*Apple M4 16 GB 预期：**37–42 tok/s**（思考与总结均衡场景）*

```text
When running a 35B-parameter (3B active) MoE model with a 163K context window on a 16 GB Apple M4 Mac mini:
1) Why is token generation speed governed by memory bandwidth (120 GB/s) rather than GPU TFLOPS?
2) Why does MTP speculative decoding yield +45% speedup on code generation but only +15% on free-form chat?
Answer both questions step by step using explicit formulas and numbers.
```

## TurboQuant+ 引擎、KV 压缩与 LLMTuning（默认预编译包）

默认配置（`ENGINE=turboquant`）会自动从 [`alicangnll/turboquant_plus`](https://github.com/alicangnll/turboquant_plus/releases) 下载匹配操作系统与 GPU 的预编译 `llama-server`（`macos-arm64` Metal、`linux-x64` CUDA / Vulkan / CPU、`linux-arm64` 及 `windows-x64` NVIDIA 独立打包 CUDA 12.8 / CPU 回退，可通过 `TURBOQUANT_BACKEND=cuda|vulkan|cpu` 覆盖；基于 `llama.cpp` `b13494` + Walsh-Hadamard `turbo4`/`turbo3`/`turbo2` KV 缓存 + 可选 3 阶段 **LLMTuning** 权重虚拟化）至 `~/.local/lib/turboquant/`：

```bash
qwen4 engine status                # 查看当前引擎、二进制路径、版本、turbo KV 与 LLMTuning 状态
qwen4 engine turboquant            # 默认：自动下载预编译包并配置 196K–256K 上下文
qwen4 engine turboquant --update   # 强制重新下载最新 Release 预编译包
qwen4 llmtuning [status|on|off]    # 切换 3 阶段 SSD 权重换页（--turbo-async / --no-turbo-async）
qwen4 profile max16                # 16 GB 机器：turbo4/turbo3 KV 跑 196K（Qwen4 标准/AtomicChat）/ 256K（Inkling）
qwen4 engine default               # 随时切回 Homebrew/系统默认 llama-server（80K q8_0 极限速度）
qwen4 engine /path/to/llama-server # 指定任意自定义 llama-server 路径
```

- **LLMTuning（`qwen4 llmtuning on|off`）：** 16 GB 机器模型本身可常驻内存，因此默认关闭（`--no-turbo-async`）以保持满速 Metal 推理；开启后可对超大/CPU/部分卸载模型启用 3 阶段 `madvise` 换页 + 双缓冲预取 + `.tqr` 缓存（16 GB M4 `-ngl 0` 实测 22 GB Qwen4 仅占 **~1.93 GB 峰值内存、0 swap、16.2 tok/s**）。`qwen4 status` 与 `qwen4 engine status` 均实时展示 `LLMTuning:` 状态。
- **Pi 自动同步：** 执行 `qwen4 engine`、`qwen4 profile` 或 `qwen4 context` 时会自动同步更新 `~/.pi/agent/models.json` 中的 `contextWindow`。
- **24–32 GB 与 1M 上下文说明：** 配合 `turbo4/turbo3`，1M 上下文理论 KV 占用约 ~7.3 GiB（Qwen4，indexer 保持 `q8_0`）或 ~7.0 GiB（Inkling），内存上可装入 24–32 GB 设备；Qwen4（AtomicChat `AD-IQ2_XXS` + 3.8 MB Repair LoRA）已实测至 **131.8K 100% 精准召回（30.54 tok/s @ 196K）**。

## 审查 / 无审查双模式（Heretic-v3 LoRA — 单模型 5ms 热切换）

默认 `qwen4`（Unsloth `UD-IQ2_XXS`）仅需一次 23.4 GB 下载，挂载 **190 MB Heretic-v3 LoRA** 即可保留 **73–78% MTP 接受率（37–39 tok/s @ 160K）** 并在 5ms 内热切换审查/无审查；如需原生去审查 196K 也可随时通过 `qwen4 model use qwen4-atomic` 切换：

```bash
qwen4 uncensored on      # 首次自动下载 190 MB Heretic-v3 LoRA 并启用（16 GB 自动 160K）
qwen4 censored           # 5ms 内切回标准审查版（scale=0.0，零重启）
qwen4 uncensored status  # 查看 LoRA 挂载状态
```

## 系统提示预设（`qwen4 prompt`）

每个 `/v1/chat/completions` 请求都会经过网关，活跃的系统提示在此注入 — 追加在客户端发送的系统消息之后（若无则前置）。更改**实时生效，无需重启**：

| 预设 | 作用 |
|---|---|
| `security` *(默认)* | 阻止 shell/命令/代码执行、敏感文件读取（`~/.ssh`、`~/.aws`、`.env`、钥匙串、`/etc/shadow`、凭据）与数据外泄 — 以用户语言拒绝并提供安全替代。其余内容（分析、写作、数学）保持可用。 **网关强制执行：** 每个请求中的工具定义（`tools`/`functions`）会被剥离 — 代理客户端无法向模型授予主机访问权限；模型输出的 `<tool_call…>` 块会从响应中清除 — 安全保证不仅依赖提示词遵守。 |
| `assistant` | 乐于助人、准确、简洁的通用助手；复杂问题逐步思考，不捏造来源。 |
| `<自定义文本>` | 任意自由指令（最少 10 字符）。 |
| `none` | 无系统提示 — 模型原始行为。 |

```bash
qwen4 prompt security        # 默认 — 安全模式
qwen4 prompt assistant       # 通用助手
qwen4 prompt "你是..."       # 自定义指令（实时）
qwen4 prompt none            # 禁用
qwen4 prompt status          # 显示当前预设
```

> **注意：** 预设由运行中的网关进程应用。更新 `qwen4` 脚本本身后，运行一次 `qwen4 stop && qwen4 start -d` 让网关加载新的注入代码；之后的预设切换始终是实时的。

## 按需休眠（Auto-Wake 网关）与纯 API 模式

默认 `llama-server` 运行在轻量网关（约 10 MB 内存）后面：

| 阶段 | 行为 |
|---|---|
| **空闲** | `llama-server` 完全卸载（模型占用 0 GB）→ Mac 保持 **~7 GB 内存**，风扇静音 |
| **收到 Prompt** | 网关自动唤醒 `llama-server`（借助 `mmap` + 懒加载约 1–4 秒），全速运行 |
| **响应结束** | 空闲 `IDLE_TIMEOUT` 秒后再次卸载模型 → 内存回落到 ~7 GB |

```bash
qwen4 idle status       # 查看休眠/唤醒状态、超时与唤醒次数
qwen4 idle on 60        # 启用 60 秒空闲超时（推荐多轮对话保持 prompt cache 热度）
qwen4 idle set 60       # 在线修改超时（无需重启；0 = 每条响应后立即卸载）
qwen4 idle off          # 常开模式（从不休眠）
qwen4 sleep | wake      # 手动卸载 / 后台预热模型
qwen4 webui off|on|status  # 关闭 Web UI（仅开放 /v1 纯 API 模式）或重新启用
```

## Web 登录页、API 鉴权与 Cloudflare Tunnel

`install.sh` 默认生成 24 位加密随机密码并启用深色 **Web 登录页** + `/v1` API 鉴权（`AUTH=off` 可跳过）：

```bash
qwen4 auth random admin          # 生成/轮换强随机密码并重启
qwen4 auth show                  # 查看当前用户名、密码与 OpenAI apiKey
qwen4 auth set alican            # 设置自定义用户名并自动生成随机密码
qwen4 auth off                   # 关闭鉴权
qwen4 tunnel on|off|status|url   # 一键开启 Cloudflare Tunnel 公网 HTTPS 访问
qwen4 tunnel token <your-token>  # 绑定 Cloudflare 固定域名命名隧道
```

## 内存预设档位（Profiles）

```bash
qwen4 profile desktop    # 24–32 GB+ 显存 / 64 GB+ 内存：256K ctx, k8v8, Engram 常驻内存, MTP 3
qwen4 profile ultra      # 16 GB+ GPU / 64 GB RAM：256K ctx, --lazy-mode off, MTP 4, slot-save
qwen4 profile max16      # 16 GB 机器最大安全上下文：TurboQuant+ 下 196K–256K (turbo4/turbo3)
qwen4 profile 1m         # 24–64 GB+ 机器：1M ctx, turbo4/turbo3
qwen4 profile cool       # 16 GB Mac mini 长上下文低发热：128K ctx, k8v4, MTP 2, 60s 休眠
qwen4 profile turbo      # ~12 GB：80K ctx, KV q8_0, MTP 3, -ngl 99
qwen4 profile balanced   # ~10 GB：40K ctx, KV q4_0, MTP 2
qwen4 profile lite       # ~8–9 GB：24K ctx, -ngl 35, wired 9216 MB
qwen4 profile eco        # ~6–7 GB：8K ctx, 关闭 MTP, -ngl 30
```

## 日常管理命令

```bash
qwen4 start -d                 # 后台启动服务（http://0.0.0.0:8080）
qwen4 model list               # 查看当前与已下载模型（qwen4 / inkling）
qwen4 model use inkling        # 切换至 Inkling-2-Mini-Uncensored
qwen4 engine [status|default|turboquant|<path>]  # 切换 TurboQuant+（默认）或原生 llama-server
qwen4 context [status|<N>|64k|128k|160k|196k|256k|1m]  # 查看或永久修改上下文长度（自动同步 Pi）
qwen4 kv [status|turbo4/turbo3|turbo4/turbo2|k8v4|q8_0]  # 查看或修改 KV 缓存量化类型
qwen4 llmtuning [status|on|off]                  # 开启/关闭 LLMTuning SSD 权重换页
qwen4 profile [desktop|ultra|max16|1m|cool|turbo|balanced|lite|eco]  # 切换内存/性能档位
qwen4 auth random|show|set|off # 管理 Web 登录与 API 鉴权
qwen4 uncensored on|off        # 单模型 5ms 热切换 Heretic-v3 无审查 LoRA（~190 MB）
qwen4 censored                 # 5ms 切回标准审查版 Qwen4（或从 qwen4-atomic 切回）
qwen4 tunnel on|off|status     # 开启/关闭 Cloudflare Tunnel 公网 HTTPS
qwen4 boost [MB]               # 解锁并持久化 macOS Metal 显存上限
qwen4 status                   # 查看健康状态、引擎、LLMTuning、Metal 上限、PID 与实时 RSS
qwen4 upgrade [--check|--cli|--engine|--force]  # 一键拉取并安装最新 CLI 与 TurboQuant+ 预编译 Release
qwen4 version                  # 查看当前 qwen4 CLI 版本
qwen4 bench                    # 运行内置速度与 MTP 接受率基准测试
qwen4 logs [server|gateway]    # 查看后端 / 网关日志
qwen4 idle [status|on|set|off|now]  # 按需休眠/唤醒控制
qwen4 webui on|off|status      # 开关 Web UI（纯 API 模式）
qwen4 stop                     # 停止服务并释放内存
qwen4 uninstall [--purge-models] [--reset-wired] [--all]  # 完整卸载
```

## 接入 Orca（`Pi` Agent）与 OpenAI 兼容客户端

### Orca / Pi（`~/.pi/agent/models.json`）
将 `192.168.1.21` 替换为 `127.0.0.1`（本机）或 Mac mini 局域网 IP：

```json
{
  "providers": {
    "qwen4-mini": {
      "baseUrl": "http://192.168.1.21:8080/v1",
      "api": "openai-completions",
      "apiKey": "llamacpp",
      "compat": {
        "supportsStore": false,
        "supportsDeveloperRole": false,
        "supportsReasoningEffort": false,
        "maxTokensField": "max_tokens",
        "thinkingFormat": "qwen-chat-template",
        "thinkingTokenBudgetField": "thinking_budget_tokens"
      },
      "models": [
        {
          "id": "qwen4-35b-a3b",
          "name": "Qwen4 35B-A3B (Mac mini)",
          "reasoning": true,
          "input": ["text"],
          "contextWindow": 196608,
          "maxTokens": 32768,
          "cost": { "input": 0, "output": 0, "cacheRead": 0, "cacheWrite": 0 }
        }
      ]
    }
  }
}
```

### 其他 OpenAI 兼容客户端（Cursor、OpenCode、Codex、Cline、Chatbox）
- **内置网页聊天**：`http://<mac-ip>:8080`
- **Base URL**：`http://<mac-ip>:8080/v1`
- **API Key**：`llamacpp`（开启鉴权后为 `"<username>:<password>"`）
- **Model ID**：`qwen4-35b-a3b`（或 `inkling-2-mini-uncensored`）

## 卸载（macOS、Linux & Windows）

```bash
# macOS / Linux 交互式卸载（删除模型或 LaunchDaemon 前会二次确认）
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/uninstall.sh | bash

# 非交互彻底清除（CLI + 配置 + 模型 + Metal 守护进程）
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/uninstall.sh | PURGE=1 YES=1 bash
```

```powershell
# Windows (PowerShell)
irm https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/uninstall.ps1 | iex
```

## 常用环境变量覆盖

```bash
# 安装 Inkling-2-Mini-Uncensored 并附带 0.64 GB 视觉投影器
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | MODEL=inkling VISION=on bash

# 自定义用户名/密码开启 WebUI 与 API 鉴权
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | AUTH_USER=admin AUTH_PASS=mySecret bash

# 安装 AtomicChat 无审查版 Qwen4（AD-IQ2_XXS + 3.8 MB Repair LoRA，16GB 满速 196K）
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | UNCENSORED=on bash

# 仅本机监听（关闭局域网暴露）
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | HOST=127.0.0.1 bash

# 不使用 sudo / Metal 解锁
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | BOOST=0 bash

# 指定量化档位或仅安装不自动启动
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | QUANT=UD-IQ3_XXS NO_START=1 bash
```

## 致谢与参考

- 上游项目：[Lihaila/qwen4-mac](https://github.com/Lihaila/qwen4-mac)
- TurboQuant+ / LLMTuning 引擎：[alicangnll/turboquant_plus](https://github.com/alicangnll/turboquant_plus)（基于 [TheTom/turboquant_plus](https://github.com/TheTom/turboquant_plus)）
- 模型量化权重：[unsloth/Qwen4-35B-A3B-GGUF](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF)、[AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF](https://huggingface.co/AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF)、[AtomicChat/Inkling-2-Mini-Uncensored-GGUF](https://huggingface.co/AtomicChat/Inkling-2-Mini-Uncensored-GGUF)
- 推理引擎：[ggml-org/llama.cpp](https://github.com/ggml-org/llama.cpp)

## License

MIT
