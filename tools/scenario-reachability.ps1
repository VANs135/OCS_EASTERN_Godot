param(
    [string]$Work = 'third-winter'
)

# 剧本可达性分析：从剧本目录的脚本及会话选中的战役入口出发，沿 preload 做传递闭包。
# 统计反映静态依赖。某个动作是否开放、某条专规是否触发，需要另查剧本配置与命令回放。
#
# 用途：判断某个文件该住作品层（两本以上剧本共用）还是剧本层（只有一本用到）。
# 只读分析，不改文件。
#
# 用法：.\tools\scenario-reachability.ps1 [-Work third-winter]

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$scenRoot = "works/$Work/scenarios"
$scenarioIds = @(Get-ChildItem -LiteralPath $scenRoot -Directory | Select-Object -ExpandProperty Name)

function Get-ThirdWinterCampaignEntries([string[]]$ids) {
    $session = Get-Content -LiteralPath 'scripts/session/local_session.gd' -Encoding UTF8 -Raw
    $entry = [regex]::Match($session, '(?m)^const Campaign := preload\("res://([^"]+)"\)')
    # 只取进入 Campaign.create_record 的分支，整份 LocalSession 同时预载 08 和 09。
    $route = [regex]::Match($session,
        '(?m)^\tif (?<condition>[^:]+):\r?\n\t\topening = Campaign\.create_record\(')
    if (-not $entry.Success -or -not $route.Success) {
        throw '找不到 LocalSession 的第三冬战役开局分支，请检查可达性扫描入口。'
    }
    $campaign = $entry.Groups[1].Value
    if (-not (Test-Path -LiteralPath $campaign -PathType Leaf)) {
        throw "LocalSession 的战役入口文件不存在：$campaign"
    }
    $roots = @{}
    $condition = $route.Groups['condition'].Value -replace '\\\r?\n\s*', ' '
    foreach ($predicate in ($condition -split '\s+or\s+')) {
        if ($predicate.Trim() -cnotmatch '^(_is_[a-z_]+)\(data\)$') {
            throw "无法识别 LocalSession 的战役开局条件：$predicate"
        }
        $name = $Matches[1]
        $checkPattern = '(?m)^static func {0}\(data: Dictionary\) -> bool:\r?\n\treturn str\(data\.get\("scenarioId", ""\)\) == ([A-Z_]+)\s*$' -f $name
        $check = [regex]::Match($session, $checkPattern)
        if (-not $check.Success) {
            throw "无法识别 LocalSession 中 $name 对应的剧本。"
        }
        $symbol = $check.Groups[1].Value
        $id = [regex]::Match($session, ('(?m)^const {0} := "([^"]+)"\s*$' -f $symbol)).Groups[1].Value
        if ($ids -cnotcontains $id) {
            throw "LocalSession 的战役剧本 $symbol 没有匹配的目录：$id"
        }
        $roots[$id] = $campaign
    }
    return $roots
}

function Resolve-Ref([string]$fromFile, [string]$ref) {
    if ($ref.StartsWith('res://')) {
        return $ref.Substring(6)
    }
    $dir = Split-Path -Parent $fromFile
    $joined = ($dir + '/' + $ref) -replace '\\', '/'
    # 归一化 ./ 与 ../
    $parts = @()
    foreach ($seg in $joined.Split('/')) {
        if ($seg -eq '' -or $seg -eq '.') { continue }
        if ($seg -eq '..') { if ($parts.Count -gt 0) { $parts = $parts[0..($parts.Count - 2)] }; continue }
        $parts += $seg
    }
    return ($parts -join '/')
}

$campaignEntries = @{}
if ($Work -eq 'third-winter') {
    $campaignEntries = Get-ThirdWinterCampaignEntries $scenarioIds
}

$edges = @{}
foreach ($f in @(Get-ChildItem -Recurse -LiteralPath 'works' -Filter *.gd -File) +
        @(Get-ChildItem -Recurse -LiteralPath 'scripts' -Filter *.gd -File)) {
    $rel = $f.FullName.Substring($root.Length + 1) -replace '\\', '/'
    $text = Get-Content -LiteralPath $f.FullName -Raw
    $targets = @()
    foreach ($m in [regex]::Matches($text, 'preload\("([^"]+)"\)')) {
        $targets += (Resolve-Ref $rel $m.Groups[1].Value)
    }
    $edges[$rel] = $targets
}

$results = @{}
foreach ($sid in $scenarioIds) {
    $entries = @(Get-ChildItem -LiteralPath (Join-Path $scenRoot $sid) -Filter *.gd |
        ForEach-Object { "works/$Work/scenarios/$sid/" + $_.Name })
    if ($campaignEntries.ContainsKey($sid)) {
        $entries += $campaignEntries[$sid]
    }
    $seen = @{}
    $queue = New-Object System.Collections.Generic.Queue[string]
    foreach ($e in $entries) { if (-not $seen.ContainsKey($e)) { $seen[$e] = $true; $queue.Enqueue($e) } }
    while ($queue.Count -gt 0) {
        $cur = $queue.Dequeue()
        if (-not $edges.ContainsKey($cur)) { continue }
        foreach ($t in $edges[$cur]) {
            if ($seen.ContainsKey($t)) { continue }
            if (-not $edges.ContainsKey($t)) { continue }
            $seen[$t] = $true
            $queue.Enqueue($t)
        }
    }
    $results[$sid] = $seen
}

$l2 = @(Get-ChildItem -LiteralPath "works/$Work/rules" -Filter *.gd | ForEach-Object { $_.BaseName })
$rows = @()
foreach ($name in $l2) {
    $path = "works/$Work/rules/$name.gd"
    $users = @()
    foreach ($sid in $scenarioIds) { if ($results[$sid].ContainsKey($path)) { $users += $sid.Substring(0, 2) } }
    $rows += [pscustomobject]@{
        Module = $name
        Users  = ($users -join ',')
        Count  = $users.Count
    }
}

$shared = @($rows | Where-Object { $_.Count -ge 2 })
$single = @($rows | Where-Object { $_.Count -eq 1 })
$orphan = @($rows | Where-Object { $_.Count -eq 0 })

Write-Output ("作品层模块 {0} 个：共用（≥2 本剧本）{1}，单本专用 {2}，无人引用 {3}" -f `
    $rows.Count, $shared.Count, $single.Count, $orphan.Count)
Write-Output ''
Write-Output '—— 共用（按使用剧本数降序）'
$shared | Sort-Object -Property Count -Descending | ForEach-Object { "  {0,-34} {1}" -f $_.Module, $_.Users }
Write-Output ''
Write-Output '—— 单本专用'
$single | Sort-Object -Property Users | ForEach-Object { "  {0,-34} {1}" -f $_.Module, $_.Users }
Write-Output ''
Write-Output '—— 剧本入口没触达（可能是死代码，也可能只被视图/会话层用）'
$orphan | ForEach-Object { "  " + $_.Module }
