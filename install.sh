#!/usr/bin/env bash
set -euo pipefail

# One-line installer for running Qwen4-35B-A3B or Muse-Glimmer-1.5-30B-Uncensored locally on 16GB+ Apple Silicon Macs
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | bash
#     (opens a native macOS GUI picker to choose model & options; falls back to terminal menu over SSH)
#   curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | MODEL=muse-glimmer bash
#     (skip GUI picker and install directly)
#
# Optional env overrides:
#   MODEL=                        (leave unset for GUI picker; or set qwen4 | muse-glimmer | choose)
#   NO_GUI=1 / YES=1              (skip GUI/menu picker and use defaults or env overrides)
#   QUANT=                        (auto by RAM; qwen4: UD-IQ2_XXS/UD-IQ3_XXS/UD-IQ4_XS; muse-glimmer: IQ2_M/IQ4_XS/Q5_K_M/Q6_K)
#   VISION=off                    (muse-glimmer only: set VISION=on to also download 3.85 GB mmproj vision projector)
#   MMPROJ_QUANT=                 (muse-glimmer vision projector: auto F16 on 16GB, BF16 on 24GB+)
#   NGL=99                        (GPU layers; 99 offloads all layers to Metal GPU)
#   CONTEXT=81920                 (80K context on 16GB Turbo for qwen4, 64K for muse-glimmer, 98304 on 24GB, 131072 on 32GB+)
#   HOST=0.0.0.0                  (bind address; 0.0.0.0 enables LAN & remote Orca/Pi access, 127.0.0.1 for local-only)
#   PORT=8080                     (HTTP server port)
#   MTP_MAX=3                     (qwen4 only: MTP speculative draft depth)
#   UNCENSORED=on                 (qwen4 only: download & attach 190 MB Heretic-v3 LoRA; muse-glimmer is already uncensored)
#   AUTH=on                       (enabled by default on 0.0.0.0: generates random password + modern Web Login UI; set AUTH=off to disable)
#   AUTH_USER=admin AUTH_PASS=... (optional: override username or password; if AUTH_PASS omitted when AUTH=on, auto-generates random password)
#   BOOST=1                       (unlock iogpu.wired_limit_mb=14336 on 16GB Macs for -ngl 99 + 80K; set BOOST=0 to skip sudo)
#   HF_ENDPOINT=https://hf-mirror.com  (optional mirror for faster downloads)
#   NO_START=1                    (install & download only, do not start server)

REPO_RAW="${REPO_RAW:-https://raw.githubusercontent.com/alicangnll/qwen4-mac/main}"
HF_ENDPOINT="${HF_ENDPOINT:-https://huggingface.co}"
HF_ENDPOINT="${HF_ENDPOINT%/}"
QWEN4_HF_REPO="unsloth/Qwen4-35B-A3B-GGUF"
MUSE_HF_REPO="AtomicChat/Muse-Glimmer-1.5-30B-Uncensored-GGUF"
HERETIC_LORA_REL="OS-Software/Qwen4-35B-A3B-Uncensored-Heretic-v3-GGUF/resolve/main/lora/Qwen4-35B-A3B-Uncensored-Heretic-v3-LoRA.gguf"
LAUNCH_DAEMON="/Library/LaunchDaemons/local.iogpu.wired_limit.plist"

say()  { printf "\033[1;36m==>\033[0m %s\n" "$*"; }
ok()   { printf "\033[1;32m  ✓\033[0m %s\n" "$*"; }
warn() { printf "\033[1;33m  !\033[0m %s\n" "$*"; }
die()  { printf "\033[1;31mError:\033[0m %s\n" "$*" >&2; exit 1; }

normalize_model() {
  local raw
  raw="$(printf '%s' "${1:-qwen4}" | tr '[:upper:]' '[:lower:]')"
  case "$raw" in
    qwen4|qwen4-35b|qwen4-35b-a3b|"") echo "qwen4" ;;
    muse-glimmer|muse|glimmer|muse-glimmer-1.5|muse-glimmer-1.5-30b|muse-glimmer-uncensored|muse-glimmer-1.5-30b-uncensored) echo "muse-glimmer" ;;
    *) die "Unsupported MODEL '${1}'. Supported models: qwen4, muse-glimmer" ;;
  esac
}

MODEL_EXPLICIT=0
if [ -n "${MODEL:-}" ] && [ "${MODEL}" != "choose" ]; then
  MODEL_EXPLICIT=1
