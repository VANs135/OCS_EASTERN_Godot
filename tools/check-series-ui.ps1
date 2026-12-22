# 通规/东线家族 UI 共享层门禁：series_ui、pregame、series_l2_ui 不得引用作品层/会话外壳，也不得写入作品名、日期或专规词。
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$files = @()
foreach ($sub in @('scripts/view/series_ui', 'scripts/view/pregame', 'scripts/view/series_l2_ui')) {
    $dir = Join-Path $root $sub
    if (Test-Path -LiteralPath $dir) {
        $files += @(Get-ChildItem -LiteralPath $dir -Filter '*.gd' -File | Sort-Object FullName)
    }
}
if ($files.Count -eq 0) {
    Write-Output '通规/专规 UI 共享层检查失败：scripts/view/series_ui、scripts/view/pregame 与 scripts/view/series_l2_ui 下没有组件文件。'
    exit 1
}
$violations = @()
foreach ($file in $files) {
    $lineNo = 0
    foreach ($line in (Get-Content -LiteralPath $file.FullName -Encoding UTF8)) {
        $lineNo++
        if ($line -match 'res://works/|works/(smolensk|third-winter|tfb|crimea)|scripts/session') {
            $violations += ("{0}:{1} 引用作品/会话外壳：{2}" -f $file.Name, $lineNo, $line.Trim())
            continue
        }
        if ($line -match 'Smolensk|斯摩棱斯克|Guderian|Hoth|NKVD|SS Reich|14 Mtr|Vyazma|Rzhev|1941-|慢动员|方面军预备队|可变撤离|装甲集群|随机事件|第三冬|被遗忘的战役|克里米亚|\bthird-winter\b|\btfb\b|\bcrimea\b') {
            $violations += ("{0}:{1} 写入作品名/专规词：{2}" -f $file.Name, $lineNo, $line.Trim())
            continue
        }
        if ($file.Directory.Name -eq 'pregame' -and $line -match '轴心国|苏联|德军|苏军|轴方|苏方|\baxis\b|\bsoviet\b') {
            $violations += ("{0}:{1} 预游戏层写入阵营：{2}" -f $file.Name, $lineNo, $line.Trim())
        }
    }
}
if ($violations.Count -gt 0) {
    Write-Output ("通规 UI 共享层违规 {0} 条：" -f $violations.Count)
    foreach ($v in $violations) { Write-Output ("  - " + $v) }
    exit 1
}
Write-Output ("通规/专规 UI 共享层检查通过：{0} 个文件无作品引用、无作品名与专规词。" -f $files.Count)
exit 0