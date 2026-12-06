@echo off
rem ===== SETTINGS =====
set DELAY=10
rem ======================
cd /d "%~dp0"

rem 1. Disable internet
for /f "usebackq delims=" %%A in ("adapters.txt") do netsh interface set interface name="%%A" admin=disabled >nul 2>&1

rem 2. Kill the game instantly (no autosave)
taskkill /F /IM GTA5.exe /IM GTA5_Enhanced.exe /IM PlayGTAV.exe >nul 2>&1

rem 3. Wait and enable internet again
set /a P=%DELAY%+1
ping -n %P% 127.0.0.1 >nul
for /f "usebackq delims=" %%A in ("adapters.txt") do netsh interface set interface name="%%A" admin=enabled >nul 2>&1
