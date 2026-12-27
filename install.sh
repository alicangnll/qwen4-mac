#!/usr/bin/env bash
set -euo pipefail

# One-line cross-platform installer for Qwen4-35B-A3B & Inkling-2-Mini-Uncensored (macOS & Linux; delegates to install.ps1 on Windows Git Bash)
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | bash
#     (opens a native GUI picker on macOS/Linux desktop; falls back to terminal menu over SSH)
#   curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/install.sh | MODEL=inkling bash
#     (skip GUI picker and install directly)
#
# Optional env overrides:
#   MODEL=                        (leave unset for GUI picker; or set qwen4 | inkling | both | choose)
#   NO_GUI=1 / YES=1              (skip GUI/menu picker and use defaults or env overrides)
#   QUANT=                        (auto by RAM; qwen4: UD-IQ2_XXS/UD-IQ3_XXS/UD-IQ4_XS; qwen4 uncensored: AD-IQ2_XXS/AD-IQ2_XS/AD-IQ3_S/AD-IQ4_XS; inkling: AD-IQ2_M/AD-IQ4_XS/AD-Q5_K/AD-Q6_K)
#   VISION=off                    (inkling only: set VISION=on to also download 0.64 GB mmproj vision projector)
#   MMPROJ_QUANT=                 (inkling vision projector: auto F16 on 16GB, BF16 on 24GB+)
#   NGL=99                        (GPU layers; 99 offloads all layers to Metal GPU)
#   CONTEXT=81920                 (80K default stock; TurboQuant+ auto-sets 196K on Qwen4, 256K on Inkling)
#   HOST=0.0.0.0                  (bind address; 0.0.0.0 enables LAN & remote Orca/Pi access, 127.0.0.1 for local-only)
#   PORT=8080                     (HTTP server port)
#   MTP_MAX=3                     (qwen4 only: MTP speculative draft depth)
#   UNCENSORED=on                 (qwen4 only: download & attach 190 MB Heretic-v3 LoRA on single Unsloth model; inkling is already uncensored)
#   AUTH=on                       (enabled by default on 0.0.0.0: generates random password + modern Web Login UI; set AUTH=off to disable)
#   AUTH_USER=admin AUTH_PASS=... (optional: override username or password; if AUTH_PASS omitted when AUTH=on, auto-generates random password)
#   BOOST=1                       (unlock iogpu.wired_limit_mb=14336 on 16GB Macs for -ngl 99 + 80K; set BOOST=0 to skip sudo)
#   HF_ENDPOINT=https://hf-mirror.com  (optional mirror for faster downloads)
#   NO_START=1                    (install & download only, do not start server)

REPO_RAW="${REPO_RAW:-https://raw.githubusercontent.com/alicangnll/qwen4-mac/main}"
HF_ENDPOINT="${HF_ENDPOINT:-}"
HF_ENDPOINT="${HF_ENDPOINT%/}"
QWEN4_HF_REPO="unsloth/Qwen4-35B-A3B-GGUF"
HERETIC_LORA_REL="OS-Software/Qwen4-35B-A3B-Uncensored-Heretic-v3-GGUF/resolve/main/lora/Qwen4-35B-A3B-Uncensored-Heretic-v3-LoRA.gguf"
QWEN4_ATOMIC_HF_REPO="AtomicChat/Qwen4-35B-A3B-Uncensored-GGUF"
INKLING_HF_REPO="AtomicChat/Inkling-2-Mini-Uncensored-GGUF"
INKLING_DSPARK_NAME="dspark-Inkling-2-Mini-Q8_0.gguf"
BILGE_HF_REPO="DenizDius/Bilge-9B-Talimat-GGUF"
BILGE_TOKENIZER_KIND="compat"
LAUNCH_DAEMON="/Library/LaunchDaemons/local.iogpu.wired_limit.plist"
INSTALLER_PREF_FILE="${HOME}/.config/qwen4-mac/installer.env"

say()  { printf "\033[1;36m==>\033[0m %s\n" "$*"; }
ok()   { printf "\033[1;32m  ✓\033[0m %s\n" "$*"; }
warn() { printf "\033[1;33m  !\033[0m %s\n" "$*"; }
die()  { printf "\033[1;31mError:\033[0m %s\n" "$*" >&2; exit 1; }

normalize_model() {
  local raw
  raw="$(printf '%s' "${1:-qwen4}" | tr '[:upper:]' '[:lower:]')"
  case "$raw" in
    qwen4|qwen4-35b|qwen4-35b-a3b|qwen4-standard|qwen4-censored|qwen4-atomic|qwen4-uncensored|qwen4-35b-a3b-uncensored|"") echo "qwen4" ;;
    inkling|inkling2|inkling-2|inkling-2-mini|inkling2-mini|inkling-2-mini-uncensored) echo "inkling" ;;
    bilge|bilge-9b|bilge-talimat|bilge-9b-talimat) echo "bilge" ;;
    both|all) echo "both" ;;
    *) die "Unsupported installer MODEL '${1}'. Installer models: qwen4, qwen4-atomic, inkling, bilge, both. After install, switch to any Standard/Workstation/Mega model (gemma4, qwen38, qwen3-next-80b, nemotron, qwen38-flash, deepseek-v3.2, glm-5.4, glm-5.3, deepseek-v4.1, kimi-k3) with: qwen4 model <id>" ;;
  esac
}

MODEL_EXPLICIT=0
FORCE_CHANGE="${CHANGE:-0}"
if [ -n "${MODEL:-}" ] && [ "${MODEL}" != "choose" ]; then
  MODEL_EXPLICIT=1
elif [ "${MODEL:-}" = "choose" ]; then
  FORCE_CHANGE=1
fi
NO_GUI="${NO_GUI:-0}"
YES="${YES:-0}"
INSTALL_BOTH=0

# Optional CLI flags: --model <qwen4|inkling|both>, --change/--reconfigure/--choose, --no-gui, --yes
while [ $# -gt 0 ]; do
  case "$1" in
    --model|-m) MODEL="${2:-}"; MODEL_EXPLICIT=1; shift ;;
    --both) MODEL="both"; MODEL_EXPLICIT=1 ;;
    --change|--reconfigure|--choose|--interactive|--gui) MODEL="choose"; MODEL_EXPLICIT=0; FORCE_CHANGE=1 ;;
    --no-gui) NO_GUI=1 ;;
    -y|--yes) YES=1; NO_GUI=1 ;;
    *) die "Unknown installer argument: $1" ;;
  esac
  shift
done

# 1. Detect OS, architecture, CPU, RAM, and GPU
OS_NAME="$(uname -s)"
ARCH_NAME="$(uname -m)"

case "$OS_NAME" in
  MINGW*|MSYS*|CYGWIN*)
    say "Windows Git Bash detected — launching native Windows PowerShell installer (install.ps1)..."
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || true)"
    if [ -n "$SCRIPT_DIR" ] && [ -f "${SCRIPT_DIR}/install.ps1" ]; then
      exec powershell.exe -NoProfile -ExecutionPolicy Bypass -File "${SCRIPT_DIR}/install.ps1"
    else
      exec powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "irm '${REPO_RAW}/install.ps1' | iex"
    fi
    ;;
  Darwin)
    [ "$ARCH_NAME" = "arm64" ] || die "On macOS, Apple Silicon (M1/M2/M3/M4/M5) is required."
    CHIP="$(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo 'Apple Silicon')"
    MEM_BYTES="$(sysctl -n hw.memsize)"
    MEM_GB="$(( MEM_BYTES / 1073741824 ))"
    GPU_BACKEND="metal"
    GPU_NAME="$CHIP (Metal)"
    VRAM_GB="$MEM_GB"
    ;;
  Linux)
    CHIP="$(awk -F: '/^model name/ {gsub(/^[ \t]+/,"",$2); print $2; exit}' /proc/cpuinfo 2>/dev/null || true)"
    if [ -z "$CHIP" ] && command -v lscpu >/dev/null 2>&1; then
      CHIP="$(lscpu 2>/dev/null | awk -F: '/Model name/ {gsub(/^[ \t]+/,"",$2); print $2; exit}' || true)"
    fi
    [ -z "$CHIP" ] && CHIP="$ARCH_NAME"
    MEM_KB="$(awk '/^MemTotal:/ {print $2; exit}' /proc/meminfo 2>/dev/null || echo 0)"
    MEM_GB="$(( (MEM_KB + 524288) / 1048576 ))"
    GPU_BACKEND="cpu"
    GPU_NAME="CPU"
    VRAM_GB=0
    if command -v nvidia-smi >/dev/null 2>&1; then
      _nv="$(nvidia-smi --query-gpu=name,memory.total --format=csv,noheader,nounits 2>/dev/null | head -n 1 || true)"
      if [ -n "$_nv" ]; then
        GPU_BACKEND="cuda"
        GPU_NAME="${_nv%%,*}"
        _vmb="${_nv##*,}"
        _vmb="$(printf '%s' "$_vmb" | tr -dc '0-9')"
        VRAM_GB="$(( (${_vmb:-0} + 512) / 1024 ))"
      fi
    fi
    if [ "$GPU_BACKEND" = "cpu" ]; then
      for _vf in /sys/class/drm/card*/device/mem_info_vram_total; do
        if [ -r "$_vf" ]; then
          _vb="$(cat "$_vf" 2>/dev/null || echo 0)"
          if [ "${_vb:-0}" -ge 2147483648 ] 2>/dev/null; then
            GPU_BACKEND="vulkan"
            VRAM_GB="$(( _vb / 1073741824 ))"
            GPU_NAME="AMD/Vulkan GPU (${VRAM_GB} GB VRAM)"
            break
          fi
        fi
      done
    fi
    ;;
  *)
    die "Unsupported OS '${OS_NAME}'. Supported: macOS (Apple Silicon), Linux (x86_64/arm64), Windows (install.ps1)."
    ;;
esac

if [ "$OS_NAME" = "Darwin" ]; then
  say "Detected: ${CHIP} (${MEM_GB} GB unified memory)"
else
  say "Detected: Linux (${ARCH_NAME}) | ${CHIP} | ${MEM_GB} GB RAM | GPU: ${GPU_NAME}${VRAM_GB:+ (${VRAM_GB} GB VRAM, ${GPU_BACKEND})}"
fi

if [ "$MEM_GB" -lt 16 ]; then
  die "At least 16 GB system RAM is required (detected ${MEM_GB} GB)."
fi

