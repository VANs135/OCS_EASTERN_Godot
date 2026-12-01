param(
    [string]$Out = 'docs/series-ledger.md'
)

# 通规台账：把 ruleset.gd 的 RULES（可被作品声明为必需）与 CLAUSES（仅登记）摊平成一张表，
# 再按源码注释里的 §x.y 引用推定各自落在哪一层，产出覆盖缺口。
# 推定只作基线，不作判定：注释没有条款号的文件不计入。

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
Set-Location $root

$rulesetPath = 'scripts/rules/series/ruleset.gd'
$src = (Get-Content $rulesetPath -Raw) -replace "`r`n", "`n"

function GetLayer([string]$rel) {
    $rel = $rel -replace '\\', '/'
    if ($rel -like 'scripts/rules/series/*' -or $rel -like 'scripts/core/*') { return 'L1' }
    if ($rel -like 'works/*/rules/*' -or $rel -like 'works/*/runtime/*') { return 'L2' }
    if ($rel -like 'works/*/scenarios/*') { return 'L3' }
    return ''
}

# 1. RULES：常量名 -> 规则点串，再取 source
$constMap = @{}
foreach ($m in [regex]::Matches($src, 'const\s+([A-Z_]+)\s*:=\s*"([^"]+)"')) {
    $constMap[$m.Groups[1].Value] = $m.Groups[2].Value
}
$rules = @()
$rulesBlock = [regex]::Match($src, 'const RULES := \{([\s\S]*?)\n\}\n')
if ($rulesBlock.Success) {
    foreach ($m in [regex]::Matches($rulesBlock.Groups[1].Value, '(?m)^\t([A-Z_]+):\s*\{[\s\S]*?"source":\s*"([^"]+)"')) {
        $point = $constMap[$m.Groups[1].Value]
        if ($point) { $rules += [pscustomobject]@{ Id = $point; Source = $m.Groups[2].Value; Kind = 'RULES' } }
    }
}

# 2. CLAUSES：id -> source
$clauses = @()
$clauseBlock = [regex]::Match($src, 'const CLAUSES := \{([\s\S]*?)\n\}\n')
if ($clauseBlock.Success) {
    foreach ($m in [regex]::Matches($clauseBlock.Groups[1].Value, '"([^"]+)":\s*\{"source":\s*"([^"]+)"')) {
        $clauses += [pscustomobject]@{ Id = $m.Groups[1].Value; Source = $m.Groups[2].Value; Kind = 'CLAUSES' }
    }
}

# 3. 源码里的条款引用（§x.y 或 x.y 出现在 ## 注释里）
$citations = @{}
Get-ChildItem -Recurse -File -Filter *.gd | Where-Object { $_.FullName -notmatch '\\\.godot\\' } | ForEach-Object {
    $rel = $_.FullName.Substring($root.Length + 1) -replace '\\', '/'
    $layer = GetLayer $rel
    if (-not $layer) { return }
    $header = (Get-Content $_.FullName -TotalCount 40)
    foreach ($line in $header) {
        if ($line -notmatch '^\s*##') { continue }
        # §x.y 与注释里的裸 x.y（排除 v4.3 这类版本号）
        foreach ($m in [regex]::Matches($line, '§\s*(\d+\.\d+)([a-z]?)')) {
            foreach ($sec in @(($m.Groups[1].Value + $m.Groups[2].Value), $m.Groups[1].Value)) {
                if (-not $citations.ContainsKey($sec)) { $citations[$sec] = @() }
                $citations[$sec] += [pscustomobject]@{ File = $rel; Layer = $layer }
            }
        }
        foreach ($m in [regex]::Matches($line, '(?<!v)(?<![\d.])(\d{1,2}\.\d{1,2})([a-z]?)')) {
            foreach ($sec in @(($m.Groups[1].Value + $m.Groups[2].Value), $m.Groups[1].Value)) {
                if (-not $citations.ContainsKey($sec)) { $citations[$sec] = @() }
                $citations[$sec] += [pscustomobject]@{ File = $rel; Layer = $layer }
            }
        }
    }
}

