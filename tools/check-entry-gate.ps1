$ErrorActionPreference = 'Stop'

# 入口约束门禁：目录登记的状态、入口、场景必须一致，作品专有初设控件不得回写共享试跑壳。
$root = Split-Path -Parent $PSScriptRoot
$catalogPath = Join-Path $root 'data/catalog/works.json'
$trialScene = 'res://opening-trial.tscn'
$sharedMatchScene = 'res://scripts/view/series_match.tscn'
$violations = New-Object System.Collections.Generic.List[string]
$seriesWorkIds = New-Object System.Collections.Generic.List[string]

$catalog = Get-Content -LiteralPath $catalogPath -Raw -Encoding UTF8 | ConvertFrom-Json
$sharedSceneFile = Join-Path $root 'scripts/view/series_match.tscn'
if (-not (Test-Path -LiteralPath $sharedSceneFile -PathType Leaf)) {
    $violations.Add("共享对局场景不存在：$sharedMatchScene")
}
foreach ($work in $catalog.works) {
    $workId = [string]$work.workId
    $entryMode = [string]$work.entryMode
    if ($entryMode -eq 'series-match') {
        $seriesWorkIds.Add($workId)
        $matchPluginRel = "works/$workId/view/match_ui.gd"
        $matchPlugin = Join-Path $root $matchPluginRel
        if (-not (Test-Path -LiteralPath $matchPlugin -PathType Leaf)) {
            $violations.Add("$workId 声明 series-match 但缺少作品层对局插件 $matchPluginRel")
        } else {
            $pluginText = Get-Content -LiteralPath $matchPlugin -Raw -Encoding UTF8
            if ($pluginText -notmatch '(?ms)^\s*static\s+func\s+board_model\s*\(') {
                $violations.Add("$matchPluginRel 必须提供 static func board_model(view)")
            }
            if ($pluginText -notmatch '(?ms)^\s*static\s+func\s+fill\s*\(') {
                $violations.Add("$matchPluginRel 必须提供 static func fill(host, view)")
            }
            if ($pluginText -notmatch 'hexOrientation') {
                $violations.Add("$matchPluginRel 必须投影本作地图朝向 hexOrientation")
            }
            if ($pluginText -notmatch '"fill"\s*:') {
                $violations.Add("$matchPluginRel 必须投影本作地图逐格填色 fill")
            }
        }
    }
    $trialPluginRel = "works/$workId/view/trial_setup.gd"
    $trialPlugin = Join-Path $root $trialPluginRel
    $hasTrialScene = $false
    foreach ($scenario in $work.scenarios) {
        $sid = [string]$scenario.scenarioId
        $status = [string]$scenario.status
        $entry = [string]$scenario.entry
        $scene = [string]$scenario.scene
        $label = "$workId/$sid"
        if ($entryMode -eq 'series-match' -and $status -ne 'locked' -and $scene -ne $sharedMatchScene) {
            $violations.Add("$label 属 series-match 作品，非锁定入口必须指向共享对局场景 $sharedMatchScene")
        }
        if ($status -eq 'locked') {
            if ($entry -ne '' -or $scene -ne '') {
                $violations.Add("$label 保持锁定，不得配置 entry/scene")
            }
        }
        if ($entry -eq 'scene' -and $scene -eq '') {
            $violations.Add("$label entry=scene 但缺少 scene")
        }
        if ($scene -ne '') {
            if (-not $scene.StartsWith('res://')) {
                $violations.Add("$label scene 必须是 res:// 路径：$scene")
            } else {
                $sceneFile = Join-Path $root ($scene.Substring(6))
                if (-not (Test-Path -LiteralPath $sceneFile -PathType Leaf)) {
                    $violations.Add("$label scene 文件不存在：$scene")
                }
            }
        }
        if ($scene -eq $trialScene) {
            $hasTrialScene = $true
            if ($status -eq 'playable') {
                $violations.Add("$label 已声明可玩，不得继续指向开发试跑表单 $trialScene")
            }
            if (-not (Test-Path -LiteralPath $trialPlugin -PathType Leaf)) {
                $violations.Add("$label 使用试跑表单，但缺少作品层初设插件 $trialPluginRel")
            }
        }
    }
    if ($hasTrialScene -and (Test-Path -LiteralPath $trialPlugin -PathType Leaf)) {
        $pluginText = Get-Content -LiteralPath $trialPlugin -Raw -Encoding UTF8
        if ($pluginText -notmatch '(?m)^\s*static\s+func\s+fill\s*\(') {
            $violations.Add("$trialPluginRel 必须提供 static func fill(host, state, side)")
        }
    }
}

