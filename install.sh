#!/usr/bin/env bash
set -euo pipefail

# One-line installer for running Qwen4-35B-A3B locally on 16GB+ Apple Silicon Macs (~48 tok/s + 80K context)
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | bash
#
# Optional env overrides:
#   QUANT=UD-IQ2_XXS              (default auto: UD-IQ2_XXS on 16GB, UD-IQ3_XXS on 24GB, UD-IQ4_XS on 32GB+)
#   NGL=99                        (GPU layers; 99 offloads all 40 layers + activates Metal fused top-k MoE mask)
#   CONTEXT=81920                 (80K context on 16GB Turbo, 98304 on 24GB, 131072 on 32GB+)
#   HOST=0.0.0.0                  (bind address; 0.0.0.0 enables LAN & remote Orca/Pi access, 127.0.0.1 for local-only)
#   PORT=8080                     (HTTP server port)
#   MTP_MAX=3                     (MTP speculative draft depth)
#   UNCENSORED=on                 (optional: download & attach 190 MB Heretic-v3 Uncensored LoRA; default off)
#   AUTH=on                       (enabled by default on 0.0.0.0: generates random password + modern Web Login UI; set AUTH=off to disable)
#   AUTH_USER=admin AUTH_PASS=... (optional: override username or password; if AUTH_PASS omitted when AUTH=on, auto-generates random password)
#   BOOST=1                       (unlock iogpu.wired_limit_mb=14336 on 16GB Macs for -ngl 99 + 80K; set BOOST=0 to skip sudo)
#   HF_ENDPOINT=https://hf-mirror.com  (optional mirror for faster downloads)
#   NO_START=1                    (install & download only, do not start server)

REPO_RAW="${REPO_RAW:-https://raw.githubusercontent.com/alicangnll/qwen4-mac/main}"
HF_ENDPOINT="${HF_ENDPOINT:-https://huggingface.co}"
HF_ENDPOINT="${HF_ENDPOINT%/}"
HF_REPO="unsloth/Qwen4-35B-A3B-GGUF"
LAUNCH_DAEMON="/Library/LaunchDaemons/local.iogpu.wired_limit.plist"

say()  { printf "\033[1;36m==>\033[0m %s\n" "$*"; }
ok()   { printf "\033[1;32m  ✓\033[0m %s\n" "$*"; }
warn() { printf "\033[1;33m  !\033[0m %s\n" "$*"; }
die()  { printf "\033[1;31mError:\033[0m %s\n" "$*" >&2; exit 1; }

# 1. Check macOS & Apple Silicon
[ "$(uname -s)" = "Darwin" ] || die "This installer is built for macOS (Apple Silicon)."
[ "$(uname -m)" = "arm64" ]  || die "Apple Silicon (M1/M2/M3/M4/M5) is required."

CHIP="$(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo 'Apple Silicon')"
MEM_BYTES="$(sysctl -n hw.memsize)"
MEM_GB="$(( MEM_BYTES / 1073741824 ))"

say "Detected: ${CHIP} (${MEM_GB} GB unified memory)"
if [ "$MEM_GB" -lt 16 ]; then
  die "At least 16 GB unified memory is required (detected ${MEM_GB} GB)."
fi

# 2. Unlock Metal wired memory on 16 GB Macs for full 40-layer GPU offload (-ngl 99) + 80K context
WIRED_MB="$(sysctl -n iogpu.wired_limit_mb 2>/dev/null || echo 0)"
if [ "$MEM_GB" -lt 24 ] && [ "${BOOST:-1}" != "0" ] && [ "${WIRED_MB:-0}" -lt 14200 ]; then
  say "Unlocking Metal GPU wired limit (14336 MB) so all 40 MoE layers + fused top-k + 80K context run on GPU..."
  if sudo -n true 2>/dev/null || [ -t 0 ] || [ -e /dev/tty ]; then
    if sudo sysctl -w iogpu.wired_limit_mb=14336 </dev/tty 2>/dev/null; then
      sudo tee "$LAUNCH_DAEMON" >/dev/null </dev/tty <<'PLIST' || true
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>local.iogpu.wired_limit</string>
  <key>ProgramArguments</key>
  <array>
    <string>/usr/sbin/sysctl</string>
    <string>iogpu.wired_limit_mb=14336</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
