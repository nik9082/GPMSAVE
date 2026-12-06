param([switch]$Uninstall)
$ErrorActionPreference = 'Stop'
$dst     = Join-Path $env:ProgramData 'GTAKill'
$cfgDir  = Join-Path $env:APPDATA 'GTAKill'
$desktop = [Environment]::GetFolderPath('Desktop')
$startm  = [Environment]::GetFolderPath('Programs')
$startup = [Environment]::GetFolderPath('Startup')
$lnkName = 'GTA Kill.lnk'
$setName = 'GTA Kill - горячая клавиша.lnk'
$lsnName = 'GTA Kill Hotkey.lnk'
$mainDir = Join-Path $PSScriptRoot 'ИСПОЛНЯЕМЫЙ ФАЙЛ'

function Stop-Listener {
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
        Where-Object { $_.CommandLine -like '*GTAKill*Hotkey.ps1*' -or $_.CommandLine -like '*GTAKill*HotkeySettings.ps1*' } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
}

if ($Uninstall) {
    Stop-Listener
    Unregister-ScheduledTask -TaskName 'GTAKill' -Confirm:$false -ErrorAction SilentlyContinue
    Remove-Item $dst -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item $cfgDir -Recurse -Force -ErrorAction SilentlyContinue
    foreach ($d in $desktop, $startm, $PSScriptRoot, $mainDir) {
        Remove-Item (Join-Path $d $lnkName) -Force -ErrorAction SilentlyContinue
        Remove-Item (Join-Path $d $setName) -Force -ErrorAction SilentlyContinue
    }
    Remove-Item $mainDir -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item (Join-Path $startup $lsnName) -Force -ErrorAction SilentlyContinue
    Write-Host 'Удалено.'
    return
}

Stop-Listener

# 1. Копируем файлы
New-Item -ItemType Directory -Force $dst | Out-Null
foreach ($f in 'GTA_Kill.bat','Kill.vbs','Launch.vbs','Hotkey.ps1','HotkeySettings.ps1','StartListener.vbs','StartSettings.vbs') {
    Copy-Item (Join-Path $PSScriptRoot $f) $dst -Force
}
Get-ChildItem $dst -File | Unblock-File -ErrorAction SilentlyContinue

# 2. Определяем активные сетевые адаптеры
$ad = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object Status -eq 'Up' | ForEach-Object Name)
if (-not $ad) { $ad = @(Get-NetAdapter | Where-Object Status -eq 'Up' | ForEach-Object Name) }
if (-not $ad) { Write-Host 'Не найден ни один активный сетевой адаптер. Подключись к интернету и запусти установку снова.'; return }
Set-Content -Path (Join-Path $dst 'adapters.txt') -Value $ad -Encoding OEM
Write-Host ('Адаптеры: ' + ($ad -join ', '))

# 3. Задача с правами администратора (чтобы не было запроса UAC при нажатии)
$user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
$act  = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument ('//B "' + (Join-Path $dst 'Kill.vbs') + '"')
$pri  = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
$set  = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 2)
Register-ScheduledTask -TaskName 'GTAKill' -Action $act -Principal $pri -Settings $set -Force | Out-Null

# 4. Ярлыки: только внутри папки установки (рабочий стол и Пуск не засоряем)
New-Item -ItemType Directory -Force $cfgDir | Out-Null
New-Item -ItemType Directory -Force $mainDir | Out-Null
# убираем ярлыки старых версий
foreach ($d in $desktop, $startm) {
    Remove-Item (Join-Path $d $lnkName) -Force -ErrorAction SilentlyContinue
    Remove-Item (Join-Path $d $setName) -Force -ErrorAction SilentlyContinue
}
$ws = New-Object -ComObject WScript.Shell

# основной ярлык: папка "ИСПОЛНЯЕМЫЙ ФАЙЛ"
$lnk = $ws.CreateShortcut((Join-Path $mainDir $lnkName))
$lnk.TargetPath       = 'wscript.exe'
$lnk.Arguments        = '//B "' + (Join-Path $dst 'Launch.vbs') + '"'
$lnk.WorkingDirectory = $dst
$lnk.IconLocation     = 'shell32.dll,27'
$lnk.WindowStyle      = 7
$lnk.Hotkey           = ''
$lnk.Save()

# настройка горячей клавиши: прямо в папке установки
$st = $ws.CreateShortcut((Join-Path $PSScriptRoot $setName))
$st.TargetPath       = 'wscript.exe'
$st.Arguments        = '//B "' + (Join-Path $dst 'StartSettings.vbs') + '"'
$st.WorkingDirectory = $dst
$st.IconLocation     = 'shell32.dll,43'
$st.Save()

# 5. Автозапуск слушателя при входе в Windows
$lsn = $ws.CreateShortcut((Join-Path $startup $lsnName))
$lsn.TargetPath       = 'wscript.exe'
$lsn.Arguments        = '//B "' + (Join-Path $dst 'StartListener.vbs') + '"'
$lsn.WorkingDirectory = $dst
$lsn.Save()

# 6. Запускаем слушатель и окно выбора клавиши
Start-Process -FilePath 'wscript.exe' -ArgumentList '//B', ('"' + (Join-Path $dst 'StartListener.vbs') + '"')
Start-Process -FilePath 'wscript.exe' -ArgumentList '//B', ('"' + (Join-Path $dst 'StartSettings.vbs') + '"')

Write-Host ''
Write-Host 'Установка завершена. Сейчас откроется окно выбора горячей клавиши:'
Write-Host 'нажми на поле и нажми любое сочетание, затем «Сохранить».'
Write-Host 'Позже его можно открыть ярлыком «GTA Kill - горячая клавиша» в этой же папке.'
Write-Host 'Запуск кликом: папка «ИСПОЛНЯЕМЫЙ ФАЙЛ» -> «GTA Kill».'
