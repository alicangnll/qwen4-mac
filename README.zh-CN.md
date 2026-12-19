# qwen4-mac

[English](README.md) | **简体中文**

一条命令在 **16 GB 统一内存 Apple Silicon Mac** 上本地跑通 **Qwen4-35B-A3B** —— Turbo 模式实测 **42–46 tok/s** 生成（8.8K 上下文下 prefill 高达 **248 tok/s**），物理内存仅占 **~11.6 GB**，零 OOM。

实测环境：**Apple M4 Mac mini（10 核 CPU / 10 核 GPU / 16 GB 统一内存）**，使用 `llama.cpp` + Unsloth `UD-IQ2_XXS` 动态量化版，全 40 层 Metal GPU 卸载（`-ngl 99`），20.5B 的 Engram 嵌入表放到 NVMe SSD 按需读取，开启 3 步 MTP 投机解码（接受率 74–80%）与 Heretic-v3 无审查 LoRA。

![Apple M4 16GB Turbo 模式实测数据](assets/benchmark.png)

## 一条命令安装并启动

```bash
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | bash
```

**中国大陆用户可使用镜像加速下载（支持断点续传）：**

```bash
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | HF_ENDPOINT=https://hf-mirror.com bash
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | HF_ENDPOINT=https://hf-mirror.com MODEL=qwen4 bash
```

脚本会自动完成以下 4 步：
1. 自动识别 Apple Silicon 芯片与统一内存容量（`16 GB` → `UD-IQ2_XXS`，`24 GB` → `UD-IQ3_XXS`，`32 GB+` → `UD-IQ4_XS`）。
2. 通过 Homebrew 安装或升级 `llama.cpp`（需 `>= 1.1.1` / build `12977` 才原生支持 `qwen4` 与 `--lazy-mode`）。
3. 双分片并行断点续传下载模型到 `~/models/Qwen4-35B-A3B-<QUANT>/`（`UD-IQ2_XXS` 合计 23.4 GB）。
4. 安装轻量级管理命令 `qwen4` 到 `~/.local/bin/qwen4`，并自动在后台启动 `http://127.0.0.1:8080`。

## 为什么 16 GB 内存也能稳跑？

Qwen4-35B-A3B 除了 35B MoE 主干（每次激活 3B 参数），还附带了一张 **20.5B 的 per-layer n-gram 嵌入表（Engram / PLE，Q4 约 11.52 GB）** 和 2B 的 MTP 投机头。

在 16 GB M2 Pro 上，macOS 默认的 Metal 工作集上限（`recommendedMaxWorkingSetSize`）是 **11.84 GiB**。直接 `-ngl 99` 或保留默认 `n_slots=4` 都会顶破红线并触发 `kIOGPUCommandBufferCallbackErrorOutOfMemory`。本脚本内置了 4 组调优参数：

| 参数 | 作用 |
|------|------|
| `--load-mode mmap --lazy-mode on -ot per_layer_token_embd=CPU` | 将 11.52 GB 的 Engram 表留在 SSD 按需读取，几乎不占显存 |
| `-ngl 35`（M1/M2 基础版默认 `30`） | 40 层里放 35 层到 Metal GPU、5 层走 CPU 统一内存，稳压在 11.84 GiB 以内 |
| `-np 1 -c 8192 -fa on -ctk q8_0 -ctv q8_0` | 单并发槽 + Flash Attention + Q8 KV 缓存，大幅减少显存开销 |
| `--spec-type draft-mtp --spec-draft-n-max 2` | 启用内置 MTP 投机解码（实测接受率 ~68.1%，显著拉升生成速度） |

## 按需休眠（Auto-Wake 网关）

默认情况下 `llama-server` 运行在一个轻量网关（约 10 MB 内存）后面，没人提问时 Mac 保持安静：

| 阶段 | 行为 |
|------|------|
| **空闲** | `llama-server` 完全卸载（模型占用 0 GB）→ Mac 保持 **~7 GB 内存**，风扇静音 |
| **收到 Prompt** | 网关自动唤醒 `llama-server`（借助 `mmap` + 懒加载约 1–4 秒），以 Turbo 全速运行 |
| **响应结束** | 空闲 `IDLE_TIMEOUT` 秒后再次卸载模型 → 内存回落到 ~7 GB |

控制命令：

```bash
qwen4 idle status       # 查看休眠/唤醒状态、超时与唤醒次数
qwen4 idle on 60        # 启用 60 秒空闲超时
qwen4 idle set 60       # 在线修改超时（无需重启；0 = 每条响应后立即卸载）
qwen4 idle off          # 常开模式（从不休眠）
qwen4 idle now          # 立即卸载模型
qwen4 sleep             # 同 'qwen4 idle now'（网关与隧道保持在线）
qwen4 wake              # 后台预热模型
```

> **提示 —— Prompt 缓存与长对话：** 每次卸载/唤醒都会清空服务端 prompt 缓存，下一个请求会对完整历史重新 prefill。多轮交互聊天建议设置 **60–120 秒**（`qwen4 idle set 60`），快速追问时缓存保持热度，离开后仍会自动回落到 ~7 GB。仅在单轮 API 调用场景才建议设为 `0`。

### 纯 API 模式（关闭 Web UI）

如果你只用 OpenAI 兼容客户端（Pi/Orca、Cursor、脚本），从不打开浏览器界面：

```bash
qwen4 webui off      # 仅服务 /v1 —— 浏览器请求返回 404，不显示登录页
qwen4 webui on       # 重新启用登录页与网页聊天
qwen4 webui status   # 查看当前状态
```

