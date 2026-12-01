param(
    [switch]$Quiet
)

# 三层层界门禁：通规集(L1) / 专规集(L2) / 剧本集(L3) 的依赖方向必须是单向的。
#   L3 -> L2 -> L1 允许；L1 不得引用 L2/L3；L2 不得引用 L3。
# scripts/session、scripts/view、menu.gd 记为 X（尚未分层），只统计穿透，不判失败。

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
Set-Location $root

function GetLayer([string]$rel) {
    $rel = $rel -replace '\\', '/'
    if ($rel -like 'scripts/rules/series/*') { return 'L1' }
    if ($rel -like 'scripts/core/*') { return 'L1' }
    if ($rel -like 'works/*/rules/*') { return 'L2' }
    if ($rel -like 'works/*/runtime/*') { return 'L2' }
    if ($rel -like 'works/*/scenarios/*') { return 'L3' }
    if ($rel -like 'scripts/session/*') { return 'X' }
    if ($rel -like 'scripts/view/*') { return 'X' }
    if ($rel -eq 'scripts/menu.gd') { return 'X' }
    if ($rel -like 'tests/*') { return 'T' }
    return 'O'
}

$violations = New-Object System.Collections.Generic.List[string]
$stats = @{}

Get-ChildItem -Recurse -File -Filter *.gd | Where-Object { $_.FullName -notmatch '\\\.godot\\' } | ForEach-Object {
    $rel = $_.FullName.Substring($root.Length + 1) -replace '\\', '/'
    $src = GetLayer $rel
    if ($src -notin @('L1', 'L2', 'L3', 'X')) { return }

    $text = Get-Content $_.FullName -Raw
    foreach ($m in [regex]::Matches($text, 'res://([^"'']+\.gd)')) {
        $target = $m.Groups[1].Value
        $dst = GetLayer $target
        $key = "$src->$dst"
        $stats[$key] = 1 + [int]$stats[$key]

        if ($src -eq 'L1' -and $dst -in @('L2', 'L3', 'X')) {
            $violations.Add("L1 不得引用 $dst：$rel -> $target")
        }
        if ($src -eq 'L2' -and $dst -in @('L3', 'X')) {
            $violations.Add("L2 不得引用 $dst：$rel -> $target")
        }
        if ($src -eq 'L3' -and $dst -eq 'X') {
            $violations.Add("L3 不得引用 $dst：$rel -> $target")
        }
    }
}

if (-not $Quiet) {
    Write-Host '=== 层间 preload 边 ==='
    $stats.GetEnumerator() | Sort-Object Value -Descending | ForEach-Object {
        Write-Host ("{0,4}  {1}" -f $_.Value, $_.Key)
    }
}

if ($violations.Count -eq 0) {
    Write-Host '层界检查通过：L1 不引用 L2/L3，L2 不引用 L3，L3 不引用跨层。'
} else {
    Write-Host ("层界违规 {0} 条：" -f $violations.Count)
    $violations | ForEach-Object { Write-Host "  - $_" }
}

# 表归属门禁：OCS v4.3 的印刷表属于通规集本体，只能住在 scripts/rules/series/data/tables。
# 作品层与剧本层不得各存一份表（否则改表要改多处，正是《斯摩棱斯克》那版的老问题）。
$tableDir = Join-Path $root 'scripts\rules\series\data\tables'
$stray = @()
$stray += Get-ChildItem -Recurse -File -Include 'ocs-v43-*.json' | Where-Object { $_.FullName -notlike "$tableDir*" }
if (-not (Test-Path $tableDir)) { $stray += [pscustomobject]@{ FullName = "(缺目录) scripts/rules/series/data/tables" } }
else {
    foreach ($id in @('barrage', 'crt', 'facility')) {
        if (-not (Test-Path (Join-Path $tableDir "ocs-v43-$id.json"))) {
            $stray += [pscustomobject]@{ FullName = "缺表：ocs-v43-$id.json" }
        }
    }
}

if ($stray.Count -eq 0) {
    Write-Host '表归属检查通过：v4.3 三张表只在通规集内，作品层无副本。'
    exit 0
}

Write-Host ("表归属违规 {0} 条：" -f $stray.Count)
$stray | ForEach-Object { Write-Host ("  - " + $_.FullName.Substring($root.Length + 1)) }
exit 1

