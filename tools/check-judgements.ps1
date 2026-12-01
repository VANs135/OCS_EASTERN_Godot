param(
    [switch]$Refresh
)

# 判据接线门禁（R1）：通规集的每条判据都要有生产消费者，或者登记在
# `docs/unwired-judgements.md` 白名单里（迁移期豁免，只能减不能增）。
#
# 数据来源是 `tools/delegation-audit.ps1 -MissingOnly`（约 90 秒，扫全库）。
# 用法：
#   .\tools\check-judgements.ps1            检查；有新出现的零引用判据 → 失败
#   .\tools\check-judgements.ps1 -Refresh   用当前结果重写白名单（只应在新批次开工时用一次）

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$whitelistPath = Join-Path $root 'docs/unwired-judgements.md'

$raw = (& (Join-Path $PSScriptRoot 'delegation-audit.ps1') -MissingOnly) -join "`n"
$entries = @()
foreach ($line in ($raw -split "`r?`n")) {
    if ($line -match '^  (\S+)\s+(\S+)\s+(只有测试|测试也没有)$') {
        $entries += [pscustomobject]@{
            Key = "$($Matches[1]).$($Matches[2])"
            Module = $Matches[1]
            Judgement = $Matches[2]
            Tag = $Matches[3]
        }
    }
}
if ($entries.Count -eq 0) {
    Write-Output '判据审计没有返回任何零引用项（可能审计脚本异常）。'
    exit 1
}

if ($Refresh) {
    $lines = @('# 通规判据未接线白名单（R1 迁移期豁免）',
        '',
        '由 `tools/check-judgements.ps1 -Refresh` 生成。格式 `模块.判据  —— 只有测试/测试也没有`。',
        '只能减不能增：接好一条就删一行；新增的判据必须自带生产消费者，不许写进来。',
        '')
    foreach ($e in ($entries | Sort-Object Key)) {
        $lines += ('- `{0}` —— {1}' -f $e.Key, $e.Tag)
    }
    [System.IO.File]::WriteAllText($whitelistPath, (($lines -join "`n") + "`n"),
        (New-Object System.Text.UTF8Encoding($false)))
    Write-Output ("白名单已重写：{0} 条" -f $entries.Count)
    exit 0
}

if (-not (Test-Path -LiteralPath $whitelistPath)) {
    Write-Output '缺 docs/unwired-judgements.md，先用 -Refresh 生成一次。'
    exit 1
}
$allowed = @()
foreach ($line in (Get-Content -LiteralPath $whitelistPath)) {
    if ($line -match '^- `([^`]+)`') { $allowed += $Matches[1] }
}

$new = @($entries | Where-Object { $allowed -notcontains $_.Key })
$fixed = @($allowed | Where-Object { -not (@($entries.Key) -contains $_) })

if ($fixed.Count -gt 0) {
    Write-Output ("已接线的判据（可从白名单摘除）{0} 条：{1}" -f $fixed.Count, (($fixed | Select-Object -First 8) -join '、'))
}
if ($new.Count -eq 0) {
    Write-Output ("判据接线检查通过：{0} 条零引用全部在白名单内。" -f $entries.Count)
    exit 0
}
Write-Output ("判据接线违规 {0} 条（未登记的零引用判据）：" -f $new.Count)
foreach ($e in $new) { Write-Output ("  - {0}（{1}）" -f $e.Key, $e.Tag) }
exit 1
