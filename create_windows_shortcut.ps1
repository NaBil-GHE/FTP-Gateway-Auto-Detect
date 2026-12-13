# Creates a Windows Desktop shortcut pointing to open_ftp.bat in this folder
$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$targetPath = Join-Path $scriptDir "open_ftp.bat"
$desktopPath = [Environment]::GetFolderPath("Desktop")
$shortcutPath = Join-Path $desktopPath "FTP Gateway Opener.lnk"

$wshShell = New-Object -ComObject WScript.Shell
$shortcut = $wshShell.CreateShortcut($shortcutPath)
$shortcut.TargetPath = $targetPath
$shortcut.WorkingDirectory = $scriptDir
$shortcut.Description = "Auto-detect default gateway and open FTP"
$shortcut.Save()

Write-Host "[+] Shortcut created at: $shortcutPath" -ForegroundColor Green
