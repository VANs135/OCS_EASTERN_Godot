# 作品视图/旧壳令牌门禁：不得复制通规主题色或壳尺寸常量。
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$files = @()
$files += @(Get-ChildItem -Path (Join-Path $root 'works/*/view') -Recurse -Filter '*.gd' -File -ErrorAction SilentlyContinue | Sort-Object FullName)
$files += @(Get-ChildItem -LiteralPath (Join-Path $root 'scripts/view') -Filter '*.gd' -File | Sort-Object FullName)
$mapView = Join-Path $root 'scripts/map_view.gd'
if (Test-Path -LiteralPath $mapView) {
    $files += @(Get-Item -LiteralPath $mapView)
}
$colorLiteral = 'Color\("#(?:0b0c0b|101210|151815|1b1f1b|23281f|2a2f2a|6f776f|c6d0cb|f2f6f3|e7ece7|b3bab4|7f8880|7a1f12|e39482|9dc0e2|e0a79d|f3c85a)"\)'
$sizeLiteral = 'const\s+(?:TOP|FOOT|SHEET_W|DOCK_W|TRAY_H|HEAD_H|CARD)\s*:=\s*(?:44|22|320|430|59|30|52)\b'
$violations = @()
foreach ($file in $files) {
    $lineNo = 0
    foreach ($line in (Get-Content -LiteralPath $file.FullName -Encoding UTF8)) {
        $lineNo++
        if ($line -match $colorLiteral -or $line -match $sizeLiteral) {
            $rel = $file.FullName.Substring($root.Length).TrimStart('\', '/')
            $violations += ("{0}:{1} 复制共享主题令牌：{2}" -f $rel, $lineNo, $line.Trim())
        }
        if ($line -match 'res://scripts/view/ttw_shell\.gd') {
            $rel = $file.FullName.Substring($root.Length).TrimStart('\', '/')
            $violations += ("{0}:{1} 仍引用已移除的共享旧壳：{2}" -f $rel, $lineNo, $line.Trim())
        }
    }
}
if ($violations.Count -gt 0) {
    Write-Output ("作品视图令牌检查失败 {0} 条：" -f $violations.Count)
    foreach ($v in $violations) { Write-Output ("  - " + $v) }
    exit 1
}
Write-Output ("作品视图令牌检查通过：{0} 个文件未复制通规主题色与壳尺寸。" -f $files.Count)
exit 0