function SectionsOf([string]$source) {
    $out = @()
    foreach ($m in [regex]::Matches($source, '§\s*(\d+\.\d+)([a-z]?)')) {
        $out += $m.Groups[1].Value + $m.Groups[2].Value
        $out += $m.Groups[1].Value
    }
    foreach ($m in [regex]::Matches($source, '(?<!v)(?<![\d.])(\d{1,2}\.\d{1,2})([a-z]?)')) {
        $out += $m.Groups[1].Value + $m.Groups[2].Value
        $out += $m.Groups[1].Value
    }
    return $out
}

$rows = @()
foreach ($item in ($rules + $clauses)) {
    $sections = SectionsOf $item.Source
    $l1 = New-Object System.Collections.Generic.List[string]
    $l2 = New-Object System.Collections.Generic.List[string]
    foreach ($s in $sections) {
        if ($citations.ContainsKey($s)) {
            foreach ($c in $citations[$s]) {
                if ($c.Layer -eq 'L1' -and -not $l1.Contains($c.File)) { $l1.Add($c.File) }
                if ($c.Layer -eq 'L2' -and -not $l2.Contains($c.File)) { $l2.Add($c.File) }
            }
        }
    }
    $status = if ($l1.Count -gt 0 -and $l2.Count -eq 0) { '通规层已覆盖' }
    elseif ($l1.Count -gt 0 -and $l2.Count -gt 0) { '两层共用' }
    elseif ($l1.Count -eq 0 -and $l2.Count -gt 0) { '仅作品层实现（待上收）' }
    else { '无条款引用（缺口）' }
    $rows += [pscustomobject]@{
        Id = $item.Id; Kind = $item.Kind; Source = $item.Source; Status = $status
        L1 = ($l1 -join '<br>'); L2 = ($l2 -join '<br>')
    }
}

$byStatus = $rows | Group-Object Status | Sort-Object Count -Descending
$md = New-Object System.Text.StringBuilder
[void]$md.AppendLine('# 通规台账（自动生成）')
[void]$md.AppendLine('')
[void]$md.AppendLine('来源：`scripts/rules/series/ruleset.gd` 的 `RULES` / `CLAUSES`，加上各 `.gd` 头部注释里的 `§x.y` 引用推定。')
[void]$md.AppendLine('推定只作基线：注释没写条款号的文件不会被算进任何条款。重新生成用 `.\build-series-ledger.ps1`。')
[void]$md.AppendLine('')
[void]$md.AppendLine("规则点 RULES：$($rules.Count) 条；条款登记 CLAUSES：$($clauses.Count) 条。")
[void]$md.AppendLine('')
[void]$md.AppendLine('| 状态 | 条数 |')
[void]$md.AppendLine('| --- | --- |')
foreach ($g in $byStatus) { [void]$md.AppendLine("| $($g.Name) | $($g.Count) |") }
[void]$md.AppendLine('')
[void]$md.AppendLine('| 条款 | 类别 | 出处 | 状态 | 通规层实现 | 作品层实现 |')
[void]$md.AppendLine('| --- | --- | --- | --- | --- | --- |')
foreach ($r in ($rows | Sort-Object Kind, Id)) {
    $l1 = if ($r.L1) { $r.L1 } else { '—' }
    $l2 = if ($r.L2) { $r.L2 } else { '—' }
    [void]$md.AppendLine("| ``$($r.Id)`` | $($r.Kind) | $($r.Source) | $($r.Status) | $l1 | $l2 |")
}

$outPath = Join-Path $root $Out
[System.IO.File]::WriteAllText($outPath, $md.ToString(), (New-Object System.Text.UTF8Encoding($false)))

Write-Host ("台账已写入 {0}" -f $Out)
foreach ($g in $byStatus) { Write-Host ("  {0,-22} {1}" -f $g.Name, $g.Count) }
