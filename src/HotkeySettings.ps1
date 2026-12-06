Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$dir = Join-Path $env:APPDATA 'GTAKill'
New-Item -ItemType Directory -Force $dir | Out-Null
$cfg = Join-Path $dir 'hotkey.txt'
$log = Join-Path $dir 'hotkey.log'
$script:pending = ''

function Get-Current {
    if (Test-Path $cfg) { return ((Get-Content $cfg -First 1) | Out-String).Trim() }
    return ''
}
function Get-Status {
    if (Test-Path $log) { return ((Get-Content $log -First 1) | Out-String).Trim() }
    return 'Слушатель ещё не запускался'
}

$form = New-Object System.Windows.Forms.Form
$form.Text = 'GTA Kill: горячая клавиша'
$form.ClientSize = New-Object System.Drawing.Size(480, 290)
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$form.Font = New-Object System.Drawing.Font('Segoe UI', 10)

$l1 = New-Object System.Windows.Forms.Label
$l1.Text = "Нажми на поле ниже и затем нажми нужное сочетание клавиш.`nМожно любое: Ctrl, Alt, Shift в любой комбинации, F-клавиши и т.д."
$l1.SetBounds(20, 15, 440, 45)
$form.Controls.Add($l1)

$tb = New-Object System.Windows.Forms.TextBox
$tb.ReadOnly = $true
$tb.TextAlign = 'Center'
$tb.Font = New-Object System.Drawing.Font('Segoe UI', 18, [System.Drawing.FontStyle]::Bold)
$tb.SetBounds(20, 70, 440, 45)
$tb.BackColor = [System.Drawing.Color]::White
$form.Controls.Add($tb)

$hint = New-Object System.Windows.Forms.Label
$hint.SetBounds(20, 125, 440, 40)
$hint.ForeColor = [System.Drawing.Color]::DimGray
$form.Controls.Add($hint)

$btnSave = New-Object System.Windows.Forms.Button
$btnSave.Text = 'Сохранить'
$btnSave.SetBounds(20, 175, 215, 38)
$btnSave.Enabled = $false
$btnSave.TabStop = $false
$form.Controls.Add($btnSave)

$btnClear = New-Object System.Windows.Forms.Button
$btnClear.Text = 'Удалить клавишу'
$btnClear.SetBounds(245, 175, 215, 38)
$btnClear.TabStop = $false
$form.Controls.Add($btnClear)

$status = New-Object System.Windows.Forms.Label
$status.SetBounds(20, 225, 440, 50)
$status.ForeColor = [System.Drawing.Color]::DimGray
$form.Controls.Add($status)

function Show-Current {
    $c = Get-Current
    if ($c) { $tb.Text = $c; $hint.Text = 'Сейчас сохранена эта клавиша. Чтобы заменить, нажми на поле и введи новое сочетание.' }
    else    { $tb.Text = '';  $hint.Text = 'Клавиша не задана. Нажми на поле и введи сочетание.' }
    $status.Text = 'Статус: ' + (Get-Status)
}

$tb.Add_Click({ $tb.Text = 'Нажми сочетание...'; $hint.Text = ''; $hint.ForeColor = [System.Drawing.Color]::DimGray })
$tb.Add_PreviewKeyDown({ param($s, $e) $e.IsInputKey = $true })

$tb.Add_KeyDown({
    param($s, $e)
    $e.SuppressKeyPress = $true
    $e.Handled = $true
    $k = $e.KeyCode.ToString()
    $mods = @()
    if ($e.Control) { $mods += 'CTRL' }
    if ($e.Alt)     { $mods += 'ALT' }
    if ($e.Shift)   { $mods += 'SHIFT' }

    if ($k -in 'ControlKey','ShiftKey','Menu','LMenu','RMenu','LControlKey','RControlKey','LShiftKey','RShiftKey','LWin','RWin') {
        $tb.Text = (($mods + '...') -join '+')
        $script:pending = ''
        $btnSave.Enabled = $false
        return
    }

    $name = $k -replace '^D(\d)$', '$1'
    if ($name -eq 'Prior') { $name = 'PageUp' }
    if ($name -eq 'Next')  { $name = 'PageDown' }

    $allowedSingle = ($name -match '^F\d{1,2}$') -or ($name -match '^NumPad\d$') -or
                     ($name -in 'Insert','Delete','Home','End','PageUp','PageDown','Pause','Scroll','Snapshot')
    if ($mods.Count -eq 0 -and -not $allowedSingle) {
        $script:pending = ''
        $btnSave.Enabled = $false
        $tb.Text = $name.ToUpper()
        $hint.ForeColor = [System.Drawing.Color]::Firebrick
        $hint.Text = 'Обычную клавишу нельзя без Ctrl/Alt/Shift: она перестанет печататься везде. Добавь модификатор.'
        return
    }

    $script:pending = (($mods + $name) -join '+').ToUpper()
    $tb.Text = $script:pending
    $hint.ForeColor = [System.Drawing.Color]::DarkGreen
    $hint.Text = 'Выбрано. Нажми «Сохранить» (или введи другое сочетание).'
    $btnSave.Enabled = $true
})

$btnSave.Add_Click({
    if (-not $script:pending) { return }
    Set-Content -Path $cfg -Value $script:pending -Encoding ASCII
    $running = Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
               Where-Object { $_.CommandLine -like '*GTAKill*Hotkey.ps1*' }
    if (-not $running) {
        Start-Process -FilePath 'wscript.exe' -ArgumentList '//B', ('"' + (Join-Path $PSScriptRoot 'StartListener.vbs') + '"')
    }
    $status.Text = 'Применяю...'
    $form.Refresh()
    Start-Sleep -Milliseconds 2500
    $btnSave.Enabled = $false
    Show-Current
    $st = Get-Status
    if ($st -like '*ERROR*') {
        $hint.ForeColor = [System.Drawing.Color]::Firebrick
        $hint.Text = 'Не удалось применить: сочетание занято другой программой. Выбери другое.'
    } else {
        $hint.ForeColor = [System.Drawing.Color]::DarkGreen
        $hint.Text = 'Готово! Сочетание работает, в том числе из игры.'
    }
})

$btnClear.Add_Click({
    Remove-Item $cfg -Force -ErrorAction SilentlyContinue
    $script:pending = ''
    $btnSave.Enabled = $false
    Start-Sleep -Milliseconds 1500
    Show-Current
    $hint.Text = 'Клавиша удалена. Запуск работает только по ярлыку «GTA Kill».'
})

Show-Current
$form.Add_Shown({ $tb.Focus() })
[void]$form.ShowDialog()
