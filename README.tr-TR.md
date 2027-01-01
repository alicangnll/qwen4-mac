# qwen4-mac (Turbo Sürüm)

[English](README.md) | **Türkçe** | [简体中文](README.zh-CN.md)

**16 GB Apple Silicon Mac, Linux veya Windows** bilgisayarında **Qwen4-35B-A3B** (Unsloth `UD-IQ2_XXS` + tek modelde 5 ms canlı sansürlü/sansürsüz geçiş için isteğe bağlı 190 MB **Heretic-v3 LoRA**, ayrıca opsiyonel `qwen4-atomic`), **Inkling-2-Mini-Uncensored** ve **Bilge-9B-Talimat** (Türkçe dense chat) modellerini yerel olarak çalıştırın. Varsayılan **TurboQuant+ (`turbo4/turbo3` KV)** motoru sayesinde kutudan çıktığı gibi **160K–256K context penceresi** (**Heretic-v3 LoRA açıkken 160K'da 37.2–38.9 tok/s**, **%73–78 MTP**, **12.6–12.8 GB** RSS, **128K'da %100 birebir needle recall**; 5 dk idle cache + `--cache-reuse 256` ile **<0.4 sn çok turlu prefill**), LAN'a hazır OpenAI `/v1` API, **talebe bağlı uyku (~7 GB boşta RAM)** ve sıfır OOM.