fi
NO_GUI="${NO_GUI:-0}"
YES="${YES:-0}"

# Optional CLI flags: --model <qwen4|muse-glimmer>, --choose, --no-gui, --yes
while [ $# -gt 0 ]; do
  case "$1" in
    --model|-m) MODEL="${2:-}"; MODEL_EXPLICIT=1; shift ;;
    --choose|--interactive|--gui) MODEL="choose"; MODEL_EXPLICIT=0 ;;
    --no-gui) NO_GUI=1 ;;
    -y|--yes) YES=1; NO_GUI=1 ;;
    *) die "Unknown installer argument: $1" ;;
  esac
  shift
done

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

# 1b. Simple graphical (native macOS) or terminal model picker when MODEL was not passed explicitly
gui_available() {
  [ "$NO_GUI" != "1" ] && \
  [ "$YES" != "1" ] && \
  [ -z "${SSH_CONNECTION:-}" ] && \
  [ -z "${SSH_TTY:-}" ] && \
  command -v osascript >/dev/null 2>&1 && \
  [ "$(launchctl managername 2>/dev/null || true)" = "Aqua" ]
}

gui_choose() {
  local title="$1" prompt="$2" ok_btn="$3"
  shift 3
  osascript - "$title" "$prompt" "$ok_btn" "$@" <<'APPLESCRIPT'
on run argv
  set dlgTitle to item 1 of argv
  set dlgPrompt to item 2 of argv
  set okLabel to item 3 of argv
  set optList to items 4 thru -1 of argv
  tell me to activate
  set picked to choose from list optList with title dlgTitle with prompt dlgPrompt default items {item 1 of optList} OK button name okLabel cancel button name "Cancel"
  if picked is false then
    return "__CANCELLED__"
  end if
  return item 1 of picked
end run
APPLESCRIPT
}

if [ "$MEM_GB" -ge 32 ]; then
  _Q4_Q="UD-IQ4_XS"; _Q4_SZ="~31 GB"
elif [ "$MEM_GB" -ge 24 ]; then
  _Q4_Q="UD-IQ3_XXS"; _Q4_SZ="~26 GB"
else
  _Q4_Q="UD-IQ2_XXS"; _Q4_SZ="~23.4 GB"
fi

if [ "$MEM_GB" -ge 48 ]; then
  _MG_Q="Q6_K"; _MG_SZ="22.9 GB"
elif [ "$MEM_GB" -ge 32 ]; then
  _MG_Q="Q5_K_M"; _MG_SZ="19.8 GB"
elif [ "$MEM_GB" -ge 24 ]; then
  _MG_Q="IQ4_XS"; _MG_SZ="15.2 GB"
else
  _MG_Q="IQ2_M"; _MG_SZ="9.85 GB"
fi

