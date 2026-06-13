param(
  [string]$ProjectRoot = "C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project",
  [string]$OutputDir = ""
)

if ([string]::IsNullOrWhiteSpace($OutputDir)) {
  $reportDirName = -join @([char]0x62A5, [char]0x544A, [char]0x8F93, [char]0x51FA)
  $OutputDir = Join-Path (Split-Path -Parent $PSScriptRoot) (Join-Path $reportDirName "clean_log_screenshots_wrapped")
}

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Import-Module ScheduledTasks -ErrorAction Stop
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class Win32CleanCapture {
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
  public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
}
"@

function Wait-WindowByTitle {
  param([string]$TitlePart)
  for ($i = 0; $i -lt 100; $i++) {
    $matches = Get-Process -ErrorAction SilentlyContinue | Where-Object {
      $_.MainWindowHandle -ne [IntPtr]::Zero -and $_.MainWindowTitle -like "*$TitlePart*"
    } | Sort-Object StartTime -Descending
    if ($matches) { return $matches[0] }
    Start-Sleep -Milliseconds 200
  }
  throw "Timed out waiting for window title: $TitlePart"
}

function Capture-CleanConsole {
  param(
    [string]$Title,
    [string]$BodyCommand,
    [string]$OutputPath
  )

  $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes(@"
`$Host.UI.RawUI.WindowTitle = '$Title'
`$Host.UI.RawUI.BackgroundColor = 'Black'
`$Host.UI.RawUI.ForegroundColor = 'Gray'
mode con: cols=150 lines=42 | Out-Null
Clear-Host
$BodyCommand
Start-Sleep -Seconds 300
"@))

  $taskName = "CodexStandardPowerShell_" + [Guid]::NewGuid().ToString("N")
  $powerShellExe = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
  $action = New-ScheduledTaskAction `
    -Execute "$env:SystemRoot\System32\conhost.exe" `
    -Argument "`"$powerShellExe`" -NoLogo -NoProfile -ExecutionPolicy Bypass -EncodedCommand $encoded"
  $principal = New-ScheduledTaskPrincipal `
    -UserId "$env:USERDOMAIN\$env:USERNAME" `
    -LogonType Interactive `
    -RunLevel Limited
  Register-ScheduledTask -TaskName $taskName -Action $action -Principal $principal -Force | Out-Null
  Start-ScheduledTask -TaskName $taskName
  $windowProcess = $null
  try {
    $windowProcess = Wait-WindowByTitle -TitlePart $Title
    $hwnd = $windowProcess.MainWindowHandle
    [Win32CleanCapture]::ShowWindow($hwnd, 3) | Out-Null
    Start-Sleep -Milliseconds 800
    [Win32CleanCapture]::SetForegroundWindow($hwnd) | Out-Null
    Start-Sleep -Milliseconds 700

    $rect = New-Object Win32CleanCapture+RECT
    [Win32CleanCapture]::GetWindowRect($hwnd, [ref]$rect) | Out-Null
    $w = [Math]::Max(600, $rect.Right - $rect.Left)
    $h = [Math]::Max(400, $rect.Bottom - $rect.Top)
    $captureHeight = [Math]::Min($h, 460)
    $bmp = New-Object System.Drawing.Bitmap($w, $captureHeight)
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
    }
    Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
  }
}

$v10Log = Join-Path $ProjectRoot "xsim_cli_v10_full\xsim_full_stdout.log"
$v8Log = Join-Path $ProjectRoot "outputs\adam_equalizer_v8_full_etafix_run_console.log"
$utilRpt = Join-Path $ProjectRoot "outputs\synth_adam_v10_ooc_utilization.rpt"

$wrapFunc = @'
function Show-WrappedLine {
  param([string]$Line, [int]$Width = 112)
  if ([string]::IsNullOrEmpty($Line)) {
    Write-Host ''
    return
  }
  $text = $Line
  while ($text.Length -gt $Width) {
    Write-Host $text.Substring(0, $Width)
    $text = '    ' + $text.Substring($Width)
  }
  Write-Host $text
}
'@

$v10Cmd = @"
$wrapFunc
Write-Host 'Original log file:' -ForegroundColor Cyan
Write-Host '$v10Log'
Write-Host ''
Select-String -Path '$v10Log' -Pattern 'ADAM_v10_VALIDATE_DONE phase=0|ADAM_v10_SUMMARY|ADAM_v10_FINAL|TEST_PASSED|run: Time' | ForEach-Object { Show-WrappedLine `$_.Line }
"@

$v8Cmd = @"
$wrapFunc
Write-Host 'Original log file:' -ForegroundColor Cyan
Write-Host '$v8Log'
Write-Host ''
Select-String -Path '$v8Log' -Pattern 'ADAM_v8_VALIDATE_DONE phase=0|ADAM_v8_SUMMARY|ADAM_v8_FINAL|TEST_PASSED|run: Time' | ForEach-Object { Show-WrappedLine `$_.Line }
"@

$utilCmd = @"
$wrapFunc
Write-Host 'Original report file:' -ForegroundColor Cyan
Write-Host '$utilRpt'
Write-Host ''
Select-String -Path '$utilRpt' -Pattern 'Tool Version|Design     :|Device     :|Design State|CLB LUTs\*|CLB Registers|Block RAM Tile|DSPs|URAM' | ForEach-Object { Show-WrappedLine `$_.Line }
"@

Capture-CleanConsole -Title "Windows PowerShell - V10 full XSim original log" -BodyCommand $v10Cmd -OutputPath (Join-Path $OutputDir "clean_v10_xsim_full_log.png")
Capture-CleanConsole -Title "Windows PowerShell - V8 full XSim original log" -BodyCommand $v8Cmd -OutputPath (Join-Path $OutputDir "clean_v8_xsim_full_log.png")
Capture-CleanConsole -Title "Windows PowerShell - V10 OOC utilization original report" -BodyCommand $utilCmd -OutputPath (Join-Path $OutputDir "clean_v10_ooc_utilization.png")

Get-ChildItem -LiteralPath $OutputDir -Filter "*.png" | Select-Object FullName,Length,LastWriteTime
