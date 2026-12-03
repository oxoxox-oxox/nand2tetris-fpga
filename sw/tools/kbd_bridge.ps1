<#
.SYNOPSIS
    PC-to-FPGA UART Keyboard Bridge for Nand2Tetris Hack Computer (115200 8N1).
.DESCRIPTION
    Polls Windows keyboard state for Arrow keys / WASD / Space / Enter / R
    and streams Hack keycodes to UART3_RX (0x6000 KBD register) while printing
    UART logs received from the Hack CPU.
.EXAMPLE
    .\sw\tools\kbd_bridge.ps1 -Port COM3
#>
param(
    [Parameter(Mandatory = $false)]
    [string]$Port,
    [int]$BaudRate = 115200
)

if (-not $Port) {
    $ports = Get-CimInstance Win32_PnPEntity | Where-Object { $_.Name -match 'COM\d+' } | Select-Object -ExpandProperty Name
    Write-Host "Available serial devices:" -ForegroundColor Cyan
    if ($ports) {
        $ports | ForEach-Object { Write-Host "  $_" }
    } else {
        Write-Host "  (none found)" -ForegroundColor Yellow
    }
    $Port = Read-Host "Enter COM port (e.g. COM3)"
}

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public static class Win32Kbd {
    [DllImport("user32.dll")]
    public static extern short GetAsyncKeyState(int vKey);

    [DllImport("kernel32.dll")]
    public static extern IntPtr GetConsoleWindow();

    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();

    public static bool IsKeyDown(int vKey) {
        return (GetAsyncKeyState(vKey) & 0x8000) != 0;
    }

    public static bool IsConsoleFocused() {
        IntPtr cw = GetConsoleWindow();
        return cw == IntPtr.Zero || cw == GetForegroundWindow();
    }
}
"@

# Priority-ordered mapping: Virtual-Key -> Hack keycode
$keyMap = @(
    @{ Vk = 0x25; Code = [byte]130; Name = "LEFT"  } # Left Arrow
    @{ Vk = 0x41; Code = [byte]130; Name = "A"     } # A
    @{ Vk = 0x27; Code = [byte]132; Name = "RIGHT" } # Right Arrow
    @{ Vk = 0x44; Code = [byte]132; Name = "D"     } # D
    @{ Vk = 0x26; Code = [byte]131; Name = "UP"    } # Up Arrow
    @{ Vk = 0x57; Code = [byte]131; Name = "W"     } # W
    @{ Vk = 0x20; Code = [byte]32;  Name = "SPACE" } # Space
    @{ Vk = 0x28; Code = [byte]133; Name = "DOWN"  } # Down Arrow
    @{ Vk = 0x53; Code = [byte]133; Name = "S"     } # S
    @{ Vk = 0x52; Code = [byte]82;  Name = "R"     } # R (Restart)
    @{ Vk = 0x0D; Code = [byte]128; Name = "ENTER" } # Enter (Restart)
)

$sp = New-Object System.IO.Ports.SerialPort $Port, $BaudRate, None, 8, One
$sp.ReadTimeout = 10
$sp.Open()

Write-Host ""
Write-Host "Connected to $Port @ $BaudRate 8N1." -ForegroundColor Green
Write-Host "Controls (keep this PowerShell window focused):" -ForegroundColor Cyan
Write-Host "  Move Left/Right : Left/Right Arrow or A/D"
Write-Host "  Rotate          : Up Arrow, W, or Space"
Write-Host "  Soft Drop       : Down Arrow or S"
Write-Host "  Restart         : R or Enter"
Write-Host "  Quit bridge     : Esc or Ctrl+C"
Write-Host ""

[byte]$lastSent = 0
$lastSendTime = [DateTime]::UtcNow
$buf = New-Object byte[] 1

try {
    while ($true) {
        # Drain any UART output from Hack CPU
        while ($sp.BytesToRead -gt 0) {
            $rxText = $sp.ReadExisting()
            if ($rxText) {
                Write-Host -NoNewline $rxText
            }
        }

        [byte]$curCode = 0
        if ([Win32Kbd]::IsConsoleFocused()) {
            if ([Win32Kbd]::IsKeyDown(0x1B)) { # ESC exits bridge
                $buf[0] = 0
                $sp.Write($buf, 0, 1)
                break
            }
            foreach ($entry in $keyMap) {
                if ([Win32Kbd]::IsKeyDown($entry.Vk)) {
                    $curCode = $entry.Code
                    break
                }
            }
        }

        $now = [DateTime]::UtcNow
        $elapsedMs = ($now - $lastSendTime).TotalMilliseconds

        # Send immediately on key change, or refresh every 80 ms while held (watchdog = 150 ms)
        if ($curCode -ne $lastSent -or ($curCode -ne 0 -and $elapsedMs -ge 80)) {
            $buf[0] = $curCode
            $sp.Write($buf, 0, 1)
            $lastSent = $curCode
            $lastSendTime = $now
        }

        Start-Sleep -Milliseconds 15
    }
} finally {
    try {
        $buf[0] = 0
        $sp.Write($buf, 0, 1)
    } catch {}
    $sp.Close()
    Write-Host "`nSerial bridge closed." -ForegroundColor Yellow
}
