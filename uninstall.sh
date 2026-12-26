#!/usr/bin/env bash
set -euo pipefail

# Clean uninstaller for qwen4-mac (macOS & Linux; delegates to uninstall.ps1 on Windows Git Bash)
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/uninstall.sh | bash
#   curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/uninstall.sh | bash -s -- --all
#   ./uninstall.sh [--purge-models] [--reset-wired] [--all] [--yes]
#
# Optional env overrides (handy with `curl ... | ENV=1 bash`):
#   PURGE=1           (same as --all: remove CLI, config, models, and Metal wired LaunchDaemon)
#   REMOVE_MODELS=1   (same as --purge-models: also delete downloaded GGUF model folders)
#   REMOVE_WIRED=1    (same as --reset-wired: also remove Metal wired LaunchDaemon & reset sysctl)
#   YES=1             (same as --yes: non-interactive, no prompts)

REPO_RAW="${REPO_RAW:-https://raw.githubusercontent.com/alicangnll/qwen4-mac/main}"
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*)
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || true)"
    if [ -n "$SCRIPT_DIR" ] && [ -f "${SCRIPT_DIR}/uninstall.ps1" ]; then
      exec powershell.exe -NoProfile -ExecutionPolicy Bypass -File "${SCRIPT_DIR}/uninstall.ps1"
    else
      exec powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "irm '${REPO_RAW}/uninstall.ps1' | iex"
    fi
    ;;
esac

BIN_PATH="${HOME}/.local/bin/qwen4"
LLAMA_LIB_DIR="${HOME}/.local/lib/llama.cpp"
TURBOQUANT_LIB_DIR="${HOME}/.local/lib/turboquant"
LLAMA_LINK="${HOME}/.local/bin/llama-server"
CONF_DIR="${HOME}/.config/qwen4-mac"
CONFIG_FILE="${CONF_DIR}/config.env"
LAUNCH_DAEMON="/Library/LaunchDaemons/local.iogpu.wired_limit.plist"

PURGE_MODELS="${REMOVE_MODELS:-0}"
RESET_WIRED="${REMOVE_WIRED:-0}"
NON_INTERACTIVE="${YES:-0}"

if [ "${PURGE:-0}" = "1" ]; then
  PURGE_MODELS=1
  RESET_WIRED=1
fi

say()  { printf "\033[1;36m==>\033[0m %s\n" "$*"; }
ok()   { printf "\033[1;32m  ✓\033[0m %s\n" "$*"; }
warn() { printf "\033[1;33m  !\033[0m %s\n" "$*"; }
die()  { printf "\033[1;31mError:\033[0m %s\n" "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
qwen4-mac uninstaller

Usage:
  uninstall.sh [options]

Options:
  --purge-models   Also delete downloaded model directories (Qwen4 / Inkling GGUFs)
  --reset-wired    Also remove Metal wired memory LaunchDaemon & reset iogpu.wired_limit_mb=0 (uses sudo)
  --all            Remove everything (CLI, config, downloaded models, and LaunchDaemon)
  -y, --yes        Non-interactive mode (skip confirmation prompts)
  -h, --help       Show this help message

Examples:
  ./uninstall.sh
  ./uninstall.sh --all --yes
  curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/uninstall.sh | bash
  curl -fsSL https://raw.githubusercontent.com/alicangnll/qwen4-mac/main/uninstall.sh | PURGE=1 YES=1 bash
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --all) PURGE_MODELS=1; RESET_WIRED=1 ;;
    --purge-models) PURGE_MODELS=1 ;;
    --reset-wired) RESET_WIRED=1 ;;
    -y|--yes) NON_INTERACTIVE=1 ;;
    -h|--help) usage; exit 0 ;;
    *) die "Unknown option: $1 (run with --help)" ;;
  esac
  shift
done

can_prompt() {
  [ "$NON_INTERACTIVE" -eq 0 ] && { [ -t 0 ] || [ -e /dev/tty ]; }
}

ask_yn() {
  local prompt="$1" ans=""
  printf "%s [y/N]: " "$prompt"
  read -r ans </dev/tty 2>/dev/null || ans=""
  case "$ans" in
    y|Y|yes|YES) return 0 ;;
    *) return 1 ;;
  esac
}

# Read configured MODEL_DIR before removing config
CFG_MODEL_DIR=""
if [ -f "$CONFIG_FILE" ]; then
  CFG_MODEL_DIR="$(awk -F= '/^MODEL_DIR=/{sub(/^MODEL_DIR=/,""); gsub(/^"|"$/,""); print; exit}' "$CONFIG_FILE" 2>/dev/null || true)"
fi

# 1. Stop running gateway, tunnel, and llama-server
say "Stopping running qwen4 services..."
if [ -x "$BIN_PATH" ]; then
  "$BIN_PATH" stop || true
fi

for pf in "${CONF_DIR}/tunnel.pid" "${CONF_DIR}/proxy.pid" "${CONF_DIR}/server.pid"; do
  if [ -f "$pf" ]; then
    pid="$(cat "$pf" 2>/dev/null || true)"
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
      kill "$pid" 2>/dev/null || true
      sleep 0.3
      kill -9 "$pid" 2>/dev/null || true
      ok "Stopped process PID ${pid} ($(basename "$pf"))"
    fi
  fi
done

for pattern in "qwen4 _gateway-run" "llama-server.*(Qwen4-35B-A3B|Inkling-2-Mini|Bilge-9B)"; do
  pids="$(pgrep -f "$pattern" 2>/dev/null || true)"
  if [ -n "$pids" ]; then
    echo "$pids" | xargs kill 2>/dev/null || true
    sleep 0.3
    echo "$pids" | xargs kill -9 2>/dev/null || true
    ok "Stopped lingering process(es) matching ${pattern}"
  fi