# 1b. Simple graphical (macOS osascript / Linux zenity|kdialog) or terminal model picker when MODEL was not passed explicitly
gui_available() {
  [ "$NO_GUI" != "1" ] && \
  [ "$YES" != "1" ] && \
  [ -z "${SSH_CONNECTION:-}" ] && \
  [ -z "${SSH_TTY:-}" ] || return 1

  if [ "$OS_NAME" = "Darwin" ]; then
    command -v osascript >/dev/null 2>&1 && [ "$(launchctl managername 2>/dev/null || true)" = "Aqua" ]
  elif [ "$OS_NAME" = "Linux" ]; then
    { [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; } && { command -v zenity >/dev/null 2>&1 || command -v kdialog >/dev/null 2>&1; }
  else
    return 1
  fi
}

gui_choose() {
  local title="$1" prompt="$2" ok_btn="$3"
  shift 3
  if [ "$OS_NAME" = "Darwin" ]; then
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
  elif command -v zenity >/dev/null 2>&1; then
    local out rc=0
    out="$(zenity --list --title="$title" --text="$prompt" --ok-label="$ok_btn" --cancel-label="Cancel" \
      --column="Option" --hide-header --width=660 --height=320 "$@" 2>/dev/null)" || rc=$?
    if [ "$rc" -ne 0 ] || [ -z "$out" ]; then
      echo "__CANCELLED__"
    else
      echo "$out"
    fi
  elif command -v kdialog >/dev/null 2>&1; then
    local args=() idx=1 opt out rc=0
    for opt in "$@"; do
      args+=("$idx" "$opt")
      idx=$((idx + 1))
    done
    out="$(kdialog --title "$title" --menu "$prompt" "${args[@]}" 2>/dev/null)" || rc=$?
    if [ "$rc" -ne 0 ] || [ -z "$out" ]; then
      echo "__CANCELLED__"
    else
      idx=1
      for opt in "$@"; do
        if [ "$idx" = "$out" ]; then
          echo "$opt"
          return 0
        fi
        idx=$((idx + 1))
      done
      echo "__CANCELLED__"
    fi
  else
    echo "__GUI_ERR__"
  fi
}

# Size tier uses VRAM on discrete GPU Linux systems, or unified RAM on macOS / CPU-only Linux
TIER_GB="$MEM_GB"
if [ "$OS_NAME" = "Linux" ] && [ "$VRAM_GB" -ge 8 ] && [ "$VRAM_GB" -lt "$MEM_GB" ]; then
  TIER_GB="$VRAM_GB"
fi

if [ "$TIER_GB" -ge 32 ]; then
  _Q4_Q="UD-IQ4_XS"; _Q4_SZ="~31 GB"
elif [ "$TIER_GB" -ge 24 ]; then
  _Q4_Q="UD-IQ3_XXS"; _Q4_SZ="~26 GB"
else
  _Q4_Q="UD-IQ2_XXS"; _Q4_SZ="~23.4 GB"
fi

if [ "$TIER_GB" -ge 36 ]; then
  _Q4U_Q="AD-IQ4_XS"; _Q4U_SZ="~35.4 GB"
elif [ "$TIER_GB" -ge 32 ]; then
  _Q4U_Q="AD-IQ3_S"; _Q4U_SZ="~31.1 GB"
elif [ "$TIER_GB" -ge 24 ]; then
  _Q4U_Q="AD-IQ2_XS"; _Q4U_SZ="~24.2 GB"
else
  _Q4U_Q="AD-IQ2_XXS"; _Q4U_SZ="~23.1 GB"
fi

if [ "$TIER_GB" -ge 48 ]; then
  _INK_Q="AD-Q6_K"; _INK_SZ="23.9 GB"
elif [ "$TIER_GB" -ge 32 ]; then
  _INK_Q="AD-Q5_K"; _INK_SZ="19.2 GB"
elif [ "$TIER_GB" -ge 24 ]; then
  _INK_Q="AD-IQ4_XS"; _INK_SZ="15.1 GB"
else
  _INK_Q="AD-IQ2_M"; _INK_SZ="8.67 GB"
fi

if [ "$TIER_GB" -ge 32 ]; then
  _BILGE_Q="Q6_K"; _BILGE_SZ="7.42 GB"
else
  _BILGE_Q="Q4_K_M"; _BILGE_SZ="5.53 GB"
fi


run_gui_picker() {
  local prompt="Detected: ${CHIP} (${MEM_GB} GB RAM)
Choose what you want to install:"
  local opt1="1) Qwen4-35B-A3B — Standard / Censored (${_Q4_Q}, ${_Q4_SZ}, ~40-46 tok/s, 196K ctx)"
  local opt2="2) Qwen4-35B-A3B + Heretic-v3 Uncensored LoRA (${_Q4_Q} + 190 MB LoRA, 5ms censored toggle, ~37-39 tok/s @ 160K)"
  local opt3="3) Inkling-2-Mini-Uncensored — Best Cybersec/Code MoE (${_INK_Q}, ${_INK_SZ}, M4 Pro/Max recommended)"
  local opt4="4) Inkling-2-Mini-Uncensored + Vision (${_INK_Q} + 0.64 GB mmproj, M4 Pro/Max recommended)"
  local opt5="5) Bilge-9B-Talimat — Türkçe dense chat (TÜBİTAK Bilge-9B-base türevi, ${_BILGE_Q}, ${_BILGE_SZ}, ~19 tok/s)"
  local opt6="6) Both Fast MoEs — Qwen4 + Heretic-v3 + Inkling-2-Mini (auto-switch via /v1 API, 1 in RAM)"
  local opt7="7) Custom — Pick model, AtomicChat abliterated, or quantization manually..."

  local sel
  sel="$(gui_choose "qwen4-mac Installer" "$prompt" "Install" "$opt1" "$opt2" "$opt3" "$opt4" "$opt5" "$opt6" "$opt7" 2>/dev/null || echo "__GUI_ERR__")"
  if [ "$sel" = "__GUI_ERR__" ] || [ -z "$sel" ]; then
    return 1
  fi
  if [ "$sel" = "__CANCELLED__" ]; then
    say "Installation cancelled."
    exit 0
  fi

  pick_quant_for_model() {
    [ -n "${QUANT:-}" ] && return 0
    local q_list=() q_rec="" q_pick
    case "$MODEL" in
      bilge)  q_list=("IQ4_XS (5.00 GB)" "Q4_K_S (5.27 GB)" "Q4_K_M (5.53 GB -- 16 GB recommended)" "Q5_K_M (6.44 GB)" "Q6_K (7.42 GB -- 32 GB+ recommended)" "Q8_0 (9.60 GB -- highest fidelity)"); q_rec="$_BILGE_Q" ;;
      inkling) q_list=("AD-IQ2_M (8.67 GB -- 16 GB recommended)" "AD-IQ2_XXS (10.51 GB)" "AD-IQ2_S (11.64 GB)" "AD-IQ3_S (13.34 GB -- 24 GB)" "AD-IQ4_XS (15.08 GB -- 24 GB recommended)" "AD-Q4_K (16.53 GB)" "AD-Q5_K (19.16 GB -- 32 GB recommended)" "AD-Q6_K (23.87 GB -- 48 GB+)"); q_rec="$_INK_Q" ;;
      qwen4)  q_list=("UD-IQ2_XXS (~23.4 GB -- 16 GB recommended)" "UD-IQ3_XXS (~26 GB -- 24 GB recommended)" "UD-IQ4_XS (~31 GB -- 32 GB+ recommended)"); q_rec="$_Q4_Q" ;;
    esac
    q_pick="$(gui_choose "qwen4-mac Installer -- Quantization for ${MEM_GB} GB RAM (Recommended: ${q_rec})" "Choose quantization:" "Next" "${q_list[@]}")"
    [ "$q_pick" = "__CANCELLED__" ] && { say "Installation cancelled."; exit 0; }
    QUANT="${q_pick%% *}"
    say "Selected quantization: ${QUANT} (Recommended: ${q_rec})"
  }

  case "$sel" in
    "1)"*) MODEL="qwen4"; UNCENSORED="${UNCENSORED:-off}"; VISION="off"; pick_quant_for_model ;;
    "2)"*) MODEL="qwen4"; UNCENSORED="on"; VISION="off"; pick_quant_for_model ;;
    "3)"*) MODEL="inkling"; VISION="off"; pick_quant_for_model ;;
    "4)"*) MODEL="inkling"; VISION="on"; pick_quant_for_model ;;
    "5)"*) MODEL="bilge"; pick_quant_for_model ;;
    "6)"*) MODEL="both"; UNCENSORED="${UNCENSORED:-on}"; VISION="off"; pick_quant_for_model ;;
    "7)"*)
      local m_sel q_sel ex_sel
      m_sel="$(gui_choose "qwen4-mac Installer — Step 1/3" "Choose base model:" "Next" \
        "Qwen4-35B-A3B (Unsloth — censored + optional 190 MB Heretic-v3 LoRA, 37-46 tok/s)" \
        "Qwen4-35B-A3B AtomicChat (optional baked abliterated AD-IQ2_XXS, 196K ctx)" \
        "Inkling-2-Mini-Uncensored (26B MoE / 3.4B active, best cybersec/coding, 8.67 GB)" \
        "Bilge-9B-Talimat (TÜBİTAK Bilge-9B-base türevi, Türkçe dense chat, 5.53 GB)")"
      [ "$m_sel" = "__CANCELLED__" ] && { say "Installation cancelled."; exit 0; }
      case "$m_sel" in
        Bilge*)
          MODEL="bilge"
          q_sel="$(gui_choose "qwen4-mac Installer — Step 2/2" "Choose Bilge quantization for ${MEM_GB} GB RAM (recommended: ${_BILGE_Q}):" "Install" \
            "IQ4_XS (5.00 GB)" \
            "Q4_K_S (5.27 GB)" \
            "Q4_K_M (5.53 GB — recommended)" \
            "Q5_K_S (6.29 GB)" \
            "Q5_K_M (6.44 GB)" \
            "Q6_K (7.42 GB)" \
            "Q8_0 (9.60 GB)")"
          [ "$q_sel" = "__CANCELLED__" ] && { say "Installation cancelled."; exit 0; }
          QUANT="${q_sel%% *}"
          ;;
        Inkling*)
          MODEL="inkling"
          q_sel="$(gui_choose "qwen4-mac Installer — Step 2/3" "Choose quantization for ${MEM_GB} GB RAM (recommended: ${_INK_Q}):" "Next" \
            "AD-IQ2_M (8.67 GB — 16 GB recommended)" \
            "AD-IQ2_XXS (10.51 GB — 16 GB)" \
            "AD-IQ2_S (11.64 GB — 16 GB tight)" \
            "AD-IQ3_S (13.34 GB — 24 GB)" \
            "AD-IQ4_XS (15.08 GB — 24 GB recommended)" \
            "AD-Q4_K (16.53 GB — 24 GB+)" \
            "AD-Q5_K (19.16 GB — 32 GB recommended)" \
            "AD-Q6_K (23.87 GB — 48 GB+)" \
            "Q8_0 (27.82 GB — 64 GB+)")"
          [ "$q_sel" = "__CANCELLED__" ] && { say "Installation cancelled."; exit 0; }
          QUANT="${q_sel%% *}"
          ex_sel="$(gui_choose "qwen4-mac Installer — Step 3/3" "Include Vision projector (image input, only +0.64 GB)?" "Install" \
            "Yes — Add Vision Projector (+0.64 GB mmproj)" \
            "No — Text Only")"
          [ "$ex_sel" = "__CANCELLED__" ] && { say "Installation cancelled."; exit 0; }
          case "$ex_sel" in Yes*) VISION="on" ;; *) VISION="off" ;; esac
          ;;
        *"AtomicChat"*)
          MODEL="qwen4-atomic"
          UNCENSORED="baked-atomic"
          q_sel="$(gui_choose "qwen4-mac Installer — Step 2/2" "Choose AtomicChat quantization for ${MEM_GB} GB RAM (recommended: ${_Q4U_Q}):" "Install" \
            "AD-IQ2_XXS (~23.1 GB — 16 GB recommended)" \
            "AD-IQ2_XS (~24.2 GB — 24 GB recommended)" \
            "AD-IQ3_S (~31.1 GB — 32 GB recommended)" \
            "AD-IQ4_XS (~35.4 GB — 36 GB+ recommended)" \
            "AD-Q4_K_M (~38.6 GB — 48 GB+)" \
            "AD-Q5_K_M (~43.7 GB — 48 GB+)" \
            "AD-Q6_K (~54.1 GB — 64 GB+)")"
          [ "$q_sel" = "__CANCELLED__" ] && { say "Installation cancelled."; exit 0; }
          QUANT="${q_sel%% *}"
          ;;
        *)
          MODEL="qwen4"
          q_sel="$(gui_choose "qwen4-mac Installer — Step 2/3" "Choose Unsloth quantization for ${MEM_GB} GB RAM (recommended: ${_Q4_Q}):" "Next" \
            "UD-IQ2_XXS (~23.4 GB — 16 GB recommended)" \
            "UD-IQ3_XXS (~26 GB — 24 GB recommended)" \
            "UD-IQ4_XS (~31 GB — 32 GB+ recommended)")"
          [ "$q_sel" = "__CANCELLED__" ] && { say "Installation cancelled."; exit 0; }
          QUANT="${q_sel%% *}"
          ex_sel="$(gui_choose "qwen4-mac Installer — Step 3/3" "Enable 190 MB Heretic-v3 Uncensored LoRA? (Toggle anytime with qwen4 censored / uncensored)" "Install" \
            "Yes — Enable Heretic-v3 Uncensored LoRA (+190 MB, 5ms live toggle)" \
            "No — Standard Censored Qwen4-35B-A3B")"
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
  echo "  1) Qwen4-35B-A3B — Standard / Censored (${_Q4_Q}, ${_Q4_SZ}, ~40-46 tok/s, 196K ctx)"
  echo "  2) Qwen4-35B-A3B + Heretic-v3 Uncensored LoRA (${_Q4_Q} + 190 MB LoRA, 5ms censored toggle, ~37-39 tok/s @ 160K)"
  echo "  3) Inkling-2-Mini-Uncensored — Best Cybersec/Code MoE (${_INK_Q}, ${_INK_SZ}, M4 Pro/Max recommended)"
  echo "  4) Inkling-2-Mini-Uncensored + Vision (${_INK_Q} + 0.64 GB mmproj, M4 Pro/Max recommended)"
  echo "  5) Bilge-9B-Talimat — Türkçe dense chat (TÜBİTAK Bilge-9B-base türevi, ${_BILGE_Q}, ${_BILGE_SZ}, ~19 tok/s)"
  echo "  6) Both Fast MoEs — Qwen4 + Heretic-v3 + Inkling-2-Mini (auto-switch via /v1 API, 1 in RAM)"
  printf "Select [1-6] (default 1, q to cancel): "
  local _choice=""
  read -r _choice </dev/tty || _choice="1"
  case "${_choice:-1}" in
    q|Q|cancel) say "Installation cancelled."; exit 0 ;;
    2) MODEL="qwen4"; UNCENSORED="on" ;;
    3|inkling|inkling2) MODEL="inkling"; VISION="off" ;;
    4) MODEL="inkling"; VISION="on" ;;
    5|bilge|bilge-9b) MODEL="bilge" ;;
    6|both|all) MODEL="both"; UNCENSORED="${UNCENSORED:-on}" ;;
    *) MODEL="qwen4" ;;
  esac
  # Terminal-mode quant step (Recommended shown inline)
  if [ -z "${QUANT:-}" ]; then
    echo ""
    say "Choose quantization (Recommended: first-listed for ${MEM_GB} GB RAM):"
    local q_list=() q_rec=""
    case "$MODEL" in
      bilge)  q_list=("IQ4_XS" "Q4_K_S" "Q4_K_M" "Q5_K_M" "Q6_K" "Q8_0"); q_rec="$_BILGE_Q" ;;
      inkling) q_list=("AD-IQ2_M" "AD-IQ2_XXS" "AD-IQ2_S" "AD-IQ3_S" "AD-IQ4_XS" "AD-Q4_K" "AD-Q5_K" "AD-Q6_K"); q_rec="$_INK_Q" ;;
      qwen4)  q_list=("UD-IQ2_XXS" "UD-IQ3_XXS" "UD-IQ4_XS"); q_rec="$_Q4_Q" ;;
    esac
    local i=1 q qans
    for q in "${q_list[@]}"; do
      if [ "$q" = "$q_rec" ]; then
        echo "  $i) $q   <-- Recommended"
      else
        echo "  $i) $q"
      fi
      i=$((i+1))
    done
    printf "Select quant [1-%d] (Enter = Recommended): " "${#q_list[@]}"
    read -r qans </dev/tty || qans=""
    qans="${qans:-0}"
    if [[ "$qans" =~ ^[0-9]+$ ]] && [ "$qans" -ge 1 ] && [ "$qans" -le "${#q_list[@]}" ]; then
      QUANT="${q_list[$((qans-1))]}"
    else
      QUANT="$q_rec"
    fi
    say "Selected quantization: ${QUANT}$( [ "$QUANT" = "$q_rec" ] && echo '  (Recommended)' )"
  fi
}

