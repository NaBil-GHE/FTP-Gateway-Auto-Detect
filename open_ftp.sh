#!/usr/bin/env bash
# ============================================================
# FTP / SFTP Gateway Auto-Detect & Opener (Linux & macOS)
# Author: NABIL GHENISSA
# ============================================================

set -euo pipefail

DEFAULT_FTP_PORT="2221"
DEFAULT_SFTP_PORT="22"
COMMON_FTP_PORTS=(2221 2121 21 3721 8021)
COMMON_SFTP_PORTS=(22 2222 8022)

CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/ftp-gateway-opener"
RECENT_FILE="${CONFIG_DIR}/recent.txt"
MAX_RECENT=10

PROTOCOL="ftp"
HOST=""
PORT=""
CLIENT="auto"
ASK_AUTH=0
NO_SCAN=0
DRY_RUN=0
DISCOVER=0
SHOW_RECENT=0

# Colors (disabled if stdout is not a TTY)
if [[ -t 1 ]]; then
  GREEN='\033[0;32m'
  YELLOW='\033[1;33m'
  RED='\033[0;31m'
  CYAN='\033[0;36m'
  BOLD='\033[1m'
  NC='\033[0m'
else
  GREEN='' YELLOW='' RED='' CYAN='' BOLD='' NC=''
fi

show_help() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS] [HOST] [PORT]

Auto-detect your network's default IPv4 gateway (or scan your LAN), verify
FTP/SFTP port reachability, and open the connection in your file manager or
FTP client.

Options:
  -H, --host HOST       Target IP/hostname (skips gateway auto-detection)
  -p, --port PORT       Target port (default: ${DEFAULT_FTP_PORT} for FTP, ${DEFAULT_SFTP_PORT} for SFTP)
  -s, --sftp            Use SFTP protocol instead of FTP
  -d, --discover        Scan local /24 subnet for active FTP/SFTP servers
  -r, --recent          Pick from recently used connections
  -a, --auth            Prompt for username and password
  -c, --client CLIENT   Launcher: auto, filemanager, filezilla (default: auto)
      --no-scan         Skip scanning common ports if target port is closed
      --dry-run         Resolve host & port, print URL without launching GUI
  -h, --help            Show this help message

Examples:
  $(basename "$0")
  $(basename "$0") --discover
  $(basename "$0") --recent
  $(basename "$0") --sftp 192.168.1.25 2222
  $(basename "$0") 2121 --auth
EOF
}