</dict>
</plist>
PLIST
      sudo chown root:wheel "$LAUNCH_DAEMON" </dev/tty 2>/dev/null || true
      sudo chmod 644 "$LAUNCH_DAEMON" </dev/tty 2>/dev/null || true
      WIRED_MB="$(sysctl -n iogpu.wired_limit_mb 2>/dev/null || echo 0)"
      ok "Metal GPU wired limit unlocked (${WIRED_MB} MB) and persisted across reboots"
    else
      warn "Could not set iogpu.wired_limit_mb automatically; falling back to conservative GPU profile (run 'qwen4 boost' anytime)."
    fi
  else
    warn "Non-interactive shell without passwordless sudo; run 'qwen4 boost' after install for ~48 tok/s + 80K context."
  fi
fi

# 3. Pick optimal defaults by memory tier
if [ -z "${QUANT:-}" ]; then
  if [ "$MEM_GB" -ge 32 ]; then
    QUANT="UD-IQ4_XS"
  elif [ "$MEM_GB" -ge 24 ]; then
    QUANT="UD-IQ3_XXS"
  else
    QUANT="UD-IQ2_XXS"
  fi
fi

if [ -z "${NGL:-}" ]; then
  if [ "$MEM_GB" -ge 24 ] || [ "${WIRED_MB:-0}" -ge 13500 ]; then
    NGL="99"
  elif echo "$CHIP" | grep -qiE "Pro|Max|Ultra"; then
    NGL="35"
  else
    NGL="30"
  fi
fi

if [ -z "${CONTEXT:-}" ]; then
  if [ "$MEM_GB" -ge 32 ]; then
    CONTEXT="131072"
  elif [ "$MEM_GB" -ge 24 ]; then
    CONTEXT="98304"
  elif [ "${WIRED_MB:-0}" -ge 14200 ]; then
    CONTEXT="81920"
  elif [ "${WIRED_MB:-0}" -ge 13500 ]; then
    if [ "${UNCENSORED:-off}" = "on" ]; then
      CONTEXT="65536"
    else
      CONTEXT="81920"
    fi
  else
    CONTEXT="16384"
  fi
fi

HOST="${HOST:-0.0.0.0}"
PORT="${PORT:-8080}"
SLOTS="${SLOTS:-1}"
MTP="${MTP:-on}"
MTP_MAX="${MTP_MAX:-3}"
KV_TYPE="${KV_TYPE:-q8_0}"
REASONING_PRESERVE="${REASONING_PRESERVE:-off}"
UNCENSORED="${UNCENSORED:-off}"
WEBUI="${WEBUI:-on}"
IDLE_UNLOAD="${IDLE_UNLOAD:-on}"
IDLE_TIMEOUT="${IDLE_TIMEOUT:-10}"
KEEPALIVE_INTERVAL="${KEEPALIVE_INTERVAL:-15}"
TUNNEL_PROTOCOL="${TUNNEL_PROTOCOL:-http2}"
POLL_LEVEL="${POLL_LEVEL:-0}"
CACHE_RAM="${CACHE_RAM:-0}"
NO_WARMUP="${NO_WARMUP:-on}"
THREADS="${THREADS:-auto}"
AUTH="${AUTH:-on}"
AUTH_USER="${AUTH_USER:-}"
AUTH_PASS="${AUTH_PASS:-}"
if [ "$AUTH" != "off" ] && [ "$AUTH" != "0" ]; then
  AUTH_USER="${AUTH_USER:-admin}"
  if [ -z "$AUTH_PASS" ]; then
    AUTH_PASS="$(python3 -c 'import secrets; print(secrets.token_urlsafe(18))')"
  fi
fi
MODEL_DIR="${MODEL_DIR:-${HOME}/models/Qwen4-35B-A3B-${QUANT}}"

