param(
    [Parameter(Mandatory = $true)][string[]]$Module,
    [switch]$DryRun
)

# 把一个 L2 规则模块上收到 L1：真实现搬到 scripts/rules/series/，作品层留同名转发壳。
# 前提：该模块不再依赖其它 L2 模块（否则先上收依赖，门禁会挡住 L1→L2）。
# 语法要求：目标模块只导出 static func 与 const；实例化模块（X.new()）不适用，请手工处理。

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
if (-not (Test-Path (Join-Path $root 'project.godot'))) { $root = Split-Path $PSScriptRoot -Parent }
Set-Location $root

function GetFuncSignatures([string]$text) {
    $out = @()
    foreach ($m in [regex]::Matches($text, '(?m)^static func (\w+)(\([\s\S]*?\))( -> \w+)?:')) {
        $out += [pscustomobject]@{ Name = $m.Groups[1].Value; Params = $m.Groups[2].Value; Ret = $m.Groups[3].Value }
    }
    return $out
}

function ArgNames([string]$params) {
    $inner = $params.Trim()
    $inner = $inner.Substring(1, $inner.Length - 2)
    if ($inner.Trim() -eq '') { return @() }
    $names = @()
    $depth = 0
    $current = ''
    foreach ($ch in $inner.ToCharArray()) {
        if ($ch -eq '(' -or $ch -eq '[' -or $ch -eq '{') { $depth++ }
        if ($ch -eq ')' -or $ch -eq ']' -or $ch -eq '}') { $depth-- }
        if ($ch -eq ',' -and $depth -eq 0) { $names += $current; $current = ''; continue }
        $current += $ch
    }
    $names += $current
    return @($names | ForEach-Object { ($_ -split ':')[0].Split('=')[0].Trim() } | Where-Object { $_ -ne '' })
}

foreach ($name in $Module) {
    $l2 = Join-Path $root "works/third-winter/rules/$name.gd"
    $l1 = Join-Path $root "scripts/rules/series/$name.gd"
    if (-not (Test-Path $l2)) { Write-Host "跳过 $name：找不到 $l2"; continue }
    if (Test-Path $l1) { Write-Host "跳过 $name：L1 已存在"; continue }

    $src = [System.IO.File]::ReadAllText($l2)
    $srcNorm = $src -replace "`r`n", "`n"

    $l2refs = [regex]::Matches($srcNorm, 'res://works/third-winter/rules/(\w+)\.gd') |
        ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -ne $name } | Sort-Object -Unique
    if ($l2refs.Count -gt 0) {
        Write-Host "跳过 $name：仍依赖 L2 模块 $($l2refs -join ', ')，先上收它们"
        continue
    }
    if ([regex]::Matches($srcNorm, "$name\.new\(").Count -gt 0) {
        Write-Host "跳过 $name：被实例化（$name.new()），需手工改为 extends 壳"
        continue
    }

    # 1. 真实现落 L1：把可能的 L2 路径字面量改写成 L1，并在头部加迁移说明。
    $l1Text = $srcNorm -replace 'res://works/third-winter/rules/', 'res://scripts/rules/series/'
    $headerNote = "## 通规实现：本文件是 OCS 通规判定本体，作品差异走作品层包装或 ruleset 选项。`n"
    $l1Text = [regex]::Replace($l1Text, '(?m)^(## .*)$', "`$1", 1)
    $l1Text = $l1Text -replace "(^extends RefCounted`n)", "`$1`n$headerNote"

    # 2. 作品层留同名转发壳
    $sigs = GetFuncSignatures $srcNorm
    $shim = New-Object System.Text.StringBuilder
    [void]$shim.AppendLine('extends RefCounted')
    [void]$shim.AppendLine('')
    [void]$shim.AppendLine("## 通规判定在 ``scripts/rules/series/$name.gd``；本文件只把作品层调用转发过去。")
    [void]$shim.AppendLine("const Series := preload(`"res://scripts/rules/series/$name.gd`")")
    [void]$shim.AppendLine('')
    foreach ($s in $sigs) {
        $args = ArgNames $s.Params
        $call = if ($args.Count -eq 0) { 'Series.' + $s.Name + '()' } else { 'Series.' + $s.Name + '(' + ($args -join ', ') + ')' }
        $retSuffix = if ($s.Ret) { $s.Ret } else { '' }
        [void]$shim.AppendLine("static func $($s.Name)$($s.Params)$retSuffix :")
        [void]$shim.AppendLine("`treturn $call")
        [void]$shim.AppendLine('')
    }

    if ($DryRun) {
        Write-Host "== $name：$($sigs.Count) 个静态函数；L1 写入 $l1；壳写入 $l2"
        continue
    }

    [System.IO.File]::WriteAllText($l1, $l1Text, (New-Object System.Text.UTF8Encoding($false)))
    [System.IO.File]::WriteAllText($l2, $shim.ToString(), (New-Object System.Text.UTF8Encoding($false)))
    Write-Host "$name → L1 已写入，作品层留 $($sigs.Count) 个转发函数"
}