is_ipv4() {
  [[ "$1" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]
}

detect_gateway() {
  local gw=""

  if command -v ip >/dev/null 2>&1; then
    gw=$(ip -4 route show default 2>/dev/null | awk '/default/ {print $3; exit}')
  fi

  if [[ -z "$gw" ]] && command -v route >/dev/null 2>&1; then
    gw=$(route -n get default 2>/dev/null | awk '/gateway:/ {print $2; exit}')
  fi

  if [[ -z "$gw" ]] && command -v netstat >/dev/null 2>&1; then
    gw=$(netstat -rn 2>/dev/null | awk '$1 == "0.0.0.0" || $1 == "default" {print $2; exit}')
  fi

  if [[ -n "$gw" ]] && is_ipv4 "$gw"; then
    printf '%s\n' "$gw"
    return 0
  fi
  return 1
}

check_port() {
  local target_host="$1"
  local target_port="$2"

  if command -v nc >/dev/null 2>&1; then
    nc -z -w 1 "$target_host" "$target_port" >/dev/null 2>&1 && return 0
  elif command -v python3 >/dev/null 2>&1; then
    python3 -c "import socket,sys; s=socket.create_connection((sys.argv[1], int(sys.argv[2])), timeout=0.8); s.close()" "$target_host" "$target_port" >/dev/null 2>&1 && return 0
  elif command -v timeout >/dev/null 2>&1; then
    timeout 1 bash -c "exec 3<>/dev/tcp/${target_host}/${target_port}" >/dev/null 2>&1 && return 0
  fi
  return 1
}

save_recent() {
  local proto="$1"
  local target_host="$2"
  local target_port="$3"
  local entry="${proto}|${target_host}|${target_port}"
  local tmp_file

  mkdir -p "$CONFIG_DIR"
  tmp_file=$(mktemp)
  {
    printf '%s\n' "$entry"
    if [[ -f "$RECENT_FILE" ]]; then
      grep -Fvx "$entry" "$RECENT_FILE" || true
    fi
  } | head -n "$MAX_RECENT" > "$tmp_file"
  mv "$tmp_file" "$RECENT_FILE"
}

pick_recent() {
  if [[ ! -s "$RECENT_FILE" ]]; then
    echo -e "${YELLOW}[!] No recent connections saved yet.${NC}"
    return 1
  fi

  local entries=()
  local line
  while IFS= read -r line; do
    [[ -n "$line" ]] && entries+=("$line")
  done < "$RECENT_FILE"

  echo -e "${CYAN}${BOLD}Recent Connections:${NC}"
  local i=1
  local p h pt
  for line in "${entries[@]}"; do
    IFS='|' read -r p h pt <<< "$line"
    printf "  [%d] %s://%s:%s/\n" "$i" "$p" "$h" "$pt"
    i=$((i + 1))
  done

  if [[ "$DRY_RUN" -eq 1 ]] || [[ ! -t 0 ]]; then
    IFS='|' read -r PROTOCOL HOST PORT <<< "${entries[0]}"
    return 0
  fi

  local choice=""
  read -r -p "Select connection [1-${#entries[@]}] (default 1): " choice
  choice="${choice:-1}"
  if [[ "$choice" =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= ${#entries[@]} )); then
    IFS='|' read -r PROTOCOL HOST PORT <<< "${entries[$((choice - 1))]}"
    return 0
  fi

  echo -e "${RED}[X] Invalid selection.${NC}" >&2
  return 1
}

discover_lan() {
  local base_ip="$1"
  shift
  local ports=("$@")
  local prefix
  prefix=$(printf '%s' "$base_ip" | awk -F. '{print $1"."$2"."$3}')

  echo -e "[*] Scanning ${BOLD}${prefix}.1-254${NC} for ${PROTOCOL^^} ports (${ports[*]})..."

  local results=()
  if command -v python3 >/dev/null 2>&1; then
    local py_out
    py_out=$(python3 - "$prefix" "${ports[@]}" <<'PYEOF'
import concurrent.futures
import socket
import sys
import time

prefix = sys.argv[1]
ports = [int(p) for p in sys.argv[2:]]

def probe(target):
    ip, port = target
    t0 = time.monotonic()
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    s.settimeout(0.35)
    try:
        if s.connect_ex((ip, port)) == 0:
            ms = int((time.monotonic() - t0) * 1000)
            return f"{ip}|{port}|{ms}"
    except OSError:
        pass
    finally:
        s.close()
    return None

targets = [(f"{prefix}.{i}", p) for i in range(1, 255) for p in ports]
found = []
with concurrent.futures.ThreadPoolExecutor(max_workers=128) as ex:
    for res in ex.map(probe, targets):
        if res:
            found.append(res)

for item in sorted(found, key=lambda x: (int(x.split("|")[0].split(".")[-1]), int(x.split("|")[1]))):
    print(item)
PYEOF
)
    local line
    while IFS= read -r line; do
      [[ -n "$line" ]] && results+=("$line")
    done <<< "$py_out"
  else
    echo -e "${YELLOW}[!] python3 not found; scanning gateway only.${NC}"
    local p
    for p in "${ports[@]}"; do
      if check_port "$base_ip" "$p"; then
        results+=("${base_ip}|${p}|-")
      fi
    done
  fi

  if [[ "${#results[@]}" -eq 0 ]]; then
    echo -e "${YELLOW}[!] No ${PROTOCOL^^} servers discovered on ${prefix}.0/24.${NC}"
    return 1
  fi

  echo -e "${GREEN}[+] Discovered ${#results[@]} server(s):${NC}"
  local idx=1
  local ip port ms
  for line in "${results[@]}"; do
    IFS='|' read -r ip port ms <<< "$line"
    printf "  [%d] %s://%s:%s/  (%sms)\n" "$idx" "$PROTOCOL" "$ip" "$port" "$ms"
    idx=$((idx + 1))
  done

  if [[ "$DRY_RUN" -eq 1 ]] || [[ ! -t 0 ]]; then
    IFS='|' read -r HOST PORT _ <<< "${results[0]}"
    return 0
  fi

  local choice=""
  read -r -p "Select server [1-${#results[@]}] (default 1): " choice
  choice="${choice:-1}"
  if [[ "$choice" =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= ${#results[@]} )); then
    IFS='|' read -r HOST PORT _ <<< "${results[$((choice - 1))]}"
    return 0
  fi

  echo -e "${RED}[X] Invalid selection.${NC}" >&2
  return 1
}

open_url() {
  local url="$1"

  if [[ "$CLIENT" == "filezilla" ]] || { [[ "$CLIENT" == "auto" ]] && [[ "$PROTOCOL" == "sftp" ]] && command -v filezilla >/dev/null 2>&1; }; then
    if command -v filezilla >/dev/null 2>&1; then
      echo -e "[*] Launching FileZilla..."
      filezilla "$url" >/dev/null 2>&1 &
      return 0
    elif [[ "$CLIENT" == "filezilla" ]]; then
      echo -e "${RED}[X] FileZilla is not installed.${NC}" >&2
      return 1
    fi
  fi

  case "$(uname -s)" in
    Darwin)
      open "$url"
      ;;
    Linux)
      if command -v xdg-open >/dev/null 2>&1; then
        xdg-open "$url" >/dev/null 2>&1 &
      elif command -v gio >/dev/null 2>&1; then
        gio open "$url" >/dev/null 2>&1 &
      elif command -v dolphin >/dev/null 2>&1; then
        dolphin "$url" >/dev/null 2>&1 &
      elif command -v nautilus >/dev/null 2>&1; then
        nautilus "$url" >/dev/null 2>&1 &
      else
        echo -e "${YELLOW}[!] No GUI file opener found. Connect manually using:${NC}"
        echo "    $url"
        return 1
      fi
      ;;
    *)
      echo -e "${YELLOW}[!] Unsupported OS launcher. Open manually:${NC} $url"
      return 1
      ;;
  esac
}

# --- Parse CLI arguments ---
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)
      show_help
      exit 0
      ;;
    -H|--host)
      HOST="${2:-}"
      shift 2
      ;;
    -p|--port)
      PORT="${2:-}"
      shift 2
      ;;
    -s|--sftp)
      PROTOCOL="sftp"
      shift
      ;;
    -d|--discover)
      DISCOVER=1
      shift
      ;;
    -r|--recent)
      SHOW_RECENT=1
      shift
      ;;
    -a|--auth)
      ASK_AUTH=1
      shift
      ;;
    -c|--client)
      CLIENT="${2:-auto}"
      shift 2
      ;;
    --no-scan)
      NO_SCAN=1
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    -*)
      echo -e "${RED}[X] Unknown option: $1${NC}" >&2
      show_help >&2
      exit 1
      ;;
    *)
      if [[ "$1" =~ ^[0-9]+$ ]] && [[ -z "$PORT" ]]; then
        PORT="$1"
      elif [[ -z "$HOST" ]]; then
        HOST="$1"
      else
        PORT="$1"
      fi
      shift
      ;;
  esac
