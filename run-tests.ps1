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

& $Godot @godotArgs
exit $LASTEXITCODE