run_gui_picker() {
  local prompt="Detected: ${CHIP} (${MEM_GB} GB RAM)
Choose what you want to install:"
  local opt1="1) Qwen4-35B-A3B — Fast Default (${_Q4_Q}, ${_Q4_SZ}, ~45 tok/s)"
  local opt2="2) Qwen4-35B-A3B + Uncensored LoRA (${_Q4_Q} + 190 MB Heretic-v3)"
  local opt3="3) Muse-Glimmer-1.5-30B-Uncensored — 30B Dense (${_MG_Q}, ${_MG_SZ})"
  local opt4="4) Muse-Glimmer-1.5-30B-Uncensored + Vision (${_MG_Q} + 3.85 GB mmproj)"
  local opt5="5) Custom — Pick model & quantization manually..."

  local sel
  sel="$(gui_choose "qwen4-mac Installer" "$prompt" "Install" "$opt1" "$opt2" "$opt3" "$opt4" "$opt5" 2>/dev/null || echo "__GUI_ERR__")"
  if [ "$sel" = "__GUI_ERR__" ] || [ -z "$sel" ]; then
    return 1
  fi
  if [ "$sel" = "__CANCELLED__" ]; then
    say "Installation cancelled."
    exit 0
  fi

  case "$sel" in
    "1)"*) MODEL="qwen4"; UNCENSORED="${UNCENSORED:-off}" ;;
    "2)"*) MODEL="qwen4"; UNCENSORED="on" ;;
    "3)"*) MODEL="muse-glimmer"; VISION="${VISION:-off}" ;;
    "4)"*) MODEL="muse-glimmer"; VISION="on" ;;
    "5)"*)
      local m_sel q_sel ex_sel
      m_sel="$(gui_choose "qwen4-mac Installer — Step 1/3" "Choose base model:" "Next" \
        "Qwen4-35B-A3B (35B MoE / 3B active, fastest on Mac)" \
        "Muse-Glimmer-1.5-30B-Uncensored (Meta 30B Dense, baked uncensored)")"
      [ "$m_sel" = "__CANCELLED__" ] && { say "Installation cancelled."; exit 0; }
      case "$m_sel" in
        Muse-Glimmer*)
          MODEL="muse-glimmer"
          q_sel="$(gui_choose "qwen4-mac Installer — Step 2/3" "Choose quantization for ${MEM_GB} GB Mac (recommended: ${_MG_Q}):" "Next" \
            "IQ2_M (9.85 GB — 16 GB Mac recommended)" \
            "IQ2_XXS (7.96 GB — 16 GB lightest)" \
            "IQ2_S (9.13 GB — 16 GB light)" \
            "Q2_K (10.69 GB — 16 GB)" \
            "IQ3_XXS (11.14 GB — 16 GB tight)" \
            "IQ3_S (12.52 GB — 24 GB Mac)" \
            "IQ4_XS (15.22 GB — 24 GB Mac recommended)" \
            "Q4_K_M (16.94 GB — 24 GB+ Mac)" \
            "Q5_K_M (19.81 GB — 32 GB Mac recommended)" \
            "Q6_K (22.87 GB — 48 GB+ Mac)" \
            "Q8_0 (29.61 GB — 64 GB+ Mac)")"
          [ "$q_sel" = "__CANCELLED__" ] && { say "Installation cancelled."; exit 0; }
          QUANT="${q_sel%% *}"
          ex_sel="$(gui_choose "qwen4-mac Installer — Step 3/3" "Include Vision projector (image input, +3.85 GB)?" "Install" \
            "No — Text Only (recommended on 16 GB)" \
            "Yes — Add Vision Projector (+3.85 GB mmproj)")"
          [ "$ex_sel" = "__CANCELLED__" ] && { say "Installation cancelled."; exit 0; }
          case "$ex_sel" in Yes*) VISION="on" ;; *) VISION="off" ;; esac
          ;;
        *)
          MODEL="qwen4"
          q_sel="$(gui_choose "qwen4-mac Installer — Step 2/3" "Choose quantization for ${MEM_GB} GB Mac (recommended: ${_Q4_Q}):" "Next" \
            "UD-IQ2_XXS (~23.4 GB — 16 GB Mac recommended)" \
            "UD-IQ3_XXS (~26 GB — 24 GB Mac recommended)" \
            "UD-IQ4_XS (~31 GB — 32 GB+ Mac recommended)")"
          [ "$q_sel" = "__CANCELLED__" ] && { say "Installation cancelled."; exit 0; }
          QUANT="${q_sel%% *}"
          ex_sel="$(gui_choose "qwen4-mac Installer — Step 3/3" "Enable Heretic-v3 Uncensored LoRA (+190 MB)?" "Install" \
            "No — Standard Qwen4-35B-A3B" \
            "Yes — Enable Heretic-v3 Uncensored LoRA (+190 MB)")"
          [ "$ex_sel" = "__CANCELLED__" ] && { say "Installation cancelled."; exit 0; }
          case "$ex_sel" in Yes*) UNCENSORED="on" ;; *) UNCENSORED="off" ;; esac
          ;;
      esac
      ;;
  esac
  return 0
}

run_tui_picker() {
  echo ""
  say "Choose a model to install (${CHIP}, ${MEM_GB} GB RAM):"
  echo "  1) Qwen4-35B-A3B — Fast Default (${_Q4_Q}, ${_Q4_SZ}, ~45 tok/s)"
  echo "  2) Qwen4-35B-A3B + Uncensored LoRA (${_Q4_Q} + 190 MB Heretic-v3)"
  echo "  3) Muse-Glimmer-1.5-30B-Uncensored — 30B Dense (${_MG_Q}, ${_MG_SZ})"
  echo "  4) Muse-Glimmer-1.5-30B-Uncensored + Vision (${_MG_Q} + 3.85 GB mmproj)"
  printf "Select [1-4] (default 1, q to cancel): "
  local _choice=""
  read -r _choice </dev/tty || _choice="1"
  case "${_choice:-1}" in
    q|Q|cancel) say "Installation cancelled."; exit 0 ;;
    2) MODEL="qwen4"; UNCENSORED="on" ;;
    3|muse|muse-glimmer|glimmer) MODEL="muse-glimmer"; VISION="off" ;;
    4) MODEL="muse-glimmer"; VISION="on" ;;
    *) MODEL="qwen4" ;;
  esac
}

