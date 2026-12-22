# 作品视图/旧壳令牌门禁：不得复制通规主题色或壳尺寸常量。
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$files = @()
$workRoot = Join-Path $root 'works'
if (Test-Path -LiteralPath $workRoot) {
    foreach ($workDir in (Get-ChildItem -LiteralPath $workRoot -Directory | Sort-Object Name)) {
        $viewDir = Join-Path $workDir.FullName 'view'
        if (Test-Path -LiteralPath $viewDir) {
            $files += @(Get-ChildItem -LiteralPath $viewDir -Recurse -Filter '*.gd' -File | Sort-Object FullName)
        }
    }
}
$files += @(Get-ChildItem -LiteralPath (Join-Path $root 'scripts/view') -Filter '*.gd' -File | Sort-Object FullName)
$mapView = Join-Path $root 'scripts/map_view.gd'
if (Test-Path -LiteralPath $mapView) {
    $files += @(Get-Item -LiteralPath $mapView)
}
$colorLiteral = 'Color\("#(?:0b0c0b|101210|151815|1b1f1b|23281f|2a2f2a|6f776f|c6d0cb|f2f6f3|e7ece7|b3bab4|7f8880|7a1f12|e39482|9dc0e2|e0a79d|f3c85a)"\)'
$sizeLiteral = 'const\s+(?:TOP|FOOT|SHEET_W|DOCK_W|TRAY_H|HEAD_H|CARD)\s*:?='
$violations = @()
foreach ($file in $files) {
    $lineNo = 0
    foreach ($line in (Get-Content -LiteralPath $file.FullName -Encoding UTF8)) {
        $lineNo++
        if ($line -match $colorLiteral -or $line -match $sizeLiteral) {
            $rel = $file.FullName.Substring($root.Length).TrimStart('\', '/')
            $violations += ("{0}:{1} 复制共享主题令牌：{2}" -f $rel, $lineNo, $line.Trim())
        }
        if ($line -match 'ttw_shell\.gd') {
            $rel = $file.FullName.Substring($root.Length).TrimStart('\', '/')
            $violations += ("{0}:{1} 仍引用已移除的过渡壳：{2}" -f $rel, $lineNo, $line.Trim())
        }
    }
}
$legacy = Join-Path $root 'works/third-winter/view/ttw_shell.gd'
if (Test-Path -LiteralPath $legacy) {
    $violations += 'works/third-winter/view/ttw_shell.gd 过渡壳仍存在，应只保留 series_shell 派生宿主与作品插件'
}
$ttwUi = Join-Path $root 'works/third-winter/view/ttw_ui.gd'
if (Test-Path -LiteralPath $ttwUi) {
    $first = Get-Content -LiteralPath $ttwUi -TotalCount 1 -Encoding UTF8
    if ($first -notmatch 'series_shell\.gd') {
        $violations += 'works/third-winter/view/ttw_ui.gd 必须派生自通规集 series_shell.gd'
    }
    $windowFuncs = '^\s*func\s+(_fill_setup_sheet|_fill_refit_sheet|_fill_combat_sheet|_fill_result_sheet|_fill_initiative_sheet|_fill_actions_sheet|_rebuild_popup|_rebuild_overlay|_layout_overlay|_rebuild_float|_layout_float|_rebuild_setup_summary)\b'
    $uiLineNo = 0
    foreach ($uiLine in (Get-Content -LiteralPath $ttwUi -Encoding UTF8)) {
        $uiLineNo++
        if ($uiLine -match $windowFuncs) {
            $violations += ("works/third-winter/view/ttw_ui.gd:{0} 专有窗口构建应留在 view/windows 作品插件：{1}" -f $uiLineNo, $uiLine.Trim())
        }
    }
}
$requiredPlugins = @(
    'works/third-winter/view/windows/ttw_setup_window.gd',
    'works/third-winter/view/windows/ttw_sheet_windows.gd',
    'works/third-winter/view/windows/ttw_setup_summary_window.gd',
    'works/third-winter/view/windows/ttw_float_window.gd',
    'works/third-winter/view/windows/ttw_overlay_window.gd',
    'works/third-winter/view/windows/ttw_context_menu.gd'
)
foreach ($relative in $requiredPlugins) {
    if (-not (Test-Path -LiteralPath (Join-Path $root $relative))) {
        $violations += ("缺少第三冬作品层窗口插件：{0}" -f $relative)
    }
}
if ($violations.Count -gt 0) {
    Write-Output ("作品视图令牌检查失败 {0} 条：" -f $violations.Count)
    foreach ($v in $violations) { Write-Output ("  - " + $v) }
    exit 1
}
Write-Output ("作品视图令牌检查通过：{0} 个文件未复制通规主题色与壳尺寸。" -f $files.Count)
exit 0