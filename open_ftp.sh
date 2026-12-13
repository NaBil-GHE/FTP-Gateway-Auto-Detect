#!/usr/bin/env bash
# ============================================================
# FTP Gateway Auto-Detect and Opener (Linux & macOS)
# Author: NABIL GHENISSA
# ============================================================

set -euo pipefail

DEFAULT_PORT="2221"
COMMON_PORTS=(2221 2121 21 3721 8021)

HOST=""
PORT=""
ASK_AUTH=0
NO_SCAN=0
DRY_RUN=0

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

Auto-detect the network's default IPv4 gateway, verify FTP port reachability,
and open the FTP connection in your system file manager.

Options:
  -H, --host HOST    Target FTP IP/hostname (skips gateway auto-detection)
  -p, --port PORT    FTP port (default: ${DEFAULT_PORT})
  -a, --auth         Prompt for FTP username and password
      --no-scan      Do not scan common FTP ports (${COMMON_PORTS[*]})
      --dry-run      Detect gateway & check port, print URL without opening
  -h, --help         Show this help message

Examples:
  ./open_ftp.sh
  ./open_ftp.sh 2121
  ./open_ftp.sh 192.168.43.1 2221
  ./open_ftp.sh --auth
EOF
}

is_ipv4() {
  [[ "$1" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]
}

detect_gateway() {
  local gw=""

  # Linux: ip route
  if command -v ip >/dev/null 2>&1; then
    gw=$(ip -4 route show default 2>/dev/null | awk '/default/ {print $3; exit}')
  fi

  # macOS / BSD: route -n get default
  if [[ -z "$gw" ]] && command -v route >/dev/null 2>&1; then
    gw=$(route -n get default 2>/dev/null | awk '/gateway:/ {print $2; exit}')
  fi

  # Fallback: netstat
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
  elif command -v timeout >/dev/null 2>&1; then
    timeout 1 bash -c "exec 3<>/dev/tcp/${target_host}/${target_port}" >/dev/null 2>&1 && return 0
  elif command -v python3 >/dev/null 2>&1; then
    python3 -c "import socket,sys; s=socket.create_connection((sys.argv[1], int(sys.argv[2])), timeout=1); s.close()" "$target_host" "$target_port" >/dev/null 2>&1 && return 0
  fi
  return 1
}

open_url() {
  local url="$1"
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

# --- Parse arguments ---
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
    -a|--auth)
      ASK_AUTH=1
      shift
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

PORT="${PORT:-$DEFAULT_PORT}"

echo -e "${CYAN}${BOLD}"
echo "===================================================="
echo "   FTP Gateway Auto-Detect & Opener"
echo "   Created by: NABIL GHENISSA"
echo "===================================================="
echo -e "${NC}"

# --- Step 1: Resolve host ---
if [[ -z "$HOST" ]]; then
  echo -e "[*] Detecting default IPv4 gateway..."
  if HOST=$(detect_gateway); then
    echo -e "${GREEN}[+] Detected Gateway:${NC} ${BOLD}${HOST}${NC}"
  else
    echo -e "${YELLOW}[!] Could not auto-detect default gateway.${NC}"
    if [[ "$DRY_RUN" -eq 1 ]]; then
      exit 1
    fi
    read -r -p "Enter FTP server IP address: " HOST
  fi
else
  echo -e "${GREEN}[+] Target Host:${NC} ${BOLD}${HOST}${NC}"
fi

if [[ -z "$HOST" ]]; then
  echo -e "${RED}[X] No host provided. Exiting.${NC}" >&2
  exit 1
fi

# --- Step 2: Check port reachability ---
echo -e "[*] Checking FTP port ${BOLD}${PORT}${NC} on ${HOST}..."
if check_port "$HOST" "$PORT"; then
  echo -e "${GREEN}[+] FTP port ${PORT} is OPEN.${NC}"
else
  echo -e "${YELLOW}[!] Port ${PORT} did not respond.${NC}"
  if [[ "$NO_SCAN" -eq 0 ]]; then
    echo -e "[*] Scanning common FTP ports (${COMMON_PORTS[*]})..."
    FOUND_PORT=""
    for p in "${COMMON_PORTS[@]}"; do
      if [[ "$p" != "$PORT" ]] && check_port "$HOST" "$p"; then
        FOUND_PORT="$p"
        break
      fi
    done

    if [[ -n "$FOUND_PORT" ]]; then
      echo -e "${GREEN}[+] Found active FTP port: ${FOUND_PORT}${NC}"
      PORT="$FOUND_PORT"
    else
      echo -e "${YELLOW}[!] No common FTP ports responded on ${HOST}.${NC}"
      if [[ "$DRY_RUN" -eq 0 ]] && [[ -t 0 ]]; then
        read -r -p "Press Enter to try port ${PORT} anyway, or enter another port: " CUSTOM_PORT
        if [[ -n "$CUSTOM_PORT" ]]; then
          PORT="$CUSTOM_PORT"
        fi
      fi
    fi
  fi
fi

# --- Step 3: Optional credentials ---
AUTH_PREFIX=""
if [[ "$ASK_AUTH" -eq 1 ]]; then
  read -r -p "FTP Username (leave empty for anonymous): " FTP_USER
  if [[ -n "$FTP_USER" ]]; then
    read -r -s -p "FTP Password: " FTP_PASS
    echo ""
    if [[ -n "$FTP_PASS" ]]; then
      AUTH_PREFIX="${FTP_USER}:${FTP_PASS}@"
    else
      AUTH_PREFIX="${FTP_USER}@"
    fi
  fi
fi

FTP_URL="ftp://${AUTH_PREFIX}${HOST}:${PORT}/"
DISPLAY_URL="ftp://${HOST}:${PORT}/"

echo ""
echo "===================================================="
if [[ "$DRY_RUN" -eq 1 ]]; then
  echo -e "${GREEN}[+] Dry run URL:${NC} ${DISPLAY_URL}"
  echo "===================================================="
  exit 0
fi

echo -e "${GREEN}[+] Opening ${DISPLAY_URL}...${NC}"
echo "===================================================="
open_url "$FTP_URL"