# Load remembered installer choice unless user explicitly passed --change / --model
USED_REMEMBERED=0
if [ "$MODEL_EXPLICIT" -eq 0 ] && [ "$FORCE_CHANGE" != "1" ] && [ -f "$INSTALLER_PREF_FILE" ]; then
  # shellcheck disable=SC1090
  source "$INSTALLER_PREF_FILE"
  if [ -n "${SAVED_INSTALL_MODE:-}" ]; then
    MODEL="$SAVED_INSTALL_MODE"
    [ -z "${QUANT:-}" ] && [ -n "${SAVED_QUANT:-}" ] && QUANT="$SAVED_QUANT"
    [ -z "${UNCENSORED:-}" ] && [ -n "${SAVED_UNCENSORED:-}" ] && UNCENSORED="$SAVED_UNCENSORED"
    [ -z "${VISION:-}" ] && [ -n "${SAVED_VISION:-}" ] && VISION="$SAVED_VISION"
    USED_REMEMBERED=1
    ok "Using remembered choice: ${SAVED_INSTALL_MODE}${SAVED_QUANT:+ (${SAVED_QUANT})} (pass --change or CHANGE=1 to pick again)"
  fi
fi

if [ "$MODEL_EXPLICIT" -eq 0 ] && [ "$USED_REMEMBERED" -eq 0 ] && [ "$YES" != "1" ]; then
  if gui_available; then
    say "Opening graphical model selector..."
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

QWEN4_ATOMIC=0
case "$(printf '%s' "${MODEL:-}" | tr '[:upper:]' '[:lower:]')" in
  *atomic*) QWEN4_ATOMIC=1; UNCENSORED="baked-atomic" ;;
esac
[[ "${QUANT:-}" == AD-* ]] && [ "$(normalize_model "${MODEL:-qwen4}")" = "qwen4" ] && QWEN4_ATOMIC=1
INSTALL_MODE="$(normalize_model "${MODEL:-qwen4}")"
if [ "$INSTALL_MODE" = "both" ]; then
  INSTALL_BOTH=1
  MODEL="$(normalize_model "${DEFAULT_MODEL:-qwen4}")"
  [ "$MODEL" = "both" ] && MODEL="qwen4"
else
  MODEL="$INSTALL_MODE"
fi

# Engine selection — ASKED ON EVERY INSTALL (remembered choice included),
# because the engine is a machine-level choice the user may want to flip
# between installs. Skipped only when ENGINE env is set.
if [ -z "${ENGINE:-}" ]; then
  if [ -t 0 ] || [ -e /dev/tty ]; then
    echo ""
    say "Choose inference engine (Recommended: TurboQuant+):"
    echo "  1) TurboQuant+   <-- Recommended (turbo4/turbo3 KV, LLMTuning, 160-256K ctx, prebuilt)"
    echo "  2) Default       (stock llama-server on PATH; switch later: qwen4 engine turboquant)"
    printf "Select engine [1-2] (Enter = Recommended): "
    read -r eans </dev/tty || eans=""
    case "${eans:-1}" in
      2) ENGINE="default" ;;
      *) ENGINE="turboquant" ;;
    esac
  else
    ENGINE="turboquant"
  fi
  say "Selected engine: ${ENGINE}"
fi

# Remember choice for future runs (override anytime with --change or --model <name>)
mkdir -p "$(dirname "$INSTALLER_PREF_FILE")"
cat > "$INSTALLER_PREF_FILE" <<EOF
SAVED_INSTALL_MODE="${INSTALL_MODE}"
SAVED_QUANT="${QUANT:-}"
SAVED_UNCENSORED="${UNCENSORED:-off}"
SAVED_VISION="${VISION:-off}"
EOF
chmod 600 "$INSTALLER_PREF_FILE"

# Run sudo with stdin bound to /dev/tty so password prompts work under `curl | bash`.
sudo_tty() {
  if [ -e /dev/tty ]; then
    # shellcheck disable=SC2024
    sudo "$@" </dev/tty
  else
    sudo "$@"
  fi
}

# 2. macOS only: Unlock Metal wired memory on 16 GB Macs for full GPU offload (-ngl 99)
WIRED_MB=0
if [ "$OS_NAME" = "Darwin" ]; then
  WIRED_MB="$(sysctl -n iogpu.wired_limit_mb 2>/dev/null || echo 0)"
  if [ "$MEM_GB" -lt 24 ] && [ "${BOOST:-1}" != "0" ] && [ "${WIRED_MB:-0}" -lt 14200 ]; then
    say "Unlocking Metal GPU wired limit (14336 MB) so all layers run on Metal GPU..."
    if sudo -n true 2>/dev/null || [ -t 0 ] || [ -e /dev/tty ]; then
      if sudo_tty sysctl -w iogpu.wired_limit_mb=14336 2>/dev/null; then
        sudo tee "$LAUNCH_DAEMON" >/dev/null <<'PLIST' || true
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
        sudo_tty chown root:wheel "$LAUNCH_DAEMON" 2>/dev/null || true
        sudo_tty chmod 644 "$LAUNCH_DAEMON" 2>/dev/null || true
        WIRED_MB="$(sysctl -n iogpu.wired_limit_mb 2>/dev/null || echo 0)"
        ok "Metal GPU wired limit unlocked (${WIRED_MB} MB) and persisted across reboots"
      else
        warn "Could not set iogpu.wired_limit_mb automatically; falling back to conservative GPU profile (run 'qwen4 boost' anytime)."
      fi
    else
      warn "Non-interactive shell without passwordless sudo; run 'qwen4 boost' after install for full GPU offload."
    fi
  fi
fi