if [ "$MODEL_EXPLICIT" -eq 0 ] && [ "$YES" != "1" ]; then
  if gui_available; then
    say "Opening macOS model selector..."
    if ! run_gui_picker; then
      if [ -t 0 ] || [ -e /dev/tty ]; then
        run_tui_picker
      else
        MODEL="qwen4"
      fi
    fi
  elif [ -t 0 ] || [ -e /dev/tty ]; then
    run_tui_picker
  else
    MODEL="qwen4"
  fi
fi

MODEL="$(normalize_model "${MODEL:-qwen4}")"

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

# 3. Pick optimal defaults by model & memory tier
if [ "$MODEL" = "muse-glimmer" ]; then
  HF_REPO="$MUSE_HF_REPO"
  MODEL_DISPLAY="Muse-Glimmer-1.5-30B-Uncensored"
  if [ -z "${QUANT:-}" ]; then
    if [ "$MEM_GB" -ge 48 ]; then
      QUANT="Q6_K"
    elif [ "$MEM_GB" -ge 32 ]; then
      QUANT="Q5_K_M"
    elif [ "$MEM_GB" -ge 24 ]; then
      QUANT="IQ4_XS"
    else
      QUANT="IQ2_M"
    fi
  fi
  case "$QUANT" in
    IQ2_XXS|IQ2_XS|IQ2_S|IQ2_M|Q2_K|IQ3_XXS|IQ3_S|Q3_K_M|IQ4_XS|Q4_K_M|Q5_K_M|Q6_K|Q8_0) ;;
    *) die "Unsupported QUANT '${QUANT}' for muse-glimmer. Valid: IQ2_XXS, IQ2_XS, IQ2_S, IQ2_M, Q2_K, IQ3_XXS, IQ3_S, Q3_K_M, IQ4_XS, Q4_K_M, Q5_K_M, Q6_K, Q8_0" ;;
  esac
else
  HF_REPO="$QWEN4_HF_REPO"
  MODEL_DISPLAY="Qwen4-35B-A3B"
  if [ -z "${QUANT:-}" ]; then
    if [ "$MEM_GB" -ge 32 ]; then
      QUANT="UD-IQ4_XS"
    elif [ "$MEM_GB" -ge 24 ]; then
      QUANT="UD-IQ3_XXS"
    else
      QUANT="UD-IQ2_XXS"
    fi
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
    if [ "$MODEL" = "muse-glimmer" ]; then
      CONTEXT="65536"
    else
      CONTEXT="81920"
    fi
  elif [ "${WIRED_MB:-0}" -ge 13500 ]; then
    if [ "$MODEL" = "muse-glimmer" ] || [ "${UNCENSORED:-off}" = "on" ]; then
      CONTEXT="65536"
    else
      CONTEXT="81920"
    fi
  else
    CONTEXT="16384"
  fi
fi

BATCH_SIZE="${BATCH_SIZE:-}"
UBATCH_SIZE="${UBATCH_SIZE:-}"
if [ "$MODEL" = "muse-glimmer" ] && [ "$MEM_GB" -lt 24 ]; then
  # Trim Metal compute/logits scratch (~500 MB saved on 202K vocab) so 16 GB Mac mini stays well under wired cap
  BATCH_SIZE="${BATCH_SIZE:-1024}"
  UBATCH_SIZE="${UBATCH_SIZE:-256}"
fi

HOST="${HOST:-0.0.0.0}"
PORT="${PORT:-8080}"
SLOTS="${SLOTS:-1}"
KV_TYPE="${KV_TYPE:-q8_0}"
REASONING_PRESERVE="${REASONING_PRESERVE:-off}"
VISION="${VISION:-off}"
if [ -z "${MMPROJ_QUANT:-}" ]; then
  if [ "$MEM_GB" -lt 24 ]; then
    MMPROJ_QUANT="F16"
  else
    MMPROJ_QUANT="BF16"
  fi
fi
MMPROJ_FILE=""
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

