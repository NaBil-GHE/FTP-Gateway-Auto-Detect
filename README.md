# FTP / SFTP Gateway Auto-Detect & Opener

[![CI](https://github.com/NaBil-GHE/FTP-Gateway-Auto-Detect/actions/workflows/ci.yml/badge.svg)](https://github.com/NaBil-GHE/FTP-Gateway-Auto-Detect/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

Cross-platform utility (**Windows**, **Linux**, and **macOS**) that automatically detects your network's active IPv4 default gateway (or scans your local Wi-Fi/LAN subnet), verifies FTP/SFTP port reachability, and opens the connection directly in your file manager or preferred client.

Ideal for connecting instantly to a phone hotspot/Wi-Fi FTP server (Solid Explorer, Material Files, MiXplorer), a router USB share, or a Termux/Linux SFTP server.

---

## Features

- **Locale-independent IPv4 gateway detection**
  - **Windows:** Uses `route print 0.0.0.0` with PowerShell `Get-NetRoute` fallback (works on all Windows languages, ignoring disconnected adapters and IPv6 link-local entries).
  - **Linux & macOS:** Uses `ip -4 route`, `route -n get default`, or `netstat -rn`.
- **LAN Subnet Auto-Discovery (`--discover`)** — Fast parallel `/24` scanner to find active FTP/SFTP servers on the same Wi-Fi network (even when the phone is not the gateway).
- **Recent Connections History (`--recent`)** — Saves your last 10 reachable connections locally (without storing passwords) for 1-key reconnection.
- **TCP Port Reachability & Auto-Scan** — Tests the target port before launching and scans common FTP (`2221`, `2121`, `21`, `3721`, `8021`) or SFTP (`22`, `2222`, `8022`) ports automatically.
- **SFTP Support & Smart Client Detection (`--sftp`, `--client`)** — Auto-detects **FileZilla** or **WinSCP** when available (especially for SFTP on Windows), or opens in your native file manager.
- **Global CLI Installer (`install.sh`)** — Install as `open-ftp` into `~/.local/bin` on Linux & macOS.

---

## Installation & Usage

### Linux & macOS (`open_ftp.sh`)

```bash
chmod +x open_ftp.sh install.sh

# Optional: install globally as `open-ftp`
./install.sh
```

```bash
open-ftp                          # Auto-detect gateway and open FTP (port 2221 + auto-scan)
open-ftp --discover               # Scan local Wi-Fi/LAN for active FTP servers
open-ftp --recent                 # Pick from recently used connections
open-ftp --sftp                   # Connect via SFTP (port 22 + auto-scan)
open-ftp --sftp 192.168.1.25 2222 # Connect to specific SFTP host and port
open-ftp 2121 --auth              # Prompt for username & hidden password
open-ftp --client filezilla       # Launch directly in FileZilla
open-ftp --dry-run                # Resolve host & port without opening GUI
```

To uninstall the global command:

```bash
./install.sh --uninstall
```

### Windows (`open_ftp.bat`)

Double-click `open_ftp.bat`, or run from Command Prompt / PowerShell:

```bat
open_ftp.bat                      :: Auto-detect gateway and open FTP
open_ftp.bat --discover           :: Scan local /24 subnet for active FTP servers
open_ftp.bat --recent             :: Pick from recently used connections
open_ftp.bat --sftp               :: Connect via SFTP (auto-detects FileZilla / WinSCP)
open_ftp.bat 192.168.43.1 2221    :: Connect to a specific host and port
open_ftp.bat 2121 --auth          :: Prompt for username and password
open_ftp.bat --client winscp      :: Launch in WinSCP (or filezilla / explorer)
```

Create a Desktop shortcut automatically on Windows:

```powershell
powershell -ExecutionPolicy Bypass -File .\create_windows_shortcut.ps1
```

---

## Testing

```bash
bash tests/test_open_ftp.sh
```

---

## Author

**NABIL GHENISSA** — [GitHub](https://github.com/NaBil-GHE) · [Portfolio](https://www.nabilll.tech)

## License

Licensed under the [MIT License](LICENSE).
