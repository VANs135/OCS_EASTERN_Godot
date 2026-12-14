param(
  [switch]$Write,
  [switch]$MissingOnly
)

# 条款覆盖：把规则书的条款目录（docs/clause-catalog.json）与通规集的注释引用对上，
# 回答"哪一条由哪个文件实现、哪些条文还没有落点"。
# 目录来自 OCS v4.3 中文规则书正文首行，一次抽取后随仓保存，脚本不再依赖 PDF。

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot | Split-Path -Parent
Set-Location $root

$catalogPath = Join-Path $root 'docs\clause-catalog.json'
$catalog = Get-Content $catalogPath -Raw | ConvertFrom-Json
# 目录里偶有 "4.4.c" 这种把子条款写成第三段的写法（PDF 抽行所致），统一归一到 "4.4c"。
$keys = @($catalog.PSObject.Properties.Name | ForEach-Object {
    if ($_ -match '^(\d+)\.(\d+)\.([a-z])$') { "$($Matches[1]).$($Matches[2])$($Matches[3])" } else { $_ }
} | Select-Object -Unique)

function ClauseKey([string]$n) {
    if ($n -notmatch '^(\d+)\.(\d+)([a-z]?)$') { return @(999, 999, '') }
    return @([int]$Matches[1], [int]$Matches[2], $Matches[3])
}

function SortClauses([string[]]$list) {
    $list | Sort-Object {
        $k = ClauseKey $_
        '{0:D3}.{1:D3}.{2}' -f $k[0], $k[1], $k[2]
    }
}

# 支持三种写法：§4.5a、§4.5a–§4.5c、§4.5a–e（缩写时上界只给字母）。
$refPattern = [regex]'§\s*(\d{1,2}\.\d+[a-z]?)(?:\s*[–\-]\s*(?:§\s*)?(\d{1,2}\.\d+[a-z]?|[a-z]))?'

$cited = @{}
Get-ChildItem -Path (Join-Path $root 'scripts\rules\series') -Recurse -File -Filter *.gd | ForEach-Object {
    $module = $_.BaseName
    $text = [System.IO.File]::ReadAllText($_.FullName)
    foreach ($m in $refPattern.Matches($text)) {
        $a = $m.Groups[1].Value
        $b = $m.Groups[2].Value
        if ($b -match '^[a-z]$') { $b = ($a -replace '[a-z]$', '') + $b }
        $add = @($a)
        if ($b -and ($a.Split('.')[0] -eq $b.Split('.')[0])) {
            $lo = ClauseKey $a
            $hi = ClauseKey $b
            $add = @()
            foreach ($c in $keys) {
                $k = ClauseKey $c
                if ($k[0] -ne $lo[0]) { continue }
                $afterLo = ($k[1] -gt $lo[1]) -or ($k[1] -eq $lo[1] -and $k[2] -ge $lo[2])
                $beforeHi = ($k[1] -lt $hi[1]) -or ($k[1] -eq $hi[1] -and ($hi[2] -eq '' -or $k[2] -le $hi[2]))
                if ($afterLo -and $beforeHi) { $add += $c }
            }
        }
        foreach ($c in $add) {
            if (-not $cited.ContainsKey($c)) { $cited[$c] = New-Object System.Collections.Generic.SortedSet[string] }
            $null = $cited[$c].Add($module)
        }
        # 引用整条（如 §13.1）时，按规则书口径包含它的全部子条款（13.1a–d）。
        if ($a -notmatch '[a-z]$') {
            $base = $a
            foreach ($c in $keys) {
                if ($c -like "$base*" -and $c -ne $base) {
                    if (-not $cited.ContainsKey($c)) { $cited[$c] = New-Object System.Collections.Generic.SortedSet[string] }
                    $null = $cited[$c].Add($module)
                }
            }
        } else {
            # 反向对称：引用了子条款（§4.5a）即视为该节正文已被处理，父条 §4.5 不再计入缺口。
            $base = $a.Substring(0, $a.Length - 1)
            if ($keys -contains $base) {
                if (-not $cited.ContainsKey($base)) { $cited[$base] = New-Object System.Collections.Generic.SortedSet[string] }
                $null = $cited[$base].Add($module)
            }
        }
    }
}

# 结构性条款：x.0 是各章总起（无判据可落）；13.7b 是可选的编队标记战雾规则
# （原文"如果双方玩家同意"，本作专规未采纳），两者不计入缺口。
$structural = @($keys | Where-Object { $_ -match '^\d+\.0$' } | Sort-Object) + @('13.7b')
$covered = SortClauses @($cited.Keys | Where-Object { $keys -contains $_ })
$uncovered = @($keys | Where-Object { -not $cited.ContainsKey($_) })
$exempt = SortClauses @($uncovered | Where-Object { $structural -contains $_ })
$missing = SortClauses @($uncovered | Where-Object { $structural -notcontains $_ })

Write-Host ("条款 {0} 条：已引用 {1} 条（{2:P0}），结构性豁免 {3} 条，未引用 {4} 条。" -f `
    $keys.Count, $covered.Count, ($covered.Count / $keys.Count), $exempt.Count, $missing.Count)
if ($exempt.Count -gt 0) {
    Write-Host ("  豁免：{0}（章总起无判据；13.7b 为可选规则，双方同意才启用）" -f `
        (($exempt | ForEach-Object { "§$_" }) -join '、'))
}

$byChapter = @{}
foreach ($c in $missing) {
    $ch = [int]($c.Split('.')[0])
    if (-not $byChapter.ContainsKey($ch)) { $byChapter[$ch] = @() }
    $byChapter[$ch] += $c
}
Write-Host ''
Write-Host '未引用条款按章分布：'
foreach ($ch in ($byChapter.Keys | Sort-Object)) {
    Write-Host ("  §{0,-3} {1,3} 条：{2}" -f $ch, $byChapter[$ch].Count, (($byChapter[$ch] | ForEach-Object { "§$_" }) -join '、'))
}

if ($MissingOnly) { exit 0 }

if ($Write) {
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add('# OCS v4.3 通规条款索引（由 tools/clause-coverage.ps1 生成，勿手改）')
    $lines.Add('')
    $lines.Add('条款目录来自 `D:\war game\OCS各作数据库\通用规则PDF\OCSv43_Rules_CN.pdf` 的条文首行；')
    $lines.Add('覆盖列由通规集 `scripts/rules/series/**/*.gd` 注释里的 `§` 引用实测得到。')
    $lines.Add('')
    $lines.Add(("条款 {0} 条，已引用 {1} 条，未引用 {2} 条。" -f $keys.Count, $covered.Count, $missing.Count))
    $lines.Add('')
    $lines.Add('| 条款 | 规则书标题 | 通规集模块 |')
    $lines.Add('| --- | --- | --- |')
    foreach ($c in (SortClauses $keys)) {
        $mods = if ($cited.ContainsKey($c)) { ($cited[$c] | ForEach-Object { $_ }) -join '、' } else { '—' }
        $title = $catalog.$c
        $lines.Add("| §$c | $title | $mods |")
    }
    $lines.Add('')
    $lines.Add('## 未引用的条款')
    $lines.Add('')
    foreach ($c in $missing) { $lines.Add("- §$c $($catalog.$c)") }
    [System.IO.File]::WriteAllText((Join-Path $root 'docs\clause-catalog.md'), (($lines -join "`n") + "`n"), (New-Object System.Text.UTF8Encoding($false)))
    Write-Host ''
    Write-Host '已写入 docs/clause-catalog.md'
}
