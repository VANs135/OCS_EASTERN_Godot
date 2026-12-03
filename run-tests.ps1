param(
    [string]$Godot = $env:OCS_GODOT
)

# 六参数无头回归：第 6 个参数必须是 08-arrivals.json，传 08-air.json 会得到偏低的假绿。
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Godot)) {
    $Godot = 'E:\godot\Godot_v4.7.2-stable_win64_console.exe'
}
if (-not (Test-Path -LiteralPath $Godot)) {
    throw "找不到 Godot：$Godot（可用 OCS_GODOT 或 -Godot 指定）"
}

$project = $PSScriptRoot
$godotArgs = @(
    '--headless', '--path', $project, '--script', 'res://tests/runner.gd', '--',
    'works/third-winter/data/packs/08-opening-data.json',
    'works/third-winter/data/packs/08-scorpion.json',
    'works/third-winter/data/packs/08-supply.json',
    'works/third-winter/data/packs/08-terrain.json',
    'works/third-winter/data/packs/08-trace.json',
    'works/third-winter/data/packs/08-arrivals.json'
)

$out = & $Godot @godotArgs 2>&1
$out | ForEach-Object { $_ }
$code = $LASTEXITCODE
# GDScript 的 SCRIPT ERROR 会让函数中途返回默认值、后续断言静默不执行，但不改进程退出码，
# 只看退出码会得到"全绿"的假象（third_winter_rumania 的 _state 曾因此在空盘上跑）。
if (($out | Out-String) -match 'SCRIPT ERROR') {
    Write-Output "!! 检测到 SCRIPT ERROR：用例可能中途静默失效，本次按失败处理。"
    exit 1
}
exit $code
