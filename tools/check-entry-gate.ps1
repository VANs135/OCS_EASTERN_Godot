$ErrorActionPreference = 'Stop'

# 入口约束门禁：目录登记的状态、入口、场景必须一致，作品专有初设控件不得回写共享试跑壳。
$root = Split-Path -Parent $PSScriptRoot
$catalogPath = Join-Path $root 'data/catalog/works.json'
$trialScene = 'res://opening-trial.tscn'
$violations = New-Object System.Collections.Generic.List[string]

$catalog = Get-Content -LiteralPath $catalogPath -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($work in $catalog.works) {
    $workId = [string]$work.workId
    $trialPluginRel = "works/$workId/view/trial_setup.gd"
    $trialPlugin = Join-Path $root $trialPluginRel
    $hasTrialScene = $false
    foreach ($scenario in $work.scenarios) {
        $sid = [string]$scenario.scenarioId
        $status = [string]$scenario.status
        $entry = [string]$scenario.entry
        $scene = [string]$scenario.scene
        $label = "$workId/$sid"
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

if ($violations.Count -gt 0) {
    Write-Host "入口门禁失败 ($($violations.Count))："
    foreach ($item in $violations) {
        Write-Host " - $item"
    }
    exit 1
}
Write-Host '入口门禁通过：目录状态/入口/场景与作品层试跑插件边界一致。'
exit 0