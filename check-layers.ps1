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
    exit 0
}

Write-Host ("层界违规 {0} 条：" -f $violations.Count)
$violations | ForEach-Object { Write-Host "  - $_" }
exit 1
