<#
.SYNOPSIS
    Устанавливает размер окна клиента 1С так, чтобы рабочая область инструмента после обрезки
    панелей/вкладок имела точное разрешение Width x Height (по умолчанию 1280x720), и сохраняет PNG.

.DESCRIPTION
    Размер видимой части окна 1С рассчитывается автоматически:
      WindowWidth  = Width  + CropLeft + CropRight
      WindowHeight = Height + CropTop  + CropBottom

    Значения по умолчанию читаются из scripts/capture-config.json и могут быть переопределены
    параметрами командной строки.

    Для быстрого подбора отступов используйте -Calibrate: скрипт сохранит полный снимок окна 1С
    с красной рамкой области обрезки и координатной шкалой (рядом с OutputPath с суффиксом -calibrate.png)
    и итоговый обрезанный PNG.

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File tests/vanessa/scripts/capture-window.ps1 `
        -OutputPath "build/test-crop.png" -Calibrate

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File tests/vanessa/scripts/capture-window.ps1 `
        -OutputPath "website/docs/tools/development-tools/metadata-navigator/img/metadata-navigator-overview.png"
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$OutputPath,

    [string]$ConfigPath = "",

    [Nullable[int]]$Width = $null,
    [Nullable[int]]$Height = $null,
    [Nullable[int]]$CropTop = $null,
    [Nullable[int]]$CropLeft = $null,
    [Nullable[int]]$CropRight = $null,
    [Nullable[int]]$CropBottom = $null,

    [string]$ProcessName = "",
    [string]$TitlePattern = "",

    [Nullable[int]]$DelayMs = $null,
    [switch]$ResizeOnly,
    [switch]$Calibrate,
    [switch]$Dialog,
    [switch]$SendEnter
)

$ErrorActionPreference = "Stop"

if ([string]::IsNullOrWhiteSpace($ConfigPath)) {
    $scriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
    $localConfig = Join-Path $scriptDir "capture-config.json"
    $exampleConfig = Join-Path $scriptDir "capture-config.example.json"
    $ConfigPath = if (Test-Path $localConfig) { $localConfig } else { $exampleConfig }
}

if (-not [System.IO.Path]::IsPathRooted($OutputPath)) {
    $OutputPath = [System.IO.Path]::GetFullPath((Join-Path (Get-Location).Path $OutputPath))
}

# Загружаем значения по умолчанию из capture-config.json
$cfg = @{
    width       = 1280
    height      = 720
    cropTop     = 0
    cropLeft    = 0
    cropRight   = 0
    cropBottom  = 0
    processName = "1cv8c"
    delayMs     = 400
}

if ($ConfigPath -and (Test-Path $ConfigPath)) {
    $jsonCfg = Get-Content -Path $ConfigPath -Encoding UTF8 -Raw | ConvertFrom-Json
    foreach ($key in @("width", "height", "cropTop", "cropLeft", "cropRight", "cropBottom", "processName", "delayMs")) {
        if ($null -ne $jsonCfg.$key) {
            $cfg[$key] = $jsonCfg.$key
        }
    }
}

$targetWidth  = if ($null -ne $Width)      { [int]$Width }      else { [int]$cfg.width }
$targetHeight = if ($null -ne $Height)     { [int]$Height }     else { [int]$cfg.height }
if ($Dialog) {
    $cTop    = if ($null -ne $CropTop)    { [int]$CropTop }    else { 0 }
    $cLeft   = if ($null -ne $CropLeft)   { [int]$CropLeft }   else { 0 }
    $cRight  = if ($null -ne $CropRight)  { [int]$CropRight }  else { 0 }
    $cBottom = if ($null -ne $CropBottom) { [int]$CropBottom } else { 0 }
}
else {
    $cTop    = if ($null -ne $CropTop)    { [int]$CropTop }    else { [int]$cfg.cropTop }
    $cLeft   = if ($null -ne $CropLeft)   { [int]$CropLeft }   else { [int]$cfg.cropLeft }
    $cRight  = if ($null -ne $CropRight)  { [int]$CropRight }  else { [int]$cfg.cropRight }
    $cBottom = if ($null -ne $CropBottom) { [int]$CropBottom } else { [int]$cfg.cropBottom }
}
$procName     = if (-not [string]::IsNullOrWhiteSpace($ProcessName)) { $ProcessName } else { [string]$cfg.processName }
$waitMs       = if ($null -ne $DelayMs)    { [int]$DelayMs }    else { [int]$cfg.delayMs }