if [ "$MODEL" = "muse-glimmer" ]; then
  MTP="off"
  MTP_MAX="0"
  LAZY_MODE="off"
  UNCENSORED="baked"
  ALIAS="${ALIAS:-muse-glimmer-1.5-30b-uncensored}"
  MODEL_DIR="${MODEL_DIR:-${HOME}/models/Muse-Glimmer-1.5-30B-Uncensored-${QUANT}}"
  MODEL_FILE_NAME="Muse-Glimmer-1.5-30B-Uncensored-${QUANT}.gguf"
  MODEL_FILE_PATH="${MODEL_DIR}/${MODEL_FILE_NAME}"
  if [ "$VISION" = "on" ] || [ "$VISION" = "1" ]; then
    case "$MMPROJ_QUANT" in
      BF16|F16) ;;
      *) die "Unsupported MMPROJ_QUANT '${MMPROJ_QUANT}' (expected BF16 or F16)." ;;
    esac
    if [ "$MEM_GB" -lt 24 ]; then
      warn "16 GB Mac detected with VISION=on: 3.85 GB mmproj will run on CPU (--no-mmproj-offload) to keep Metal GPU memory safe."
    fi
    MMPROJ_NAME="mmproj-Muse-Glimmer-1.5-30B-Uncensored-${MMPROJ_QUANT}.gguf"
    MMPROJ_FILE="${MODEL_DIR}/${MMPROJ_NAME}"
  fi
  if [ "$MEM_GB" -lt 24 ]; then
    case "$QUANT" in
      IQ2_XXS|IQ2_XS|IQ2_S|IQ2_M|Q2_K|IQ3_XXS) ;;
      *) warn "QUANT=${QUANT} exceeds typical 16 GB Mac mini RAM budget; IQ2_M (9.85 GB) or IQ2_XXS (7.96 GB) is recommended on 16 GB." ;;
    esac
  fi
  ok "Selected model: ${MODEL_DISPLAY} (${QUANT}) | -ngl ${NGL} | -c ${CONTEXT} | -np ${SLOTS} | vision ${VISION} | host ${HOST}"
else
  MTP="${MTP:-on}"
  MTP_MAX="${MTP_MAX:-3}"
  LAZY_MODE="${LAZY_MODE:-on}"
  UNCENSORED="${UNCENSORED:-off}"
  ALIAS="${ALIAS:-qwen4-35b-a3b}"
  MODEL_DIR="${MODEL_DIR:-${HOME}/models/Qwen4-35B-A3B-${QUANT}}"
  MODEL_FILE_PATH=""
  ok "Selected model: ${MODEL_DISPLAY} (${QUANT}) | -ngl ${NGL} | -c ${CONTEXT} | -np ${SLOTS} | MTP ${MTP} (max=${MTP_MAX}) | host ${HOST}"
fi

# 4. Check free disk space
if [ "$MODEL" = "muse-glimmer" ]; then
  case "$QUANT" in
    IQ2_XXS) NEED_GB=10 ;;
    IQ2_XS|IQ2_S) NEED_GB=11 ;;
    IQ2_M) NEED_GB=12 ;;
    Q2_K|IQ3_XXS) NEED_GB=13 ;;
    IQ3_S) NEED_GB=15 ;;
    Q3_K_M) NEED_GB=16 ;;
    IQ4_XS) NEED_GB=17 ;;
    Q4_K_M) NEED_GB=19 ;;
    Q5_K_M) NEED_GB=22 ;;
    Q6_K) NEED_GB=25 ;;
    Q8_0) NEED_GB=32 ;;
    *) NEED_GB=16 ;;
  esac
  if [ -n "$MMPROJ_FILE" ] && [ ! -f "$MMPROJ_FILE" ]; then
    NEED_GB=$(( NEED_GB + 4 ))
  fi
  if [ ! -f "$MODEL_FILE_PATH" ]; then
    FREE_GB="$(df -g "${HOME}" | awk 'NR==2 {print $4}')"
    if [ "${FREE_GB:-0}" -lt "$NEED_GB" ]; then
      die "Not enough free disk space (${FREE_GB} GB free). At least ${NEED_GB} GB is needed for ${MODEL_DISPLAY} ${QUANT}."
    fi
    ok "Disk space ok (${FREE_GB} GB available, need ~${NEED_GB} GB)"
  fi
else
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

