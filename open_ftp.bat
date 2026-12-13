@echo off
setlocal EnableDelayedExpansion
title FTP / SFTP Gateway Auto-Detect - By NABIL GHENISSA
color 0A

REM ============================================================
REM FTP / SFTP Gateway Auto-Detect and Opener (Windows)
REM Author: NABIL GHENISSA
REM Features:
REM   - Locale-independent IPv4 gateway detection
REM   - Fast TCP port reachability check & common port auto-scan
REM   - LAN /24 subnet discovery (--discover)
REM   - Recent connections menu (--recent)
REM   - SFTP support (--sftp) + FileZilla / WinSCP auto-detection
REM ============================================================

set "PROTOCOL=ftp"
set "DEFAULT_FTP_PORT=2221"
set "DEFAULT_SFTP_PORT=22"
set "COMMON_FTP_PORTS=2221 2121 21 3721 8021"
set "COMMON_SFTP_PORTS=22 2222 8022"
set "RECENT_FILE=%USERPROFILE%\.ftp-gateway-opener-recent.txt"

set "GATEWAY="
set "FTP_PORT="
set "ASK_AUTH=0"
set "NO_SCAN=0"
set "DISCOVER=0"
set "SHOW_RECENT=0"
set "CLIENT=auto"

REM --- Parse CLI arguments ---
:parse_args
if "%~1"=="" goto :args_done
if /I "%~1"=="-h" goto :show_help
if /I "%~1"=="--help" goto :show_help
if "%~1"=="/?" goto :show_help
if /I "%~1"=="--sftp" (
    set "PROTOCOL=sftp"
    shift
    goto :parse_args
)
if /I "%~1"=="-s" (
    set "PROTOCOL=sftp"
    shift
    goto :parse_args
)
if /I "%~1"=="--discover" (
    set "DISCOVER=1"
    shift
    goto :parse_args
)
if /I "%~1"=="-d" (
    set "DISCOVER=1"
    shift
    goto :parse_args
)
if /I "%~1"=="--recent" (
    set "SHOW_RECENT=1"
    shift
    goto :parse_args
)
if /I "%~1"=="-r" (
    set "SHOW_RECENT=1"
    shift
    goto :parse_args
)
if /I "%~1"=="--auth" (
    set "ASK_AUTH=1"
    shift
    goto :parse_args
)
if /I "%~1"=="-a" (
    set "ASK_AUTH=1"
    shift
    goto :parse_args
)
if /I "%~1"=="--no-scan" (
    set "NO_SCAN=1"
    shift
    goto :parse_args
)
if /I "%~1"=="--client" (
    set "CLIENT=%~2"
    shift
    shift
    goto :parse_args
)
echo %~1| findstr /R "^[0-9][0-9]*$" >nul
if !errorlevel!==0 (
    set "FTP_PORT=%~1"
) else (
    set "GATEWAY=%~1"
)
shift
goto :parse_args

:show_help
echo.
echo Usage: open_ftp.bat [HOST] [PORT] [OPTIONS]
echo.
echo Options:
echo   -s, --sftp            Use SFTP protocol (default port 22)
echo   -d, --discover        Scan local /24 subnet for active FTP/SFTP servers
echo   -r, --recent          Pick from recently used connections
echo   -a, --auth            Prompt for username and password
echo       --client NAME     auto, explorer, filezilla, winscp
echo       --no-scan         Skip auto-scanning common ports
echo   -h, --help            Show this help message
echo.
echo Examples:
echo   open_ftp.bat
echo   open_ftp.bat --discover
echo   open_ftp.bat --recent
echo   open_ftp.bat --sftp 192.168.1.25 2222
echo   open_ftp.bat 2121 --auth
echo.
endlocal
exit /b 0

:args_done
echo.
echo ====================================================
echo    FTP / SFTP Gateway Auto-Detect ^& Opener
echo    Created by: NABIL GHENISSA
echo ====================================================
echo.

REM --- Mode A: Recent connections ---
if "!SHOW_RECENT!"=="1" (
    if not exist "!RECENT_FILE!" (
        echo [!] No recent connections saved yet.
        pause
        endlocal
        exit /b 1
    )
    echo Recent Connections:
    set "IDX=0"
    for /f "usebackq tokens=1-3 delims=|" %%a in ("!RECENT_FILE!") do (
        set /a IDX+=1
        set "REC_PROTO_!IDX!=%%a"
        set "REC_HOST_!IDX!=%%b"
        set "REC_PORT_!IDX!=%%c"
        echo   [!IDX!] %%a://%%b:%%c/
    )
    if "!IDX!"=="0" (
        echo [!] Recent history is empty.
        pause
        endlocal
        exit /b 1
    )
    set "CHOICE=1"
    set /p "CHOICE=Select connection [1-!IDX!] (default 1): "
    call set "PROTOCOL=%%REC_PROTO_!CHOICE!%%"
    call set "GATEWAY=%%REC_HOST_!CHOICE!%%"
    call set "FTP_PORT=%%REC_PORT_!CHOICE!%%"
)

