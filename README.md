# qwen4-mac

Run **Qwen4-35B-A3B** locally on a **16 GB Apple Silicon Mac** with one command — **22.5 tok/s**, **9.01 GB RAM**, zero OOM.

一条命令在 **16 GB 统一内存 Mac** 上本地跑通 **Qwen4-35B-A3B**（Unsloth `UD-IQ2_XXS` + `llama.cpp`），实测 Apple M2 Pro 16G 达到 **22.5 tok/s**，物理内存仅占 **9.01 GB（56.3%）**，加载只需 **4.1 秒**。

![Benchmark on Apple M2 Pro 16GB](assets/benchmark.png)

## One-Line Install / 一条命令安装并启动

```bash
curl -fsSL https://raw.githubusercontent.com/Lihaila/qwen4-mac/main/install.sh | bash
```

**中国大陆用户可使用镜像加速下载（支持断点续传）：**

```bash
curl -fsSL https://raw.githubusercontent.com/Lihaila/qwen4-mac/main/install.sh | HF_ENDPOINT=https://hf-mirror.com bash
```

What the script does:
1. Detects your Apple Silicon chip and unified memory (`16 GB` → `UD-IQ2_XXS`, `24 GB` → `UD-IQ3_XXS`, `32 GB+` → `UD-IQ4_XS`).
2. Installs or upgrades `llama.cpp` via Homebrew (requires `>= 1.1.1` / build `12977` for native `qwen4` + `--lazy-mode`).
3. Downloads both GGUF shards in parallel with resume support (`curl -C -`) into `~/models/Qwen4-35B-A3B-<QUANT>/`.
4. Installs a lightweight `qwen4` CLI to `~/.local/bin/qwen4` and starts `llama-server` in the background on `http://127.0.0.1:8080`.

## Why It Works on 16 GB Macs / 为什么 16G 内存也能稳跑？

Qwen4-35B-A3B has 35B MoE backbone weights (3B active) plus a **20.5B per-layer n-gram table (Engram, ~11.52 GB at Q4)** and a 2B MTP drafter. On a 16 GB M2 Pro, macOS's Metal working set limit (`recommendedMaxWorkingSetSize`) is **11.84 GiB**.

Naive setups (`-ngl 99` or default `n_slots=4`) overflow 11.84 GiB and hit `kIOGPUCommandBufferCallbackErrorOutOfMemory`. This launcher applies four tuned flags automatically:

| Flag | Purpose |
|------|---------|
| `--load-mode mmap --lazy-mode on -ot per_layer_token_embd=CPU` | Streams the 11.52 GB Engram table on-demand from NVMe SSD instead of GPU memory |
| `-ngl 35` (or `30` on base M1/M2) | Places 35 of 40 layers on Metal GPU and leaves 5 on CPU unified RAM, staying safely under 11.84 GiB |
| `-np 1 -c 8192 -fa on -ctk q8_0 -ctv q8_0` | Single slot + Flash Attention + Q8 KV cache cuts memory overhead |
| `--spec-type draft-mtp --spec-draft-n-max 2` | Enables the built-in MTP head (~68% acceptance rate, boosting speed to 22.5 tok/s) |

## Real Benchmark (Apple M2 Pro, 16 GB Unified Memory)

| Setup | Memory / Metal | Result |
|-------|----------------|--------|
| Strata 0.1.74 Compact (4K) | ~16.9 GB Metal | OOM on startup |
| `llama.cpp` `-ngl 99` (default 4 slots) | >11.84 GiB Metal | OOM (HTTP 500) |
| `llama.cpp` `-ngl 30 -np 1` | 9.10 GB RSS (56.9%) | **14.2 – 18.4 tok/s** |
| **`llama.cpp` `-ngl 35 -np 1` (default on Pro/Max)** | **9.01 GB RSS (56.3%)** | **22.5 tok/s** (Prefill 21.0 tok/s, MTP 68.1%) |

![Live Llama Chat WebUI on 16GB M2 Pro](assets/webui.png)

## Daily Commands / 常用命令

```bash
qwen4 start -d          # Start in background (http://127.0.0.1:8080)
qwen4 start --no-thinking -d  # Start with reasoning chain off (fastest replies)
qwen4 status            # Check health, PID, and RSS memory
qwen4 bench             # Run a built-in tok/s + MTP benchmark
qwen4 logs              # View server logs
qwen4 stop              # Stop background server and free ~9 GB RAM
qwen4 uninstall         # Remove CLI and config (prints model path if you want to delete it)
```

## Connect Your Tools / 接入客户端

- **Built-in Web UI**: open `http://127.0.0.1:8080` in any browser
- **OpenAI-Compatible API** (Cursor, Chatbox, DeepSeek Harness / DSH, OpenCode, etc.):
  - **Base URL**: `http://127.0.0.1:8080/v1`
  - **API Key**: `local` (any non-empty string)
  - **Model ID**: `qwen4-35b-a3b`

## Tuning Overrides / 可选环境变量

```bash
# Base M1/M2 16GB Mac with fewer GPU cores: use -ngl 30
curl -fsSL https://raw.githubusercontent.com/Lihaila/qwen4-mac/main/install.sh | NGL=30 bash

# Larger context window (e.g. 16K for coding agents)
curl -fsSL https://raw.githubusercontent.com/Lihaila/qwen4-mac/main/install.sh | CONTEXT=16384 bash

# Download & install without auto-starting
curl -fsSL https://raw.githubusercontent.com/Lihaila/qwen4-mac/main/install.sh | NO_START=1 bash
```

## Credits

- Model quants: [unsloth/Qwen4-35B-A3B-GGUF](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF)
- Inference engine: [ggml-org/llama.cpp](https://github.com/ggml-org/llama.cpp)

## License

MIT