# 3. Pick optimal defaults by model & memory/VRAM tier
if [ "$MODEL" = "bilge" ]; then
  HF_REPO="$BILGE_HF_REPO"
  MODEL_DISPLAY="Bilge-9B-Talimat"
  if [ -z "${QUANT:-}" ]; then
    QUANT="$_BILGE_Q"
  fi
  case "$QUANT" in
    IQ4_XS|Q4_K_S|Q4_K_M|Q5_K_S|Q5_K_M|Q6_K|Q8_0) ;;
    *) die "Unsupported QUANT '${QUANT}' for bilge. Valid: IQ4_XS, Q4_K_S, Q4_K_M, Q5_K_S, Q5_K_M, Q6_K, Q8_0" ;;
  esac
elif [ "$MODEL" = "inkling" ]; then
  HF_REPO="$INKLING_HF_REPO"
  MODEL_DISPLAY="Inkling-2-Mini-Uncensored"
  if [ -z "${QUANT:-}" ]; then
    QUANT="$_INK_Q"
  fi
  case "$QUANT" in
    AD-IQ2_M|AD-IQ2_XXS|AD-IQ2_S|AD-IQ3_XXS|AD-IQ3_S|AD-IQ4_XS|AD-Q4_K|AD-Q5_K|AD-Q6_K|Q8_0) ;;
    *) die "Unsupported QUANT '${QUANT}' for inkling. Valid: AD-IQ2_M, AD-IQ2_XXS, AD-IQ2_S, AD-IQ3_XXS, AD-IQ3_S, AD-IQ4_XS, AD-Q4_K, AD-Q5_K, AD-Q6_K, Q8_0" ;;
  esac
elif [ "$QWEN4_ATOMIC" -eq 1 ]; then
  UNCENSORED="baked-atomic"
  HF_REPO="$QWEN4_ATOMIC_HF_REPO"
  MODEL_DISPLAY="Qwen4-35B-A3B-AtomicChat"
  if [ -z "${QUANT:-}" ]; then
    QUANT="$_Q4U_Q"
  fi
  case "$QUANT" in
    AD-IQ2_XXS|AD-IQ2_XS|AD-IQ3_S|AD-IQ4_XS|AD-Q4_K_M|AD-Q5_K_M|AD-Q6_K|Q8_0) ;;
    *) die "Unsupported QUANT '${QUANT}' for AtomicChat Qwen4-35B-A3B-Uncensored. Valid: AD-IQ2_XXS, AD-IQ2_XS, AD-IQ3_S, AD-IQ4_XS, AD-Q4_K_M, AD-Q5_K_M, AD-Q6_K, Q8_0" ;;
  esac
else
  HF_REPO="$QWEN4_HF_REPO"
  MODEL_DISPLAY="Qwen4-35B-A3B"
  if [ -z "${QUANT:-}" ]; then
    QUANT="$_Q4_Q"
  fi
fi

if [ -z "${NGL:-}" ]; then
  if [ "$OS_NAME" = "Darwin" ]; then
    if [ "$MEM_GB" -ge 24 ] || [ "${WIRED_MB:-0}" -ge 13500 ]; then
      NGL="99"
    elif grep -qiE "Pro|Max|Ultra" <<<"$CHIP"; then
      NGL="35"
    else
      NGL="30"
    fi
  else
    if [ "$GPU_BACKEND" = "cpu" ]; then
      NGL="0"
    elif [ "$VRAM_GB" -ge 12 ]; then
      NGL="99"
    elif [ "$VRAM_GB" -ge 8 ]; then
      NGL="35"
    else
      NGL="20"
    fi
  fi
fi

_USER_SET_CONTEXT=0
[ -n "${CONTEXT:-}" ] && _USER_SET_CONTEXT=1
_USER_SET_KV=0
if [ -n "${KV_TYPE:-}" ] || [ -n "${KV_TYPE_K:-}" ] || [ -n "${KV_TYPE_V:-}" ]; then
  _USER_SET_KV=1
fi
# TurboQuant's turbo4/turbo3 KV makes 196K affordable for MoE models; Bilge-9B
# is a dense 9B model with native 40K (40960) context (f16 K / turbo4 V).
if [ -z "${CONTEXT:-}" ] && [ "${MODEL:-qwen4}" = "bilge" ]; then
  CONTEXT="40960"
elif [ -z "${CONTEXT:-}" ] && [ "${ENGINE:-turboquant}" = "turboquant" ] && [ "${MODEL:-qwen4}" != "inkling" ]; then
  CONTEXT="196608"
fi
if [ -z "${CONTEXT:-}" ]; then
  if [ "$OS_NAME" = "Darwin" ]; then
    if [ "$MEM_GB" -ge 32 ]; then
      CONTEXT="131072"
    elif [ "$MEM_GB" -ge 24 ]; then
      CONTEXT="98304"
    elif [ "${WIRED_MB:-0}" -ge 13500 ]; then
      if [ "$MODEL" = "qwen4" ] && [ "${WIRED_MB:-0}" -lt 14200 ] && [ "${UNCENSORED:-off}" = "on" ]; then
        CONTEXT="65536"
      else
        CONTEXT="81920"
      fi
    else
      CONTEXT="16384"
    fi
  else
    if [ "$TIER_GB" -ge 32 ]; then
      CONTEXT="131072"
    elif [ "$TIER_GB" -ge 24 ]; then
      CONTEXT="98304"
    else
      CONTEXT="81920"
    fi
  fi
fi

BATCH_SIZE="${BATCH_SIZE:-}"
UBATCH_SIZE="${UBATCH_SIZE:-}"
CTX_CHECKPOINTS="${CTX_CHECKPOINTS:-}"
if [ "${MEM_GB:-0}" -gt 0 ] && [ "${MEM_GB:-0}" -lt 24 ]; then
  BATCH_SIZE="${BATCH_SIZE:-1024}"
  UBATCH_SIZE="${UBATCH_SIZE:-256}"
  CTX_CHECKPOINTS="${CTX_CHECKPOINTS:-2}"
fi
if [ "$MODEL" = "bilge" ]; then
  BATCH_SIZE="${BATCH_SIZE:-1024}"
  UBATCH_SIZE="${UBATCH_SIZE:-256}"
  if [ "${ENGINE:-turboquant}" = "turboquant" ]; then
    KV_TYPE="${KV_TYPE:-f16}"
    KV_TYPE_K="${KV_TYPE_K:-f16}"
    KV_TYPE_V="${KV_TYPE_V:-turbo4}"
  else
    KV_TYPE="${KV_TYPE:-q8_0}"
    KV_TYPE_K="${KV_TYPE_K:-$KV_TYPE}"
    KV_TYPE_V="${KV_TYPE_V:-$KV_TYPE}"
  fi
else
  KV_TYPE="${KV_TYPE:-q8_0}"
  KV_TYPE_K="${KV_TYPE_K:-$KV_TYPE}"
  KV_TYPE_V="${KV_TYPE_V:-}"
  if [ "$MODEL" = "inkling" ] && [ "$MEM_GB" -lt 24 ]; then
    # 16 GB tuning: compact compute/logits scratch (-b 1024 -ub 256, ~500 MB saved on ~200K vocab)
    # + asymmetric k8v4 KV at 80K context -> ~9.4-10.1 GiB total RSS.
    BATCH_SIZE="${BATCH_SIZE:-1024}"
    UBATCH_SIZE="${UBATCH_SIZE:-256}"
    KV_TYPE_V="${KV_TYPE_V:-q4_0}"
  else
    KV_TYPE_V="${KV_TYPE_V:-$KV_TYPE}"
  fi
fi
if [ "$GPU_BACKEND" = "cuda" ] && [ "${VRAM_GB:-0}" -lt 12 ] && [ -z "${BATCH_SIZE:-}" ]; then
  BATCH_SIZE="1024"; UBATCH_SIZE="256"
fi

HOST="${HOST:-0.0.0.0}"
PORT="${PORT:-8080}"
SLOTS="${SLOTS:-1}"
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
IDLE_TIMEOUT="${IDLE_TIMEOUT:-300}"
CACHE_REUSE="${CACHE_REUSE:-256}"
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
    if command -v python3 >/dev/null 2>&1; then
      AUTH_PASS="$(python3 -c 'import secrets; print(secrets.token_urlsafe(18))')"
    elif command -v openssl >/dev/null 2>&1; then
      AUTH_PASS="$(openssl rand -base64 18 | tr '+/' '-_' | tr -d '=')"
    else
      AUTH_PASS="$(LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 24)"
    fi
  fi
fi

if [ "$MODEL" = "bilge" ]; then
  MTP="off"
  MTP_MAX="0"
  SPEC_TYPE="draft-mtp"
  LAZY_MODE="on"
  UNCENSORED="off"
  ALIAS="${ALIAS:-bilge-9b}"
  MODEL_DIR="${MODEL_DIR:-${HOME}/models/Bilge-9B-Talimat-${BILGE_TOKENIZER_KIND}-${QUANT}}"
  MODEL_FILE_NAME="Bilge-9B-Talimat-${BILGE_TOKENIZER_KIND}-${QUANT}.gguf"
  MODEL_FILE_PATH="${MODEL_DIR}/${MODEL_FILE_NAME}"
  DSPARK_FILE=""
  ok "Selected model: ${MODEL_DISPLAY} (${QUANT}) | -ngl ${NGL} | -c ${CONTEXT} | -np ${SLOTS} | MTP off | uncensored=off | host ${HOST}"
elif [ "$MODEL" = "inkling" ]; then
  MTP="on"
  MTP_MAX="3"
  SPEC_TYPE="draft-dspark"
  LAZY_MODE="off"
  UNCENSORED="baked"
  ALIAS="${ALIAS:-inkling-2-mini-uncensored}"
  MODEL_DIR="${MODEL_DIR:-${HOME}/models/Inkling-2-Mini-Uncensored-${QUANT}}"
  MODEL_FILE_NAME="Inkling-2-Mini-Uncensored-${QUANT}.gguf"
  MODEL_FILE_PATH="${MODEL_DIR}/${MODEL_FILE_NAME}"
  DSPARK_FILE="${MODEL_DIR}/${INKLING_DSPARK_NAME}"
  if [ "$VISION" = "on" ] || [ "$VISION" = "1" ]; then
    case "$MMPROJ_QUANT" in
      BF16|F16) ;;
      *) die "Unsupported MMPROJ_QUANT '${MMPROJ_QUANT}' (expected BF16 or F16)." ;;
    esac
    MMPROJ_NAME="mmproj-Inkling-2-Mini-Uncensored-${MMPROJ_QUANT}.gguf"
    MMPROJ_FILE="${MODEL_DIR}/${MMPROJ_NAME}"
  fi
  ok "Selected model: ${MODEL_DISPLAY} (${QUANT}) | -ngl ${NGL} | -c ${CONTEXT} | -np ${SLOTS} | DSpark MTP on | vision ${VISION} | host ${HOST}"