$windowVisibleWidth  = $targetWidth + $cLeft + $cRight
$windowVisibleHeight = $targetHeight + $cTop + $cBottom

Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms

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

    [DllImport("user32.dll")]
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

$screenBounds = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
if ($windowVisibleWidth -gt $screenBounds.Width -or $windowVisibleHeight -gt $screenBounds.Height) {
    Write-Warning ("Расчетный размер окна 1С ({0}x{1}) превышает рабочую область экрана ({2}x{3}). " +
        "Скройте лишние панели в 1С или уменьшите отступы в capture-config.json." -f
        $windowVisibleWidth, $windowVisibleHeight, $screenBounds.Width, $screenBounds.Height)
}

$cimProcs = Get-CimInstance Win32_Process -Filter "Name='1cv8c.exe' OR Name='1cv8.exe'" -ErrorAction SilentlyContinue
if (-not $cimProcs) {
    throw "Не найден процесс клиента 1С ('$procName' или '1cv8')."
}

# Если запущен TestClient (Vanessa Automation), выбираем именно его окно, чтобы не путать с TestManager или другими сеансами 1С
$testClientProcs = @($cimProcs | Where-Object { $_.CommandLine -match '(/|-)TestClient\b' })
if ($testClientProcs.Count -gt 0) {
    $selectedProcs = $testClientProcs
}
else {
    $nonManagerProcs = @($cimProcs | Where-Object { $_.CommandLine -notmatch '(/|-)TestManager\b' -and $_.CommandLine -notmatch '\bDESIGNER\b' })
    $selectedProcs = if ($nonManagerProcs.Count -gt 0) { $nonManagerProcs } else { $cimProcs }
}