开关在网关运行时热加载（无需重启），并持久化在 `~/.config/qwen4-mac/config.env`（`WEBUI=on|off`），重启后依然生效。

## 同机实测对比（Apple M2 Pro 16 GB）

| 方案 / 参数 | 显存 / 内存占用 | 实测结果 |
|------------|----------------|---------|
| Strata 0.1.74 Compact（4K 上下文、关视觉/MTP） | ~16.9 GB Metal | 启动即 OOM |
| `llama.cpp` `-ngl 99`（默认 4 并发槽） | >11.84 GiB Metal | 请求 OOM（HTTP 500） |
| `llama.cpp` `-ngl 30 -np 1` | 9.10 GB RSS（56.9%） | **14.2 – 18.4 tok/s**（MTP 65.7% – 73.5%） |
| **`llama.cpp` `-ngl 35 -np 1`（Pro/Max 默认）** | **9.01 GB RSS（56.3%）** | **22.5 tok/s**（Prefill 21.0 tok/s，MTP 68.1%，加载 4.1 秒） |

> 说明：`22.5 tok/s` 为本地 API 直出模式（`enable_thinking: false`）且前台无重负载时的实测成绩；如果在浏览器开启长思考链并伴随录屏或其他 GPU 应用，速度约为 9–14 tok/s。

![本地 Llama Chat 实时问答截图](assets/webui.png)

## Cloudflare Tunnel（随时随地公网 HTTPS 访问）

通过 Cloudflare 的 `cloudflared` 把本地 Qwen4 服务以 HTTPS 暴露到公网 —— 无需端口映射、无需路由器配置：

```bash
qwen4 tunnel on                # 快速隧道：随机分配 https://<slug>.trycloudflare.com 域名
qwen4 tunnel url               # 打印当前公网 URL
qwen4 tunnel off               # 停止并禁用隧道
qwen4 tunnel status            # 查看隧道状态（运行中 / 已停止 / URL）
```

隧道指向 `http://127.0.0.1:8080`（开启鉴权时指向鉴权代理），因此即使暴露到公网，登录页与 `/v1` API 依然受密码保护。启用后（`TUNNEL=on`），`qwen4 start -d` 会自动拉起隧道。

### 固定域名（命名隧道）

快速隧道每次重启都会换一个随机域名。想要固定域名，请在 [Cloudflare Zero Trust → Networks → Tunnels](https://one.cloudflare.com) 创建一个隧道并复制 Token，然后：

```bash
qwen4 tunnel token <your-token>            # 保存 Token，切换到命名隧道模式
qwen4 tunnel hostname ai.example.com       # 设置公网域名
# 然后在 Cloudflare 控制台：Tunnels → 你的隧道 → Public Hostname → ai.example.com → http://127.0.0.1:8080
```

`cloudflared` 会由 `install.sh` 自动安装（也可手动安装：`brew install cloudflared`）。

## 日常管理命令

```bash
qwen4 start -d                 # 后台启动服务（http://127.0.0.1:8080）
qwen4 start --no-thinking -d   # 关闭思考链启动（响应最快）
qwen4 status                   # 查看运行状态、PID 与实时物理内存占用
qwen4 bench                    # 跑一遍内置速度与 MTP 命中率测试
qwen4 logs                     # 查看服务日志
qwen4 tunnel on|off|status     # 通过 Cloudflare Tunnel 将服务暴露到公网（HTTPS）
qwen4 idle [status|on|set|off|now]  # 按需休眠/唤醒控制（空闲 ~7 GB 内存）
qwen4 webui on|off|status    # 关闭 Web UI（纯 API 模式）或重新启用
qwen4 sleep|wake              # 手动卸载 / 预热模型
qwen4 stop                     # 停止后台服务，立刻释放 ~9 GB 内存
qwen4 logs [server|gateway]   # 查看服务 / 网关日志
qwen4 uninstall                # 干净卸载 CLI 与配置（会提示模型目录路径供按需删除）
```

## 接入日常工具与 AI 编程客户端

- **浏览器直接聊**：打开 `http://127.0.0.1:8080`
- **OpenAI 兼容 API**（支持 Cursor、Chatbox、DeepSeek Harness / DSH、OpenCode、Cline 等）：
  - **Base URL**：`http://127.0.0.1:8080/v1`
  - **API Key**：`local`（任意非空字符串）
  - **Model ID**：`qwen4-35b-a3b`

## 可选环境变量覆盖

```bash
# M1 / M2 基础版 16G 或后台常驻软件较多时，建议保守用 -ngl 30
curl -fsSL https://raw.githubusercontent.com/Lihaila/qwen4-mac/main/install.sh | NGL=30 bash

# 需要更大上下文（例如接 Agent 跑多轮任务开到 16K）
curl -fsSL https://raw.githubusercontent.com/Lihaila/qwen4-mac/main/install.sh | CONTEXT=16384 bash

# 手动指定量化档位（如 24G/32G Mac）
curl -fsSL https://raw.githubusercontent.com/Lihaila/qwen4-mac/main/install.sh | QUANT=UD-IQ3_XXS bash

# 仅下载安装、暂不自动启动服务
curl -fsSL https://raw.githubusercontent.com/Lihaila/qwen4-mac/main/install.sh | NO_START=1 bash
```

## 致谢与参考

- 模型量化权重：[unsloth/Qwen4-35B-A3B-GGUF](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF)
- 推理引擎：[ggml-org/llama.cpp](https://github.com/ggml-org/llama.cpp)
- 完整踩坑记录与实战长文：[X Article (@QwenAIFans)](https://x.com/QwenAIFans/status/2129088462376837173)

## License

MIT
