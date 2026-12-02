param(
    [switch]$Quiet
)

# 剧本集（L3）门禁：
#   R3a 每个 scenario.json 的必填字段齐全（scenarioId/workId/status/seriesVersion/implementationVersion/
#       requiredSeriesRules/provides），且 scenarioId 与目录名一致；
#   R3b 剧本只做数据包：有 scenario.json 即可；`.gd` 可选，出现也只能起转发/声明作用；
#   R3d scenario.json.ruleClauses 清单（若有）每条 clause/module/probe 非空，且 module 在 works/<work>/rules 里存在；
#   R3c registry.json 与磁盘上的剧本目录一一对应（号、目录、playable 一致）。
#   R3e scenario.json.engine（可选）只声明回合引擎归属：campaign = 走作品层通用回合机，
#       phase = 剧本保留自己的相位机（现只有 08）。取值不在两者之一即报错。
#   R3f scenario.json.setup（可选）是唯一的初设声明块（回合数/首方/首回合天气/跳表/态势/
#       要塞/胜利/声明面）。旧写法 rules、declaredSurfaces 不得再出现；setup.first 只能是
#       soviet/axis，firstTurnSkips 只认 supply/replacements；有数据包时 first/turns 须一致。
#   R2  L2（works/<work>/rules）文件名不得带剧本名/剧本号——剧本实现属于 L3，不属于专规层。
#       `docs/l2-naming-whitelist.txt` 里登记的是迁移期的存量豁免，只能减不能增。
#
# 用法：.\tools\check-scenarios.ps1 [-Quiet]

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$violations = New-Object System.Collections.Generic.List[string]

$keys = @('scenarioId', 'workId', 'name', 'status', 'seriesVersion', 'implementationVersion',
    'requiredSeriesRules', 'provides')

foreach ($workDir in (Get-ChildItem -LiteralPath (Join-Path $root 'works') -Directory)) {
    $scenRoot = Join-Path $workDir.FullName 'scenarios'
    if (-not (Test-Path -LiteralPath $scenRoot)) { continue }
    $dirs = Get-ChildItem -LiteralPath $scenRoot -Directory | Sort-Object Name

    # R3a + R3b
    foreach ($dir in $dirs) {
        $jsonPath = Join-Path $dir.FullName 'scenario.json'
        if (-not (Test-Path -LiteralPath $jsonPath)) {
            $violations.Add("R3a 缺 scenario.json：$($dir.Name)")
        } else {
            try {
                $json = Get-Content -LiteralPath $jsonPath -Raw | ConvertFrom-Json
            } catch {
                $violations.Add("R3a scenario.json 不是合法 JSON：$($dir.Name)")
                $json = $null
            }
            if ($null -ne $json) {
                foreach ($k in $keys) {
                    if (-not ($json.PSObject.Properties.Name -contains $k)) {
                        $violations.Add("R3a 缺字段 $k：$($dir.Name)")
                    }
                }
                if ([string]$json.scenarioId -ne $dir.Name) {
                    $violations.Add("R3a scenarioId 与目录名不一致：$($dir.Name) → $($json.scenarioId)")
                }
                if ($json.PSObject.Properties.Name -contains 'engine') {
                    $engine = [string]$json.engine
                    if (@('campaign', 'phase') -notcontains $engine) {
                        $violations.Add("R3e engine 只能是 campaign 或 phase：$($dir.Name) → $engine")
                    }
                }
                # R3f：初设块统一为 setup；旧键 rules/declaredSurfaces 不得再出现。
                foreach ($legacy in @('rules', 'declaredSurfaces')) {
                    if ($json.PSObject.Properties.Name -contains $legacy) {
                        $violations.Add("R3f 初设块已统一为 setup，不得再留 $legacy：$($dir.Name)")
                    }
                }
                if ($json.PSObject.Properties.Name -contains 'setup') {
                    $setup = $json.setup
                    if ($setup -isnot [System.Management.Automation.PSCustomObject]) {
                        $violations.Add("R3f setup 必须是对象：$($dir.Name)")
                    } else {
                        $setupKeys = $setup.PSObject.Properties.Name
                        if ($setupKeys -contains 'first' -and @('soviet', 'axis') -notcontains [string]$setup.first) {
                            $violations.Add("R3f setup.first 只能是 soviet 或 axis：$($dir.Name) → $($setup.first)")
                        }
                        if ($setupKeys -contains 'turns' -and [int]$setup.turns -le 0) {
                            $violations.Add("R3f setup.turns 必须是正整数：$($dir.Name)")
                        }
                        if ($setupKeys -contains 'firstTurnSkips') {
                            foreach ($skip in @($setup.firstTurnSkips)) {
                                if (@('supply', 'replacements') -notcontains [string]$skip) {
                                    $violations.Add("R3f firstTurnSkips 只能写 supply/replacements：$($dir.Name) → $skip")
                                }
                            }
                        }
                        # 声明与生效不得漂移：有数据包就比对 first / turns。
                        $num = ([string]$json.scenarioId).Split('-')[0]
                        $packPath = Join-Path (Join-Path $workDir.FullName 'data\packs') "$num-opening-data.json"
                        if (Test-Path -LiteralPath $packPath) {
                            try {
                                $pack = Get-Content -LiteralPath $packPath -Raw | ConvertFrom-Json
                            } catch {
                                $pack = $null
                            }
                            $active = $pack.view.scenario
                            if ($null -ne $active) {
                                if ($setupKeys -contains 'first' -and [string]$setup.first -ne [string]$active.first) {
                                    $violations.Add("R3f setup.first 与数据包不一致：$($dir.Name) → $($setup.first) / $($active.first)")
                                }
                                if ($setupKeys -contains 'turns' -and [int]$setup.turns -ne [int]$active.turns) {
                                    $violations.Add("R3f setup.turns 与数据包不一致：$($dir.Name) → $($setup.turns) / $($active.turns)")
                                }
                            }
                        }
                    }
                }
            }
        }
        # R3b：剧本层只要有数据（scenario.json，上面已核）；.gd 不再强制。
        # R3d：数据包里的专规清单不得指向不存在的实现模块。
        if ($null -ne $json -and ($json.PSObject.Properties.Name -contains 'ruleClauses')) {
            $ruleEntries = @($json.ruleClauses)
            $l2Dir = Join-Path $workDir.FullName 'rules'
            foreach ($rule in $ruleEntries) {
                $clause = [string]$rule.clause
                $module = [string]$rule.module
                $probe = [string]$rule.probe
                if ($clause -eq '' -or $module -eq '' -or $probe -eq '') {
                    $violations.Add("R3d 专规清单字段不全：$($dir.Name) → 「$clause」")
                    continue
                }
                if (-not (Test-Path -LiteralPath (Join-Path $l2Dir "$module.gd"))) {
                    $violations.Add("R3d 专规清单指向不存在的模块：$($dir.Name) → $module.gd")
                }
            }
        }
    }

    # R3c
    $registryPath = Join-Path $scenRoot 'registry.json'
    if (Test-Path -LiteralPath $registryPath) {
        $registry = Get-Content -LiteralPath $registryPath -Raw | ConvertFrom-Json
        $entries = @($registry.scenarios)
        foreach ($entry in $entries) {
            $sid = [string]$entry.scenarioId
            if (-not (Test-Path -LiteralPath (Join-Path $scenRoot $sid))) {
                $violations.Add("R3c registry 有、盘上没有：$sid")
            }
        }
        foreach ($dir in $dirs) {
            if (-not ($entries.scenarioId -contains $dir.Name)) {
                $violations.Add("R3c 盘上有、registry 没有：$($dir.Name)")
            }
        }
    } else {
        $violations.Add("R3c 缺 registry.json：$($workDir.Name)")
    }

    # R2：L2 命名
    $rulesDir = Join-Path $workDir.FullName 'rules'
    if (Test-Path -LiteralPath $rulesDir) {
        $whitelistPath = Join-Path $root 'docs/l2-naming-whitelist.txt'
        $whitelist = @()
        if (Test-Path -LiteralPath $whitelistPath) {
            $whitelist = @(Get-Content -LiteralPath $whitelistPath |
                Where-Object { $_.Trim() -ne '' -and -not $_.Trim().StartsWith('#') } |
                ForEach-Object { $_.Trim() })
        }
        # 剧本名/号的词根：来自 registry 的 scenarioId 段 + 既有实现里出现过的旧拼法。
        $tokens = @('dnepr', 'dnieper', 'gotterdammerung', 'red_thunder', 'redthunder',
            'manstein', 'fire_brigade', 'ii_ss', 'iiss', 'rumanian', 'hube', 'korsun',
            'scorpion', 'kirovograd')
        foreach ($f in (Get-ChildItem -LiteralPath $rulesDir -Filter *.gd -File)) {
            $rel = $f.FullName.Substring($root.Length + 1) -replace '\\', '/'
            if ($whitelist -contains $rel) { continue }
            $name = $f.BaseName.ToLower()
            foreach ($t in $tokens) {
                if ($name.Contains($t)) {
                    $violations.Add("R2 专规层出现剧本标识「" + $f.Name + "」（剧本实现应住 works/<work>/scenarios/）")
                    break
                }
            }
        }
    }
}