# 共享试跑壳只能按会话作品 id 动态挂作品层插件，不得写死作品名或按会话名分支。
$trialHost = Join-Path $root 'scripts/view/opening_trial.gd'
$trialText = Get-Content -LiteralPath $trialHost -Raw -Encoding UTF8
foreach ($work in $catalog.works) {
    $workId = [string]$work.workId
    if ($trialText.Contains('"' + $workId + '"')) {
        $violations.Add("scripts/view/opening_trial.gd 写死作品名 $workId")
    }
}
$forbidden = @(
    @{ pattern = 'view\.session\s*=='; label = '按会话作品名分支' },
    @{ pattern = 'view\.session\s*!='; label = '按会话作品名分支' }
)
foreach ($rule in $forbidden) {
    if ($trialText -match $rule.pattern) {
        $violations.Add("scripts/view/opening_trial.gd 出现 $($rule.label)")
    }
}

$sharedMatchHost = Join-Path $root 'scripts/view/series_match.gd'
if (Test-Path -LiteralPath $sharedMatchHost -PathType Leaf) {
    $matchText = Get-Content -LiteralPath $sharedMatchHost -Raw -Encoding UTF8
    foreach ($workId in $seriesWorkIds) {
        if ($matchText.Contains('"' + $workId + '"')) {
            $violations.Add("scripts/view/series_match.gd 写死作品名 $workId")
        }
    }
    if ($matchText -notmatch 'series_shell\.gd') {
        $violations.Add('scripts/view/series_match.gd 必须复用通规共享壳 series_shell.gd')
    }
    if ($matchText -notmatch 'series_l2_ui/series_l2_panel\.gd') {
        $violations.Add('scripts/view/series_match.gd 必须按投影挂载 L2 共享面板')
    }
}

# 联动对局宿主同样只准挂通用壳（东线方案 §7-26），不得回到自建三列布局。
$linkedHost = Join-Path $root 'scripts/view/linked_match.gd'
if (Test-Path -LiteralPath $linkedHost -PathType Leaf) {
    $linkedText = Get-Content -LiteralPath $linkedHost -Raw -Encoding UTF8
    if ($linkedText -notmatch 'series_shell\.gd') {
        $violations.Add('scripts/view/linked_match.gd 必须复用通规共享壳 series_shell.gd')
    }
    if ($linkedText -notmatch '_shell\.content') {
        $violations.Add('scripts/view/linked_match.gd 专规面板必须挂进共享壳槽位 _shell.content')
    }
}

# 共享对局盘面只做通用绘制：地图朝向与地形填色由作品层插件投影，不得内置作品地形色表。
$sharedBoard = Join-Path $root 'scripts/view/series_match_board.gd'
if (-not (Test-Path -LiteralPath $sharedBoard -PathType Leaf)) {
    $violations.Add('缺少共享对局盘面控件 scripts/view/series_match_board.gd')
} else {
    $boardText = Get-Content -LiteralPath $sharedBoard -Raw -Encoding UTF8
    foreach ($work in $catalog.works) {
        $workId = [string]$work.workId
        if ($boardText.Contains('"' + $workId + '"')) {
            $violations.Add("scripts/view/series_match_board.gd 写死作品名 $workId")
        }
    }
    if ($boardText -notmatch 'hexOrientation') {
        $violations.Add('scripts/view/series_match_board.gd 必须读取作品层模型 hexOrientation')
    }
    if ($boardText -notmatch '"fill"') {
        $violations.Add('scripts/view/series_match_board.gd 必须读取作品层模型逐格 fill')
    }
    if ($boardText -match 'const\s+TERRAIN_FILL') {
        $violations.Add('scripts/view/series_match_board.gd 不得内置地形色表，具体地图色表留在作品层')
    }
}

if ($violations.Count -gt 0) {
    Write-Host "入口门禁失败 ($($violations.Count))："
    foreach ($item in $violations) {
        Write-Host " - $item"
    }
    exit 1
}
Write-Host '入口门禁通过：目录状态/入口/场景与作品层试跑/共享对局插件边界一致。'
exit 0