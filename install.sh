#!/usr/bin/env bash
# ============================================================
# Installer for open-ftp (Linux & macOS)
# Installs open_ftp.sh as `open-ftp` into ~/.local/bin
# ============================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_SCRIPT="${SCRIPT_DIR}/open_ftp.sh"
INSTALL_DIR="${INSTALL_DIR:-$HOME/.local/bin}"
TARGET_BIN="${INSTALL_DIR}/open-ftp"

if [[ "${1:-}" == "--uninstall" ]]; then
  if [[ -f "$TARGET_BIN" || -L "$TARGET_BIN" ]]; then
    rm -f "$TARGET_BIN"
    echo "[+] Uninstalled ${TARGET_BIN}"
  else
    echo "[!] ${TARGET_BIN} is not installed."
  fi
  exit 0
fi

if [[ ! -f "$SOURCE_SCRIPT" ]]; then
  echo "[X] Could not find open_ftp.sh in ${SCRIPT_DIR}" >&2
  exit 1
fi

mkdir -p "$INSTALL_DIR"
cp "$SOURCE_SCRIPT" "$TARGET_BIN"
chmod +x "$TARGET_BIN"

echo "[+] Installed open-ftp to ${TARGET_BIN}"

case ":${PATH}:" in
  *":${INSTALL_DIR}:"*)
    echo "[+] Run 'open-ftp --help' from anywhere."
    ;;
  *)
    echo "[!] ${INSTALL_DIR} is not in your PATH. Add this to your ~/.bashrc or ~/.zshrc:"
    echo "    export PATH=\"${INSTALL_DIR}:\$PATH\""
    ;;
esac