# R8 作品之间不得互相引用：要共享就上收 L1，不许 A 作品直接 preload B 作品的模块。
# 一旦允许，第二个作品就会悄悄长成第一个作品的副本（"斯摩棱斯克毛病"的翻版）。
$workNames = @(Get-ChildItem -LiteralPath (Join-Path $root 'works') -Directory | Select-Object -ExpandProperty Name)
foreach ($workDir in (Get-ChildItem -LiteralPath (Join-Path $root 'works') -Directory)) {
    foreach ($f in (Get-ChildItem -Recurse -LiteralPath $workDir.FullName -Filter *.gd -File)) {
        $text = Get-Content -LiteralPath $f.FullName -Raw
        $rel = $f.FullName.Substring($root.Length + 1) -replace '\\', '/'
        foreach ($m in [regex]::Matches($text, 'preload\("(res://)?(works/[^/]+)/')) {
            $target = $m.Groups[2].Value -replace '^works/', ''
            if ($target -eq $workDir.Name) { continue }
            if ($workNames -contains $target) {
                $violations.Add("R8 作品间交叉引用「" + $rel + "」→ works/" + $target + "（要共享请上收 L1）")
            }
        }
    }
}

$whitelistPath = Join-Path $root 'docs/gate-whitelist.txt'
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
    # 豁免只能减不能增：已经不成立的豁免必须当场删掉，否则清单会一直骗人。
    foreach ($a in $allowed) {
        if (-not $used.Contains($a)) {
            $violations.Add("豁免过期，请从 docs/gate-whitelist.txt 删除：$a")
        }
    }
}

if ($violations.Count -eq 0) {
    if (-not $Quiet) {
        Write-Output '剧本数据包检查通过：字段齐、registry 对齐、专规层无剧本标识、作品间无交叉引用。'
    }
    exit 0
}

Write-Output ("剧本集/命名违规 {0} 条：" -f $violations.Count)
$violations | ForEach-Object { Write-Output ("  - " + $_) }
exit 1
