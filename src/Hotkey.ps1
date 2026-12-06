# Background hotkey listener. Reads %APPDATA%\GTAKill\hotkey.txt and reloads it automatically when it changes.
$dir = Join-Path $env:APPDATA 'GTAKill'
try { New-Item -ItemType Directory -Force $dir | Out-Null } catch {}
$cfg = Join-Path $dir 'hotkey.txt'
$log = Join-Path $dir 'hotkey.log'

$mutex = New-Object System.Threading.Mutex($false, 'Local\GTAKillHotkeyListener')
if (-not $mutex.WaitOne(0)) { exit }

function Log([string]$t) {
    try { ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ' ' + $t) | Set-Content -Path $log -ErrorAction Stop } catch {}
}

try {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -ReferencedAssemblies System.Windows.Forms -TypeDefinition @'
using System;
using System.Windows.Forms;
using System.Runtime.InteropServices;
public class HotkeyWindow : Form {
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr hWnd, int id);
    public event EventHandler HotkeyPressed;
    public HotkeyWindow() { ShowInTaskbar = false; IntPtr h = this.Handle; }
    public bool Register(uint mod, uint vk) { UnregisterHotKey(this.Handle, 1); return RegisterHotKey(this.Handle, 1, mod, vk); }
    public void Unregister() { UnregisterHotKey(this.Handle, 1); }
    protected override void SetVisibleCore(bool value) { base.SetVisibleCore(false); }
    protected override void WndProc(ref Message m) {
        if (m.Msg == 0x0312 && HotkeyPressed != null) HotkeyPressed(this, EventArgs.Empty);
        base.WndProc(ref m);
    }
}
'@

    function Parse-Hotkey([string]$spec) {
        $parts = $spec -split '\+'
        $mod = 0x4000   # NOREPEAT
        for ($i = 0; $i -lt $parts.Count - 1; $i++) {
            switch ($parts[$i].Trim()) {
                'CTRL'  { $mod = $mod -bor 2 }
                'ALT'   { $mod = $mod -bor 1 }
                'SHIFT' { $mod = $mod -bor 4 }
                'WIN'   { $mod = $mod -bor 8 }
            }
        }
        $name = $parts[$parts.Count - 1].Trim()
        if ($name -match '^[0-9]$') { $name = 'D' + $name }
        $vk = [int][Enum]::Parse([System.Windows.Forms.Keys], $name, $true)
        return @{ Mod = [uint32]$mod; Vk = [uint32]$vk }
    }

    $script:w = New-Object HotkeyWindow
    $script:stamp = -1

    function Apply-Config {
        if (-not (Test-Path $cfg)) { $script:w.Unregister(); Log 'No hotkey set yet'; return }
        $spec = ((Get-Content $cfg -First 1) | Out-String).Trim().ToUpper()
        if (-not $spec) { $script:w.Unregister(); Log 'No hotkey set yet'; return }
        try {
            $h = Parse-Hotkey $spec
            if ($script:w.Register($h.Mod, $h.Vk)) { Log ('listening on ' + $spec) }
            else { Log ('ERROR: cannot register ' + $spec + ' (already used by another program?)') }
        } catch { Log ('ERROR: ' + $_.Exception.Message) }
    }

    $script:w.add_HotkeyPressed({
        Start-Process -FilePath 'schtasks.exe' -ArgumentList '/run','/tn','GTAKill' -WindowStyle Hidden
    })

    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 1000
    $timer.add_Tick({
        $t = 0
        if (Test-Path $cfg) { $t = (Get-Item $cfg).LastWriteTimeUtc.Ticks }
        if ($t -ne $script:stamp) { $script:stamp = $t; Apply-Config }
    })
    $timer.Start()

    [System.Windows.Forms.Application]::Run()
} catch {
    Log ('ERROR: ' + $_.Exception.Message)
}
