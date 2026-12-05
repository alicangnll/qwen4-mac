# qwen4-mac

**English** | [简体中文](README.zh-CN.md)

Run **Qwen4-35B-A3B** locally on a **16 GB Apple Silicon Mac** with one command — **22.5 tok/s** decode speed, **9.01 GB** physical RAM (RSS), zero OOM.

Tested on an **Apple M2 Pro (10-core CPU / 16-core GPU / 16 GB unified memory)** using `llama.cpp` + Unsloth's `UD-IQ2_XXS` dynamic quant with SSD lazy-loading for the 20.5B Engram table and built-in MTP speculative decoding.

![Benchmark on Apple M2 Pro 16GB](assets/benchmark-en.png)

## One-Line Install & Start

```bash
curl -fsSL https://raw.githubusercontent.com/Lihaila/qwen4-mac/main/install.sh | bash
```

If Hugging Face is slow in your region, pass a mirror via `HF_ENDPOINT` (resumable downloads):

```bash
curl -fsSL https://raw.githubusercontent.com/Lihaila/qwen4-mac/main/install.sh | HF_ENDPOINT=https://hf-mirror.com bash
```

What `install.sh` does:
1. Detects your Apple Silicon chip and unified memory (`16 GB` → `UD-IQ2_XXS`, `24 GB` → `UD-IQ3_XXS`, `32 GB+` → `UD-IQ4_XS`).
2. Installs or upgrades `llama.cpp` via Homebrew (requires `>= 1.1.1` / build `12977` for native `qwen4` + `--lazy-mode`).
3. Downloads both GGUF shards in parallel with resume support (`curl -C -`) to `~/models/Qwen4-35B-A3B-<QUANT>/` (~23.4 GB total for `UD-IQ2_XXS`).
4. Installs the lightweight `qwen4` CLI to `~/.local/bin/qwen4` and starts `llama-server` in the background on `http://127.0.0.1:8080`.

## Why It Fits on a 16 GB Mac

Qwen4-35B-A3B combines a 35B MoE backbone (3B active parameters per token), a **20.5B per-layer n-gram embedding table (Engram / PLE, ~11.52 GB at Q4)**, and a 2B MTP speculative head.

On a 16 GB M2 Pro, macOS caps Metal's `recommendedMaxWorkingSetSize` at **11.84 GiB**. Naive setups (`-ngl 99` or default `n_slots=4`) exceed that ceiling and fail with `kIOGPUCommandBufferCallbackErrorOutOfMemory`. `qwen4-mac` configures four tuned flags out of the box:

| Flag | What It Does |
|------|--------------|
| `--load-mode mmap --lazy-mode on -ot per_layer_token_embd=CPU` | Streams the 11.52 GB Engram table on-demand from NVMe SSD instead of GPU memory |
| `-ngl 35` (`30` on base M1/M2) | Offloads 35 of 40 layers to Metal GPU and keeps 5 on CPU unified RAM, staying safely below 11.84 GiB |
| `-np 1 -c 8192 -fa on -ctk q8_0 -ctv q8_0` | Single slot + Flash Attention + Q8 KV cache cuts memory overhead |
| `--spec-type draft-mtp --spec-draft-n-max 2` | Activates the baked-in MTP drafter (~68% acceptance rate, pushing speed past 20 tok/s) |

## Real Benchmarks (Apple M2 Pro, 16 GB Unified Memory)

| Setup | Memory / Metal | Result |
|-------|----------------|--------|
| Strata 0.1.74 Compact (4K context, no vision/MTP) | ~16.9 GB Metal | OOM on startup |
| `llama.cpp` `-ngl 99` (default 4 slots) | >11.84 GiB Metal | OOM (HTTP 500) |
| `llama.cpp` `-ngl 30 -np 1` | 9.10 GB RSS (56.9%) | **14.2 – 18.4 tok/s** (MTP 65.7% – 73.5%) |
| **`llama.cpp` `-ngl 35 -np 1` (default on Pro/Max)** | **9.01 GB RSS (56.3%)** | **22.5 tok/s** (Prefill 21.0 tok/s, MTP 68.1%, 4.1 s load) |

> Note: `22.5 tok/s` was measured in direct-output mode via local API (`enable_thinking: false`). With long reasoning chains enabled alongside active browser/GPU workloads, expect ~9–14 tok/s.

![Live Llama Chat WebUI on 16GB M2 Pro](assets/webui-en.png)

## Daily CLI Commands

```bash
qwen4 start -d                 # Start in background (http://127.0.0.1:8080)
qwen4 start --no-thinking -d   # Start with reasoning chain off (fastest replies)
qwen4 status                   # Show health, PID, and live RSS memory usage
qwen4 bench                    # Run built-in tok/s + MTP acceptance benchmark
qwen4 logs                     # Tail server logs
qwen4 stop                     # Stop background server and free ~9 GB RAM
qwen4 uninstall                # Remove CLI and config (model path printed if you want to delete it)
```

## Connect Your Apps & Coding Agents

- **Built-in Web Chat UI**: open `http://127.0.0.1:8080` in your browser
- **OpenAI-Compatible API** (Cursor, Chatbox, DeepSeek Harness / DSH, OpenCode, Cline, etc.):
  - **Base URL**: `http://127.0.0.1:8080/v1`
  - **API Key**: `local` (any non-empty string)
  - **Model ID**: `qwen4-35b-a3b`

## Environment Overrides

```bash
# Base M1/M2 16GB Mac (fewer GPU cores or heavy background apps): use -ngl 30
curl -fsSL https://raw.githubusercontent.com/Lihaila/qwen4-mac/main/install.sh | NGL=30 bash

# Larger context window (e.g. 16K for multi-turn coding agents)
curl -fsSL https://raw.githubusercontent.com/Lihaila/qwen4-mac/main/install.sh | CONTEXT=16384 bash

# Override quantization explicitly (e.g. on 24GB/32GB Macs)
curl -fsSL https://raw.githubusercontent.com/Lihaila/qwen4-mac/main/install.sh | QUANT=UD-IQ3_XXS bash

# Download & install without auto-starting the server
curl -fsSL https://raw.githubusercontent.com/Lihaila/qwen4-mac/main/install.sh | NO_START=1 bash
```

## Credits

- Dynamic GGUF quants: [unsloth/Qwen4-35B-A3B-GGUF](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF)
- Inference engine: [ggml-org/llama.cpp](https://github.com/ggml-org/llama.cpp)
- Full Chinese write-up & walkthrough: [X Article (@QwenAIFans)](https://x.com/QwenAIFans/status/2129088462376837173)

## License

MIT
