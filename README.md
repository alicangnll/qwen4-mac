# qwen4-mac (Turbo Edition)

**English** | [Türkçe](README.tr-TR.md) | [简体中文](README.zh-CN.md)

Run **Qwen4-35B-A3B** (Unsloth `UD-IQ2_XXS` + optional 190 MB **Heretic-v3 LoRA** for 5 ms live censored/uncensored switching, plus optional `qwen4-atomic` abliterated), **Inkling-2-Mini-Uncensored**, and **Bilge-9B-Talimat** (Türkçe dense chat) locally on a **16 GB Apple Silicon Mac, Linux, or Windows** machine with a **160K–256K context window** out of the box via the default **TurboQuant+ (`turbo4/turbo3` KV)** engine (**37–39 tok/s @ 160K** with Heretic-v3 LoRA, **73–78% MTP**, **12.6–12.8 GB** RSS, and **100% exact 128K needle recall**; **<0.4s multi-turn prefill** via 5 min idle cache + `--cache-reuse 256`) — with a LAN-ready OpenAI `/v1` API, **on-demand auto-sleep (~7 GB idle RAM)**, and zero OOM.

Live-measured on a base **Apple M4 Mac mini (10-core CPU / 10-core GPU / 16 GB unified memory)** using the prebuilt [`alicangnll/turboquant_plus`](https://github.com/alicangnll/turboquant_plus/releases) (`llama.cpp` `b13494`) engine + Unsloth `UD-IQ2_XXS` dynamic quant + 190 MB Heretic-v3 LoRA (0/40 MoE experts & 0/30 MTP tensors touched), full 40-layer Metal offload (`-ngl 99` + hardware `fused top-k mask`), and SSD lazy-loading for the 20.5B Engram table.

![Benchmark on Apple M4 16GB — Turbo Mode](assets/benchmark-en.png)

## One-Line Install & Start (macOS, Linux & Windows)

### Homebrew (macOS Apple Silicon & Linuxbrew)
```bash
# Install the qwen4 launcher from the tap (one command):
brew install alicangnll/tap/qwen4

# Or tap first, then install:
brew tap alicangnll/tap
brew install qwen4

# First run: unlock Metal wired limit on 16 GB Macs (once, asks sudo), then pull TurboQuant+ & start:
qwen4 boost                # 16 GB Macs only (sets iogpu.wired_limit_mb=14336)
qwen4 engine turboquant    # Downloads prebuilt TurboQuant+ llama-server into ~/.local/lib/turboquant/
qwen4 start -d             # Starts gateway on http://0.0.0.0:8080

# Upgrade anytime (updates both Homebrew formula & TurboQuant+ prebuilt release):
qwen4 upgrade              # Runs 'brew upgrade alicangnll/tap/qwen4' + updates TurboQuant+ binary
# Or manually via Homebrew:
brew upgrade qwen4

# Uninstall:
qwen4-uninstall            # Stops services & optionally removes config/models
brew uninstall qwen4
```
The formula installs the lightweight ~170 KB `qwen4` launcher (plus `qwen4-uninstall`); the TurboQuant+ engine (`~/.local/lib/turboquant/`), GGUF weights (`~/models/`), and config (`~/.config/qwen4-mac/`) are downloaded and managed automatically on demand.

### macOS & Linux
```bash
# First run: opens native GUI picker (macOS osascript / Linux zenity|kdialog; terminal menu over SSH)
# and remembers your choice in ~/.config/qwen4-mac/installer.env for future runs
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | bash

# Change your remembered model choice anytime with --change (or CHANGE=1):
./install.sh --change
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | CHANGE=1 bash

# Or pass a model directly (qwen4 | inkling | bilge | both):
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | MODEL=inkling bash
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | MODEL=both bash
```

### Windows (PowerShell 5.1 / 7 — Native GUI + CUDA / Vulkan / CPU)

**One-line install (copy-paste into PowerShell):**

```powershell
irm https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.ps1 | iex
```

```powershell
# First run: opens native Windows GUI picker and remembers your choice in %USERPROFILE%\.config\qwen4-mac\installer.env

# Change your remembered model choice anytime with -Change (or $env:CHANGE="1"):
.\install.ps1 -Change
$env:CHANGE="1"; irm https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.ps1 | iex

# Or install directly (qwen4 | inkling | bilge | both):
$env:MODEL="inkling"; irm https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.ps1 | iex
$env:MODEL="both"; irm https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.ps1 | iex
```

> **Multi-Model (`MODEL=both`) on 16 GB Machines:** Downloads both fast MoE models (`qwen4-35b-a3b` + `inkling-2-mini-uncensored`) to disk. `/v1/models` exposes every installed model, and the `qwen4` gateway automatically unloads the inactive model and wakes the requested one on demand (~2–4 s via `mmap`) — keeping only **1 model in RAM at a time** so a 16 GB Mac mini never OOMs.

Downloads automatically benchmark `huggingface.co` vs `hf-mirror.com` and pick the fastest mirror. You can pin a custom mirror via `HF_ENDPOINT` or opt into `aria2c` 16-connection acceleration with `USE_ARIA2=1`:

```bash
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | HF_ENDPOINT=https://hf-mirror.com bash
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | HF_ENDPOINT=https://hf-mirror.com MODEL=qwen4 bash
```

### Supported Models

| Model (`MODEL=...`) | Hugging Face Repo | Architecture | Auto Quant by RAM | Model ID (`ALIAS`) |
|---|---|---|---|---|
| `qwen4` *(default — censored + 190 MB Heretic-v3 LoRA)* | [`unsloth/Qwen4-35B-A3B-GGUF`](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF) | 35B MoE (3B active) + 20.5B Engram + MTP (**37–39 tok/s @ 160K** w/ Heretic-v3 LoRA, **73–78% MTP**; 5 ms live `qwen4 censored` / `qwen4 uncensored on`) | 16GB: `UD-IQ2_XXS`, 24GB: `UD-IQ3_XXS`, 32GB+: `UD-IQ4_XS` | `qwen4-35b-a3b` |
| `qwen4-atomic` *(optional baked abliterated)* | [`AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF`](https://huggingface.co/AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF) | 35B MoE (3B active) baked abliterated (**33.9–41.1 tok/s @ 196K** w/o Repair LoRA; 25–29 tok/s on non-English chat w/ Repair LoRA) | 16GB: `AD-IQ2_XXS` (23.1 GB), 24GB: `AD-IQ2_XS` (24.2 GB), 32GB: `AD-IQ3_S` (31.1 GB), 36GB+: `AD-IQ4_XS` | `qwen4-35b-a3b` |
| `qwen4-29b` *(512K context pruned Qwen4)* | [`barozp/Qwen4-29B-A3B-Pruned-GGUF`](https://huggingface.co/barozp/Qwen4-29B-A3B-Pruned-GGUF) | 29.3B expert-pruned MoE (205/256 experts, 3B active, **9.03 GB** backbone + lazy `--ple` Engram + MTP); defaults to **`524,288` (512K)** ctx with `turbo4/turbo3` KV (Apache-2.0) | `IQ1_M` (9.03 GB + 11.52 GB `IQ4_NL` engram, or `--engram q2_0` 5.77 GB) | `qwen4-29b-a3b-pruned` |
| `inkling` *(baked uncensored MoE — M4 Pro/Max recommended)* | [`AtomicChat/Inkling-2-Mini-Uncensored-GGUF`](https://huggingface.co/AtomicChat/Inkling-2-Mini-Uncensored-GGUF) | 26.4B MoE (3.4B active, looped-core + DSpark MTP, baked uncensored, 0.64 GB vision; **M4 Pro / M4 Max recommended** for 35–40+ tok/s; ~12–19 tok/s on base M4 16GB) | 16GB: `AD-IQ2_M` (8.67 GB + 0.50 GB DSpark), 24GB: `AD-IQ4_XS` (15.1 GB), 32GB: `AD-Q5_K` (19.2 GB), 48GB+: `AD-Q6_K` | `inkling-2-mini-uncensored` |
| `bilge` *(Türkçe dense chat — TÜBİTAK Bilge-9B-base türevi, 3. parti)* | [`DenizDius/Bilge-9B-Talimat-GGUF`](https://huggingface.co/DenizDius/Bilge-9B-Talimat-GGUF) | 9B dense Qwen3-arch (36 layers, 144K vocab, ChatML; SFT+DPO+GRPO, `/think` reasoning, JSON `<tool_call>`; **18.8–19.0 tok/s** on M4 @ native 40K ctx with Wave 2 TurboQuant+ `f16/turbo4` KV, 8.92 GiB RSS). Bilge Community License: "Built with Bilge — https://bilge.gov.tr/license" attribution required | 16GB: `Q4_K_M` (5.53 GB), 32GB+: `Q6_K` (7.42 GB) | `bilge-9b` |
| `qwen3-next-80b` *(80B MoE hybrid-attention — extended catalog)* | [`unsloth/Qwen3-Next-80B-A3B-Instruct-GGUF`](https://huggingface.co/unsloth/Qwen3-Next-80B-A3B-Instruct-GGUF) | 80B MoE (3B active, linear attention + gated delta net hybrid; 131K ctx; `qwen3_next` arch — llama.cpp b13663+ required) | 32GB: `UD-IQ2_XXS` (26.2 GB), 48GB+: `UD-IQ3_XXS` (33.1 GB) | `qwen3-next-80b-a3b` |
| `gemma4` *(fast multimodal MoE)* | [`unsloth/gemma-4-26B-A4B-it-GGUF`](https://huggingface.co/unsloth/gemma-4-26B-A4B-it-GGUF) | 26B MoE (4B active), 256K native ctx + optional Vision (`--vision`), fits 16 GB RAM cleanly | 16GB: `UD-IQ2_M` (10.0 GB), 24GB: `UD-IQ3_S` (11.3 GB), 32GB+: `UD-IQ4_XS` (13.6 GB) | `gemma-4-26b-a4b` |
| `qwen38` *(dense coding/reasoning)* | [`unsloth/Qwen3.8-27B-GGUF`](https://huggingface.co/unsloth/Qwen3.8-27B-GGUF) | 27B dense + optional Vision (`--vision`) | 16GB: `UD-IQ2_XXS` (7.2 GB), 24GB: `UD-IQ3_S` (12.0 GB), 32GB+: `UD-Q4_K_XL` | `qwen3.8-27b` |

#### Workstation / Pro Models (32–128 GB RAM; LLMTuning-capable on smaller machines)

| Model (`qwen4 model <id>`) | Hugging Face Repo | Size (Default Quant) | Recommended RAM | Model ID (`ALIAS`) |
|---|---|---|---|---|
| `nemotron` | [`unsloth/NemoChonk-Nano-95B-A7B-Preview-GGUF`](https://huggingface.co/unsloth/NemoChonk-Nano-95B-A7B-Preview-GGUF) | **26.8 GB** (`UD-IQ2_XXS`) – 53.4 GB (`UD-Q4_K_XL`) + 1.6 MB Hierophant LoRA (`qwen4 uncensored on`) | **36 GB+** (**16 GB M4: 200K ctx, 0 swap, 20–25 tok/s** via Zero-Blit MoE Cache + MTP) | `nemochonk-nano-95b` |
| `qwen38-flash` | [`unsloth/Qwen3.8-Flash-Next-GGUF`](https://huggingface.co/unsloth/Qwen3.8-Flash-Next-GGUF) | **66.4 GB** (`UD-IQ1_S`) – 93.7 GB (`UD-IQ4_XS`) | **96–128 GB+** (24 GB+ via LLMTuning) | `qwen3.8-flash-next` |

#### Mega / Frontier Models (256–512 GB+ Mac Studio Ultra / Multi-GPU Server)

| Model (`qwen4 model <id>`) | Hugging Face Repo | Architecture & Size (Default Quant) | Recommended RAM | Model ID (`ALIAS`) |
|---|---|---|---|---|
| `deepseek-v3.2` | [`unsloth/DeepSeek-V3.2-GGUF`](https://huggingface.co/unsloth/DeepSeek-V3.2-GGUF) | ~685B MoE (`deepseek32`), **161 GB** (`UD-TQ1_0`) – 247 GB | **256 GB+** | `deepseek-v3.2` |
| `glm-5.4` | [`AtomicChat/GLM-5.4-Uncensored-GSQ-RCO-GGUF`](https://huggingface.co/AtomicChat/GLM-5.4-Uncensored-GSQ-RCO-GGUF) | `glm-loop` baked uncensored, **185 GB** (`IQ1_M`) – 211 GB (`IQ2_XXS`) | **256 GB+** | `glm-5.4-uncensored` |
| `glm-5.3` | [`unsloth/GLM-5.3-GGUF`](https://huggingface.co/unsloth/GLM-5.3-GGUF) | `glm_dsa` / `glm5_next`, **217 GB** (`UD-IQ1_S`) – 365 GB | **256–384 GB+** | `glm-5.3` |
| `deepseek-v4.1` | [`unsloth/DeepSeek-V4.1-Flash-1214-GGUF`](https://huggingface.co/unsloth/DeepSeek-V4.1-Flash-1214-GGUF) | `deepseek41` + 8 GB DSpark MTP, **233 GB** (`UD-IQ1_S`) – 507 GB | **256–384 GB+** | `deepseek-v4.1-flash` |
| `kimi-k3` | [`unsloth/Kimi-K3-GGUF`](https://huggingface.co/unsloth/Kimi-K3-GGUF) | ~1T+ MoE (`kimi_k3`) + Vision, **466 GB** (`UD-Q1_0`) – 711 GB | **512 GB+** | `kimi-k3` |

> **Cross-Platform Hardware Guard (macOS / Linux / Windows):** `qwen4 model list` dynamically checks your detected RAM, GPU VRAM, and free disk space and tags every model with `[OK]`, `[LLMTuning / needs XGB]`, or `[! Requires XGB+ RAM]`. Running `qwen4 model <id>` on under-spec hardware displays an explicit warning and asks confirmation (`[y/N]`) before starting large downloads (override with `--force` or `FORCE_LARGE=1`).

Switch models anytime after installation without re-running the installer:

```bash
qwen4 model list                             # Show active & downloaded models
qwen4 uncensored on                          # 5ms live Heretic-v3 Uncensored LoRA on single Qwen4 model
qwen4 censored                               # 5ms live switch back to standard censored Qwen4 (scale=0.0)
qwen4 model use qwen4-atomic                 # Optional: baked abliterated AtomicChat AD-IQ2_XXS (196K)
qwen4 model use inkling                      # Download (if needed) & switch to Inkling-2-Mini-Uncensored (8.67 GB on 16GB)
qwen4 model use inkling --vision             # Also download & enable lightweight 0.64 GB vision projector (mmproj)
qwen4 model use bilge                        # Download (if needed) & switch to Bilge-9B-Talimat Türkçe chat (5.53 GB on 16GB)
qwen4 model use qwen3-next-80b               # Download (if needed) & switch to Qwen3-Next-80B-A3B-Instruct (80B MoE / 3B active, ~26 GB IQ2_XXS, 32 GB RAM)
qwen4 model use qwen4                        # Switch back to default Qwen4-35B-A3B (Unsloth)
qwen4 prompt security                        # (default) Security system prompt: blocks command execution & sensitive file reads — live, no restart
qwen4 prompt assistant                       # Helpful general-purpose assistant system prompt
qwen4 prompt "Your custom instructions here" # Any custom system prompt (live, no restart)
qwen4 prompt none                            # Disable system prompt entirely
qwen4 prompt status                          # Show active preset & prompt text
```

What `install.sh` does:
1. Detects your chip/OS and unified memory (`16 GB` → `UD-IQ2_XXS`, `24 GB` → `UD-IQ3_XXS`, `32 GB+` → `UD-IQ4_XS`).
2. Unlocks macOS Metal GPU wired memory (`iogpu.wired_limit_mb=14336`, persisted across reboots via `/Library/LaunchDaemons/local.iogpu.wired_limit.plist`) on 16 GB Macs so **all 40 MoE layers + hardware `fused top-k mask`** run on Metal GPU (`-ngl 99`) with up to **196K (`196,608`)** context via TurboQuant+ (`turbo4/turbo3` KV) or **80K (`81,920`)** with stock `q8_0` KV.
3. Downloads the OS-appropriate prebuilt **TurboQuant+** `llama-server` release (`ENGINE=turboquant` default, `llama.cpp` `b13494`) into `~/.local/lib/turboquant/` — and also supports stock Homebrew/PATH `llama.cpp` (`>= 1.1.1` / build `12977`) as fallback or via `qwen4 engine default`.
4. Downloads model GGUF shards with resume support (`curl -C -`, or opt-in `USE_ARIA2=1`) to `~/models/<MODEL>-<QUANT>/` (~23.4 GB total for Qwen4 `UD-IQ2_XXS`).
5. Installs the `qwen4` CLI to `~/.local/bin/qwen4` and starts the gateway + `llama-server` in the background on `http://0.0.0.0:8080` (accessible locally and across your LAN).

## Why Turbo Mode Jumps from ~18 tok/s to ~49 tok/s on 16 GB Macs

Qwen4-35B-A3B combines a 35B MoE backbone (3B active parameters per token), a **20.5B per-layer n-gram embedding table (Engram / PLE, ~11.52 GB at Q4)**, and a 2B MTP speculative head.

By default, macOS caps Metal's wired memory at **~11.84 GiB** on a 16 GB Mac. When `-ngl` is lowered to `30` or `35` to stay under that cap, 5–10 layers fall back to CPU **and `llama.cpp` disables Metal's hardware `fused top-k mask` across the MoE router**, forcing costly CPU↔GPU synchronization on every layer.

Raising `iogpu.wired_limit_mb=14336` (`14.0 GB`) lets **all 40 MoE layers + the MTP head reside 100% on Metal GPU (`-ngl 99`)** while streaming only the 11.52 GB Engram table on demand via `mmap`:

| Flag / Setting | What It Does |
|----------------|--------------|
| `iogpu.wired_limit_mb=14336` + `-ngl 99` | Offloads all 40 MoE layers to Metal GPU & activates hardware **`fused top-k mask`** |
| `--load-mode mmap --lazy-mode on -ot per_layer_token_embd=CPU` | Streams the 11.52 GB Engram table on-demand from NVMe SSD instead of GPU memory |
| `-np 1 -c 81920 -fa on -ctk q8_0 -ctv q8_0` | **80K context window** with single slot + Flash Attention + Q8 KV cache |
| `--spec-type draft-mtp --spec-draft-n-max 3 --no-reasoning-preserve` | 3-token MTP speculative drafting (~80% acceptance) without multi-turn reasoning bloat |

## Real Benchmarks (16 GB Unified Memory)

| Hardware & Profile | Context | Memory (RSS) | Prefill | Decode Speed |
|--------------------|---------|--------------|---------|--------------|
| Apple M4 (16 GB) — `-ngl 30`, `MTP max=2` (stock 16 GB cap) | `44,000` | ~9.1 GB (swapping) | `15.4 tok/s` | `18.7 tok/s` *(10–15 long ctx)* |
| Apple M2 Pro (16 GB) — `-ngl 35`, `MTP max=2` (upstream default) | `8,192` | 9.01 GB (56.3%) | `21.0 tok/s` | `22.5 tok/s` |
| **Apple M4 (16 GB) — Turbo (`-ngl 99`, `wired=13824`, `MTP max=3`)** | **`24,576`** | **11.64 GB (72.7%)** | **`86.3 tok/s`** | **`49.02 tok/s`** (MTP 80.4%) |
| **Apple M4 (16 GB) — Turbo 80K (`-ngl 99`, `wired=13824`, `MTP max=3`)** | **`81,920`** | **12.15 GB (75.9%)** | **`105.5 tok/s`** | **`47.60 tok/s`** (MTP 78.2%) |
| **Apple M4 (16 GB) — TurboQuant+ `v1.2.6+` `max16`, Unsloth `UD-IQ2_XXS` (State-Only MTP + AutoDV `65K/Full` + Adaptive MTP, `KV=turbo4/turbo3`)** | **`163,840`** | **12.5–12.8 GB (0 swap)** | **`324.1 t/s` `pp512` / `307.4 t/s` `pp4096` / `272.3 t/s` @ 19.3K** (`216.6` @ 128K, 100% needle) | **`42.54 t/s` avg (`MTP max=2`, 6/6 bit-exact: `49.3` code, `51.1` JSON, `52.5` math, `38.4` TR) / `43.5–48.1 t/s` avg (`MTP max=3`, peak `57.1 t/s` JSON)** |
| **Apple M4 (16 GB) — NemoChonk-Nano-95B-A7B `UD-IQ2_XXS` (26.8 GB MoE — Zero-Blit MoE Cache `5.4–5.6 GiB` + Periodic Soft-Bias Warm-Lock + `r=3` `rs_replay` MTP + `163K` draft vocab, `KV=turbo4/turbo3`)** | **`200,000`** | **12.51 GB wired (0.0 MB swap)** | **`33.5–34.1 t/s` @ 2.25K** *(0 OOM, `-ub 32`)* | **`20.0–24.9 t/s`** (`21.40 t/s` avg @ 200K, `24.2–24.9 t/s` JSON, 0 loops — up from `~0.3 t/s` stock / `10.9 t/s` baseline `-cmoe`) |
| **Apple M4 (16 GB) — TurboQuant+ `max16`, Unsloth `UD-IQ2_XXS` Censored (`KV=turbo4/turbo3`, `MTP max=2`)** | **`196,608`** | **12.5–12.7 GB (78%)** | **`264.2 tok/s` @ 11K** *(100% needle)* | **`33.8–39.7 tok/s`** (MTP 74.6%) |
| **Apple M4 (16 GB) — TurboQuant+ `max16`, Optional `qwen4-atomic` (`AD-IQ2_XXS`, `KV=turbo4/turbo3`)** | **`196,608`** | **12.54 GB (78.4%)** | **`264–275 tok/s`** (`215.6` @ 131.8K needle) | **`33.9–41.1 tok/s`** *(no LoRA; `25–29` w/ Repair LoRA on TR chat)* |
| **Apple M4 (16 GB) — Inkling-2-Mini `AD-IQ2_M` (`KV=turbo4/turbo3`, looped-core MoE + DSpark MTP; *M4 Pro/Max recommended*)** | **`204,800` / `262,144`** | **10.78 GB (w/ DSpark) / 9.88–10.28 GB** | **`84.6 tok/s` @ 15.3K** *(needle found)* | **`16.7–18.65 tok/s` code** (DSpark 58–66%, `12.4–12.8` w/o DSpark) |
| **Apple M4 (16 GB) — Bilge-9B-Talimat `compat-Q4_K_M` (TurboQuant+ Wave 2/3, default `KV=f16/turbo4`, `-ngl 99`, `--jinja`, no MTP)** | **`40,960`** *(native)* | **8.92 GiB RSS** | **`197.9 tok/s` server / `138.71 tok/s` `pp16384`** *(+1.5% vs f16/f16 `136.65`)* | **`18.95 tok/s` (`tg64`)** — **98.7% of `f16/f16` (`19.20`)** with half the KV + native `<tool_call>` |
| **Apple M4 (16 GB) — Bilge-9B-Talimat `compat-Q4_K_M` (TurboQuant+ Wave 2/3, `KV=turbo4/turbo4` — 4× smaller KV)** | **`40,960`** *(native)* | **~7.1 GiB RSS** | **`136.81 tok/s` `pp16384`** *(+24.6% vs pre-Wave 2 `109.8`; matches `f16/f16`)* | **`18.78 tok/s` (`tg64`)** *(+15.5% vs pre-Wave 2 `16.26`; **97.8% of `f16/f16`**)* |
| **Apple M4 (16 GB) — Bilge-9B-Talimat `compat-Q4_K_M` on stock `f16/f16` KV (`-fa on`, baseline)** | **`40,960`** | **~10.9 GiB RSS** | **`187.10 tok/s` `pp4096` / `136.65 tok/s` `pp16384`** | **`19.20 tok/s` (`tg64`)** — dense 9B bandwidth ceiling (~120 GB/s); Wave 2 TurboQuant+ matches within 1.3–2.2% |
| **Apple M4 (16 GB) — Inkling-2-Mini `AD-IQ2_M` **dense KV matrix** (TurboQuant+ `31f0635`, `-fa on`, all 4 K/V combos clean)** | **`16,384`** | **—** | **`92–95 tok/s`** — config-insensitive (−1% to −3%) | **`14.7–17.1 tok/s`** (tg64; −8% at `f16 K/turbo4 V`, −14% at full turbo4) |
| **Apple M4 (16 GB) — LLMTuning CPU paging (`-ngl 0`, `--turbo-async`, `KV=turbo4/turbo3`)** | **`8,192`** | **~1.93 GB peak (0 swap)** | **`25.6 tok/s`** | **`16.2 tok/s`** |
| **Workstation (RTX A4500 16 GB + 64 GB RAM) — Ultra (`--lazy-mode off`, `MTP max=4`, `--slot-save-path`)** | **`262,144` / `131,072`** | **Engram RAM-resident (37.9 GiB free)** | **—** | **`65.53 tok/s` @ 256K / `72.88 tok/s` @ 128K** |

## Benchmark Prompt

Copy and paste the prompts below into the Web UI or your OpenAI-compatible client to reproduce and compare real-world decode speeds across different workloads. For reliable steady-state `tok/s`, prefer prompts that generate **300–500+ tokens** (Prompts 1–3), since short 50–150 token replies are heavily skewed by first-token overhead and reasoning-to-prose transitions.

### 1. Code Generation (High MTP Acceptance — Upper-Bound Real Speed)
*Expected on Apple M4 16 GB (`Qwen4-35B-A3B-UD-IQ2_XXS`, `KV=turbo4/turbo3`, `MTP max=2`): **40–46 tok/s** (~75–90% MTP acceptance)*

```text
Write a production-quality async Token Bucket + Sliding Window rate limiter class in Python using only the standard library (asyncio, collections, time, dataclasses). Include an in-memory Redis-like TTL cache, per-key rate limits, burst support, an async context manager (`async with limiter.acquire(key):`), and at least 6 thorough unit tests using `unittest.IsolatedAsyncioTestCase`. Output only clean, well-documented, complete code.
```

### 2. Structured JSON Generation (Peak MTP Throughput)
*Expected on Apple M4 16 GB: **44–52 tok/s** (~85–95% MTP acceptance — practical 120 GB/s bandwidth ceiling)*

```text
Generate a valid JSON array of 25 products for an e-commerce REST API. Every product must contain the exact fields: `id` (formatted as `PRD-001`), `sku`, `name`, `category`, `price_usd`, `stock`, `rating`, `tags` (array of 3 strings), `dimensions_cm` (`width`, `height`, `depth`), and `is_active`. Output only valid JSON with no extra explanation.
```

### 3. Long-Form Technical Prose (Sustained Natural Language Decode)
*Expected on Apple M4 16 GB: **35–40 tok/s** (~55–70% MTP acceptance — steady-state prose over 600+ tokens)*

```text
Write a comprehensive technical guide explaining KV cache compression, FlashAttention, Mixture-of-Experts (MoE) routing, and Multi-Token Prediction (MTP) in modern large language models. In each section, contrast memory-bandwidth-bound decode with compute-bound prefill, explain why these techniques are critical on 16 GB unified-memory Apple Silicon devices, and walk through long-context (128K+) bottlenecks with concrete numbers. Make it at least 800 words.
```

### 4. Compact Reasoning + Hardware Math (Balanced Thinking & Summary)
*Expected on Apple M4 16 GB: **37–42 tok/s** (balanced reasoning + structured summary)*

```text
When running a 35B-parameter (3B active) MoE model with a 163K context window on a 16 GB Apple M4 Mac mini:
1) Why is token generation speed governed by memory bandwidth (120 GB/s) rather than GPU TFLOPS?
2) Why does MTP speculative decoding yield +45% speedup on code generation but only +15% on free-form chat?
Answer both questions step by step using explicit formulas and numbers.
```

## Censored & Uncensored Mode (`Heretic-v3` LoRA — Single Model, 5 ms Live Toggle)

On the default `qwen4` (Unsloth `UD-IQ2_XXS`) model, you get **both standard censored and uncensored modes on a single 23.4 GB download** using [`OS-Software/Qwen4-35B-A3B-Uncensored-Heretic-v3-GGUF`](https://huggingface.co/OS-Software/Qwen4-35B-A3B-Uncensored-Heretic-v3-GGUF)'s **190 MB OT-Ridge LoRA**:

- **0 of 40 routed MoE experts and 0 of 30 MTP tensors touched** — preserves **73–78% MTP acceptance** (`37–39 tok/s` even on multi-turn Turkish + tool-calling chats, vs 34–47% on abliterated weights whose target distribution drifted from the MTP draft head).
- **5 ms live hot-toggle** between censored and uncensored without restarting or re-downloading:

```bash
qwen4 uncensored on      # Auto-downloads 190 MB Heretic-v3 LoRA (first time) & enables live (160K on 16 GB)
qwen4 censored           # 5 ms live switch to standard censored weights (scale=0.0, zero restart)
qwen4 uncensored status  # Inspect active LoRA adapter state
```

Prefer baked abliteration at full 196K? Install the optional AtomicChat variant anytime with `qwen4 model use qwen4-atomic` (and switch back with `qwen4 censored`).

## System Prompt Presets (`qwen4 prompt`)

Every `/v1/chat/completions` request passes through the gateway, which injects the active system prompt — appended after any client-sent system message (or prepended if none). Changes apply **live, no restart**:

| Preset | What It Does |
|---|---|
| `security` *(default)* | Blocks shell/command/code execution, sensitive file reads (`~/.ssh`, `~/.aws`, `.env`, keychains, `/etc/shadow`, credentials), and data exfiltration — refuses in the user's language with safe alternatives. Everything else stays helpful. **Hard enforcement at the gateway:** tool definitions (`tools`/`functions`) are stripped from every request so agent clients cannot grant the model host access, and any `<tool_call…>` block emitted by the model is scrubbed from responses — the security guarantee does not rely on prompt compliance alone. |
| `assistant` | Helpful, accurate, concise general-purpose persona; steps through complex problems, no fabricated sources. |
| `<custom text>` | Any free-form instructions (min 10 chars). |
| `none` | No system prompt — raw model behavior. |

```bash
qwen4 prompt security        # Default — safe mode
qwen4 prompt assistant       # General assistant persona
qwen4 prompt "You are..."    # Custom instructions (live)
qwen4 prompt none            # Disable
qwen4 prompt status          # Show active preset
```

> **Note:** presets are applied by the running gateway process. After updating the `qwen4` script itself, run `qwen4 stop && qwen4 start -d` once so the gateway picks up the new injection code; preset *switches* afterwards are always live.

## On-Demand Idle Sleep (Auto-Wake Gateway)

By default `llama-server` runs behind a lightweight gateway (~10 MB RAM) that keeps your Mac quiet when nobody is prompting it:

| Phase | What Happens |
|-------|--------------|
| **Idle** | `llama-server` is fully unloaded (0 GB model RAM) → Mac stays at **~7 GB RAM**, fans silent |
| **Prompt arrives** | Gateway auto-wakes `llama-server` (~1–4 s via `mmap` + lazy-load) and runs at full Turbo speed |
| **Response finished** | Model is unloaded again after `IDLE_TIMEOUT` seconds → RAM returns to ~7 GB |

Controls:

```bash
qwen4 idle status       # Show sleep/wake state, timeout, total wakes
qwen4 idle on 60        # Enable with 60s idle timeout
qwen4 idle set 60       # Change timeout live (no restart; 0 = unload instantly after each response)
qwen4 idle off          # Always-on mode (never sleep)
qwen4 idle now          # Unload the model immediately
qwen4 sleep             # Same as 'qwen4 idle now' (gateway & tunnel stay online)
qwen4 wake              # Pre-warm the model in the background
```

> **Tip — prompt cache & long chats:** every unload/wake cycle clears the server-side prompt cache, so the next request re-runs prefill on the full history. For interactive multi-turn chats, a timeout of **60–120 s** (`qwen4 idle set 60`) keeps the cache warm between quick follow-ups while still dropping to ~7 GB when you walk away. Use `0` only for single-shot API use.

### API-only mode (no Web UI)

If you only use OpenAI-compatible clients (Pi/Orca, Cursor, scripts) and never open the browser UI:

```bash
qwen4 webui off      # Serve only /v1 — browser requests get 404, no login page
qwen4 webui on       # Re-enable the login page & web chat
qwen4 webui status   # Show current state
```

The toggle is live-reloaded (no restart) when the gateway is running, and persisted in `~/.config/qwen4-mac/config.env` (`WEBUI=on|off`) across restarts.

## Web Login UI & OpenAI `/v1` API Authentication (Random Password by Default)

`install.sh` automatically generates a cryptographically random 24-character password (`secrets.token_urlsafe(18)`) and enables a modern dark-themed **Web Login Screen** + `/v1` API protection out of the box (`AUTH=off` to skip):

```bash
qwen4 auth random admin          # Generate/rotate a strong random password & restart
qwen4 auth show                  # Show active username, password, and OpenAI apiKey
qwen4 auth set alican            # Set username and auto-generate a random password
qwen4 auth status                # Check current auth state (hides password)
qwen4 auth off                   # Disable authentication
```

How it works:
- **`llama-server` isolation**: Binds `llama-server` exclusively to `127.0.0.1:<internal_port>` with a random per-boot 192-bit internal API key so the backend port cannot be bypassed over LAN.
- **Modern Web Login UI (`http://<mac-ip>:8080`)**: Displays a zero-fingerprint glassmorphic dark login card (no model/hardware disclosure prior to login, show/hide password toggle, and `/auth/logout` route) and issues an HMAC-SHA256 signed `HttpOnly; SameSite=Lax` session cookie.
- **OpenAI `/v1` API clients (Orca, Pi, Cursor, OpenCode, Codex, `curl`)**: Accepts Bearer token format (`apiKey: "<user>:<password>"` / `Authorization: Bearer <user>:<password>`), `X-API-Key`, and HTTP Basic Auth (`-u <user>:<password>`).

## Cloudflare Tunnel (Public HTTPS Access from Anywhere)

Expose your local Qwen4 server to the internet over HTTPS with Cloudflare's `cloudflared` — no port forwarding, no router config:

```bash
qwen4 tunnel on                # Quick tunnel: random https://<slug>.trycloudflare.com URL
qwen4 tunnel url               # Print the current public URL
qwen4 tunnel off               # Stop and disable the tunnel
qwen4 tunnel status            # Show tunnel state (running / stopped / URL)
```

The tunnel targets `http://127.0.0.1:8080` (the auth proxy when auth is enabled), so your login screen and `/v1` API stay protected even when exposed publicly. Tunnels auto-start with `qwen4 start -d` once enabled.

### Stable hostname (named tunnel)

Quick tunnels get a new random URL on every restart. For a permanent domain, create a tunnel in [Cloudflare Zero Trust → Networks → Tunnels](https://one.cloudflare.com), copy its token, and:

```bash
qwen4 tunnel token <your-token>            # Save token, switch to named tunnel mode
qwen4 tunnel hostname ai.example.com       # Point the Public Hostname at this domain
# Then in Cloudflare: Tunnels → your tunnel → Public Hostname → ai.example.com → http://127.0.0.1:8080
```

`cloudflared` is installed automatically by `install.sh` (or install manually: `brew install cloudflared`).

## RAM Budget Profiles (16 GB Macs Sharing RAM with Other Apps)

The `Turbo` profile reserves ~11.6–12.4 GB RSS (80K context, `-ngl 99`, 14336 MB Metal wired limit). If other processes (coding agents, browsers, IDEs) are already consuming RAM, the server can hit the 16 GB ceiling and get killed. Profiles shrink the whole footprint:

```bash
qwen4 profile desktop    # Desktop 24-32 GB+ VRAM / 64 GB+ RAM (qwengine defaults): 256K ctx, k8v8, -b/-ub 4096, Engram in RAM, ngram+MTP 3, slot-save
qwen4 profile ultra      # 16 GB+ GPU / 64 GB RAM: 256K ctx, Engram in RAM (--lazy-mode off), MTP 4, --slot-save-path, 8 GB RAM cache
qwen4 profile max16      # 16 GB machines: max safe ctx without OOM — turbo4/turbo3 KV with TurboQuant+ engine (else q4_0)
qwen4 profile 1m         # 24-64 GB+ machines: 1M ctx, turbo4/turbo3 KV (else q4_0), slot-save
qwen4 profile cool       # Mac mini 16 GB (long ctx + low heat): 128K ctx, k8v4 KV (q8_0/q4_0), -b 1024 -ub 256, --cache-reuse 256, ngram+MTP 2, 60s idle
qwen4 profile turbo      # ~12 GB: 80K ctx, KV q8_0, MTP 3, -ngl 99 (default)
qwen4 profile balanced   # ~10 GB: 40K ctx, KV q4_0, MTP 2
qwen4 profile lite       # ~8-9 GB: 24K ctx, -ngl 35, wired 9216 MB
qwen4 profile eco        # ~6-7 GB: 8K ctx, no MTP, -ngl 30
qwen4 status             # shows active profile + free RAM
```

Then apply: `sudo sysctl -w iogpu.wired_limit_mb=<value> && qwen4 stop && qwen4 start -d` (or `qwen4 boost <MB>` to persist the wired limit across reboots).

Additionally, `qwen4 start` now measures **live free RAM** before launching and auto-clamps the context window if other processes are eating memory, so the server never OOM-kills mid-load. KV cache types are independently configurable via `KV_TYPE_K` / `KV_TYPE_V` (e.g., `k8v4` = `q8_0` K + `q4_0` V in `cool` profile for ~25% smaller KV with minimal quality impact).

### TurboQuant+ Engine, KV Compression & LLMTuning (Default, Prebuilt OS Releases)

By default (`ENGINE=turboquant`), the installer automatically downloads the OS- and GPU-appropriate prebuilt [`alicangnll/turboquant_plus`](https://github.com/alicangnll/turboquant_plus/releases) `llama-server` (`macos-arm64` Metal, `linux-x64` CUDA / Vulkan / CPU, `linux-arm64`, and `windows-x64` self-contained CUDA 12.8 on NVIDIA GPUs or CPU fallback — override with `TURBOQUANT_BACKEND=cuda|vulkan|cpu`) built on `llama.cpp` `b13494` with Walsh-Hadamard `turbo4`/`turbo3`/`turbo2` KV cache + optional 3-stage **LLMTuning** weight paging into `~/.local/lib/turboquant/`. You can switch engines or toggle LLMTuning anytime:

```bash
qwen4 engine status                # Active engine, binary path, version, turbo KV support, and LLMTuning state
qwen4 engine turboquant            # Default: auto-downloads OS-appropriate prebuilt release + sets 196K–256K ctx
qwen4 engine turboquant --update   # Force re-download the latest release bundle
qwen4 llmtuning [status|on|off]    # Toggle 3-stage SSD weight paging (--turbo-async vs --no-turbo-async)
qwen4 profile max16                # 160K (Qwen4 + Heretic-v3) / 196K (Qwen4 censored & qwen4-atomic) / 256K (Inkling) on 16 GB
qwen4 engine default               # Switch to stock Homebrew/PATH llama-server anytime (e.g. 80K q8_0 speed)
qwen4 engine /path/to/llama-server # Use any custom llama-server binary
```

- **Live-measured on Apple M4 16 GB (`KV=turbo4/turbo3`, `-b 2048 -ub 512`, `--cache-reuse 256`, `IDLE_TIMEOUT=300`):** Unsloth `UD-IQ2_XXS` + Heretic-v3 LoRA runs **160K (`163,840`)** at **`37.2–38.9 tok/s`** (**73–78% MTP**, **`12.6–12.8 GB` RSS**, 100% 128K needle recall), and multi-turn chats reuse the cached system-prompt KV prefix in **<0.4 s** instead of re-prefilling 5K+ tokens. Standard censored `UD-IQ2_XXS` and optional `qwen4-atomic` (`AD-IQ2_XXS`) run full **196K (`196,608`)** at **`12.54 GB` RSS**.
- **LLMTuning (`qwen4 llmtuning on|off`):** OFF by default (`--no-turbo-async`) so 16 GB RAM-resident models stay at full Metal speed. Turning it ON enables 3-stage `madvise` evacuation + double-buffered prefetch + `.tqr` weight cache for CPU/partial-offload and 70B+ models (live-verified on 16 GB M4 at `-ngl 0`: 22 GB Qwen4 runs in **~1.93 GB peak RAM**, **0 swap**, **16.2 tok/s**). `qwen4 status` and `qwen4 engine status` both report the active `LLMTuning:` state.
- **Automatic Pi sync:** Running `qwen4 engine`, `qwen4 profile`, or `qwen4 context` automatically updates `contextWindow` in `~/.pi/agent/models.json` (if present) to match your active context window (`196,608` for Qwen4 / `262,144` for Inkling).
- **24–32 GB & 1M context note:** On paper with `turbo4/turbo3`, 1M KV memory is ~7.3 GiB (Qwen4, indexer kept `q8_0`) or ~7.0 GiB (Inkling), which fits 24–32 GB machines alongside weights — and Qwen4 exact needle recall is live-verified up to **131.8K** (`30.54 tok/s` decode @ `196K`). Full-1M prefill takes hours on base M4.

## Daily CLI Commands

```bash
qwen4 start -d                 # Start in background (http://0.0.0.0:8080)
qwen4 model list               # Show active & downloaded models (qwen4 / inkling)
qwen4 model use inkling        # Download (if needed) & switch to Inkling-2-Mini-Uncensored (fast MoE)
qwen4 model use qwen4          # Switch back to Qwen4-35B-A3B
qwen4 auth random [user]       # Generate strong random password + enable modern Web Login UI
qwen4 auth show                # Display current username, random password, and OpenAI apiKey
qwen4 auth set <user> [pass]   # Set custom username (omit pass to auto-generate random)
qwen4 auth off                 # Disable WebUI & API authentication
qwen4 uncensored on|off        # 5ms live toggle Heretic-v3 Uncensored LoRA (~190 MB) on single Unsloth model
qwen4 censored                 # Switch to standard censored Qwen4 (5ms live scale=0.0, or switches from qwen4-atomic)
qwen4 tunnel on|off|status     # Expose server publicly via Cloudflare Tunnel (HTTPS)
qwen4 start --no-thinking -d   # Start with reasoning chain completely disabled
qwen4 boost [MB]               # Unlock & persist Metal GPU wired memory limit (16GB Turbo)
qwen4 engine [status|default|turboquant|<path>]  # Switch between TurboQuant+ (default) and stock llama-server
qwen4 context [status|<N>|64k|128k|160k|196k|256k|1m]  # Show or permanently change context window (+ sync Pi)
qwen4 kv [status|turbo4/turbo3|turbo4/turbo2|k8v4|q8_0]  # Show or permanently change KV cache quantization
qwen4 llmtuning [status|on|off]                  # Toggle LLMTuning SSD weight paging (--turbo-async / --no-turbo-async)
qwen4 profile [desktop|ultra|max16|1m|cool|turbo|balanced|lite|eco]  # Set permanent RAM/performance profile
qwen4 status                   # Show health, engine, LLMTuning state, Metal wired limit, PID, and live RSS usage
qwen4 upgrade [--check|--cli|--engine|--force]  # Auto-download & install latest CLI + TurboQuant+ release
qwen4 version                  # Print installed qwen4 CLI version
qwen4 bench                    # Run built-in tok/s + MTP acceptance benchmark
qwen4 logs                     # Tail server logs
qwen4 idle [status|on|set|off|now]  # On-demand sleep/wake control (~7 GB idle RAM)
qwen4 webui on|off|status    # Disable Web UI (API-only mode) or re-enable it
qwen4 sleep|wake              # Manually unload / pre-warm the model
qwen4 stop                     # Stop background server and free ~12 GB RAM
qwen4 logs [server|gateway]   # Tail server / gateway logs
qwen4 uninstall [--purge-models] [--reset-wired] [--all]  # Remove CLI/config (and optionally models / wired daemon)
```

## Uninstall (macOS, Linux & Windows)

Run the standalone uninstaller (stops gateway, tunnel & `llama-server`, removes CLI & config, and optionally deletes downloaded models and the macOS Metal LaunchDaemon):

**macOS & Linux:**
```bash
# Interactive uninstall (asks before deleting models or LaunchDaemon)
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/uninstall.sh | bash

# Full non-interactive purge (CLI + config + downloaded models + LaunchDaemon reset)
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/uninstall.sh | PURGE=1 YES=1 bash

# Or locally with flags:
./uninstall.sh --purge-models --reset-wired --yes
```

**Windows (PowerShell):**
```powershell
# Interactive uninstall
irm https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/uninstall.ps1 | iex

# Full non-interactive purge (CLI + runtime + config + downloaded models)
$env:PURGE="1"; $env:YES="1"; irm https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/uninstall.ps1 | iex
```

## Connect Orca (`Pi` Agent) & Other Coding Agents

### Orca / Pi (`~/.pi/agent/models.json`)
Replace `192.168.1.21` with `127.0.0.1` (same Mac) or your Mac mini's LAN IP:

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

### Other OpenAI-Compatible Clients (Cursor, OpenCode, Codex, Cline, Chatbox)
- **Built-in Web Chat UI**: `http://<mac-ip>:8080`
- **Base URL**: `http://<mac-ip>:8080/v1`
- **API Key**: `llamacpp` (or `"<username>:<password>"` when `qwen4 auth set` is enabled)
- **Model ID**: `qwen4-35b-a3b`

## Environment Overrides

```bash
# Install Inkling-2-Mini-Uncensored (fast 26.4B MoE) with optional 0.64 GB vision projector
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | MODEL=inkling VISION=on bash

# Install with WebUI & API user:pass authentication enabled out of the box
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | AUTH_USER=admin AUTH_PASS=mySecret bash

# Install AtomicChat Qwen4-35B-A3B-Uncensored (AD-IQ2_XXS + 3.8 MB Repair LoRA, full 196K context on 16GB)
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | UNCENSORED=on bash

# Localhost-only binding (disable LAN exposure)
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | HOST=127.0.0.1 bash

# Install without sudo / Metal boost (falls back to -ngl 35/30 and 16K context)
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | BOOST=0 bash

# Override quantization explicitly (e.g. on 24GB/32GB Macs)
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | QUANT=UD-IQ3_XXS bash

# Download & install without auto-starting the server
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | NO_START=1 bash
```

## Credits

- Upstream project: [Lihaila/qwen4-mac](https://github.com/Lihaila/qwen4-mac)
- Dynamic GGUF quants: [unsloth/Qwen4-35B-A3B-GGUF](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF)
- Uncensored Qwen4 + Repair LoRA GGUF: [AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF](https://huggingface.co/AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF)
- Inkling-2-Mini Uncensored GGUF: [AtomicChat/Inkling-2-Mini-Uncensored-GGUF](https://huggingface.co/AtomicChat/Inkling-2-Mini-Uncensored-GGUF)
- TurboQuant+ / LLMTuning engine: [alicangnll/turboquant_plus](https://github.com/alicangnll/turboquant_plus) (based on [TheTom/turboquant_plus](https://github.com/TheTom/turboquant_plus))
- Inference engine: [ggml-org/llama.cpp](https://github.com/ggml-org/llama.cpp)

## License

MIT