ok "Selected profile: ${QUANT} | -ngl ${NGL} | -c ${CONTEXT} | -np ${SLOTS} | MTP ${MTP} (max=${MTP_MAX}) | host ${HOST}"

# 4. Check free disk space (~26 GB minimum if shards not already downloaded)
SHARD1_NAME="Qwen4-35B-A3B-${QUANT}-00001-of-00002.gguf"
SHARD2_NAME="Qwen4-35B-A3B-${QUANT}-00002-of-00002.gguf"
SHARD1_PATH="${MODEL_DIR}/${SHARD1_NAME}"
SHARD2_PATH="${MODEL_DIR}/${SHARD2_NAME}"

if [ ! -f "$SHARD1_PATH" ] || [ ! -f "$SHARD2_PATH" ]; then
  FREE_GB="$(df -g "${HOME}" | awk 'NR==2 {print $4}')"
  if [ "${FREE_GB:-0}" -lt 26 ]; then
    die "Not enough free disk space (${FREE_GB} GB free). At least 26 GB is needed for ${QUANT}."
  fi
  ok "Disk space ok (${FREE_GB} GB available)"
fi

# 5. Install or upgrade llama.cpp via Homebrew
if ! command -v brew >/dev/null 2>&1; then
  die "Homebrew is required. Install it from https://brew.sh and re-run."
fi

say "Checking llama.cpp..."
if ! command -v llama-server >/dev/null 2>&1; then
  say "Installing llama.cpp via Homebrew..."
  (yes || true) | HOMEBREW_NO_AUTO_UPDATE=1 brew install llama.cpp
elif ! llama-server --help 2>&1 | grep -q -- "--lazy-mode"; then
  say "Upgrading llama.cpp for Qwen4 --lazy-mode support..."
  (yes || true) | HOMEBREW_NO_AUTO_UPDATE=1 brew upgrade llama.cpp
fi

if ! llama-server --help 2>&1 | grep -q -- "--lazy-mode"; then
  die "Your llama-server does not support --lazy-mode yet. Run: brew update && brew upgrade llama.cpp"
fi
ok "llama-server ready: $(llama-server --version 2>&1 | head -n 1)"

# 5b. Install cloudflared (optional, for 'qwen4 tunnel' Cloudflare Tunnel support)
if ! command -v cloudflared >/dev/null 2>&1; then
  say "Installing cloudflared via Homebrew (for 'qwen4 tunnel' / public URL support)..."
  (yes || true) | HOMEBREW_NO_AUTO_UPDATE=1 brew install cloudflared || warn "cloudflared install failed (you can install it later: brew install cloudflared)"
else
  ok "cloudflared already installed ($(cloudflared --version 2>&1 | head -n 1))"
fi

# 6. Download both GGUF shards in parallel (resumable)
mkdir -p "$MODEL_DIR"
URL1="${HF_ENDPOINT}/${HF_REPO}/resolve/main/${QUANT}/${SHARD1_NAME}"
URL2="${HF_ENDPOINT}/${HF_REPO}/resolve/main/${QUANT}/${SHARD2_NAME}"

say "Downloading Qwen4-35B-A3B ${QUANT} from ${HF_ENDPOINT} (resumable, 2 shards in parallel)..."
echo "  Destination: ${MODEL_DIR}"
echo "  Tip: if HuggingFace is slow in your region, stop (Ctrl+C) and re-run with:"
echo "       HF_ENDPOINT=https://hf-mirror.com curl -fsSL ${REPO_RAW}/install.sh | HF_ENDPOINT=https://hf-mirror.com bash"
echo ""

curl -fL -C - --retry 5 --retry-delay 3 --progress-bar -o "$SHARD1_PATH" "$URL1" &
PID1=$!
curl -fL -C - --retry 5 --retry-delay 3 -sS -o "$SHARD2_PATH" "$URL2" &
PID2=$!

FAIL=0
wait "$PID1" || FAIL=1
wait "$PID2" || FAIL=1
[ "$FAIL" -eq 0 ] || die "Download interrupted. Re-run the exact same command to resume from where it stopped."