if /I "!PROTOCOL!"=="sftp" (
    if not defined FTP_PORT set "FTP_PORT=%DEFAULT_SFTP_PORT%"
    set "COMMON_PORTS=%COMMON_SFTP_PORTS%"
) else (
    if not defined FTP_PORT set "FTP_PORT=%DEFAULT_FTP_PORT%"
    set "COMMON_PORTS=%COMMON_FTP_PORTS%"
)

REM --- Step 1: Detect default IPv4 gateway if needed ---
if not defined GATEWAY (
    echo [*] Detecting default IPv4 gateway...
    for /f "tokens=3" %%g in ('route print 0.0.0.0 2^>nul ^| findstr /R /C:"^ *0\.0\.0\.0 *0\.0\.0\.0 "') do (
        if not defined GATEWAY (
            echo %%g| findstr /R "^[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*$" >nul
            if !errorlevel!==0 set "GATEWAY=%%g"
        )
    )
)

if not defined GATEWAY (
    for /f "usebackq delims=" %%g in (`powershell -NoProfile -Command "(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Where-Object { $_.NextHop -match '^\d+\.\d+\.\d+\.\d+$' -and $_.NextHop -ne '0.0.0.0' } | Sort-Object RouteMetric | Select-Object -First 1 -ExpandProperty NextHop)" 2^>nul`) do (
        if not defined GATEWAY set "GATEWAY=%%g"
    )
)

REM --- Mode B: LAN /24 Discovery ---
if "!DISCOVER!"=="1" (
    if not defined GATEWAY (
        echo [X] Could not determine local gateway for LAN discovery.
        pause
        endlocal
        exit /b 1
    )
    echo [*] Scanning local /24 subnet around !GATEWAY! for !PROTOCOL! ports ^(!COMMON_PORTS!^)...
    set "DISC_COUNT=0"
    for /f "usebackq tokens=1-2 delims=|" %%a in (`powershell -NoProfile -Command "$prefix = ('!GATEWAY!'.Split('.')[0..2] -join '.'); $ports = '!COMMON_PORTS!'.Split(' ') | ForEach-Object { [int]$_ }; $tasks = @(); 1..254 | ForEach-Object { $ip = \"$prefix.$_\"; foreach ($p in $ports) { $c = New-Object System.Net.Sockets.TcpClient; $t = $c.ConnectAsync($ip, $p); $tasks += [PSCustomObject]@{ IP=$ip; Port=$p; Client=$c; Task=$t } } }; $sw = [Diagnostics.Stopwatch]::StartNew(); while ($sw.ElapsedMilliseconds -lt 600) { Start-Sleep -Milliseconds 50 }; foreach ($item in $tasks) { if ($item.Task.IsCompleted -and $item.Client.Connected) { Write-Output \"$($item.IP)|$($item.Port)\" }; $item.Client.Dispose() }" 2^>nul`) do (
        set /a DISC_COUNT+=1
        set "DISC_HOST_!DISC_COUNT!=%%a"
        set "DISC_PORT_!DISC_COUNT!=%%b"
        echo   [!DISC_COUNT!] !PROTOCOL!://%%a:%%b/
    )
    if "!DISC_COUNT!"=="0" (
        echo [!] No !PROTOCOL! servers discovered on the local subnet.
        pause
        endlocal
        exit /b 1
    )
    set "CHOICE=1"
    set /p "CHOICE=Select server [1-!DISC_COUNT!] (default 1): "
    call set "GATEWAY=%%DISC_HOST_!CHOICE!%%"
    call set "FTP_PORT=%%DISC_PORT_!CHOICE!%%"
    set "NO_SCAN=1"
)

if not defined GATEWAY (
    echo [!] Could not auto-detect default gateway.
    set /p "GATEWAY=Enter !PROTOCOL! server IP address: "
)

if not defined GATEWAY (
    echo [X] No IP address provided. Exiting.
    pause
    endlocal
    exit /b 1
)

echo [+] Target Host : !GATEWAY! ^(!PROTOCOL!^)

