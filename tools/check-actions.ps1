# 通规动作层门禁：L1 动作规划器不得引用作品层，也不得直接写对局状态。
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$dir = Join-Path $root 'scripts/rules/series/actions'
$files = @(Get-ChildItem -LiteralPath $dir -Filter '*.gd' -File | Sort-Object Name)
if ($files.Count -eq 0) {
    Write-Output '通规动作层检查失败：scripts/rules/series/actions 下没有规划器文件。'
    exit 1
}
$violations = @()
foreach ($file in $files) {
    $lineNo = 0
    foreach ($line in (Get-Content -LiteralPath $file.FullName -Encoding UTF8)) {
        $lineNo++
        if ($line -match 'res://works/|works/(smolensk|third-winter|tfb|crimea)|scripts/session|scripts/view') {
            $violations += ("{0}:{1} 引用作品/外壳层：{2}" -f $file.Name, $lineNo, $line.Trim())
            continue
        }
        if ($line -match '^\s*(state|context\s*\.\s*state)\s*(\.|\[)[^=]*[^=!<>]=[^=]') {
            $violations += ("{0}:{1} 直接写 state：{2}" -f $file.Name, $lineNo, $line.Trim())
        }
    }
}
if ($violations.Count -gt 0) {
    Write-Output ("通规动作层违规 {0} 条：" -f $violations.Count)
    foreach ($v in $violations) { Write-Output ("  - " + $v) }
    exit 1
}
Write-Output ("通规动作层检查通过：{0} 个规划器文件无作品引用、无直接写 state。" -f $files.Count)
exit 0