ok "Shard 1 ready: $(du -h "$SHARD1_PATH" | cut -f1)"
ok "Shard 2 ready (Engram table): $(du -h "$SHARD2_PATH" | cut -f1)"

# 7. Install qwen4 helper CLI and save config
BIN_DIR="${HOME}/.local/bin"
CONF_DIR="${HOME}/.config/qwen4-mac"
mkdir -p "$BIN_DIR" "$CONF_DIR"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || true)"
if [ -n "$SCRIPT_DIR" ] && [ -f "${SCRIPT_DIR}/qwen4" ]; then
  cp "${SCRIPT_DIR}/qwen4" "${BIN_DIR}/qwen4"
else
  curl -fsSL "${REPO_RAW}/qwen4" -o "${BIN_DIR}/qwen4"
fi
chmod +x "${BIN_DIR}/qwen4"

cat > "${CONF_DIR}/config.env" <<EOF
QUANT="${QUANT}"
MODEL_DIR="${MODEL_DIR}"
HOST="${HOST}"
PORT="${PORT}"
CONTEXT="${CONTEXT}"
NGL="${NGL}"
SLOTS="${SLOTS}"
MTP="${MTP}"
MTP_MAX="${MTP_MAX}"
KV_TYPE="${KV_TYPE}"
REASONING_PRESERVE="${REASONING_PRESERVE}"
UNCENSORED="${UNCENSORED}"
WEBUI="${WEBUI}"
IDLE_UNLOAD="${IDLE_UNLOAD}"
IDLE_TIMEOUT="${IDLE_TIMEOUT}"
KEEPALIVE_INTERVAL="${KEEPALIVE_INTERVAL}"
TUNNEL_PROTOCOL="${TUNNEL_PROTOCOL}"
POLL_LEVEL="${POLL_LEVEL}"
CACHE_RAM="${CACHE_RAM}"
NO_WARMUP="${NO_WARMUP}"
THREADS="${THREADS}"
AUTH_USER="${AUTH_USER}"
AUTH_PASS="${AUTH_PASS}"
ALIAS="qwen4-35b-a3b"
EOF
chmod 600 "${CONF_DIR}/config.env"

ok "Installed CLI to ${BIN_DIR}/qwen4"
ok "Saved config to ${CONF_DIR}/config.env"

case ":${PATH}:" in
  *":${BIN_DIR}:"*) ;;
  *)
    warn "${BIN_DIR} is not in your PATH. Add this to ~/.zshrc:"
    echo "    export PATH=\"\$HOME/.local/bin:\$PATH\""
    ;;
esac

# 8. Start server unless NO_START=1
if [ "${NO_START:-0}" = "1" ]; then
  echo ""
  say "Installation complete! Start anytime with:"
  echo "  ${BIN_DIR}/qwen4 start -d"
  exit 0
fi

echo ""
"${BIN_DIR}/qwen4" start -d
echo ""
if [ -n "$AUTH_USER" ] && [ -n "$AUTH_PASS" ]; then
  say "Web Login UI & OpenAI /v1 API Credentials (saved to ${CONF_DIR}/config.env):"
  echo "  Username:   ${AUTH_USER}"
  echo "  Password:   ${AUTH_PASS}"
  echo "  OpenAI Key: ${AUTH_USER}:${AUTH_PASS}"
  echo ""
fi
say "All set! Quick commands:"
echo "  qwen4 status                 # check RAM usage, Metal wired limit, and server health"
echo "  qwen4 bench                  # run a built-in tok/s benchmark"
echo "  qwen4 auth random [user]     # rotate to a new random password"
echo "  qwen4 auth show              # print current username, password & apiKey"
echo "  qwen4 uncensored on|off      # hot-toggle Heretic-v3 Uncensored LoRA (~190 MB)"
echo "  qwen4 boost                  # unlock Metal wired limit (-ngl 99 on 16GB Macs)"
echo "  qwen4 stop        # stop background server"
echo "  qwen4 uninstall   # cleanly remove CLI & config"
