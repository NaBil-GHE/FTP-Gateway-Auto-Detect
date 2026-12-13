@echo off
setlocal EnableDelayedExpansion
title FTP Gateway Auto-Detect - By NABIL GHENISSA
color 0A

REM ============================================================
REM FTP Gateway Auto-Detect and Opener (Windows)
REM Author: NABIL GHENISSA
REM Supports all Windows locales, IPv4 validation, TCP port
REM reachability checks, common FTP port scanning, and CLI args.
REM ============================================================

set "DEFAULT_PORT=2221"
set "COMMON_PORTS=2221 2121 21 3721 8021"
set "GATEWAY="
set "FTP_PORT="
set "ASK_AUTH=0"
set "NO_SCAN=0"

REM --- Parse CLI arguments ---
:parse_args
if "%~1"=="" goto :args_done
if /I "%~1"=="-h" goto :show_help
if /I "%~1"=="--help" goto :show_help
if "%~1"=="/?" goto :show_help
if /I "%~1"=="--auth" (
    set "ASK_AUTH=1"
    shift
    goto :parse_args
)
if /I "%~1"=="--no-scan" (
    set "NO_SCAN=1"
    shift
    goto :parse_args
)
REM Check if argument is purely numeric (port) or an IP/hostname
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
echo Examples:
echo   open_ftp.bat                      Auto-detect gateway and open FTP
echo   open_ftp.bat 2121                 Auto-detect gateway on port 2121
echo   open_ftp.bat 192.168.43.1 2221    Connect to specific host and port
echo   open_ftp.bat --auth               Prompt for FTP username and password
echo   open_ftp.bat --no-scan            Skip auto-scanning common FTP ports
echo.
endlocal
exit /b 0

:args_done
if not defined FTP_PORT set "FTP_PORT=%DEFAULT_PORT%"

echo.
echo ====================================================
echo    FTP Gateway Auto-Detect ^& Opener
echo    Created by: NABIL GHENISSA
echo ====================================================
echo.

REM --- Step 1: Detect default IPv4 gateway (locale-independent) ---
if not defined GATEWAY (
    echo [*] Detecting default IPv4 gateway...
    for /f "tokens=3" %%g in ('route print 0.0.0.0 2^>nul ^| findstr /R /C:"^ *0\.0\.0\.0 *0\.0\.0\.0 "') do (
        if not defined GATEWAY (
            echo %%g| findstr /R "^[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*$" >nul
            if !errorlevel!==0 set "GATEWAY=%%g"
        )
    )
)

REM --- Fallback: PowerShell Get-NetRoute ---
if not defined GATEWAY (
    for /f "usebackq delims=" %%g in (`powershell -NoProfile -Command "(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Where-Object { $_.NextHop -match '^\d+\.\d+\.\d+\.\d+$' -and $_.NextHop -ne '0.0.0.0' } | Sort-Object RouteMetric | Select-Object -First 1 -ExpandProperty NextHop)" 2^>nul`) do (
        if not defined GATEWAY set "GATEWAY=%%g"
    )
)

if not defined GATEWAY (
    echo [!] Could not auto-detect default gateway.
    set /p "GATEWAY=Enter FTP server IP address: "
)

if not defined GATEWAY (
    echo [X] No IP address provided. Exiting.
    pause
    endlocal
    exit /b 1
)

echo [+] Target Host : !GATEWAY!

REM --- Step 2: Check port reachability & optional common port scan ---
echo [*] Checking FTP port !FTP_PORT! on !GATEWAY!...
call :check_port "!GATEWAY!" "!FTP_PORT!"
if !errorlevel!==0 (
    echo [+] FTP port !FTP_PORT! is OPEN.
) else (
    echo [!] Port !FTP_PORT! did not respond.
    if "!NO_SCAN!"=="0" (
        echo [*] Scanning common FTP ports ^(!COMMON_PORTS!^)...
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
            echo [+] Found active FTP port: !FOUND_PORT!
            set "FTP_PORT=!FOUND_PORT!"
        ) else (
            echo [!] No common FTP ports responded on !GATEWAY!.
            set /p "CUSTOM_PORT=Press Enter to try !FTP_PORT! anyway, or enter another port: "
            if defined CUSTOM_PORT set "FTP_PORT=!CUSTOM_PORT!"
        )
    )
)

REM --- Step 3: Optional credentials ---
set "AUTH_PREFIX="
if "!ASK_AUTH!"=="1" (
    set /p "FTP_USER=FTP Username (leave empty for anonymous): "
    if defined FTP_USER (
        set /p "FTP_PASS=FTP Password: "
        if defined FTP_PASS (
            set "AUTH_PREFIX=!FTP_USER!:!FTP_PASS!@"
        ) else (
            set "AUTH_PREFIX=!FTP_USER!@"
        )
    )
)

set "FTP_URL=ftp://!AUTH_PREFIX!!GATEWAY!:!FTP_PORT!/"
set "DISPLAY_URL=ftp://!GATEWAY!:!FTP_PORT!/"

echo.
echo ====================================================
echo [+] Opening !DISPLAY_URL! in Windows Explorer...
echo ====================================================
echo.

explorer.exe "!FTP_URL!"
timeout /t 2 >nul
endlocal
exit /b 0

REM --- Subroutine: Fast TCP port check via PowerShell (800ms timeout) ---
:check_port
powershell -NoProfile -Command "$c = New-Object System.Net.Sockets.TcpClient; try { $ar = $c.BeginConnect('%~1', %~2, $null, $null); if ($ar.AsyncWaitHandle.WaitOne(800, $false) -and $c.Connected) { $c.EndConnect($ar); exit 0 } else { exit 1 } } catch { exit 1 } finally { $c.Close() }" >nul 2>&1
exit /b %errorlevel%