done

# 2. Remove CLI and configuration/runtime directory
say "Removing CLI and config..."
if [ -f "$BIN_PATH" ] || [ -L "$BIN_PATH" ]; then
  rm -f "$BIN_PATH"
  ok "Removed ${BIN_PATH}"
else
  ok "${BIN_PATH} not present (already removed)"
fi

for _sys_link in /opt/homebrew/bin/qwen4 /usr/local/bin/qwen4; do
  if [ -L "$_sys_link" ] && [ "$(readlink "$_sys_link" 2>/dev/null || true)" = "$BIN_PATH" ]; then
    rm -f "$_sys_link"
    ok "Removed symlink ${_sys_link}"
  fi
done

if [ -d "$CONF_DIR" ]; then
  rm -rf "$CONF_DIR"
  ok "Removed ${CONF_DIR}"
else
  ok "${CONF_DIR} not present (already removed)"
fi

if [ -d "$TURBOQUANT_LIB_DIR" ]; then
  rm -rf "$TURBOQUANT_LIB_DIR"
  ok "Removed TurboQuant+ runtime (${TURBOQUANT_LIB_DIR})"
fi

if [ "$(uname -s)" = "Linux" ] && [ -d "$LLAMA_LIB_DIR" ]; then
  rm -rf "$LLAMA_LIB_DIR"
  [ -L "$LLAMA_LINK" ] && rm -f "$LLAMA_LINK"
  ok "Removed bundled Linux llama.cpp runtime (${LLAMA_LIB_DIR})"
fi

# 3. Optional: remove Metal GPU wired memory LaunchDaemon (macOS only)
if [ "$(uname -s)" = "Darwin" ] && [ -f "$LAUNCH_DAEMON" ]; then
  DO_WIRED="$RESET_WIRED"
  if [ "$DO_WIRED" -eq 0 ] && can_prompt; then
    echo ""
    if ask_yn "Remove Metal wired memory LaunchDaemon (${LAUNCH_DAEMON}) and reset iogpu.wired_limit_mb=0? (requires sudo)"; then
      DO_WIRED=1
    fi
  fi

  if [ "$DO_WIRED" -eq 1 ]; then
    say "Removing Metal wired memory LaunchDaemon..."
    _sudo_tty() {
      if [ -e /dev/tty ]; then
        # shellcheck disable=SC2024
        sudo "$@" </dev/tty
      else
        sudo "$@"
      fi
    }
    _sudo_tty launchctl bootout system "$LAUNCH_DAEMON" 2>/dev/null || true
    if _sudo_tty rm -f "$LAUNCH_DAEMON" 2>/dev/null && _sudo_tty sysctl -w iogpu.wired_limit_mb=0 2>/dev/null; then
      ok "Removed ${LAUNCH_DAEMON} and reset iogpu.wired_limit_mb=0"
    else
      warn "Could not remove LaunchDaemon automatically. Run manually:"
      echo "    sudo rm -f \"${LAUNCH_DAEMON}\" && sudo sysctl -w iogpu.wired_limit_mb=0"
    fi
  else
    warn "Metal wired memory LaunchDaemon kept at ${LAUNCH_DAEMON}"
    echo "    To remove later: sudo rm -f \"${LAUNCH_DAEMON}\" && sudo sysctl -w iogpu.wired_limit_mb=0"
  fi
fi

# 4. Optional: remove downloaded model weights
MODEL_DIRS=()
SEEN=":"
for d in "$CFG_MODEL_DIR" "${HOME}/models"/Qwen4-35B-A3B-* "${HOME}/models"/Qwen4-29B-A3B-Pruned-* "${HOME}/models"/Inkling-2-Mini-Uncensored-* "${HOME}/models"/Bilge-9B-Talimat-* \
         "${HOME}/models"/Gemma-4-26B-A4B-it-* "${HOME}/models"/Qwen3.8-27B-* "${HOME}/models"/NemoChonk-Nano-95B-A7B-* \
         "${HOME}/models"/Qwen3.8-Flash-Next-* "${HOME}/models"/DeepSeek-V3.2-* "${HOME}/models"/GLM-5.4-Uncensored-* \
         "${HOME}/models"/GLM-5.3-* "${HOME}/models"/DeepSeek-V4.1-Flash-* "${HOME}/models"/Kimi-K3-*; do
  [ -n "$d" ] && [ -d "$d" ] || continue
  case "$SEEN" in *":${d}:"*) continue ;; esac
  SEEN="${SEEN}${d}:"
  MODEL_DIRS+=("$d")
done

if [ "${#MODEL_DIRS[@]}" -gt 0 ]; then
  echo ""
  say "Found downloaded model directory(s):"
  for d in "${MODEL_DIRS[@]}"; do
    sz="$(du -sh "$d" 2>/dev/null | cut -f1 || echo "?")"
    echo "    ${d} (${sz})"
  done

  DO_MODELS="$PURGE_MODELS"
  if [ "$DO_MODELS" -eq 0 ] && can_prompt; then
    if ask_yn "Delete these downloaded model files to free disk space?"; then
      DO_MODELS=1
    fi
  fi

  if [ "$DO_MODELS" -eq 1 ]; then
    for d in "${MODEL_DIRS[@]}"; do
      rm -rf "$d"
      ok "Deleted ${d}"
    done
    rmdir "${HOME}/models" 2>/dev/null || true
  else
    warn "Model files were kept (re-run with --purge-models or delete manually to free disk space)."
  fi
fi

echo ""
ok "qwen4-mac uninstall complete."
if command -v brew >/dev/null 2>&1; then
  echo "  Note: Homebrew packages (llama.cpp, cloudflared) were not touched."
  echo "  If you no longer need them: brew uninstall llama.cpp cloudflared"
fi
