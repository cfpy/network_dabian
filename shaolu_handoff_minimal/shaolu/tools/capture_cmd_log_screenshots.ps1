param(
  [string]$ProjectRoot = "C:\Users\19145\Desktop\dc\shaolu\adam_equalizer_71_64_1_project",
  [string]$OutputDir = ""
)

if ([string]::IsNullOrWhiteSpace($OutputDir)) {
  $reportDirName = -join @([char]0x62A5, [char]0x544A, [char]0x8F93, [char]0x51FA)
  $OutputDir = Join-Path (Split-Path -Parent $PSScriptRoot) (Join-Path $reportDirName "cmd_terminal_screenshots_nonadmin")
}

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

Add-Type -AssemblyName System.Drawing
Import-Module ScheduledTasks -ErrorAction Stop
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class Win32CmdCapture {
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
  throw "Timed out waiting for cmd window title: $TitlePart"
}

function Capture-StandardCmd {
  param(
    [string]$Title,
    [string]$Command,
    [string]$OutputPath
  )

  $taskName = "CodexStandardCmd_" + [Guid]::NewGuid().ToString("N")
  $cmdExe = "$env:SystemRoot\System32\cmd.exe"
  $cmdArgs = "/D /Q /K `"title $Title & color 07 & mode con: cols=150 lines=42 >nul & cls & $Command & timeout /t 300 >nul`""
  $action = New-ScheduledTaskAction `
    -Execute "$env:SystemRoot\System32\conhost.exe" `
    -Argument "`"$cmdExe`" $cmdArgs"
  $principal = New-ScheduledTaskPrincipal `
    -UserId "$env:USERDOMAIN\$env:USERNAME" `
    -LogonType Interactive `
    -RunLevel Limited
  Register-ScheduledTask -TaskName $taskName -Action $action -Principal $principal -Force | Out-Null
  $windowProcess = $null
  try {
    Start-ScheduledTask -TaskName $taskName
    $windowProcess = Wait-WindowByTitle -TitlePart $Title
    $hwnd = $windowProcess.MainWindowHandle
    [Win32CmdCapture]::ShowWindow($hwnd, 3) | Out-Null
    Start-Sleep -Milliseconds 700
    [Win32CmdCapture]::SetForegroundWindow($hwnd) | Out-Null
    Start-Sleep -Milliseconds 500

    $rect = New-Object Win32CmdCapture+RECT
    [Win32CmdCapture]::GetWindowRect($hwnd, [ref]$rect) | Out-Null
    $width = [Math]::Max(600, $rect.Right - $rect.Left)
    $height = [Math]::Min([Math]::Max(400, $rect.Bottom - $rect.Top), 700)
    $bitmap = New-Object System.Drawing.Bitmap($width, $height)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $graphics.CopyFromScreen($rect.Left, $rect.Top, 0, 0, $bitmap.Size)
    $bitmap.Save($OutputPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $graphics.Dispose()
    $bitmap.Dispose()
  }
  finally {
    if ($windowProcess -and -not $windowProcess.HasExited) {
      $windowProcess.CloseMainWindow() | Out-Null
      Start-Sleep -Milliseconds 200
      if (-not $windowProcess.HasExited) { $windowProcess.Kill() }
    }
    Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
  }
}

$v10Log = Join-Path $ProjectRoot "xsim_cli_v10_full\xsim_full_stdout.log"
$v8Log = Join-Path $ProjectRoot "outputs\adam_equalizer_v8_full_etafix_run_console.log"
$v10Result = Join-Path $ProjectRoot "outputs\adam_equalizer_v10_full_result.txt"
$v8Result = Join-Path $ProjectRoot "outputs\adam_equalizer_v8_full_result.txt"
$utilRpt = Join-Path $ProjectRoot "outputs\synth_adam_v10_ooc_utilization.rpt"

foreach ($path in @($v10Log, $v8Log, $v10Result, $v8Result, $utilRpt)) {
  if (-not (Test-Path -LiteralPath $path)) {
    throw "Required source file not found: $path"
  }
}

$resultKeys = '/B /C:"mode=" /C:"lanes=" /C:"num_epochs=" /C:"train_samples=" /C:"valid_full_samples=" /C:"epoch_count=" /C:"batch_count=" /C:"sample_count=" /C:"valid_checked_count=" /C:"valid_symbol_error_count=" /C:"valid_bit_error_count=" /C:"best_epoch=" /C:"lr_decay_count=" /C:"cycle_count_last=" /C:"weight_mismatch=" /C:"master_mismatch=" /C:"adam_state_mismatch=" /C:"best_mismatch=" /C:"count_mismatch=" /C:"status="'
$v10Command = "echo Original result file: & echo $v10Result & findstr $resultKeys `"$v10Result`" & echo. & echo Original XSim completion log: & echo $v10Log & findstr /C:`"TEST_PASSED`" /C:`"run: Time`" `"$v10Log`""
$v8Command = "echo Original result file: & echo $v8Result & findstr $resultKeys `"$v8Result`" & echo. & echo Original XSim completion log: & echo $v8Log & findstr /C:`"TEST_PASSED`" /C:`"run: Time`" `"$v8Log`""
$utilCommand = "echo Original report file: & echo $utilRpt & echo. & findstr /C:`"Tool Version`" /C:`"Design State`" /C:`"CLB LUTs*`" /C:`"CLB Registers`" `"$utilRpt`" & findstr /C:`"320.5`" `"$utilRpt`" & findstr /C:`"URAM`" /C:`"DSPs`" `"$utilRpt`""

Capture-StandardCmd -Title "Command Prompt - V10 full result and XSim completion" -Command $v10Command -OutputPath (Join-Path $OutputDir "cmd_v10_xsim_full_log.png")
Capture-StandardCmd -Title "Command Prompt - V8 full result and XSim completion" -Command $v8Command -OutputPath (Join-Path $OutputDir "cmd_v8_xsim_full_log.png")
Capture-StandardCmd -Title "Command Prompt - V10 OOC utilization original report" -Command $utilCommand -OutputPath (Join-Path $OutputDir "cmd_v10_ooc_utilization.png")

Get-ChildItem -LiteralPath $OutputDir -Filter "*.png" | Select-Object FullName, Length, LastWriteTime
