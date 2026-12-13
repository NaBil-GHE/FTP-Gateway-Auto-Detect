# FTP Gateway Auto-Detect & Opener

Cross-platform utility (**Windows**, **Linux**, and **macOS**) that automatically detects your network's active IPv4 default gateway, verifies FTP port reachability (with common mobile/router port auto-scanning), and opens the FTP session directly in your system file manager.

Ideal for connecting quickly to a phone hotspot FTP server (Solid Explorer, Material Files, MiXplorer, etc.) or a router FTP share without checking IP addresses manually.

---

## Features

- **Locale-independent IPv4 gateway detection**
  - **Windows:** Uses `route print 0.0.0.0` with PowerShell `Get-NetRoute` fallback (works on English, French, Arabic, and all Windows locales, ignoring disconnected adapters and IPv6 link-local entries).
  - **Linux & macOS:** Uses `ip -4 route`, `route -n get default`, or `netstat -rn`.
- **TCP port reachability check & auto-scan** — Tests the target port before launching and automatically scans common FTP ports (`2221`, `2121`, `21`, `3721`, `8021`) if the default port is closed.
- **CLI arguments & optional authentication** — Pass a custom host/port directly or use `--auth` to prompt for credentials (hidden password input on Linux/macOS).
- **Zero dependencies** — Pure Batch/PowerShell on Windows and pure Bash on Linux/macOS.

---

## Usage

### Windows (`open_ftp.bat`)

Double-click `open_ftp.bat`, or run from Command Prompt / PowerShell:

```bat
open_ftp.bat                      :: Auto-detect gateway and open FTP (port 2221 + auto-scan)
open_ftp.bat 2121                 :: Auto-detect gateway on port 2121
open_ftp.bat 192.168.43.1 2221    :: Connect to a specific host and port
open_ftp.bat --auth               :: Prompt for FTP username and password
open_ftp.bat --no-scan            :: Skip scanning common FTP ports
open_ftp.bat --help               :: Show help
```

To create a Desktop shortcut on Windows:

```powershell
powershell -ExecutionPolicy Bypass -File .\create_windows_shortcut.ps1
```

### Linux & macOS (`open_ftp.sh`)

```bash
chmod +x open_ftp.sh

./open_ftp.sh                     # Auto-detect gateway and open FTP in file manager
./open_ftp.sh 2121                # Auto-detect gateway on port 2121
./open_ftp.sh 192.168.43.1 2221   # Connect to a specific host and port
./open_ftp.sh --auth              # Prompt for FTP username and password
./open_ftp.sh --dry-run           # Detect gateway & check port without opening GUI
./open_ftp.sh --help              # Show help
```

---

## Configuration

To change the default port (`2221`):
- **Windows:** Edit `DEFAULT_PORT=2221` near the top of [open_ftp.bat](open_ftp.bat).
- **Linux / macOS:** Edit `DEFAULT_PORT="2221"` near the top of [open_ftp.sh](open_ftp.sh).

---

## Notes & Troubleshooting

- **Windows Explorer & custom ports:** Modern Windows Explorer supports `ftp://ip:port/`, though some FTP servers with strict passive-mode configs work better with dedicated clients like **FileZilla** or **WinSCP**.
- **Linux file managers:** `open_ftp.sh` uses `xdg-open` (with `gio`, `dolphin`, and `nautilus` fallbacks). Most KDE/GNOME file managers mount `ftp://` natively via KIO/GVFS.
- **macOS Finder:** Finder mounts FTP shares as read-only; for full read/write access on macOS, use **Cyberduck**, **FileZilla**, or `lftp`.

---

## Author

**NABIL GHENISSA** — [GitHub](https://github.com/NaBil-GHE) · [Portfolio](https://www.nabilll.tech)

## License

Licensed under the [MIT License](LICENSE).