Tüm veriler temel **Apple M4 Mac mini (10 çekirdek CPU / 10 çekirdek GPU / 16 GB birleşik bellek)** üzerinde hazır derlenmiş [`alicangnll/turboquant_plus`](https://github.com/alicangnll/turboquant_plus/releases) (`llama.cpp` `b13494`) motoru + Unsloth `UD-IQ2_XXS` + 190 MB Heretic-v3 LoRA (`0/40` MoE expert ve `0/30` MTP tensörüne dokunulmadan), tam 40 katman Metal GPU yüklemesi (`-ngl 99` + donanımsal `fused top-k mask`) ve 20.5B Engram tablosunun NVMe SSD'den tembel yüklenmesiyle canlı ölçülmüştür.

![Apple M4 16GB Canlı Ölçüm Grafiği](assets/benchmark-tr.png)

## Tek Komutla Kurulum & Başlatma (macOS, Linux & Windows)

### Homebrew (macOS Apple Silicon & Linuxbrew) ve Linux APT
```bash
# Tap üzerinden qwen4 başlatıcısını tek komutla kurun:
brew install alicangnll/tap/qwen4

# Veya önce tap ekleyip sonra kurun:
brew tap alicangnll/tap
brew install qwen4

# İlk çalıştırmada kurulum sihirbazı (install.sh) otomatik açılır — sonraki çalıştırmalarda tekrar açılmaz:
qwen4

# İstediğiniz zaman güncelleyin (hem Homebrew paketini hem TurboQuant+ Release'ini günceller):
qwen4 upgrade

# Kaldırma:
qwen4-uninstall            # Servisleri durdurur, isteğe bağlı olarak ayar/modelleri temizler
brew uninstall qwen4
```
Homebrew veya Linux APT ile kurulduğunda yalnızca hafif `qwen4` CLI'ı gelir; ilk `qwen4` çalıştırmasında kurulum yöneticisi otomatik açılıp donanımınıza uygun modeli, **TurboQuant+** motorunu (`~/.local/lib/turboquant/`) ve 16 GB Mac'lerde Metal wired bellek ayarını tek seferde kurar (sonraki çalıştırmalarda normal CLI'a geçer; tekrar açmak isterseniz `qwen4 setup`).

### macOS & Linux (Doğrudan Kurulum Betiği)
```bash
# İlk çalıştırma: yerel GUI seçici açar (macOS osascript / Linux zenity|kdialog; SSH'ta terminal menüsü)
# ve seçiminizi ~/.config/qwen4-mac/installer.env içine kaydeder
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | bash

# Kayıtlı model seçiminizi istediğiniz zaman --change (veya CHANGE=1) ile değiştirin:
./install.sh --change
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | CHANGE=1 bash

# Veya modeli doğrudan belirtin (qwen4 | qwen4-atomic | inkling | bilge | both):
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | MODEL=inkling bash
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | MODEL=both bash
```

### Windows (PowerShell 5.1 / 7 — Yerel GUI + CUDA / Vulkan / CPU)

**Tek satır kurulum (PowerShell'e kopyala-yapıştır):**

```powershell
irm https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.ps1 | iex
```

```powershell
# İlk çalıştırma: Windows GUI seçici açar ve seçiminizi %USERPROFILE%\.config\qwen4-mac\installer.env içine kaydeder

# Seçimi değiştirmek için:
.\install.ps1 -Change
$env:CHANGE="1"; irm https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.ps1 | iex

# Doğrudan model seçerek kurulum (qwen4 | qwen4-atomic | inkling | both):
$env:MODEL="inkling"; irm https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.ps1 | iex
$env:MODEL="both"; irm https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.ps1 | iex
```

> **16 GB Makinede Çoklu Model (`MODEL=both`):** Hem `qwen4-35b-a3b` hem `inkling-2-mini-uncensored` diske indirilir. `/v1/models` tüm kurulu modelleri gösterir; `qwen4` gateway'i istek geldiğinde aktif olmayan modeli indirip istenen modeli `mmap` ile ~2–4 sn içinde uyandırır — RAM'de her zaman yalnızca **1 model** tutulur.

İndirici otomatik olarak `huggingface.co` ve `hf-mirror.com` hızlarını ölçüp hızlı olanı seçer (`HF_ENDPOINT=...` ile sabitleyebilir veya `USE_ARIA2=1` ile `aria2c` 16 bağlantılı indirmeyi açabilirsiniz).

### Desteklenen Modeller

| Model (`MODEL=...`) | Hugging Face Deposu | Mimari & Gerçek Hız | RAM'e Göre Otomatik Quant | Model ID (`ALIAS`) |
|---|---|---|---|---|
| `qwen4` *(varsayılan — sansürlü + 190 MB Heretic-v3 LoRA)* | [`unsloth/Qwen4-35B-A3B-GGUF`](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF) | 35B MoE (3B aktif) + 20.5B Engram + MTP (Heretic-v3 ile **160K'da 37–39 tok/s**, **%73–78 MTP**; 5 ms canlı `qwen4 censored` / `qwen4 uncensored on`) | 16GB: `UD-IQ2_XXS`, 24GB: `UD-IQ3_XXS`, 32GB+: `UD-IQ4_XS` | `qwen4-35b-a3b` |
| `qwen4-atomic` *(isteğe bağlı gömülü abliterated)* | [`AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF`](https://huggingface.co/AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF) | 35B MoE (3B aktif) gömülü sansürsüz (Repair LoRA'sız **196K'da 33.9–41.1 tok/s**) | 16GB: `AD-IQ2_XXS` (23.1 GB), 24GB: `AD-IQ2_XS` (24.2 GB), 32GB: `AD-IQ3_S` (31.1 GB), 36GB+: `AD-IQ4_XS` | `qwen4-35b-a3b` |
| `qwen4-29b` *(512K bağlam için budanmış Qwen4)* | [`barozp/Qwen4-29B-A3B-Pruned-GGUF`](https://huggingface.co/barozp/Qwen4-29B-A3B-Pruned-GGUF) | 29.3B expert-pruned MoE (205/256 uzman, 3B aktif, **9.03 GB** ana model + `--ple` Engram + MTP); `turbo4/turbo3` KV ile varsayılan **`524.288` (512K)** bağlam (Apache-2.0) | `IQ1_M` (9.03 GB + 11.52 GB `IQ4_NL` engram, veya `--engram q2_0` 5.77 GB) | `qwen4-29b-a3b-pruned` |
| `inkling` *(gömülü sansürsüz MoE — M4 Pro/Max önerilir)* | [`AtomicChat/Inkling-2-Mini-Uncensored-GGUF`](https://huggingface.co/AtomicChat/Inkling-2-Mini-Uncensored-GGUF) | 26.4B MoE (3.4B aktif, döngülü çekirdek + DSpark MTP, 0.64 GB Vision; 35–40+ tok/s için **M4 Pro / M4 Max önerilir**; temel M4 16GB'ta ~12–19 tok/s) | 16GB: `AD-IQ2_M` (8.67 GB + 0.50 GB DSpark), 24GB: `AD-IQ4_XS` (15.1 GB), 32GB: `AD-Q5_K` (19.2 GB), 48GB+: `AD-Q6_K` | `inkling-2-mini-uncensored` |
| `bilge` *(Türkçe dense chat — TÜBİTAK Bilge-9B-base türevi, 3. parti)* | [`DenizDius/Bilge-9B-Talimat-GGUF`](https://huggingface.co/DenizDius/Bilge-9B-Talimat-GGUF) | 9B dense Qwen3-mimari (36 katman, 144K vocab, ChatML; SFT+DPO+GRPO, `/think` akıl yürütme, JSON `<tool_call>`; Wave 2 TurboQuant+ `f16/turbo4` ile M4'te yerel 40K bağlamda **18.8–19.0 tok/s**, 8.92 GiB RSS). Bilge Community License: "Built with Bilge — https://bilge.gov.tr/license" atfı zorunludur | 16GB: `Q4_K_M` (5.53 GB), 32GB+: `Q6_K` (7.42 GB) | `bilge-9b` |
| `qwen3-next-80b` *(80B MoE hibrit-attention — genişletilmiş katalog)* | [`unsloth/Qwen3-Next-80B-A3B-Instruct-GGUF`](https://huggingface.co/unsloth/Qwen3-Next-80B-A3B-Instruct-GGUF) | 80B MoE (3B aktif, linear attention + gated delta net hibrit; 131K ctx; `qwen3_next` mimarisi — llama.cpp b13663+ gerekir) | 32GB: `UD-IQ2_XXS` (26.2 GB), 48GB+: `UD-IQ3_XXS` (33.1 GB) | `qwen3-next-80b-a3b` |
| `gemma4` *(hızlı multimodal MoE)* | [`unsloth/gemma-4-26B-A4B-it-GGUF`](https://huggingface.co/unsloth/gemma-4-26B-A4B-it-GGUF) | 26B MoE (4B aktif), 256K doğal bağlam + isteğe bağlı Vision (`--vision`), 16 GB RAM'e rahat sığar | 16GB: `UD-IQ2_M` (10.0 GB), 24GB: `UD-IQ3_S` (11.3 GB), 32GB+: `UD-IQ4_XS` (13.6 GB) | `gemma-4-26b-a4b` |
| `qwen38` *(yoğun kodlama/akıl yürütme)* | [`unsloth/Qwen3.8-27B-GGUF`](https://huggingface.co/unsloth/Qwen3.8-27B-GGUF) | 27B dense + isteğe bağlı Vision (`--vision`) | 16GB: `UD-IQ2_XXS` (7.2 GB), 24GB: `UD-IQ3_S` (12.0 GB), 32GB+: `UD-Q4_K_XL` | `qwen3.8-27b` |

#### Workstation / Pro Modeller (32–128 GB RAM; düşük RAM'de LLMTuning destekli)

| Model (`qwen4 model <id>`) | Hugging Face Deposu | Boyut (Varsayılan Quant) | Önerilen RAM | Model ID (`ALIAS`) |
|---|---|---|---|---|
| `nemotron` | [`unsloth/NemoChonk-Nano-95B-A7B-Preview-GGUF`](https://huggingface.co/unsloth/NemoChonk-Nano-95B-A7B-Preview-GGUF) | **26.8 GB** (`UD-IQ2_XXS`) – 53.4 GB (`UD-Q4_K_XL`) + 1.6 MB Hierophant LoRA (`qwen4 uncensored on`) | **36 GB+** (**16 GB M4: 200K bağlam, 0 swap, 20–25 tok/s** — Zero-Blit MoE Cache + MTP) | `nemochonk-nano-95b` |
| `qwen38-flash` | [`unsloth/Qwen3.8-Flash-Next-GGUF`](https://huggingface.co/unsloth/Qwen3.8-Flash-Next-GGUF) | **66.4 GB** (`UD-IQ1_S`) – 93.7 GB (`UD-IQ4_XS`) | **96–128 GB+** (24 GB+ LLMTuning) | `qwen3.8-flash-next` |

#### Mega / Frontier Modeller (256–512 GB+ Mac Studio Ultra / Çoklu-GPU Sunucu)

| Model (`qwen4 model <id>`) | Hugging Face Deposu | Mimari & Boyut | Önerilen RAM | Model ID (`ALIAS`) |
|---|---|---|---|---|
| `deepseek-v3.2` | [`unsloth/DeepSeek-V3.2-GGUF`](https://huggingface.co/unsloth/DeepSeek-V3.2-GGUF) | ~685B MoE (`deepseek32`), **161 GB** (`UD-TQ1_0`) – 247 GB | **256 GB+** | `deepseek-v3.2` |
| `glm-5.4` | [`AtomicChat/GLM-5.4-Uncensored-GSQ-RCO-GGUF`](https://huggingface.co/AtomicChat/GLM-5.4-Uncensored-GSQ-RCO-GGUF) | `glm-loop` yerleşik sansürsüz, **185 GB** (`IQ1_M`) – 211 GB (`IQ2_XXS`) | **256 GB+** | `glm-5.4-uncensored` |
| `glm-5.3` | [`unsloth/GLM-5.3-GGUF`](https://huggingface.co/unsloth/GLM-5.3-GGUF) | `glm_dsa` / `glm5_next`, **217 GB** (`UD-IQ1_S`) – 365 GB | **256–384 GB+** | `glm-5.3` |
| `deepseek-v4.1` | [`unsloth/DeepSeek-V4.1-Flash-1214-GGUF`](https://huggingface.co/unsloth/DeepSeek-V4.1-Flash-1214-GGUF) | `deepseek41` + 8 GB DSpark MTP, **233 GB** (`UD-IQ1_S`) – 507 GB | **256–384 GB+** | `deepseek-v4.1-flash` |
| `kimi-k3` | [`unsloth/Kimi-K3-GGUF`](https://huggingface.co/unsloth/Kimi-K3-GGUF) | ~1T+ MoE (`kimi_k3`) + Vision, **466 GB** (`UD-Q1_0`) – 711 GB | **512 GB+** | `kimi-k3` |

> **Çapraz-Platform Donanım Koruması (macOS / Linux / Windows):** `qwen4 model list` makinenizin RAM, GPU VRAM ve boş disk alanını ölçüp her modelin yanında `[OK]`, `[LLMTuning / needs XGB]` veya `[! Requires XGB+ RAM]` uyarısını gösterir. Donanımı yetersiz bir makinede `qwen4 model <id>` çalıştırıldığında indirmeye başlamadan önce açık bir donanım uyarısı verir ve `[y/N]` onayı ister (`--force` veya `FORCE_LARGE=1` ile aşılabilir).

Kurulum sonrası modelleri yeniden kurmadan tek komutla değiştirebilirsiniz:

```bash
qwen4 model list                             # Aktif ve indirilen modelleri listele
qwen4 uncensored on                          # Tek Qwen4 modelinde 5 ms canlı Heretic-v3 sansürsüz LoRA
qwen4 censored                               # 5 ms canlı standart sansürlü Qwen4'e dön (scale=0.0)
qwen4 model use qwen4-atomic                 # İsteğe bağlı: AtomicChat abliterated AD-IQ2_XXS (196K)
qwen4 model use inkling                      # Inkling-2-Mini-Uncensored'a geç (16GB'ta 8.67 GB)
qwen4 model use inkling --vision             # 0.64 GB Vision (görsel) projektörüyle birlikte aç
qwen4 model use bilge                        # Bilge-9B-Talimat Türkçe chat'e geç (16GB'ta 5.53 GB)
qwen4 model use qwen3-next-80b               # Qwen3-Next-80B-A3B-Instruct'a geç (80B MoE / 3B aktif, ~26 GB IQ2_XXS, 32 GB RAM)
qwen4 prompt security                        # (varsayılan) Security sistem promptu: komut çalıştırmayı ve hassas dosya okumayı engeller — canlı, restart yok
qwen4 prompt assistant                       # Yardımsever genel amaçlı asistan sistem promptu
qwen4 prompt "Kendi özel talimatların buraya" # Herhangi bir özel sistem promptu (canlı, restart yok)
qwen4 prompt none                            # Sistem promptunu tamamen kapat
qwen4 prompt status                          # Aktif preset ve metni göster
qwen4 model use qwen4                        # Varsayılan Unsloth Qwen4-35B-A3B'ye dön
```

## 16 GB Mac'te Turbo Mod Neden ~18 tok/s'den ~49 tok/s'ye Çıkıyor?

Qwen4-35B-A3B; 35B MoE gövdesini (token başına 3B aktif parametre), **20.5B'lik per-layer n-gram Engram tablosunu (Q4'te ~11.52 GB)** ve 2B MTP spekülatif başlığını birleştirir.

macOS, 16 GB Mac'lerde Metal wired bellek limitini varsayılan olarak **~11.84 GiB** ile sınırlar. Bu sınırın altında kalmak için `-ngl 30/35` verildiğinde birkaç katman CPU'ya düşer ve **`llama.cpp` donanımsal `fused top-k mask` optimizasyonunu kapatır** — her katmanda CPU↔GPU senkronizasyonu oluşur. `iogpu.wired_limit_mb=14336` (`14.0 GB`) açıldığında **40 MoE katmanının tamamı + MTP başlığı Metal GPU'da (`-ngl 99`)** çalışır, yalnızca 11.52 GB Engram tablosu NVMe SSD'den `mmap` ile talep üzerine okunur.

## Gerçek Canlı Ölçümler (16 GB Birleşik Bellek — Apple M4 Mac mini)

| Donanım & Profil | Context | Bellek (RSS) | Prefill | Decode Hızı |
|---|---:|---:|---:|---:|
| Apple M4 (16 GB) — `-ngl 30`, `MTP max=2` (stok 16 GB sınırı) | `44,000` | ~9.1 GB (swap) | `15.4 tok/s` | `18.7 tok/s` |
| Apple M2 Pro (16 GB) — `-ngl 35`, `MTP max=2` | `8,192` | 9.01 GB (56.3%) | `21.0 tok/s` | `22.5 tok/s` |
| **Apple M4 (16 GB) — Turbo 80K (`-ngl 99`, `q8_0`, `MTP max=3`)** | **`81,920`** | **12.15 GB (75.9%)** | **`105.5 tok/s`** | **`47.60 tok/s`** (MTP %78.2) |
| **Apple M4 (16 GB) — TurboQuant+ `v1.2.6+` `max16`, Unsloth `UD-IQ2_XXS` (State-Only MTP + AutoDV `65K/Full` + Adaptif MTP, `KV=turbo4/turbo3`)** | **`163,840`** | **12.5–12.8 GB (0 swap)** | **`324.1 t/s` `pp512` / `307.4 t/s` `pp4096` / `272.3 t/s` @ 19.3K** (`216.6` @ 128K, %100 needle) | **`42.54 t/s` ort. (`MTP max=2`, 6/6 bit-exact: `49.3` kod, `51.1` JSON, `52.5` mat, `38.4` TR) / `43.5–48.1 t/s` ort. (`MTP max=3`, tepe `57.1 t/s` JSON)** |
| **Apple M4 (16 GB) — NemoChonk-Nano-95B-A7B `UD-IQ2_XXS` (26.8 GB MoE — Zero-Blit MoE Cache `5.4–5.6 GiB` + Periyodik Soft-Bias Warm-Lock + `r=3` `rs_replay` MTP + `163K` draft sözlük, `KV=turbo4/turbo3`)** | **`200,000`** | **12.51 GB wired (0.0 MB swap)** | **`33.5–34.1 t/s` @ 2.25K** *(0 OOM, `-ub 32`)* | **`20.0–24.9 t/s`** (`21.40 t/s` ort. @ 200K, `24.2–24.9 t/s` JSON, 0 döngü — stok `~0.3 t/s` / taban `-cmoe` `10.9 t/s`'den) |
| **Apple M4 (16 GB) — TurboQuant+ `max16`, Unsloth Sansürlü (`KV=turbo4/turbo3`)** | **`196,608`** | **12.5–12.7 GB (78%)** | **`264.2 tok/s` @ 11K** *(100% needle)* | **`33.8–39.7 tok/s`** (MTP %74.6) |
| **Apple M4 (16 GB) — Opsiyonel `qwen4-atomic` (`AD-IQ2_XXS`, `KV=turbo4/turbo3`)** | **`196,608`** | **12.54 GB (78.4%)** | **`264–275 tok/s`** (`215.6` @ 131.8K needle) | **`33.9–41.1 tok/s`** *(LoRA'sız; TR sohbette Repair LoRA ile `25–29`)* |
| **Apple M4 (16 GB) — Inkling-2-Mini `AD-IQ2_M` + DSpark MTP (*M4 Pro/Max önerilir*)** | **`204,800` / `262,144`** | **10.78 GB** | **`84.6 tok/s` @ 15.3K** | **`16.7–18.65 tok/s`** (DSpark %58–66) |
| **Apple M4 (16 GB) — Bilge-9B-Talimat `compat-Q4_K_M` (TurboQuant+ Wave 2/3, varsayılan `KV=f16/turbo4`, `-ngl 99`, `--jinja`, MTP yok)** | **`40,960`** *(yerel)* | **8.92 GiB RSS** | **`197.9 tok/s` server / `138.71 tok/s` `pp16384`** *(f16/f16 `136.65`'ten +%1.5 hızlı)* | **`18.95 tok/s` (`tg64`)** — **`f16/f16` (`19.20`) hızının %98.7'si** + yarı yarıya KV + yerel `<tool_call>` |
| **Apple M4 (16 GB) — Bilge-9B-Talimat `compat-Q4_K_M` (TurboQuant+ Wave 2/3, `KV=turbo4/turbo4` — 4× küçük KV)** | **`40,960`** *(yerel)* | **~7.1 GiB RSS** | **`136.81 tok/s` `pp16384`** *(Wave 2 öncesi `109.8`'den +%24.6; `f16/f16` ile başa baş)* | **`18.78 tok/s` (`tg64`)** *(Wave 2 öncesi `16.26`'dan +%15.5; **`f16/f16`'nın %97.8'i**)* |
| **Apple M4 (16 GB) — Bilge-9B-Talimat `compat-Q4_K_M` stok `f16/f16` KV (`-fa on`, referans)** | **`40,960`** | **~10.9 GiB RSS** | **`187.10 tok/s` `pp4096` / `136.65 tok/s` `pp16384`** | **`19.20 tok/s` (`tg64`)** — dense 9B bellek bant genişliği tavanı (~120 GB/s); Wave 2 TurboQuant+ %1.3–2.2 içinde kalır |
| **Apple M4 (16 GB) — LLMTuning CPU sayfalama (`-ngl 0`, `--turbo-async`)** | **`8,192`** | **~1.93 GB peak (0 swap)** | **`25.6 tok/s`** | **`16.2 tok/s`** |
| **İş İstasyonu (RTX A4500 16 GB + 64 GB RAM) — Ultra (`--lazy-mode off`, `MTP 4`)** | **`262,144` / `131,072`** | **Engram RAM'de** | **—** | **`65.53 tok/s` @ 256K / `72.88 tok/s` @ 128K** |

## Benchmark Prompt

Farklı iş yüklerinde gerçek dünya decode hızını Web UI veya OpenAI uyumlu istemciniz üzerinden doğrudan ölçmek için aşağıdaki 4 İngilizce prompt'u kopyalayıp deneyebilirsiniz. Güvenilir kararlı `tok/s` ölçümü için **300–500+ token** üreten prompt'lara (1–3) odaklanın; 50–150 token'lık kısa yanıtlar ilk token gecikmesi ve düşünme→metin geçişinden fazla etkilenir.

### 1. Code Generation (Yüksek MTP Kabulü — Gerçek Üst Hız)
*Apple M4 16 GB beklentisi (`Qwen4-35B-A3B-UD-IQ2_XXS`, `KV=turbo4/turbo3`, `MTP max=2`): **40–46 tok/s** (~%75–90 MTP kabul)*

```text
Write a production-quality async Token Bucket + Sliding Window rate limiter class in Python using only the standard library (asyncio, collections, time, dataclasses). Include an in-memory Redis-like TTL cache, per-key rate limits, burst support, an async context manager (`async with limiter.acquire(key):`), and at least 6 thorough unit tests using `unittest.IsolatedAsyncioTestCase`. Output only clean, well-documented, complete code.
```

### 2. Structured JSON Generation (MTP Tavan Hızı)
*Apple M4 16 GB beklentisi: **44–52 tok/s** (~%85–95 MTP kabul — 120 GB/s bellek bant genişliğinin pratik tavanı)*

```text
Generate a valid JSON array of 25 products for an e-commerce REST API. Every product must contain the exact fields: `id` (formatted as `PRD-001`), `sku`, `name`, `category`, `price_usd`, `stock`, `rating`, `tags` (array of 3 strings), `dimensions_cm` (`width`, `height`, `depth`), and `is_active`. Output only valid JSON with no extra explanation.
```

### 3. Long-Form Technical Prose (Kararlı Doğal Dil Decode)
*Apple M4 16 GB beklentisi: **35–40 tok/s** (~%55–70 MTP kabul — 600+ token boyunca kararlı düzyazı hızı)*

```text
Write a comprehensive technical guide explaining KV cache compression, FlashAttention, Mixture-of-Experts (MoE) routing, and Multi-Token Prediction (MTP) in modern large language models. In each section, contrast memory-bandwidth-bound decode with compute-bound prefill, explain why these techniques are critical on 16 GB unified-memory Apple Silicon devices, and walk through long-context (128K+) bottlenecks with concrete numbers. Make it at least 800 words.
```

### 4. Compact Reasoning + Hardware Math (Dengeli Düşünme & Özet)
*Apple M4 16 GB beklentisi: **37–42 tok/s** (düşünme + yapısal özet dengesi)*

```text
When running a 35B-parameter (3B active) MoE model with a 163K context window on a 16 GB Apple M4 Mac mini:
1) Why is token generation speed governed by memory bandwidth (120 GB/s) rather than GPU TFLOPS?
2) Why does MTP speculative decoding yield +45% speedup on code generation but only +15% on free-form chat?
Answer both questions step by step using explicit formulas and numbers.
```

## Sansürlü & Sansürsüz Mod (`Heretic-v3` LoRA — Tek Model, 5 ms Canlı Geçiş)

Varsayılan `qwen4` (Unsloth `UD-IQ2_XXS`) modelinde yalnızca **tek bir 23.4 GB indirmeyle** hem standart sansürlü hem sansürsüz kullanım sunulur:

- **0/40 MoE expert ve 0/30 MTP tensörüne dokunmaz** — çok turlu Türkçe ve araç çağrılı (tool-calling) sohbetlerde bile **%73–78 MTP kabulünü (`37–39 tok/s`)** korur.
- Yeniden başlatmadan veya ekstra 23 GB indirmeden **5 ms'de canlı geçiş**:

```bash
qwen4 uncensored on      # İlk seferde 190 MB Heretic-v3 LoRA indirir & canlı açar (16 GB'ta 160K)
qwen4 censored           # 5 ms'de standart sansürlü moda döner (scale=0.0, sıfır restart)
qwen4 uncensored status  # Aktif LoRA durumunu gösterir
```

Tam 196K gömülü abliterated model isteyenler istediği zaman `qwen4 model use qwen4-atomic` ile geçebilir (`qwen4 censored` ile tekrar standart Unsloth'a döner).

## Sistem Promptu Presetleri (`qwen4 prompt`)

Her `/v1/chat/completions` isteği gateway'den geçer ve aktif sistem promptu burada enjekte edilir — istemcinin gönderdiği sistem mesajının sonuna (yoksa başına) eklenir. Değişiklikler **canlı uygulanır, restart gerekmez**:

| Preset | Ne Yapar |
|---|---|
| `security` *(varsayılan)* | Shell/komut/kod çalıştırmayı, hassas dosya okumayı (`~/.ssh`, `~/.aws`, `.env`, keychain, `/etc/shadow`, credential'lar) ve veri sızdırmayı engeller — kullanıcının dilinde reddeder, güvenli alternatif önerir. Diğer her şey (analiz, yazma, matematik) serbest kalır. **Gateway'de zorunlu kılma:** her istekten tool tanımları (`tools`/`functions`) silinir — ajan istemcileri modele host erişimi VEREMEZ; modelin ürettiği `<tool_call…>` blokları yanıtlardan temizlenir — güvenlik yalnızca prompt uyumuna dayanmaz. |
| `assistant` | Yardımsever, doğru, öz genel amaçlı asistan; karmaşık problemlerde adım adım ilerler, kaynak uydurmaz. |
| `<özel metin>` | Serbest talimatlar (min 10 karakter). |
| `none` | Sistem promptu yok — modelin ham davranışı. |

```bash
qwen4 prompt security        # Varsayılan — güvenli mod
qwen4 prompt assistant       # Genel asistan kişiliği
qwen4 prompt "Sen..."        # Özel talimatlar (canlı)
qwen4 prompt none            # Kapat
qwen4 prompt status          # Aktif preset'i göster
```

> **Not:** preset'ler çalışan gateway process'i tarafından uygulanır. `qwen4` script'ini güncelledikten sonra bir kez `qwen4 stop && qwen4 start -d` çalıştırın ki gateway yeni enjeksiyon kodunu yüklesin; sonraki preset geçişleri her zaman canlıdır.

## Talebe Bağlı Uyku (Auto-Wake Gateway) & 5 dk Prompt Önbelleği

Varsayılan olarak `llama-server`, yalnızca ~10 MB RAM tüketen bir gateway arkasında çalışır (`IDLE_TIMEOUT=300` sn + `--cache-reuse 256` + `-b 2048 -ub 512`):
- **Aktif sohbette (5 dk içinde):** Sistem promptu KV cache'i sıcak tutulur → 2. mesaj ve sonrasında 5K+ token baştan işlenmez (**<0.4 sn** prefill!).
- **5 dk boşta kalınca:** `llama-server` tamamen boşaltılır → Mac **~7 GB RAM** ve sessiz fana döner; yeni mesaj gelince ~1–4 sn'de uyanır.

```bash
qwen4 idle status       # Uyku/uyanıklık durumunu göster
qwen4 idle set 300      # Boşta kalma süresini canlı değiştir (saniye)
qwen4 idle off          # Sürekli RAM'de tut (asla uyuma)
qwen4 sleep / wake      # Elle uyut / uyandır
qwen4 webui off|on      # Web arayüzünü kapat (sadece /v1 API) veya aç
```

## TurboQuant+ Motoru, KV Sıkıştırma & LLMTuning

Varsayılan (`ENGINE=turboquant`) olarak [`alicangnll/turboquant_plus`](https://github.com/alicangnll/turboquant_plus/releases) üzerinden işletim sistemi ve GPU'ya özel derlenmiş `llama-server` (`macos-arm64` Metal, `linux-x64` CUDA / Vulkan / CPU, `linux-arm64` ve `windows-x64` NVIDIA GPU'larda yerleşik CUDA 12.8 veya CPU yedeği — `TURBOQUANT_BACKEND=cuda|vulkan|cpu` ile geçersiz kılınabilir; `turbo4`/`turbo3`/`turbo2` KV + isteğe bağlı 3 aşamalı **LLMTuning** SSD sayfalama) `~/.local/lib/turboquant/` altına kurulur:

```bash
qwen4 engine status                # Aktif motor, sürüm, turbo KV ve LLMTuning durumu
qwen4 engine turboquant [--update] # Hazır TurboQuant+ paketini indir / güncelle
qwen4 engine default               # Sistem / Homebrew llama-server'a dön
qwen4 context 160k                 # Context penceresini değiştir (+ Pi models.json otomatik senkron)
qwen4 kv turbo4/turbo3             # KV cache sıkıştırma tipini değiştir
qwen4 llmtuning on|off|status      # 3 aşamalı LLMTuning ağırlık sayfalamasını aç/kapat
qwen4 profile max16                # 16 GB için güvenli maksimum context profili
```

## Günlük CLI Komutları

```bash
qwen4 start -d                 # Arka planda başlat (http://0.0.0.0:8080)
qwen4 status                   # Sağlık, motor, LLMTuning, Metal wired limiti ve canlı RSS
qwen4 bench                    # Dahili tok/s + MTP kabul testi
qwen4 model list               # Kurulu ve desteklenen modelleri listele
qwen4 uncensored on|off        # 5 ms canlı Heretic-v3 sansürsüz LoRA
qwen4 censored                 # 5 ms canlı standart sansürlü mod
qwen4 auth show|random|set|off # Web Giriş Ekranı & /v1 API şifre yönetimi
qwen4 tunnel on|off|url|status # Cloudflare Tunnel ile güvenli HTTPS paylaşımı
qwen4 setup                    # Kurulum sihirbazını tekrar aç
qwen4 upgrade                  # CLI + TurboQuant+ motorunu son sürüme güncelle
qwen4 logs [server|gateway]    # Sunucu / gateway loglarını izle
qwen4 stop                     # Sunucuyu durdur
qwen4 uninstall [--all]        # Temiz kaldırma
```

## Orca (`Pi` Agent) & OpenAI Uyumlu İstemciler

- **Web Arayüzü:** `http://<mac-ip>:8080`
- **OpenAI Base URL:** `http://<mac-ip>:8080/v1`
- **API Anahtarı:** `qwen4 auth show` çıktısındaki `"<kullanıcı>:<şifre>"` (auth kapalıysa `llamacpp`)
- **Model ID:** `qwen4-35b-a3b` (veya `inkling-2-mini-uncensored`)
- `qwen4 engine`, `qwen4 profile` ve `qwen4 context` çalıştırıldığında varsa `~/.pi/agent/models.json` içindeki `contextWindow` değeri otomatik güncellenir.

## Kaldırma (macOS, Linux & Windows)

```bash
# macOS / Linux etkileşimli kaldırma:
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/uninstall.sh | bash

# Tam temizlik (CLI + ayarlar + modeller + Metal LaunchDaemon):
curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/uninstall.sh | PURGE=1 YES=1 bash
```

```powershell
# Windows (PowerShell):
irm https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/uninstall.ps1 | iex
```

## Kaynaklar & Teşekkür

- Üst proje: [Lihaila/qwen4-mac](https://github.com/Lihaila/qwen4-mac)
- Dinamik GGUF quantları: [unsloth/Qwen4-35B-A3B-GGUF](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF)
- Opsiyonel abliterated Qwen4 & Inkling-2-Mini: [AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF](https://huggingface.co/AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF), [AtomicChat/Inkling-2-Mini-Uncensored-GGUF](https://huggingface.co/AtomicChat/Inkling-2-Mini-Uncensored-GGUF)
- TurboQuant+ / LLMTuning motoru: [alicangnll/turboquant_plus](https://github.com/alicangnll/turboquant_plus) ([TheTom/turboquant_plus](https://github.com/TheTom/turboquant_plus) tabanlı)
- Çıkarım motoru: [ggml-org/llama.cpp](https://github.com/ggml-org/llama.cpp)

## Lisans

MIT (üçüncü parti atıflar için [NOTICE](NOTICE) dosyasına bakın).
