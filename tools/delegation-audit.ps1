# 通规集判据的实际消费者统计。
#
# 目的：通规层（scripts/rules/series）里写好的判据，如果生产路径（works/、scripts/ 非测试部分）
# 没有人调用，说明它只是"摆着的口径"，作品层很可能自己另写了一套。这类重复不会有编译错误，
# 也不会被 duplicate-scan 抓到（duplicate-scan 比的是函数体），只能靠点名。
#
# 口径：
#   - 判据：L1 模块内 `static func` 定义的公开函数（下划线开头的不算，视为内部辅助）。
#   - 生产引用：在 scripts/ 与 works/ 下、且不在定义文件自身里出现的 `<任意别名>.<函数名>(`
#     或裸调用 `函数名(`。L1 模块之间互相组合也算生产引用——trace_path 这类底层算法
#     本来就只被 supply_network 装配，旧口径把它误判成"没人用"。
#   - 测试引用：tests/ 下的引用，只作旁证，不算"已接通"。
#
# 用法：.\tools\delegation-audit.ps1 [-Write] [-MissingOnly]
#   -Write        把结果写进 docs/delegation-audit.md
#   -MissingOnly  只列生产路径零引用的判据

[CmdletBinding()]
param(
    [switch]$Write,
    [switch]$MissingOnly
)

$root = Split-Path -Parent $PSScriptRoot
$seriesDir = Join-Path $root 'scripts/rules/series'
$docsPath = Join-Path $root 'docs/delegation-audit.md'

function Get-GdFiles([string]$path) {
    if (-not (Test-Path -LiteralPath $path)) { return @() }
    Get-ChildItem -LiteralPath $path -Recurse -Filter *.gd -File
}

$prodFiles = @(Get-GdFiles (Join-Path $root 'scripts')) + @(Get-GdFiles (Join-Path $root 'works'))
$testFiles = @(Get-GdFiles (Join-Path $root 'tests'))
$prodText = ($prodFiles | ForEach-Object { [System.IO.File]::ReadAllText($_.FullName) }) -join "`n"
$testText = ($testFiles | ForEach-Object { [System.IO.File]::ReadAllText($_.FullName) }) -join "`n"

$rows = @()
foreach ($file in (Get-GdFiles $seriesDir)) {
    $text = [System.IO.File]::ReadAllText($file.FullName)
    $module = $file.BaseName
    foreach ($m in [regex]::Matches($text, '(?m)^\s*static func ([a-z][A-Za-z0-9_]*)\(([^)]*)\)')) {
        $name = $m.Groups[1].Value
        # 本模块内其它函数是否引用（L1 内部复用，只作列示）
        $internal = ([regex]::Matches($text, "(?<![A-Za-z0-9_\.])$name\s*\(")).Count - 1
        # 自身文件的命中要扣掉，剩下的才是别的文件里的调用（含 L1 间的组合）。
        $selfHits = ([regex]::Matches($text, "(?<![A-Za-z0-9_])$name\s*\(")).Count
        $prodHits = ([regex]::Matches($prodText, "(?<![A-Za-z0-9_])$name\s*\(")).Count - $selfHits
        $testHits = ([regex]::Matches($testText, "(?<![A-Za-z0-9_])$name\s*\(")).Count
        $rows += [pscustomobject]@{
            Module = $module
            Judgement = $name
            Params = $m.Groups[2].Value.Trim()
            Internal = $internal
            Prod = $prodHits
            Test = $testHits
        }
    }
}

$total = $rows.Count
$unused = @($rows | Where-Object { $_.Prod -eq 0 })
$testOnly = @($rows | Where-Object { $_.Prod -eq 0 -and $_.Test -gt 0 })
# 只在本模块内被别的公开函数调用不算缺口（trace_path 的 bounded_reach 归此类）。
$internalOnly = @($rows | Where-Object { $_.Prod -eq 0 -and $_.Test -eq 0 -and $_.Internal -gt 0 })
$neverSeen = @($rows | Where-Object { $_.Prod -eq 0 -and $_.Test -eq 0 -and $_.Internal -eq 0 })

function Get-Tag($r) {
    if ($r.Test -gt 0) { return '只有测试' }
    if ($r.Internal -gt 0) { return '仅模块内' }
    return '测试也没有'
}

if ($MissingOnly) {
    foreach ($r in ($unused | Sort-Object Module, Judgement)) {
        "  {0,-22} {1,-28} {2}" -f $r.Module, $r.Judgement, (Get-Tag $r)
    }
    exit 0
}

"通规判据 {0} 个：生产路径有引用 {1} 个，零引用 {2} 个（仅测试 {3}、仅模块内 {4}、测试也没有 {5}）。" -f `
    $total, ($total - $unused.Count), $unused.Count, $testOnly.Count, $internalOnly.Count, $neverSeen.Count
""
"生产路径零引用的判据："
foreach ($r in ($unused | Sort-Object Module, Judgement)) {
    "  {0,-22} {1,-30} {2}" -f $r.Module, $r.Judgement, (Get-Tag $r)
}

if ($Write) {
    $lines = @('# 判据消费者审计（{0}）' -f (Get-Date -Format 'yyyy-MM-dd'), '',
        '由 `tools/delegation-audit.ps1 -Write` 生成。判据 = 通规集 `static func` 的公开函数；',
        '生产路径 = `scripts/` 与 `works/`（排除定义文件自身），测试路径只作旁证。', '',
        ('合计 {0} 个判据，生产路径零引用 {1} 个（仅测试 {2} / 仅模块内 {3} / 测试也没有 {4}）。' -f `
            $total, $unused.Count, $testOnly.Count, $internalOnly.Count, $neverSeen.Count), '',
        '| 模块 | 判据 | 生产引用 | 测试引用 | 本模块内 |', '| --- | --- | --- | --- | --- |')
    foreach ($r in ($unused | Sort-Object Module, Judgement)) {
        $lines += ('| {0} | {1} | 0 | {2} | {3} |' -f $r.Module, $r.Judgement, $r.Test, $r.Internal)
    }
    [System.IO.File]::WriteAllText($docsPath, (($lines -join "`n") + "`n"),
        (New-Object System.Text.UTF8Encoding($false)))
    "已写入 docs/delegation-audit.md"
}