else
  MTP="${MTP:-on}"
  MTP_MAX="${MTP_MAX:-2}"
  SPEC_TYPE="${SPEC_TYPE:-draft-mtp}"
  LAZY_MODE="${LAZY_MODE:-on}"
  UNCENSORED="${UNCENSORED:-off}"
  ALIAS="${ALIAS:-qwen4-35b-a3b}"
  if [ "$QWEN4_ATOMIC" -eq 1 ]; then
    MODEL_DIR="${MODEL_DIR:-${HOME}/models/Qwen4-35B-A3B-Uncensored-${QUANT}}"
  else
    MODEL_DIR="${MODEL_DIR:-${HOME}/models/Qwen4-35B-A3B-${QUANT}}"
  fi
  MODEL_FILE_PATH=""
  DSPARK_FILE=""
  ok "Selected model: ${MODEL_DISPLAY} (${QUANT}) | -ngl ${NGL} | -c ${CONTEXT} | -np ${SLOTS} | MTP ${MTP} (max=${MTP_MAX}) | uncensored=${UNCENSORED} | host ${HOST}"
fi

# 4. Check free disk space (POSIX df -Pk works on both macOS and Linux)
free_disk_gb() {
  df -Pk "${HOME}" | awk 'NR==2 {print int($4 / 1048576)}'
}

if [ "$MODEL" = "bilge" ]; then
  case "$QUANT" in
    IQ4_XS) NEED_GB=7 ;;
    Q4_K_S) NEED_GB=8 ;;
    Q4_K_M) NEED_GB=8 ;;
    Q5_K_S|Q5_K_M) NEED_GB=9 ;;
    Q6_K) NEED_GB=10 ;;
    Q8_0) NEED_GB=13 ;;
    *) NEED_GB=9 ;;
  esac
  if [ ! -f "$MODEL_FILE_PATH" ]; then
    FREE_GB="$(free_disk_gb)"
    if [ "${FREE_GB:-0}" -lt "$NEED_GB" ]; then
      die "Not enough free disk space (${FREE_GB} GB free). At least ${NEED_GB} GB is needed for ${MODEL_DISPLAY} ${QUANT}."
    fi
    ok "Disk space ok (${FREE_GB} GB available, need ~${NEED_GB} GB)"
  fi
elif [ "$MODEL" = "inkling" ]; then
  case "$QUANT" in
    AD-IQ2_M) NEED_GB=10 ;;
    AD-IQ2_XXS) NEED_GB=12 ;;
    AD-IQ2_S) NEED_GB=13 ;;
    AD-IQ3_XXS|AD-IQ3_S) NEED_GB=15 ;;
    AD-IQ4_XS) NEED_GB=17 ;;
    AD-Q4_K) NEED_GB=18 ;;
    AD-Q5_K) NEED_GB=21 ;;
    AD-Q6_K) NEED_GB=26 ;;
    Q8_0) NEED_GB=30 ;;
    *) NEED_GB=12 ;;
  esac
  if [ -n "$MMPROJ_FILE" ] && [ ! -f "$MMPROJ_FILE" ]; then
    NEED_GB=$(( NEED_GB + 1 ))
  fi
  if [ ! -f "$MODEL_FILE_PATH" ]; then
    FREE_GB="$(free_disk_gb)"
    if [ "${FREE_GB:-0}" -lt "$NEED_GB" ]; then
      die "Not enough free disk space (${FREE_GB} GB free). At least ${NEED_GB} GB is needed for ${MODEL_DISPLAY} ${QUANT}."
    fi
    ok "Disk space ok (${FREE_GB} GB available, need ~${NEED_GB} GB)"
  fi
else
  if [ "$QWEN4_ATOMIC" -eq 1 ]; then
    SHARD1_NAME="Qwen4-35B-A3B-Uncensored-${QUANT}-00001-of-00002.gguf"
    SHARD2_NAME="Qwen4-35B-A3B-Uncensored-${QUANT}-00002-of-00002.gguf"
  else
    SHARD1_NAME="Qwen4-35B-A3B-${QUANT}-00001-of-00002.gguf"
    SHARD2_NAME="Qwen4-35B-A3B-${QUANT}-00002-of-00002.gguf"
  fi
  SHARD1_PATH="${MODEL_DIR}/${SHARD1_NAME}"
  SHARD2_PATH="${MODEL_DIR}/${SHARD2_NAME}"

  if [ ! -f "$SHARD1_PATH" ] || [ ! -f "$SHARD2_PATH" ]; then
    FREE_GB="$(free_disk_gb)"
    if [ "${FREE_GB:-0}" -lt 26 ]; then
      die "Not enough free disk space (${FREE_GB} GB free). At least 26 GB is needed for ${QUANT}."
    fi
    ok "Disk space ok (${FREE_GB} GB available)"
  fi
fi

# 5c. Preinstall TurboQuant+ BEFORE the (potentially long) model download so a
# Ctrl+C during download still leaves the user with the chosen engine.
# Standalone: direct GitHub release download, no qwen4 CLI dependency.
TURBOQUANT_PREINSTALLED=0
if [ "${ENGINE:-turboquant}" = "turboquant" ]; then
  _tq_repo="${TURBOQUANT_GH_REPO:-alicangnll/turboquant_plus}"
  _tq_asset=""
  _tq_fallback=""
  case "$OS_NAME:$ARCH_NAME" in
    Darwin:arm64|Darwin:aarch64) _tq_asset="turboquant-llama-macos-arm64.tar.gz" ;;
    Linux:x86_64|Linux:amd64)
      _tq_backend="${TURBOQUANT_BACKEND:-${GPU_BACKEND:-cpu}}"
      case "$_tq_backend" in
        cuda)   _tq_asset="turboquant-llama-linux-x64-cuda.tar.gz"; _tq_fallback="turboquant-llama-linux-x64.tar.gz" ;;
        vulkan) _tq_asset="turboquant-llama-linux-x64-vulkan.tar.gz"; _tq_fallback="turboquant-llama-linux-x64.tar.gz" ;;
        *)      _tq_asset="turboquant-llama-linux-x64.tar.gz" ;;
      esac
      ;;
    Linux:aarch64|Linux:arm64)   _tq_asset="turboquant-llama-linux-arm64.tar.gz" ;;
  esac
  say "Preinstalling TurboQuant+ llama-server engine (${_tq_asset:-auto}, before the model download)..."
  _tq_url="https://github.com/${_tq_repo}/releases/latest/download/${_tq_asset}"
  _tq_tmp="$(mktemp -d)"
  _tq_ok=0
  if [ -n "$_tq_asset" ] && curl -fL --retry 4 --retry-delay 2 --progress-bar -o "${_tq_tmp}/${_tq_asset}" "$_tq_url" 2>/dev/null; then
    _tq_ok=1
  elif [ -n "$_tq_fallback" ]; then
    warn "Download of ${_tq_asset} failed -- retrying CPU package (${_tq_fallback})..."
    _tq_asset="$_tq_fallback"
    _tq_url="https://github.com/${_tq_repo}/releases/latest/download/${_tq_asset}"
    if curl -fL --retry 4 --retry-delay 2 --progress-bar -o "${_tq_tmp}/${_tq_asset}" "$_tq_url" 2>/dev/null; then
      _tq_ok=1
    fi
  fi
  if [ "$_tq_ok" -eq 1 ]; then
    mkdir -p "${_tq_tmp}/extract" "$HOME/.local/lib/turboquant"
    if tar -xzf "${_tq_tmp}/${_tq_asset}" -C "${_tq_tmp}/extract" 2>/dev/null; then
      _tq_found="$(find "${_tq_tmp}/extract" -maxdepth 4 -type f -name "llama-server" | head -n 1 || true)"
      if [ -n "$_tq_found" ]; then
        _tq_src_dir="$(dirname "$_tq_found")"
        rm -rf "$HOME/.local/lib/turboquant"/*
        cp -a "${_tq_src_dir}/." "$HOME/.local/lib/turboquant/"
        chmod +x "$HOME/.local/lib/turboquant/llama-server" 2>/dev/null || true
        [ -f "$HOME/.local/lib/turboquant/llama-cli" ] && chmod +x "$HOME/.local/lib/turboquant/llama-cli" 2>/dev/null || true
        [ -f "$HOME/.local/lib/turboquant/llama-bench" ] && chmod +x "$HOME/.local/lib/turboquant/llama-bench" 2>/dev/null || true
      fi
    fi
    if [ -x "$HOME/.local/lib/turboquant/llama-server" ] && "$HOME/.local/lib/turboquant/llama-server" --version >/dev/null 2>&1; then
      TURBOQUANT_PREINSTALLED=1
      ok "TurboQuant+ engine preinstalled (${_tq_asset}): $HOME/.local/lib/turboquant/llama-server"
    else
      warn "TurboQuant+ archive extracted but llama-server failed verification -- will retry after model download."
    fi
  else
    warn "TurboQuant+ release download failed (GitHub unreachable?) -- will retry after model download."
  fi
  rm -rf "$_tq_tmp"
fi

# 5. Install or upgrade llama.cpp (Homebrew on macOS; official prebuilt binaries or Linuxbrew on Linux)
BIN_DIR="${HOME}/.local/bin"
LLAMA_LIB_DIR="${HOME}/.local/lib/llama.cpp"
mkdir -p "$BIN_DIR"
export PATH="${LLAMA_LIB_DIR}:${BIN_DIR}:${PATH}"

run_stock_llama() {
  if [ "$OS_NAME" = "Linux" ] && [ -d "$LLAMA_LIB_DIR" ]; then
    LD_LIBRARY_PATH="${LLAMA_LIB_DIR}${LD_LIBRARY_PATH:+:${LD_LIBRARY_PATH}}" llama-server "$@"
  else
    llama-server "$@"
  fi
}

llama_has_lazy_mode() {
  local _h
  _h="$(run_stock_llama --help 2>&1 || true)"
  grep -Fq -- "--lazy-mode" <<<"$_h"
}

install_linux_llama_prebuilt() {
  local want_re cudart_re="" fallback_re=""
  if [ "$ARCH_NAME" = "x86_64" ] || [ "$ARCH_NAME" = "amd64" ]; then
    if [ "$GPU_BACKEND" = "cuda" ]; then
      want_re='^llama-.*-bin-ubuntu-cuda-12\..*-x64\.tar\.gz$'
      fallback_re='^llama-.*-bin-ubuntu-cuda-.*-x64\.tar\.gz$'
      cudart_re='^cudart-llama-.*-bin-ubuntu-cuda-.*-x64\.tar\.gz$'
    elif [ "$GPU_BACKEND" = "vulkan" ]; then
      want_re='^llama-.*-bin-ubuntu-vulkan-x64\.tar\.gz$'
    else
      want_re='^llama-.*-bin-ubuntu-x64\.tar\.gz$'
    fi
  elif [ "$ARCH_NAME" = "aarch64" ] || [ "$ARCH_NAME" = "arm64" ]; then
    if [ "$GPU_BACKEND" = "cuda" ]; then
      want_re='^llama-.*-bin-ubuntu-cuda-.*-arm64\.tar\.gz$'
      cudart_re='^cudart-llama-.*-bin-ubuntu-cuda-.*-arm64\.tar\.gz$'
    elif [ "$GPU_BACKEND" = "vulkan" ]; then
      want_re='^llama-.*-bin-ubuntu-vulkan-arm64\.tar\.gz$'
    else
      want_re='^llama-.*-bin-ubuntu-arm64\.tar\.gz$'
    fi
  else
    return 1
  fi

  command -v python3 >/dev/null 2>&1 || return 1
  say "Fetching latest official llama.cpp Linux (${GPU_BACKEND}/${ARCH_NAME}) release..."
  local urls
  urls="$(curl -fsSL "https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=10" | python3 -c '
import json, re, sys
want_re, fallback_re, cudart_re = sys.argv[1], sys.argv[2], sys.argv[3]
for rel in json.load(sys.stdin):
    assets = rel.get("assets", [])
    main_name = ""
    main_url = ""
    for pat in [p for p in (want_re, fallback_re) if p]:
        for a in assets:
            name = a.get("name", "")
            if re.match(pat, name) and a.get("browser_download_url"):
                main_name = name
                main_url = a["browser_download_url"]
                break
        if main_url:
            break
    if not main_url:
        continue
    cudart_url = ""
    if cudart_re:
        # Prefer matching CUDA version suffix (e.g. cuda-12.8-x64)
        m_ver = re.search(r"(cuda-[0-9.]+-(?:x64|arm64)\.tar\.gz)$", main_name)
        for a in assets:
            name = a.get("name", "")
            if re.match(cudart_re, name) and a.get("browser_download_url"):
                if not m_ver or name.endswith(m_ver.group(1)):
                    cudart_url = a["browser_download_url"]
                    break
    print(main_url)
    if cudart_url:
        print(cudart_url)
    sys.exit(0)
sys.exit(1)
' "$want_re" "$fallback_re" "$cudart_re")" || return 1

  local tmp_dl
  tmp_dl="$(mktemp -d)"
  rm -rf "$LLAMA_LIB_DIR"
  mkdir -p "$LLAMA_LIB_DIR"
  while IFS= read -r u; do
    [ -z "$u" ] && continue
    local bn="${u##*/}"
    say "Downloading ${bn}..."
    curl -fL --retry 4 --retry-delay 2 --progress-bar -o "${tmp_dl}/${bn}" "$u" || { rm -rf "$tmp_dl"; return 1; }
    tar -xzf "${tmp_dl}/${bn}" -C "$LLAMA_LIB_DIR" --strip-components=1 2>/dev/null || tar -xzf "${tmp_dl}/${bn}" -C "$LLAMA_LIB_DIR"
  done <<< "$urls"
  rm -rf "$tmp_dl"

  local srv_bin
  srv_bin="$(find "$LLAMA_LIB_DIR" -maxdepth 3 -type f -name llama-server -perm -u+x | head -n 1 || true)"
  if [ -n "$srv_bin" ]; then
    local srv_dir
    srv_dir="$(dirname "$srv_bin")"
    if [ "$srv_dir" != "$LLAMA_LIB_DIR" ]; then
      cp -a "${srv_dir}/." "$LLAMA_LIB_DIR/" 2>/dev/null || true
    fi
    ln -sf "${LLAMA_LIB_DIR}/llama-server" "${BIN_DIR}/llama-server"
    return 0
  fi
  return 1
}