done

echo -e "${CYAN}${BOLD}"
echo "===================================================="
echo "   FTP / SFTP Gateway Auto-Detect & Opener"
echo "   Created by: NABIL GHENISSA"
echo "===================================================="
echo -e "${NC}"

# --- Mode A: Recent connections ---
if [[ "$SHOW_RECENT" -eq 1 ]]; then
  pick_recent || exit 1
fi

if [[ "$PROTOCOL" == "sftp" ]]; then
  DEFAULT_PORT="$DEFAULT_SFTP_PORT"
  COMMON_PORTS=("${COMMON_SFTP_PORTS[@]}")
else
  DEFAULT_PORT="$DEFAULT_FTP_PORT"
  COMMON_PORTS=("${COMMON_FTP_PORTS[@]}")
fi

# --- Mode B: LAN Discovery ---
if [[ "$DISCOVER" -eq 1 ]]; then
  BASE_GW="$HOST"
  if [[ -z "$BASE_GW" ]]; then
    BASE_GW=$(detect_gateway || true)
  fi
  if [[ -z "$BASE_GW" ]]; then
    echo -e "${RED}[X] Could not determine local subnet gateway for discovery.${NC}" >&2
    exit 1
  fi
  discover_lan "$BASE_GW" "${COMMON_PORTS[@]}" || exit 1
  NO_SCAN=1
