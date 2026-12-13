#!/usr/bin/env bash
# Automated test suite for open_ftp.sh and install.sh

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="${REPO_DIR}/open_ftp.sh"
INSTALLER="${REPO_DIR}/install.sh"

TMP_HOME=$(mktemp -d)
MOCK_PID=""
cleanup() {
  if [[ -n "$MOCK_PID" ]]; then
    kill "$MOCK_PID" 2>/dev/null || true
  fi
  rm -rf "$TMP_HOME"
}
trap cleanup EXIT

export HOME="$TMP_HOME"
export XDG_CONFIG_HOME="${TMP_HOME}/.config"

pass() { printf '[PASS] %s\n' "$1"; }
fail() { printf '[FAIL] %s\n' "$1" >&2; exit 1; }

# 1. Syntax checks
bash -n "$SCRIPT" && pass "bash -n open_ftp.sh"
bash -n "$INSTALLER" && pass "bash -n install.sh"

# 2. --help output
HELP_OUT=$("$SCRIPT" --help)
[[ "$HELP_OUT" == *"--discover"* && "$HELP_OUT" == *"--sftp"* && "$HELP_OUT" == *"--recent"* ]] \
  && pass "--help lists all new flags" \
  || fail "--help missing expected flags"

# 3. Start a temporary local TCP server on a random free port using python3
PORT_FILE="${TMP_HOME}/mock_port.txt"
python3 - "$PORT_FILE" <<'PYEOF' &
import socket, sys, time
s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("127.0.0.1", 0))
port = s.getsockname()[1]
s.listen(5)
with open(sys.argv[1], "w") as f:
    f.write(str(port))
try:
    while True:
        try:
            conn, _ = s.accept()
            conn.close()
        except OSError:
            break
except KeyboardInterrupt:
    pass
PYEOF
MOCK_PID=$!

for _ in $(seq 1 20); do
  [[ -s "$PORT_FILE" ]] && break
  sleep 0.1
done
MOCK_PORT=$(cat "$PORT_FILE")
[[ -n "$MOCK_PORT" ]] || fail "Mock TCP server failed to start"

# 4. Direct host + live port dry-run + recent history persistence
OUT=$("$SCRIPT" --dry-run --no-scan 127.0.0.1 "$MOCK_PORT")
[[ "$OUT" == *"FTP port ${MOCK_PORT} is OPEN"* && "$OUT" == *"ftp://127.0.0.1:${MOCK_PORT}/"* ]] \
  && pass "Live TCP port detection + dry-run URL (FTP)" \
  || fail "Expected open FTP port output, got: $OUT"

# 5. SFTP mode dry-run
SFTP_OUT=$("$SCRIPT" --sftp --dry-run --no-scan 127.0.0.1 "$MOCK_PORT")
[[ "$SFTP_OUT" == *"sftp://127.0.0.1:${MOCK_PORT}/"* ]] \
  && pass "SFTP mode URL formatting" \
  || fail "Expected SFTP URL output, got: $SFTP_OUT"

# 6. Recent history saved and readable via --recent --dry-run
RECENT_FILE="${XDG_CONFIG_HOME}/ftp-gateway-opener/recent.txt"
[[ -s "$RECENT_FILE" ]] || fail "Recent file was not created"
REC_OUT=$("$SCRIPT" --recent --dry-run --no-scan)
[[ "$REC_OUT" == *"Recent Connections:"* && "$REC_OUT" == *"sftp://127.0.0.1:${MOCK_PORT}/"* ]] \
  && pass "--recent loads saved connection history" \
  || fail "Expected recent connection output, got: $REC_OUT"

# 7. Installer & uninstaller test
INSTALL_DIR="${TMP_HOME}/bin" "$INSTALLER" >/dev/null
[[ -x "${TMP_HOME}/bin/open-ftp" ]] && pass "install.sh installs executable open-ftp" || fail "install.sh failed"
INSTALL_DIR="${TMP_HOME}/bin" "$INSTALLER" --uninstall >/dev/null
[[ ! -e "${TMP_HOME}/bin/open-ftp" ]] && pass "install.sh --uninstall removes open-ftp" || fail "uninstall failed"

echo "All tests passed!"