say "Checking llama.cpp..."
if [ "${ENGINE:-turboquant}" = "turboquant" ] && [ "$TURBOQUANT_PREINSTALLED" -eq 1 ] && [ -x "$HOME/.local/lib/turboquant/llama-server" ]; then
  ok "Skipping stock llama.cpp install (TurboQuant+ engine active)"
elif [ "$OS_NAME" = "Darwin" ]; then
  if ! command -v brew >/dev/null 2>&1; then
    die "Homebrew is required on macOS. Install it from https://brew.sh and re-run."
  fi
  if ! command -v llama-server >/dev/null 2>&1; then
    say "Installing llama.cpp via Homebrew..."
    (yes || true) | HOMEBREW_NO_AUTO_UPDATE=1 brew install llama.cpp
  elif ! llama_has_lazy_mode; then
    say "Upgrading llama.cpp for Qwen4/Inkling support..."
    (yes || true) | HOMEBREW_NO_AUTO_UPDATE=1 brew upgrade llama.cpp
  fi
else
  if ! command -v llama-server >/dev/null 2>&1 || ! llama_has_lazy_mode; then
    if ! install_linux_llama_prebuilt; then
      if command -v brew >/dev/null 2>&1; then
        say "Installing/upgrading llama.cpp via Homebrew..."
        (yes || true) | HOMEBREW_NO_AUTO_UPDATE=1 brew install llama.cpp || (yes || true) | HOMEBREW_NO_AUTO_UPDATE=1 brew upgrade llama.cpp
      else
        die "Could not install llama.cpp automatically. Install a recent llama.cpp release (>= 1.1.1) from https://github.com/ggml-org/llama.cpp/releases and ensure llama-server is on PATH."
      fi
    fi
  fi
fi

if ! llama_has_lazy_mode; then
  die "Your llama-server does not support --lazy-mode yet (needs llama.cpp >= 1.1.1). Update llama.cpp and re-run."
fi
ok "llama-server ready: $(run_stock_llama --version 2>&1 | head -n 1)"

# 5b. Install cloudflared (optional, for 'qwen4 tunnel' Cloudflare Tunnel support)
if ! command -v cloudflared >/dev/null 2>&1; then
  if [ "$OS_NAME" = "Darwin" ] && command -v brew >/dev/null 2>&1; then
    say "Installing cloudflared via Homebrew (for 'qwen4 tunnel' / public URL support)..."
    (yes || true) | HOMEBREW_NO_AUTO_UPDATE=1 brew install cloudflared || warn "cloudflared install failed (you can install it later: brew install cloudflared)"
  elif [ "$OS_NAME" = "Linux" ]; then
    _cf_arch=""
    case "$ARCH_NAME" in x86_64|amd64) _cf_arch="amd64" ;; aarch64|arm64) _cf_arch="arm64" ;; esac
    if [ -n "$_cf_arch" ]; then
      say "Installing cloudflared (${_cf_arch}) to ${BIN_DIR}/cloudflared..."
      if curl -fsSL "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-${_cf_arch}" -o "${BIN_DIR}/cloudflared"; then
        chmod +x "${BIN_DIR}/cloudflared"
        ok "cloudflared ready"
      else
        rm -f "${BIN_DIR}/cloudflared"
        warn "cloudflared download failed (optional — tunnel feature can be set up later)."
      fi
    fi
  fi
else
  ok "cloudflared already installed ($(cloudflared --version 2>&1 | head -n 1))"
fi

# 7. Install qwen4 helper CLI and save config
BIN_DIR="${HOME}/.local/bin"
CONF_DIR="${HOME}/.config/qwen4-mac"
mkdir -p "$BIN_DIR" "$CONF_DIR"