REM --- Step 2: Check port reachability & optional common port scan ---
echo [*] Checking !PROTOCOL! port !FTP_PORT! on !GATEWAY!...
call :check_port "!GATEWAY!" "!FTP_PORT!"
if !errorlevel!==0 (
    echo [+] Port !FTP_PORT! is OPEN.
) else (
    echo [!] Port !FTP_PORT! did not respond.
    if "!NO_SCAN!"=="0" (
        echo [*] Scanning common !PROTOCOL! ports ^(!COMMON_PORTS!^)...
        set "FOUND_PORT="
        for %%p in (!COMMON_PORTS!) do (
            if not defined FOUND_PORT (
                if not "%%p"=="!FTP_PORT!" (
                    call :check_port "!GATEWAY!" "%%p"
                    if !errorlevel!==0 set "FOUND_PORT=%%p"
                )
            )
        )
        if defined FOUND_PORT (
            echo [+] Found active port: !FOUND_PORT!
            set "FTP_PORT=!FOUND_PORT!"
        ) else (
            echo [!] No common ports responded on !GATEWAY!.
            set /p "CUSTOM_PORT=Press Enter to try !FTP_PORT! anyway, or enter another port: "
            if defined CUSTOM_PORT set "FTP_PORT=!CUSTOM_PORT!"
        )
    )
)

REM --- Save to recent connections (no credentials stored) ---
powershell -NoProfile -Command "$f='!RECENT_FILE!'; $e='!PROTOCOL!|!GATEWAY!|!FTP_PORT!'; $lines=@($e); if (Test-Path $f) { $lines += (Get-Content $f | Where-Object { $_ -and $_ -ne $e }) }; $lines | Select-Object -First 10 | Set-Content -Path $f -Encoding UTF8" >nul 2>&1

REM --- Step 3: Optional credentials ---
set "AUTH_PREFIX="
if "!ASK_AUTH!"=="1" (
    set /p "FTP_USER=Username (leave empty for anonymous): "
    if defined FTP_USER (
        set /p "FTP_PASS=Password: "
        if defined FTP_PASS (
            set "AUTH_PREFIX=!FTP_USER!:!FTP_PASS!@"
        ) else (
            set "AUTH_PREFIX=!FTP_USER!@"
        )
    )
)

set "TARGET_URL=!PROTOCOL!://!AUTH_PREFIX!!GATEWAY!:!FTP_PORT!/"
set "DISPLAY_URL=!PROTOCOL!://!GATEWAY!:!FTP_PORT!/"

echo.
echo ====================================================
echo [+] Opening !DISPLAY_URL!...
echo ====================================================
echo.

REM --- Step 4: Launch preferred / detected client ---
set "FZ_PATH=%ProgramFiles%\FileZilla FTP Client\filezilla.exe"
set "WS_PATH=%ProgramFiles(x86)%\WinSCP\WinSCP.exe"
if not exist "!WS_PATH!" set "WS_PATH=%LOCALAPPDATA%\Programs\WinSCP\WinSCP.exe"

if /I "!CLIENT!"=="filezilla" goto :launch_fz
if /I "!CLIENT!"=="winscp" goto :launch_ws
if /I "!CLIENT!"=="explorer" goto :launch_explorer

REM Auto client selection: prefer FileZilla/WinSCP for SFTP (Explorer doesn't support SFTP)
if /I "!PROTOCOL!"=="sftp" (
    if exist "!FZ_PATH!" goto :launch_fz
    if exist "!WS_PATH!" goto :launch_ws
    echo [!] Windows Explorer does not support SFTP natively.
    echo [!] Install FileZilla or WinSCP, or run: sftp -P !FTP_PORT! !GATEWAY!
    pause
    endlocal
    exit /b 0
)

:launch_explorer
explorer.exe "!TARGET_URL!"
timeout /t 2 >nul
endlocal
exit /b 0

:launch_fz
if exist "!FZ_PATH!" (
    start "" "!FZ_PATH!" "!TARGET_URL!"
    timeout /t 2 >nul
    endlocal
    exit /b 0
)
echo [X] FileZilla not found at "!FZ_PATH!". Falling back to Explorer...
goto :launch_explorer

:launch_ws
if exist "!WS_PATH!" (
    start "" "!WS_PATH!" "!TARGET_URL!"
    timeout /t 2 >nul
    endlocal
    exit /b 0
)
echo [X] WinSCP not found. Falling back to Explorer...
goto :launch_explorer

REM --- Subroutine: Fast TCP port check via PowerShell (800ms timeout) ---
:check_port
powershell -NoProfile -Command "$c = New-Object System.Net.Sockets.TcpClient; try { $ar = $c.BeginConnect('%~1', %~2, $null, $null); if ($ar.AsyncWaitHandle.WaitOne(800, $false) -and $c.Connected) { $c.EndConnect($ar); exit 0 } else { exit 1 } } catch { exit 1 } finally { $c.Close() }" >nul 2>&1
exit /b %errorlevel%