$pids = New-Object 'System.Collections.Generic.HashSet[uint32]'
foreach ($p in $selectedProcs) {
    [void]$pids.Add([uint32]$p.ProcessId)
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

if ($SendEnter) {
    [void][Win32Capture]::SetForegroundWindow($targetHwnd)
    Start-Sleep -Milliseconds 300
    [System.Windows.Forms.SendKeys]::SendWait("{TAB}")
    Start-Sleep -Milliseconds ([Math]::Max(900, $waitMs))
    exit 0
}

# Выводим окно из свернутого/развернутого состояния и активируем
[void][Win32Capture]::ShowWindow($targetHwnd, [Win32Capture]::SW_RESTORE)
[void][Win32Capture]::SetForegroundWindow($targetHwnd)

# Компенсируем невидимые рамки DWM, чтобы видимая часть окна была ровно windowVisibleWidth x windowVisibleHeight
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
$leftPad = 0
$topPad = 0
if ($hr -eq 0) {
    $extraW = ($winRect.Right - $winRect.Left) - ($dwmRect.Right - $dwmRect.Left)
    $extraH = ($winRect.Bottom - $winRect.Top) - ($dwmRect.Bottom - $dwmRect.Top)
    $leftPad = $dwmRect.Left - $winRect.Left
    $topPad = $dwmRect.Top - $winRect.Top
}

# Позиционируем окно в верхний левый угол экрана (с компенсацией невидимой рамки), чтобы оно поместилось целиком
$posX = [Math]::Max(0, $screenBounds.Left) - $leftPad
$posY = [Math]::Max(0, $screenBounds.Top) - $topPad

[void][Win32Capture]::SetWindowPos(
    $targetHwnd,
    [IntPtr]::Zero,
    $posX,
    $posY,
    $windowVisibleWidth + $extraW,
    $windowVisibleHeight + $extraH,
    [Win32Capture]::SWP_NOZORDER -bor [Win32Capture]::SWP_SHOWWINDOW
)

Start-Sleep -Milliseconds $waitMs

if ($ResizeOnly) {
    Write-Host ("Окно 1С выставлено в {0}x{1} (область обрезки {2}x{3}, отступы T={4} L={5} R={6} B={7})" -f `
        $windowVisibleWidth, $windowVisibleHeight, $targetWidth, $targetHeight, $cTop, $cLeft, $cRight, $cBottom)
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

$actualW = $captureRect.Right - $captureRect.Left
$actualH = $captureRect.Bottom - $captureRect.Top

$outDir = Split-Path -Parent $OutputPath
if ($outDir -and -not (Test-Path $outDir)) {
    New-Item -ItemType Directory -Force -Path $outDir | Out-Null
}

# В режиме калибровки сохраняем полный снимок окна с красной рамкой области обрезки и метками
if ($Calibrate) {
    $calPath = [System.IO.Path]::Combine(
        (Split-Path -Parent $OutputPath),
        ([System.IO.Path]::GetFileNameWithoutExtension($OutputPath) + "-calibrate.png")
    )
    $fullBmp = New-Object System.Drawing.Bitmap($actualW, $actualH)
    try {
        $gfx = [System.Drawing.Graphics]::FromImage($fullBmp)
        try {
            $gfx.CopyFromScreen($captureRect.Left, $captureRect.Top, 0, 0, (New-Object System.Drawing.Size($actualW, $actualH)))

            $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::Red, 2)
            $gridPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(140, 0, 120, 215), 1)
            $font = New-Object System.Drawing.Font("Consolas", 10, [System.Drawing.FontStyle]::Bold)
            $brush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::Red)
            $bgBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(200, 255, 255, 255))

            try {
                # Линейка каждые 20px по верхнему и левому краю для точного подбора CropTop / CropLeft
                for ($y = 20; $y -lt [Math]::Min($actualH, 260); $y += 20) {
                    $gfx.DrawLine($gridPen, 0, $y, 35, $y)
                    if ($y % 40 -eq 0) {
                        $gfx.FillRectangle($bgBrush, 36, $y - 8, 34, 15)
                        $gfx.DrawString("$y", $font, $brush, 37, $y - 8)
                    }
                }
                for ($x = 20; $x -lt [Math]::Min($actualW, 320); $x += 20) {
                    $gfx.DrawLine($gridPen, $x, 0, $x, 24)
                    if ($x % 40 -eq 0) {
                        $gfx.FillRectangle($bgBrush, $x - 12, 25, 34, 15)
                        $gfx.DrawString("$x", $font, $brush, $x - 12, 25)
                    }
                }

                # Красная рамка области обрезки
                $gfx.DrawRectangle($pen, $cLeft, $cTop, $targetWidth - 1, $targetHeight - 1)
                $info = "Window: ${actualW}x${actualH} | Crop: ${targetWidth}x${targetHeight} | T=$cTop L=$cLeft R=$cRight B=$cBottom"
                $gfx.FillRectangle($bgBrush, $cLeft + 8, $cTop + 8, 560, 22)
                $gfx.DrawString($info, $font, $brush, $cLeft + 12, $cTop + 11)
            }
            finally {
                $pen.Dispose()
                $gridPen.Dispose()
                $font.Dispose()
                $brush.Dispose()
                $bgBrush.Dispose()
            }
        }
        finally {
            $gfx.Dispose()
        }
        $fullBmp.Save($calPath, [System.Drawing.Imaging.ImageFormat]::Png)
        Write-Host "Сохранен калибровочный снимок ($($actualW)x$($actualH)): $calPath"
    }
    finally {
        $fullBmp.Dispose()
    }
}

# Снимаем ровно целевую область Width x Height с учетом отступов
$cropX = $captureRect.Left + $cLeft
$cropY = $captureRect.Top + $cTop

$bmp = New-Object System.Drawing.Bitmap($targetWidth, $targetHeight)
try {
    $gfx = [System.Drawing.Graphics]::FromImage($bmp)
    try {
        $gfx.CopyFromScreen($cropX, $cropY, 0, 0, (New-Object System.Drawing.Size($targetWidth, $targetHeight)))
    }
    finally {
        $gfx.Dispose()
    }
    $bmp.Save($OutputPath, [System.Drawing.Imaging.ImageFormat]::Png)
}
finally {
    $bmp.Dispose()
}

Write-Host ("Сохранен скриншот ({0}x{1}, окно {2}x{3}, отступы T={4} L={5} R={6} B={7}): {8}" -f `
    $targetWidth, $targetHeight, $actualW, $actualH, $cTop, $cLeft, $cRight, $cBottom, $OutputPath)