fi

PORT="${PORT:-$DEFAULT_PORT}"

# --- Step 1: Resolve host ---
if [[ -z "$HOST" ]]; then
  echo -e "[*] Detecting default IPv4 gateway..."
  if HOST=$(detect_gateway); then
    echo -e "${GREEN}[+] Detected Gateway:${NC} ${BOLD}${HOST}${NC}"
  else
    echo -e "${YELLOW}[!] Could not auto-detect default gateway.${NC}"
    if [[ "$DRY_RUN" -eq 1 ]] || [[ ! -t 0 ]]; then
      exit 1
    fi
    read -r -p "Enter ${PROTOCOL^^} server IP address: " HOST
  fi
else
  echo -e "${GREEN}[+] Target Host:${NC} ${BOLD}${HOST}${NC} (${PROTOCOL^^})"
fi

if [[ -z "$HOST" ]]; then
  echo -e "${RED}[X] No host provided. Exiting.${NC}" >&2
  exit 1
fi

# --- Step 2: Check port reachability ---
echo -e "[*] Checking ${PROTOCOL^^} port ${BOLD}${PORT}${NC} on ${HOST}..."
PORT_OPEN=0
if check_port "$HOST" "$PORT"; then
  echo -e "${GREEN}[+] ${PROTOCOL^^} port ${PORT} is OPEN.${NC}"
  PORT_OPEN=1
else
  echo -e "${YELLOW}[!] Port ${PORT} did not respond.${NC}"
  if [[ "$NO_SCAN" -eq 0 ]]; then
    echo -e "[*] Scanning common ${PROTOCOL^^} ports (${COMMON_PORTS[*]})..."
    FOUND_PORT=""
    for p in "${COMMON_PORTS[@]}"; do
      if [[ "$p" != "$PORT" ]] && check_port "$HOST" "$p"; then
        FOUND_PORT="$p"
        break
      fi
    done

    if [[ -n "$FOUND_PORT" ]]; then
      echo -e "${GREEN}[+] Found active ${PROTOCOL^^} port: ${FOUND_PORT}${NC}"
      PORT="$FOUND_PORT"
      PORT_OPEN=1
    else
      echo -e "${YELLOW}[!] No common ${PROTOCOL^^} ports responded on ${HOST}.${NC}"
      if [[ "$DRY_RUN" -eq 0 ]] && [[ -t 0 ]]; then
        read -r -p "Press Enter to try port ${PORT} anyway, or enter another port: " CUSTOM_PORT
        if [[ -n "$CUSTOM_PORT" ]]; then
          PORT="$CUSTOM_PORT"
        fi
      fi
    fi
  fi
fi

# Save reachable (or explicitly chosen non-dry-run) connection to recent history
if [[ "$PORT_OPEN" -eq 1 ]] || [[ "$DRY_RUN" -eq 0 ]]; then
  save_recent "$PROTOCOL" "$HOST" "$PORT"
fi

# --- Step 3: Optional credentials ---
AUTH_PREFIX=""
if [[ "$ASK_AUTH" -eq 1 ]]; then
  read -r -p "${PROTOCOL^^} Username (leave empty for anonymous): " FTP_USER
  if [[ -n "$FTP_USER" ]]; then
    read -r -s -p "${PROTOCOL^^} Password: " FTP_PASS
    echo ""
    if [[ -n "$FTP_PASS" ]]; then
      AUTH_PREFIX="${FTP_USER}:${FTP_PASS}@"
    else
      AUTH_PREFIX="${FTP_USER}@"
    fi
  fi
fi

TARGET_URL="${PROTOCOL}://${AUTH_PREFIX}${HOST}:${PORT}/"
DISPLAY_URL="${PROTOCOL}://${HOST}:${PORT}/"

echo ""
echo "===================================================="
if [[ "$DRY_RUN" -eq 1 ]]; then
  echo -e "${GREEN}[+] Dry run URL:${NC} ${DISPLAY_URL}"
  echo "===================================================="
  exit 0
fi

echo -e "${GREEN}[+] Opening ${DISPLAY_URL}...${NC}"
echo "===================================================="
open_url "$TARGET_URL"