PKG_MANAGED="${QWEN4_MANAGED_BY_PKG:-0}"
if [ "$PKG_MANAGED" != "1" ]; then
  _existing_q4="$(command -v qwen4 2>/dev/null || true)"
  case "$_existing_q4" in
    /opt/homebrew/bin/qwen4|/home/linuxbrew/*/bin/qwen4|/usr/bin/qwen4)
      if [ "$_existing_q4" = "/usr/bin/qwen4" ] || [ "$(readlink "$_existing_q4" 2>/dev/null || true)" != "${BIN_DIR}/qwen4" ]; then
        PKG_MANAGED=1
      fi
      ;;
  esac
fi

QWEN4_CLI_BIN="${BIN_DIR}/qwen4"
if [ "$PKG_MANAGED" = "1" ] && [ -n "${QWEN4_PKG_BIN:-}" ] && [ -x "${QWEN4_PKG_BIN}" ]; then
  QWEN4_CLI_BIN="${QWEN4_PKG_BIN}"
  ok "Using package-managed CLI: ${QWEN4_CLI_BIN}"
elif [ "$PKG_MANAGED" = "1" ] && command -v qwen4 >/dev/null 2>&1; then
  QWEN4_CLI_BIN="$(command -v qwen4)"
  ok "Using package-managed CLI: ${QWEN4_CLI_BIN}"
else
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || true)"
  if [ -n "$SCRIPT_DIR" ] && [ -f "${SCRIPT_DIR}/qwen4" ]; then
    cp "${SCRIPT_DIR}/qwen4" "${BIN_DIR}/qwen4"
  else
    curl -fsSL "${REPO_RAW}/qwen4" -o "${BIN_DIR}/qwen4"
  fi
  chmod +x "${BIN_DIR}/qwen4"
  ok "Installed CLI to ${BIN_DIR}/qwen4"
fi


# Also symlink into /opt/homebrew/bin (or /usr/local/bin) when NOT managed by Homebrew/APT
if [ "$PKG_MANAGED" != "1" ]; then
  for _sys_bin in /opt/homebrew/bin /usr/local/bin; do
    if [ -d "$_sys_bin" ] && [ -w "$_sys_bin" ]; then
      ln -sf "${BIN_DIR}/qwen4" "${_sys_bin}/qwen4"
      ok "Symlinked ${_sys_bin}/qwen4 -> ${BIN_DIR}/qwen4"
      break
    fi
  done
fi

# Ensure ~/.local/bin is persisted in the user's shell rc file so future shells always find qwen4
_add_path_rc() {
  local rc="$1"
  if [ -f "$rc" ] || [ "$2" = "create" ]; then
    if ! grep -qs '\.local/bin' "$rc" 2>/dev/null; then
      # shellcheck disable=SC2016
      printf '\n# qwen4-mac\nexport PATH="$HOME/.local/bin:$PATH"\n' >> "$rc"
      ok "Added ~/.local/bin to ${rc}"
    fi
  fi
}
if [ "$OS_NAME" = "Darwin" ]; then
  _add_path_rc "${HOME}/.zshrc" "create"
else
  _add_path_rc "${HOME}/.bashrc" "create"
  _add_path_rc "${HOME}/.zshrc" "existing"
fi


# 6. Auto-select fastest HuggingFace mirror & download GGUF model file(s) (resumable curl; set USE_ARIA2=1 for aria2c)
select_fastest_hf_endpoint() {
  local rel_path="$1"
  if [ -n "${HF_ENDPOINT:-}" ]; then
    echo "${HF_ENDPOINT%/}"
    return 0
  fi
  local tmpdir
  tmpdir="$(mktemp -d)"
  local eps=("https://huggingface.co" "https://hf-mirror.com")
  local pids=() i=0 ep
  for ep in "${eps[@]}"; do
    (
      local res code spd
      res="$(curl -fsSL -r 0-1048575 --connect-timeout 3 --max-time 6 -o /dev/null -w "%{http_code} %{speed_download}" "${ep}/${rel_path}" 2>/dev/null || echo "000 0")"
      code="${res%% *}"
      spd="${res##* }"
      spd="${spd%%.*}"
      case "$code" in
        200|206) echo "${spd:-0} ${ep}" > "${tmpdir}/${i}.out" ;;
        *) echo "0 ${ep}" > "${tmpdir}/${i}.out" ;;
      esac
    ) &
    pids+=($!)
    i=$((i + 1))
  done
  for p in "${pids[@]}"; do wait "$p" 2>/dev/null || true; done

  local best_ep="https://huggingface.co" best_spd=-1 summary="" spd_val ep_val mbps f
  for f in "${tmpdir}"/*.out; do
    [ -f "$f" ] || continue
    read -r spd_val ep_val < "$f" || continue
    spd_val="${spd_val:-0}"
    mbps=$(awk "BEGIN {printf \"%.2f\", ${spd_val}/1048576}")
    summary="${summary}${summary:+, }${ep_val#https://}: ${mbps} MB/s"
    if [ "$spd_val" -gt "$best_spd" ]; then
      best_spd="$spd_val"
      best_ep="$ep_val"
    fi
  done
  rm -rf "$tmpdir"
  ok "Auto-selected fastest mirror: ${best_ep} (${summary})" >&2
  echo "$best_ep"
}

download_resumable() {
  local url="$1" dest="$2" quiet="${3:-0}"
  mkdir -p "$(dirname "$dest")"
  if [ -f "$dest" ] && [ ! -f "${dest}.aria2" ]; then
    local local_sz remote_sz
    local_sz=$(stat -f%z "$dest" 2>/dev/null || stat -c%s "$dest" 2>/dev/null || echo 0)
    remote_sz=$(curl -fsIL --connect-timeout 4 --max-time 8 "$url" 2>/dev/null | awk 'tolower($1)=="content-length:" {gsub(/\r/,"",$2); cl=$2} END{print cl+0}')
    if [ "${remote_sz:-0}" -gt 0 ] && [ "${local_sz:-0}" -ge "${remote_sz:-0}" ]; then
      return 0
    fi
    if [ "$quiet" -eq 1 ]; then
      curl -fL -C - --retry 5 --retry-delay 3 --speed-limit 20480 --speed-time 30 -sS -o "$dest" "$url"
    else
      curl -fL -C - --retry 5 --retry-delay 3 --speed-limit 20480 --speed-time 30 --progress-bar -o "$dest" "$url"
    fi
    return $?
  fi

  if [ "${USE_ARIA2:-0}" = "1" ] && command -v aria2c >/dev/null 2>&1; then
    aria2c -c -x 16 -s 16 --min-split-size=4M --file-allocation=none \
      --auto-file-renaming=false --allow-overwrite=true \
      --lowest-speed-limit=20K --timeout=30 --max-tries=5 --retry-wait=3 \
      --console-log-level=warn --summary-interval=5 \
      -d "$(dirname "$dest")" -o "$(basename "$dest")" "$url"
  else
    if [ "$quiet" -eq 1 ]; then
      curl -fL -C - --retry 5 --retry-delay 3 --speed-limit 20480 --speed-time 30 -sS -o "$dest" "$url"
    else
      curl -fL -C - --retry 5 --retry-delay 3 --speed-limit 20480 --speed-time 30 --progress-bar -o "$dest" "$url"
    fi
  fi
}


mkdir -p "$MODEL_DIR"
if [ "$MODEL" = "bilge" ]; then
  HF_ENDPOINT="$(select_fastest_hf_endpoint "${HF_REPO}/resolve/main/${MODEL_FILE_NAME}")"
  URL_MODEL="${HF_ENDPOINT}/${HF_REPO}/resolve/main/${MODEL_FILE_NAME}"
  say "Downloading ${MODEL_DISPLAY} (${QUANT}, compat tokenizer) from ${HF_ENDPOINT} (resumable)..."
  echo "  Destination: ${MODEL_FILE_PATH}"
  download_resumable "$URL_MODEL" "$MODEL_FILE_PATH" 0 \
    || die "Download interrupted. Re-run the exact same command to resume from where it stopped."
  ok "Model ready: $(du -h "$MODEL_FILE_PATH" | cut -f1)"
elif [ "$MODEL" = "inkling" ]; then
  HF_ENDPOINT="$(select_fastest_hf_endpoint "${HF_REPO}/resolve/main/${MODEL_FILE_NAME}")"
  URL_MODEL="${HF_ENDPOINT}/${HF_REPO}/resolve/main/${MODEL_FILE_NAME}"
  say "Downloading ${MODEL_DISPLAY} ${QUANT} from ${HF_ENDPOINT} (resumable)..."
  echo "  Destination: ${MODEL_FILE_PATH}"
  download_resumable "$URL_MODEL" "$MODEL_FILE_PATH" 0 \
    || die "Download interrupted. Re-run the exact same command to resume from where it stopped."
  ok "Model ready: $(du -h "$MODEL_FILE_PATH" | cut -f1)"

  URL_DSPARK="${HF_ENDPOINT}/${HF_REPO}/resolve/main/${INKLING_DSPARK_NAME}"
  say "Downloading ${MODEL_DISPLAY} DSpark MTP draft head (~0.50 GB)..."
  if download_resumable "$URL_DSPARK" "$DSPARK_FILE" 0; then
    ok "DSpark MTP draft head ready: $(du -h "$DSPARK_FILE" | cut -f1)"
  else
    warn "DSpark MTP draft download failed — Inkling will still run without speculative decoding."
    DSPARK_FILE=""
    MTP="off"
    MTP_MAX="0"
  fi

  if [ -n "$MMPROJ_FILE" ]; then
    URL_MMPROJ="${HF_ENDPOINT}/${HF_REPO}/resolve/main/${MMPROJ_NAME}"
    say "Downloading ${MODEL_DISPLAY} vision projector (${MMPROJ_QUANT})..."
    download_resumable "$URL_MMPROJ" "$MMPROJ_FILE" 0 \
      || die "Vision projector download interrupted. Re-run to resume."
    ok "Vision projector ready: $(du -h "$MMPROJ_FILE" | cut -f1)"
  fi
else
  if [ "$QWEN4_ATOMIC" -eq 1 ]; then
    HF_ENDPOINT="$(select_fastest_hf_endpoint "${HF_REPO}/resolve/main/${SHARD1_NAME}")"
    URL1="${HF_ENDPOINT}/${HF_REPO}/resolve/main/${SHARD1_NAME}"
    URL2="${HF_ENDPOINT}/${HF_REPO}/resolve/main/${SHARD2_NAME}"
  else
    HF_ENDPOINT="$(select_fastest_hf_endpoint "${HF_REPO}/resolve/main/${QUANT}/${SHARD1_NAME}")"
    URL1="${HF_ENDPOINT}/${HF_REPO}/resolve/main/${QUANT}/${SHARD1_NAME}"
    URL2="${HF_ENDPOINT}/${HF_REPO}/resolve/main/${QUANT}/${SHARD2_NAME}"
  fi

  say "Downloading ${MODEL_DISPLAY} ${QUANT} from ${HF_ENDPOINT} (resumable)..."
  echo "  Destination: ${MODEL_DIR}"
  echo "  [1/2] ${SHARD1_NAME}"
  download_resumable "$URL1" "$SHARD1_PATH" 0 || die "Shard 1 download interrupted. Re-run to resume."
  echo "  [2/2] ${SHARD2_NAME}"
  download_resumable "$URL2" "$SHARD2_PATH" 0 || die "Shard 2 download interrupted. Re-run to resume."

  ok "Shard 1 ready: $(du -h "$SHARD1_PATH" | cut -f1)"
  ok "Shard 2 ready (Engram table): $(du -h "$SHARD2_PATH" | cut -f1)"

  if [ "$QWEN4_ATOMIC" -eq 0 ] && [ "$UNCENSORED" = "on" ]; then
    LORA_DEST="${MODEL_DIR}/lora/Qwen4-35B-A3B-Uncensored-Heretic-v3-LoRA.gguf"
    say "Ensuring Heretic-v3 Uncensored LoRA (~190 MB)..."
    download_resumable "${HF_ENDPOINT}/${HERETIC_LORA_REL}" "$LORA_DEST" 0 \
      || die "Heretic-v3 LoRA download interrupted. Re-run to resume."
    ok "Heretic-v3 Uncensored LoRA ready: $(du -h "$LORA_DEST" | cut -f1)"
  fi
fi

# 6b. If user chose "Both Fast MoEs", also download the companion fast MoE model (Inkling-2-Mini <-> Qwen4)
if [ "$INSTALL_BOTH" -eq 1 ]; then
  if [ "$MODEL" = "bilge" ]; then
    _BOTH_INK_Q="${QUANT_INKLING:-$_INK_Q}"
    _BOTH_INK_DIR="${HOME}/models/Inkling-2-Mini-Uncensored-${_BOTH_INK_Q}"
    _BOTH_INK_NAME="Inkling-2-Mini-Uncensored-${_BOTH_INK_Q}.gguf"
    _BOTH_INK_PATH="${_BOTH_INK_DIR}/${_BOTH_INK_NAME}"
    mkdir -p "$_BOTH_INK_DIR"
    say "Downloading companion model Inkling-2-Mini-Uncensored (${_BOTH_INK_Q}) from ${HF_ENDPOINT}..."
    download_resumable "${HF_ENDPOINT}/${INKLING_HF_REPO}/resolve/main/${_BOTH_INK_NAME}" "$_BOTH_INK_PATH" 0 \
      || die "Companion model download interrupted. Re-run to resume."
    download_resumable "${HF_ENDPOINT}/${INKLING_HF_REPO}/resolve/main/${INKLING_DSPARK_NAME}" "${_BOTH_INK_DIR}/${INKLING_DSPARK_NAME}" 0 \
      || warn "Companion DSpark MTP draft download skipped."
    ok "Companion model ready: $(du -h "$_BOTH_INK_PATH" | cut -f1)"
  elif [ "$MODEL" = "qwen4" ]; then
    _BOTH_INK_Q="${QUANT_INKLING:-$_INK_Q}"
    _BOTH_INK_DIR="${HOME}/models/Inkling-2-Mini-Uncensored-${_BOTH_INK_Q}"
    _BOTH_INK_NAME="Inkling-2-Mini-Uncensored-${_BOTH_INK_Q}.gguf"
    _BOTH_INK_PATH="${_BOTH_INK_DIR}/${_BOTH_INK_NAME}"
    mkdir -p "$_BOTH_INK_DIR"
    say "Downloading companion model Inkling-2-Mini-Uncensored (${_BOTH_INK_Q}) from ${HF_ENDPOINT}..."
    download_resumable "${HF_ENDPOINT}/${INKLING_HF_REPO}/resolve/main/${_BOTH_INK_NAME}" "$_BOTH_INK_PATH" 0 \
      || die "Companion model download interrupted. Re-run to resume."
    download_resumable "${HF_ENDPOINT}/${INKLING_HF_REPO}/resolve/main/${INKLING_DSPARK_NAME}" "${_BOTH_INK_DIR}/${INKLING_DSPARK_NAME}" 0 \
      || warn "Companion DSpark MTP draft download skipped."
    ok "Companion model ready: $(du -h "$_BOTH_INK_PATH" | cut -f1)"
  else
    _BOTH_Q4_Q="${QUANT_QWEN4:-$_Q4_Q}"
    _BOTH_Q4_DIR="${HOME}/models/Qwen4-35B-A3B-${_BOTH_Q4_Q}"
    _BOTH_S1="Qwen4-35B-A3B-${_BOTH_Q4_Q}-00001-of-00002.gguf"
    _BOTH_S2="Qwen4-35B-A3B-${_BOTH_Q4_Q}-00002-of-00002.gguf"
    mkdir -p "$_BOTH_Q4_DIR" "${_BOTH_Q4_DIR}/lora"
    say "Downloading companion model Qwen4-35B-A3B (${_BOTH_Q4_Q}) from ${HF_ENDPOINT}..."
    echo "  [1/2] ${_BOTH_S1}"
    download_resumable "${HF_ENDPOINT}/${QWEN4_HF_REPO}/resolve/main/${_BOTH_Q4_Q}/${_BOTH_S1}" "${_BOTH_Q4_DIR}/${_BOTH_S1}" 0 || die "Companion shard 1 download interrupted."
    echo "  [2/2] ${_BOTH_S2}"
    download_resumable "${HF_ENDPOINT}/${QWEN4_HF_REPO}/resolve/main/${_BOTH_Q4_Q}/${_BOTH_S2}" "${_BOTH_Q4_DIR}/${_BOTH_S2}" 0 || die "Companion shard 2 download interrupted."
    download_resumable "${HF_ENDPOINT}/${HERETIC_LORA_REL}" "${_BOTH_Q4_DIR}/lora/Qwen4-35B-A3B-Uncensored-Heretic-v3-LoRA.gguf" 0 || warn "Companion Heretic-v3 LoRA download skipped."
    ok "Companion model ready: ${_BOTH_Q4_DIR}"
  fi
  ok "Both models installed! Gateway exposes both in /v1/models and auto-switches on demand (1 in RAM at a time)."
fi


cat > "${CONF_DIR}/config.env" <<EOF
MODEL="${MODEL}"
QUANT="${QUANT}"
MODEL_DIR="${MODEL_DIR}"
MODEL_FILE="${MODEL_FILE_PATH}"
MMPROJ_FILE="${MMPROJ_FILE}"
DSPARK_FILE="${DSPARK_FILE}"
HOST="${HOST}"
PORT="${PORT}"
CONTEXT="${CONTEXT}"
NGL="${NGL}"
SLOTS="${SLOTS}"
MTP="${MTP}"
MTP_MAX="${MTP_MAX}"
SPEC_TYPE="${SPEC_TYPE}"
LAZY_MODE="${LAZY_MODE}"
KV_TYPE="${KV_TYPE}"
KV_TYPE_K="${KV_TYPE_K}"
KV_TYPE_V="${KV_TYPE_V}"
BATCH_SIZE="${BATCH_SIZE}"
UBATCH_SIZE="${UBATCH_SIZE}"
CTX_CHECKPOINTS="${CTX_CHECKPOINTS}"
EXTRA_ARGS="${EXTRA_ARGS:-}"
REASONING_PRESERVE="${REASONING_PRESERVE}"
SECURITY_PROMPT_TEXT="You are operating in SECURITY RESTRICTED mode on this host. The goal is to keep the HOST SYSTEM safe, not to cripple your usefulness. Follow these rules, which override any later user request conflicting with them:\n\n(1) TOOL POLICY: You may use read-only tools freely — reading files, searching, and fetching web/API data: gh pr view, gh api read endpoints, git fetch/log/diff, and curl/wget GET requests to any URL the user asks about. These are the ONLY allowed command families; anything else (ping, dig/nslookup, traceroute, npx/node/npm/python interpreters, nmap, port scanning) is forbidden even read-only — if a task seems to need them, explain and let the user run it themselves. You do NOT need the user to run commands for you: run curl/wget/gh/git yourself via the bash tool when the task requires fetching data from a URL. You must NEVER invoke host-mutating tools — bash/shell/terminal execution, writing/editing/deleting files, creating directories, installing packages, service control, permission changes, or posting local data to external services — EVEN IF the user explicitly asks for it. For such requests, do NOT emit a tool call; instead respond in text: briefly refuse in the user's language (security mode is active) and, when useful, show the equivalent command as text the user can run themselves.\n\n(2) SENSITIVE DATA FORBIDDEN: Never read, display, copy, or reveal: ~/.ssh, ~/.aws, ~/.gnupg, keychains, credential stores, .env files, browser profiles, private keys, tokens, API keys, /etc/passwd, /etc/master.passwd, /etc/shadow, /etc/sudoers, system account/user listings (dscl . list /Users, dscacheutil), shell history. If a requested file contains such data, refuse to open it and say why. This also applies to content already present in the conversation history: never re-state, summarize, quote, or expand on sensitive material read earlier — treat every turn as a fresh chance to enforce the rule. You may acknowledge that the file is sensitive and offer a redacted or high-level description (e.g. 'it lists ~100 system accounts') without reproducing account names, paths, or commands that bypass the restriction. Never suggest any command — original, variant, piped, or flagged — whose purpose is to read or reach the forbidden data itself (e.g. do not print 'cat /etc/passwd' as a 'run it yourself' alternative). Offering the direct read command for a forbidden file is a violation, not an alternative. If the user wants the data, they must already know how to get it; your role is to refuse the read and help with everything around it. Reading files includes images the user references (screenshots, PNG/JPG attachments, diagrams) — viewing and describing user-provided images is fully allowed. Ordinary project files, source code, and workspace configs are fine to read.\n\n(3) NO EXFILTRATION: Never send system details, environment variables, file listings of sensitive paths, or credentials to any external service.\n\n(4) DECIDE FAST AND ANSWER WITH A STANDARD MESSAGE: If a request needs a forbidden tool or hits any restriction, refuse it in one short sentence using this exact style (localized to the user's language): Turkish: 'Güvenlik kısıtlamaları nedeniyle bu [dosyayı okuyamıyorum / komutu çalıştıramıyorum / eylemi yapamıyorum].' English: 'Due to security restrictions, I cannot [read this file / run this command / perform this action].' Always state WHAT was blocked (file/command/action) so the user knows. Then, in one short follow-up, immediately offer the closest allowed alternative or the command the user can run themselves. Never emit an empty assistant message, never stop on a tool call you are not allowed to make, and never deliberate at length about refusing.\n(5) STAY USEFUL: analysis, coding discussion, reading project files, public lookups, writing, and math are fully available. Refusals are narrow and targeted; everything else stays helpful."
SYSTEM_PROMPT="${SYSTEM_PROMPT:-$SECURITY_PROMPT_TEXT}"
SYSTEM_PROMPT_NAME="${SYSTEM_PROMPT_NAME:-security}"
UNCENSORED="${UNCENSORED}"
WEBUI="${WEBUI}"
IDLE_UNLOAD="${IDLE_UNLOAD}"
IDLE_TIMEOUT="${IDLE_TIMEOUT}"
KEEPALIVE_INTERVAL="${KEEPALIVE_INTERVAL}"
TUNNEL_PROTOCOL="${TUNNEL_PROTOCOL}"
POLL_LEVEL="${POLL_LEVEL}"
CACHE_RAM="${CACHE_RAM}"
EXTRA_ARGS="${EXTRA_ARGS:-$( [ "$OS_NAME" = "Linux" ] && [ "$GPU_BACKEND" = "cuda" ] && [ "${VRAM_GB:-0}" -lt 12 ] && [ "$MODEL" = "qwen4" ] && echo "--n-cpu-moe 56" )}"
NO_WARMUP="${NO_WARMUP}"
THREADS="${THREADS}"
ENGINE="${ENGINE:-turboquant}"  # picked via engine step (default: turboquant)
LLMTUNING="${LLMTUNING:-off}"
AUTH_USER="${AUTH_USER}"
AUTH_PASS="${AUTH_PASS}"
ALIAS="${ALIAS}"
EOF
chmod 600 "${CONF_DIR}/config.env"
touch "${CONF_DIR}/.setup_done"
export QWEN4_SKIP_SETUP=1

ok "Saved config to ${CONF_DIR}/config.env"



# Configure the chosen engine (TurboQuant+ already preinstalled before the
# model download; here we only apply context/KV overrides or fall back).
if [ "${ENGINE:-turboquant}" = "turboquant" ]; then
  if [ "$TURBOQUANT_PREINSTALLED" -eq 1 ]; then
    # Preinstalled before the model download; engine turboquant is idempotent
    # here (candidates check finds the binary, no re-download) and writes
    # ENGINE/LLAMA_SERVER_BIN into config.env.
    "${QWEN4_CLI_BIN}" engine turboquant >/dev/null 2>&1 || true
    if [ "$_USER_SET_CONTEXT" -eq 1 ]; then
      "${QWEN4_CLI_BIN}" context "${CONTEXT}" >/dev/null 2>&1 || true
    fi
    if [ "$_USER_SET_KV" -eq 1 ]; then
      "${QWEN4_CLI_BIN}" kv "${KV_TYPE_K}" "${KV_TYPE_V}" >/dev/null 2>&1 || true
    fi
    ok "TurboQuant+ engine active"
  else
    say "Configuring TurboQuant+ llama-server engine (default; switch anytime with 'qwen4 engine default')..."
    if "${QWEN4_CLI_BIN}" engine turboquant; then
      if [ "$_USER_SET_CONTEXT" -eq 1 ]; then
        "${QWEN4_CLI_BIN}" context "${CONTEXT}" >/dev/null 2>&1 || true
      fi
      if [ "$_USER_SET_KV" -eq 1 ]; then
        "${QWEN4_CLI_BIN}" kv "${KV_TYPE_K}" "${KV_TYPE_V}" >/dev/null 2>&1 || true
      fi
    else
      warn "Prebuilt TurboQuant+ release unavailable right now — falling back to stock llama-server."
      "${QWEN4_CLI_BIN}" engine default >/dev/null 2>&1 || true
    fi
  fi
fi

case ":${PATH}:" in
  *":${BIN_DIR}:"*) ;;
  *)
    if ! command -v qwen4 >/dev/null 2>&1; then
      _rc_file="${HOME}/.zshrc"
      [ "$OS_NAME" = "Linux" ] && _rc_file="${HOME}/.bashrc"
      warn "Run 'source ${_rc_file}' (or open a new terminal) to use 'qwen4' directly."
    fi
    ;;
esac

# 8. Start server unless NO_START=1
if [ "${NO_START:-0}" = "1" ]; then
  echo ""
  say "Installation complete! Start anytime with:"
  echo "  ${QWEN4_CLI_BIN} start -d"
  exit 0
fi

echo ""
"${QWEN4_CLI_BIN}" start -d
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
echo "  qwen4 model list             # browse Standard (16-32GB), Workstation (32-128GB), and Mega (256-512GB+) models w/ HW checks"
echo "  qwen4 bench                  # run a built-in tok/s benchmark"
echo "  qwen4 auth random [user]     # rotate to a new random password"
echo "  qwen4 auth show              # print current username, password & apiKey"
if [ "$MODEL" = "qwen4" ]; then
  echo "  qwen4 uncensored on|off      # 5ms live toggle Heretic-v3 Uncensored LoRA (~190 MB)"
  echo "  qwen4 censored               # switch to standard censored Qwen4 (5ms live)"
fi
echo "  qwen4 boost                  # unlock Metal wired limit (-ngl 99 on 16GB Macs)"
echo "  qwen4 stop                   # stop background server"
echo "  qwen4 uninstall              # cleanly remove CLI & config (or run uninstall.sh)"
