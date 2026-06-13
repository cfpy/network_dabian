param(
  [string]$ProjectRoot = "C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project",
  [string]$OutputDir = "C:\Users\19145\Desktop\dc\shaolu\报告输出\real_log_screenshots"
)

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class Win32Capture {
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
  public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
}
"@

function Wait-WindowByTitle {
  param([string]$TitlePart)
  for ($i = 0; $i -lt 80; $i++) {
    $matches = Get-Process -ErrorAction SilentlyContinue | Where-Object {
      $_.MainWindowHandle -ne [IntPtr]::Zero -and $_.MainWindowTitle -like "*$TitlePart*"
    } | Sort-Object StartTime -Descending
    if ($matches) {
      return $matches[0]
    }
    Start-Sleep -Milliseconds 250
  }
  throw "Timed out waiting for window title: $TitlePart"
}

function Capture-Window {
  param(
    [string]$FilePath,
    [string]$OutputPath,
    [string]$Keys,
    [int]$DelayMs = 900
  )

  $titlePart = Split-Path -Leaf $FilePath
  Get-Process -ErrorAction SilentlyContinue | Where-Object {
    $_.MainWindowHandle -ne [IntPtr]::Zero -and $_.MainWindowTitle -like "*$titlePart*"
  } | ForEach-Object {
    $_.CloseMainWindow() | Out-Null
  }
  Start-Sleep -Milliseconds 500

  $launcher = Start-Process -FilePath "notepad.exe" -ArgumentList "`"$FilePath`"" -PassThru
  $windowProcess = $null
  try {
    $windowProcess = Wait-WindowByTitle -TitlePart $titlePart
    $hwnd = $windowProcess.MainWindowHandle
    [Win32Capture]::ShowWindow($hwnd, 3) | Out-Null
    Start-Sleep -Milliseconds 700
    [Win32Capture]::SetForegroundWindow($hwnd) | Out-Null
    Start-Sleep -Milliseconds 400

    if ($Keys -like "__SEARCH__:*") {
      $searchText = $Keys.Substring("__SEARCH__:".Length)
      [System.Windows.Forms.Clipboard]::SetText($searchText)
      $shell = New-Object -ComObject WScript.Shell
      $shell.SendKeys("^{HOME}")
      Start-Sleep -Milliseconds 300
      $shell.SendKeys("^f")
      Start-Sleep -Milliseconds 500
      $shell.SendKeys("^v")
      Start-Sleep -Milliseconds 400
      $shell.SendKeys("{ENTER}")
      Start-Sleep -Milliseconds 800
      $shell.SendKeys("{ESC}")
      Start-Sleep -Milliseconds $DelayMs
    } elseif ($Keys) {
      $shell = New-Object -ComObject WScript.Shell
      $shell.SendKeys($Keys)
      Start-Sleep -Milliseconds $DelayMs
    }

    $rect = New-Object Win32Capture+RECT
    [Win32Capture]::GetWindowRect($hwnd, [ref]$rect) | Out-Null
    $w = [Math]::Max(200, $rect.Right - $rect.Left)
    $h = [Math]::Max(200, $rect.Bottom - $rect.Top)
    $bmp = New-Object System.Drawing.Bitmap($w, $h)
    $gfx = [System.Drawing.Graphics]::FromImage($bmp)
    $gfx.CopyFromScreen($rect.Left, $rect.Top, 0, 0, $bmp.Size)
    $bmp.Save($OutputPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $gfx.Dispose()
    $bmp.Dispose()
  }
  finally {
    if ($windowProcess -and -not $windowProcess.HasExited) {
      $windowProcess.CloseMainWindow() | Out-Null
      Start-Sleep -Milliseconds 300
      if (-not $windowProcess.HasExited) { $windowProcess.Kill() }
    } elseif ($launcher -and -not $launcher.HasExited) {
      $launcher.CloseMainWindow() | Out-Null
    }
  }
}

$v10Log = Join-Path $ProjectRoot "xsim_cli_v10_full\xsim_full_stdout.log"
$v8Log = Join-Path $ProjectRoot "outputs\adam_equalizer_v8_full_etafix_run_console.log"
$utilRpt = Join-Path $ProjectRoot "outputs\synth_adam_v10_ooc_utilization.rpt"

Capture-Window -FilePath $v10Log -OutputPath (Join-Path $OutputDir "real_v10_xsim_full_log.png") -Keys "^{END}" -DelayMs 1200
Capture-Window -FilePath $v8Log -OutputPath (Join-Path $OutputDir "real_v8_xsim_full_log.png") -Keys "^{END}" -DelayMs 1200
Capture-Window -FilePath $utilRpt -OutputPath (Join-Path $OutputDir "real_v10_ooc_utilization_rpt.png") -Keys "^{HOME}{DOWN 30}" -DelayMs 1200

Get-ChildItem -LiteralPath $OutputDir -Filter "*.png" | Select-Object FullName,Length,LastWriteTime