# 6. Download GGUF model file(s) (resumable)
mkdir -p "$MODEL_DIR"
if [ "$MODEL" = "muse-glimmer" ]; then
  URL_MODEL="${HF_ENDPOINT}/${HF_REPO}/resolve/main/${MODEL_FILE_NAME}"
  say "Downloading ${MODEL_DISPLAY} ${QUANT} from ${HF_ENDPOINT} (resumable)..."
  echo "  Destination: ${MODEL_FILE_PATH}"
  echo "  Tip: if HuggingFace is slow in your region, stop (Ctrl+C) and re-run with:"
  echo "       curl -fsSL ${REPO_RAW}/install.sh | MODEL=muse-glimmer HF_ENDPOINT=https://hf-mirror.com bash"
  echo ""
  curl -fL -C - --retry 5 --retry-delay 3 --progress-bar -o "$MODEL_FILE_PATH" "$URL_MODEL" \
    || die "Download interrupted. Re-run the exact same command to resume from where it stopped."
  ok "Model ready: $(du -h "$MODEL_FILE_PATH" | cut -f1)"

  if [ -n "$MMPROJ_FILE" ]; then
    URL_MMPROJ="${HF_ENDPOINT}/${HF_REPO}/resolve/main/${MMPROJ_NAME}"
    say "Downloading Muse-Glimmer vision projector (${MMPROJ_QUANT}, ~3.85 GB)..."
    curl -fL -C - --retry 5 --retry-delay 3 --progress-bar -o "$MMPROJ_FILE" "$URL_MMPROJ" \
      || die "Vision projector download interrupted. Re-run to resume."
    ok "Vision projector ready: $(du -h "$MMPROJ_FILE" | cut -f1)"
  fi
else
  URL1="${HF_ENDPOINT}/${HF_REPO}/resolve/main/${QUANT}/${SHARD1_NAME}"
  URL2="${HF_ENDPOINT}/${HF_REPO}/resolve/main/${QUANT}/${SHARD2_NAME}"

  say "Downloading Qwen4-35B-A3B ${QUANT} from ${HF_ENDPOINT} (resumable, 2 shards in parallel)..."
  echo "  Destination: ${MODEL_DIR}"
  echo "  Tip: if HuggingFace is slow in your region, stop (Ctrl+C) and re-run with:"
  echo "       curl -fsSL ${REPO_RAW}/install.sh | HF_ENDPOINT=https://hf-mirror.com bash"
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

  if [ "$UNCENSORED" = "on" ]; then
    LORA_DEST="${MODEL_DIR}/lora/Qwen4-35B-A3B-Uncensored-Heretic-v3-LoRA.gguf"
    if [ ! -f "$LORA_DEST" ]; then
      mkdir -p "$(dirname "$LORA_DEST")"
      say "Downloading Heretic-v3 Uncensored LoRA (~190 MB)..."
      curl -fL -C - --retry 5 --retry-delay 3 --progress-bar -o "$LORA_DEST" "${HF_ENDPOINT}/${HERETIC_LORA_REL}" \
        || die "LoRA download interrupted. Re-run to resume."
    fi
    ok "Heretic-v3 Uncensored LoRA ready: $(du -h "$LORA_DEST" | cut -f1)"
  fi
fi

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
MODEL="${MODEL}"
QUANT="${QUANT}"
MODEL_DIR="${MODEL_DIR}"
MODEL_FILE="${MODEL_FILE_PATH}"
MMPROJ_FILE="${MMPROJ_FILE}"
HOST="${HOST}"
PORT="${PORT}"
CONTEXT="${CONTEXT}"
NGL="${NGL}"
SLOTS="${SLOTS}"
MTP="${MTP}"
MTP_MAX="${MTP_MAX}"
LAZY_MODE="${LAZY_MODE}"
KV_TYPE="${KV_TYPE}"
BATCH_SIZE="${BATCH_SIZE}"
UBATCH_SIZE="${UBATCH_SIZE}"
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
ALIAS="${ALIAS}"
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
echo "  qwen4 model list             # list/switch between Qwen4-35B-A3B and Muse-Glimmer-1.5-30B-Uncensored"
echo "  qwen4 bench                  # run a built-in tok/s benchmark"
echo "  qwen4 auth random [user]     # rotate to a new random password"
echo "  qwen4 auth show              # print current username, password & apiKey"
if [ "$MODEL" = "qwen4" ]; then
  echo "  qwen4 uncensored on|off      # hot-toggle Heretic-v3 Uncensored LoRA (~190 MB)"
fi
echo "  qwen4 boost                  # unlock Metal wired limit (-ngl 99 on 16GB Macs)"
echo "  qwen4 stop                   # stop background server"
echo "  qwen4 uninstall              # cleanly remove CLI & config (or run uninstall.sh)"
