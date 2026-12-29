<#
.SYNOPSIS
    Устанавливает размер окна клиента 1С (1cv8c / 1cv8) ровно в 1280x720 и сохраняет скриншот в PNG.

.DESCRIPTION
    Скрипт предназначен для вызова из сценариев Vanessa Automation (или вручную) на Windows.
    Учитывает DPI-масштабирование (Per-Monitor V2) и невидимые тени/рамки DWM Windows 10/11,
    чтобы итоговый PNG имел точное разрешение Width x Height (по умолчанию 1280x720).

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File tests/vanessa/scripts/capture-window.ps1 `
        -OutputPath "website/docs/tools/development-tools/metadata-navigator/img/metadata-navigator-overview.png"
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$OutputPath,

    [int]$Width = 1280,
    [int]$Height = 720,

    [string]$ProcessName = "1cv8c",
    [string]$TitlePattern = "",

    [int]$DelayMs = 400,
    [switch]$ResizeOnly
)

$ErrorActionPreference = "Stop"

Add-Type -AssemblyName System.Drawing

Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

public static class Win32Capture
{
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT
    {
        public int Left;
        public int Top;
        public int Right;
        public int Bottom;
    }

    public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

    [DllImport("user32.dll")]
    public static extern bool SetProcessDpiAwarenessContext(IntPtr value);

    [DllImport("user32.dll")]
    public static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);

    [DllImport("user32.dll")]
    public static extern bool IsWindowVisible(IntPtr hWnd);

    [DllImport("user32.dll")]
    public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint processId);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern int GetWindowTextLength(IntPtr hWnd);

    [DllImport("user32.dll")]
    public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);

    [DllImport("user32.dll")]
    public static extern bool SetForegroundWindow(IntPtr hWnd);

    [DllImport("user32.dll")]
    public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);

    [DllImport("user32.dll")]
    public static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);

    [DllImport("dwmapi.dll")]
    public static extern int DwmGetWindowAttribute(IntPtr hwnd, int dwAttribute, out RECT pvAttribute, int cbAttribute);

    public const int SW_RESTORE = 9;
    public const int DWMWA_EXTENDED_FRAME_BOUNDS = 9;
    public const uint SWP_NOZORDER = 0x0004;
    public const uint SWP_SHOWWINDOW = 0x0040;

    public static string GetTitle(IntPtr hWnd)
    {
        int len = GetWindowTextLength(hWnd);
        if (len <= 0) return string.Empty;
        var sb = new StringBuilder(len + 1);
        GetWindowText(hWnd, sb, sb.Capacity);
        return sb.ToString();
    }

    public static List<IntPtr> FindWindowsByProcessIds(HashSet<uint> pids)
    {
        var result = new List<IntPtr>();
        EnumWindows((hWnd, lParam) =>
        {
            if (!IsWindowVisible(hWnd)) return true;
            uint pid;
            GetWindowThreadProcessId(hWnd, out pid);
            if (pids.Contains(pid))
            {
                string title = GetTitle(hWnd);
                if (!string.IsNullOrWhiteSpace(title))
                {
                    result.Add(hWnd);
                }
            }
            return true;
        }, IntPtr.Zero);
        return result;
    }
}
"@

# DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2 = -4
[void][Win32Capture]::SetProcessDpiAwarenessContext([IntPtr](-4))

$processes = Get-Process -Name $ProcessName -ErrorAction SilentlyContinue
if (-not $processes -and $ProcessName -eq "1cv8c") {
    $processes = Get-Process -Name "1cv8" -ErrorAction SilentlyContinue
}
if (-not $processes) {
    throw "Не найден процесс клиента 1С ('$ProcessName' или '1cv8')."
}

$pids = New-Object 'System.Collections.Generic.HashSet[uint32]'
foreach ($p in $processes) {
    [void]$pids.Add([uint32]$p.Id)
}

$windows = [Win32Capture]::FindWindowsByProcessIds($pids)
if ($windows.Count -eq 0) {
    throw "Не найдено видимое окно клиента 1С."
}

$targetHwnd = [IntPtr]::Zero
if (-not [string]::IsNullOrWhiteSpace($TitlePattern)) {
    foreach ($w in $windows) {
        $title = [Win32Capture]::GetTitle($w)
        if ($title -like $TitlePattern) {
            $targetHwnd = $w
            break
        }
    }
}
if ($targetHwnd -eq [IntPtr]::Zero) {
    # Исключаем окно TestManager/Vanessa, если их несколько
    foreach ($w in $windows) {
        $title = [Win32Capture]::GetTitle($w)
        if ($title -notlike "*Vanessa*") {
            $targetHwnd = $w
            break
        }
    }
}
if ($targetHwnd -eq [IntPtr]::Zero) {
    $targetHwnd = $windows[0]
}

# Выводим окно из свернутого/развернутого состояния и активируем
[void][Win32Capture]::ShowWindow($targetHwnd, [Win32Capture]::SW_RESTORE)
[void][Win32Capture]::SetForegroundWindow($targetHwnd)

# Компенсируем невидимые рамки DWM, чтобы видимая часть окна была ровно Width x Height
$winRect = New-Object Win32Capture+RECT
$dwmRect = New-Object Win32Capture+RECT
[void][Win32Capture]::GetWindowRect($targetHwnd, [ref]$winRect)
$hr = [Win32Capture]::DwmGetWindowAttribute(
    $targetHwnd,
    [Win32Capture]::DWMWA_EXTENDED_FRAME_BOUNDS,
    [ref]$dwmRect,
    [System.Runtime.InteropServices.Marshal]::SizeOf([type][Win32Capture+RECT])
)

$extraW = 0
$extraH = 0
if ($hr -eq 0) {
    $extraW = ($winRect.Right - $winRect.Left) - ($dwmRect.Right - $dwmRect.Left)
    $extraH = ($winRect.Bottom - $winRect.Top) - ($dwmRect.Bottom - $dwmRect.Top)
}

[void][Win32Capture]::SetWindowPos(
    $targetHwnd,
    [IntPtr]::Zero,
    40,
    40,
    $Width + $extraW,
    $Height + $extraH,
    [Win32Capture]::SWP_NOZORDER -bor [Win32Capture]::SWP_SHOWWINDOW
)

Start-Sleep -Milliseconds $DelayMs

if ($ResizeOnly) {
    exit 0
}

# Получаем актуальные видимые границы окна
$captureRect = New-Object Win32Capture+RECT
$hr = [Win32Capture]::DwmGetWindowAttribute(
    $targetHwnd,
    [Win32Capture]::DWMWA_EXTENDED_FRAME_BOUNDS,
    [ref]$captureRect,
    [System.Runtime.InteropServices.Marshal]::SizeOf([type][Win32Capture+RECT])
)
if ($hr -ne 0) {
    [void][Win32Capture]::GetWindowRect($targetHwnd, [ref]$captureRect)
}

$capW = $captureRect.Right - $captureRect.Left
$capH = $captureRect.Bottom - $captureRect.Top

$outDir = Split-Path -Parent $OutputPath
if ($outDir -and -not (Test-Path $outDir)) {
    New-Item -ItemType Directory -Force -Path $outDir | Out-Null
}

$bmp = New-Object System.Drawing.Bitmap($capW, $capH)
try {
    $gfx = [System.Drawing.Graphics]::FromImage($bmp)
    try {
        $gfx.CopyFromScreen($captureRect.Left, $captureRect.Top, 0, 0, (New-Object System.Drawing.Size($capW, $capH)))
    }
    finally {
        $gfx.Dispose()
    }
    $bmp.Save($OutputPath, [System.Drawing.Imaging.ImageFormat]::Png)
}
finally {
    $bmp.Dispose()
}

Write-Host "Сохранен скриншот ($($capW)x$($capH)): $OutputPath"
