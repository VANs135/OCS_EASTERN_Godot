param(
    [switch]$Quiet,
    [switch]$Refresh
)

# 母版纪律门禁（R7）：作品层与通规层不得出现"只属于某本剧本"的字面。
#
# 为什么：以剧本 01 做母版派生其余剧本时，最省事的做法是往共用层里塞
#   一个具体日期、一个年份、一个剧本号，然后加个 if —— 那正是《斯摩棱斯克》那版毛病。
#   门禁拦的是"会驱动逻辑的字面"，不拦注释里的规则书条款号。
#
# 拦三类：
#   R7a 具体日期字面（19xx-xx-xx、19xx年x月x日）
#   R7b 剧本号字面（registry.json 里的 scenarioId，如 01-dnepr-battles）
#   R7c 剧本名/作品内专名（剧本目录名里出现的剧本词根，且写在代码里）
#
# 存量登记在 docs/r7-whitelist.txt，只能减不能增；过期豁免当场报错。
#
# 用法：
#   .\tools\check-master-discipline.ps1            检查
#   .\tools\check-master-discipline.ps1 -Refresh   重写白名单（只在确认"存量是既有债"时用）
#   .\tools\check-master-discipline.ps1 -Quiet

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$whitelistPath = Join-Path $root 'docs/r7-whitelist.txt'

# 扫描面：有两层承载规则，两层都受 R7 约束。
$scanRoots = @(
    @{ Path = 'scripts/rules/series'; Label = 'L1' },
    @{ Path = 'works'; Label = 'L2' }
)

# 剧本号：从各作品的 registry.json 读，避免把剧本号写进本脚本（否则脚本自己就成了脏数据）。
$scenarioIds = @()
foreach ($registry in (Get-ChildItem -Recurse -LiteralPath 'works' -Filter 'registry.json' -File)) {
    $json = Get-Content -LiteralPath $registry.FullName -Raw | ConvertFrom-Json
    foreach ($entry in @($json.scenarios)) {
        if ($null -ne $entry.scenarioId) { $scenarioIds += [string]$entry.scenarioId }
    }
}

function Strip-Comment([string]$line) {
    $idx = $line.IndexOf('#')
    if ($idx -lt 0) { return $line }
    return $line.Substring(0, $idx)
}

$violations = New-Object System.Collections.Generic.List[string]
$datePattern = '19\d\d-\d\d-\d\d|19\d\d\s*年\s*\d{1,2}\s*月\s*\d{1,2}\s*日'

foreach ($scan in $scanRoots) {
    $base = Join-Path $root $scan.Path
    if (-not (Test-Path -LiteralPath $base)) { continue }
    foreach ($f in (Get-ChildItem -Recurse -LiteralPath $base -Filter *.gd -File)) {
        if ($f.FullName -match '[\\/]scenarios[\\/]') { continue }
        $rel = $f.FullName.Substring($root.Length + 1) -replace '\\', '/'
        $lines = Get-Content -LiteralPath $f.FullName
        $n = 0
        foreach ($line in $lines) {
            $n++
            $code = Strip-Comment $line
            if ($code.Trim() -eq '') { continue }
            foreach ($m in [regex]::Matches($code, $datePattern)) {
                $violations.Add("R7a 具体日期「$($m.Value)」：${rel}:${n}")
            }
            foreach ($sid in $scenarioIds) {
                if ($code.Contains($sid)) {
                    $violations.Add("R7b 剧本号「$sid」：${rel}:${n}")
                }
            }
            # R7c 只查"每个作品自己的剧本名"出现得莫名其妙的情况，先不启用：
            # 作品目录名（third-winter）在作品层里合法，剧本名则已被 R2 拦。
        }
    }
}

if ($Refresh) {
    $lines = @('# 母版纪律（R7）迁移期豁免清单。逐行等于一条违规文本，只能减不能增。')
    foreach ($v in ($violations | Sort-Object -Unique)) { $lines += $v }
    [System.IO.File]::WriteAllText($whitelistPath, ($lines -join "`n") + "`n",
        (New-Object System.Text.UTF8Encoding($false)))
    Write-Output ("已重写白名单：{0} 条" -f ($violations.Count))
    exit 0
}

if (Test-Path -LiteralPath $whitelistPath) {
    $allowed = @(Get-Content -LiteralPath $whitelistPath |
        Where-Object { $_.Trim() -ne '' -and -not $_.Trim().StartsWith('#') } |
        ForEach-Object { $_.Trim() })
    $kept = New-Object System.Collections.Generic.List[string]
    $used = New-Object System.Collections.Generic.List[string]
    foreach ($v in $violations) {
        if ($allowed -contains $v) {
            if (-not $used.Contains($v)) { $used.Add($v) }
            continue
        }
        $kept.Add($v)
    }
    $violations = $kept
    foreach ($a in $allowed) {
        if (-not $used.Contains($a)) {
            $violations.Add("豁免过期，请从 docs/r7-whitelist.txt 删除：$a")
        }
    }
}

if ($violations.Count -eq 0) {
    if (-not $Quiet) {
        Write-Output '母版纪律检查通过：两层规则代码里没有剧本专属字面。'
    }
    exit 0
}

Write-Output ("母版纪律违规 {0} 条：" -f $violations.Count)
$violations | Sort-Object -Unique | ForEach-Object { Write-Output ("  - " + $_) }
exit 1
