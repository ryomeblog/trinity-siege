# Godot をヘッドレスで時間制限付きで実行する（開発用）。
#   画面を撮るとき：-Window を付ける（例：-Window -Script res://tools/capture_screen.gd -UserArgs "--screen s01 --out .cache/shots/s01.png"）
#   動きを連番で撮るとき：-EngineArgs "--fixed-fps 30" を付けて capture_screen.gd の --frames を使う
#   powershell -File tools/godot_run.ps1 -Script res://tests/run_tests.gd [-Timeout 120] [-UserArgs "--only=battle"]
param(
	[string]$Script = "",
	[int]$Timeout = 180,
	[switch]$Import,
	[switch]$Window,
	[string]$UserArgs = "",
	[string]$ExportRelease = "",
	[string]$ExportPath = "",
	[string]$EngineArgs = ""
)
$godot = 'C:\Program Files\Godot\Godot_v4.7-stable_win64_console.exe'
$root = Split-Path -Parent $PSScriptRoot
$args2 = if ($Window) { @('--path', $root, '--resolution', '1920x1080', '--windowed') } else { @('--headless', '--path', $root) }
if ($Import) { $args2 += '--import' }
if ($EngineArgs -ne '') { $args2 += ($EngineArgs -split ' ') }
if ($ExportRelease -ne '') { $args2 += @('--export-release', ('"{0}"' -f $ExportRelease), $ExportPath) }
if ($Script -ne '') { $args2 += @('-s', $Script) }
if ($UserArgs -ne '') { $args2 += @('--') + ($UserArgs -split ' ') }
$out = [System.IO.Path]::GetTempFileName()
$err = [System.IO.Path]::GetTempFileName()
$p = Start-Process -FilePath $godot -ArgumentList $args2 -NoNewWindow -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
$null = $p.Handle  # 終了コードを取れるようにハンドルを保持
if (-not $p.WaitForExit($Timeout * 1000)) {
	$p.Kill()
	Write-Output "TIMEOUT after $Timeout s"
}
Get-Content -Encoding utf8 $out | Where-Object { $_ -notmatch '^Godot Engine v' }
Get-Content -Encoding utf8 $err | Where-Object { $_ -match 'ERROR|error|Error|WARNING|✗' } | Select-Object -First 40
Remove-Item $out, $err -ErrorAction SilentlyContinue
exit $p.ExitCode
