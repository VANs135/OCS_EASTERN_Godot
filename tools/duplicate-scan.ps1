param(
  [switch]$Verbose,
  [int]$MinBodyLines = 4
)

# 扫描作品层（L2）里"与通规层（L1）同名、且函数体仍是真实现"的函数。
# 用途：台账（series-ledger.md）只统计"条款在哪层出现"，看不到重复实现；
# 本脚本按函数名 + 函数体长度给出候选清单，供"依赖反转 / 去重"逐条处理。
# 委托壳（body 只有 return X.y(...) 一行）不计入。

$root = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path (Join-Path $root 'project.godot'))) { $root = (Get-Location).Path }
$GenericNames = @('apply', 'init', '_init', 'resolve', 'options', 'initial', '_total_tokens', 'total_tokens', 'remaining')
$l1Dir = Join-Path $root 'scripts\rules\series'
$l2Dir = Join-Path $root 'works\third-winter\rules'

function Get-Functions([string]$path) {
  $lines = (Get-Content $path) -join "`n"
  $result = @()
  $matches = [regex]::Matches($lines, '(?m)^static func ([a-zA-Z0-9_]+)\(([^)]*)\)[^\n]*:\n')
  for ($i = 0; $i -lt $matches.Count; $i++) {
    $start = $matches[$i].Index + $matches[$i].Length
    $end = if ($i + 1 -lt $matches.Count) { $matches[$i + 1].Index } else { $lines.Length }
    $body = $lines.Substring($start, $end - $start)
    $codes = ($body -split "`n" | Where-Object { $_.Trim() -ne '' -and -not $_.Trim().StartsWith('#') })
    $result += [pscustomobject]@{
      Name = $matches[$i].Groups[1].Value
      Args = $matches[$i].Groups[2].Value.Trim()
      Body = $body
      CodeLines = $codes.Count
    }
  }
  return $result
}

$l1 = @{}
Get-ChildItem $l1Dir -Recurse -Filter *.gd | ForEach-Object {
  $module = $_.BaseName
  foreach ($f in Get-Functions $_.FullName) { if (-not $l1.ContainsKey($f.Name)) { $l1[$f.Name] = $module } }
}

$rows = @()
Get-ChildItem $l2Dir -Filter *.gd | ForEach-Object {
  $module = $_.BaseName
  foreach ($f in Get-Functions $_.FullName) {
    if (-not $l1.ContainsKey($f.Name)) { continue }
    if ($GenericNames -contains $f.Name) { continue }
    if ($f.CodeLines -lt $MinBodyLines) { continue }
    $isDelegate = $f.CodeLines -le 3 -and $f.Body -match '(?m)^\s*return\s+[A-Za-z0-9_]+\.[a-zA-Z0-9_]+\('
    if ($isDelegate) { continue }
    $rows += [pscustomobject]@{ Module = $module; Func = $f.Name; BodyLines = $f.CodeLines; L1 = $l1[$f.Name] }
  }
}

if (-not $Verbose) { $rows = $rows | Where-Object { $_.BodyLines -ge $MinBodyLines } }
$rows = $rows | Sort-Object Module, Func

# 已判定的同名函数：docs/duplicate-accepted.md 里写了理由的，不再报。
$acceptedPath = Join-Path $root 'docs\duplicate-accepted.md'
$accepted = @{}
if (Test-Path -LiteralPath $acceptedPath) {
  foreach ($line in (Get-Content -LiteralPath $acceptedPath)) {
    if ($line -match '^- `([a-zA-Z0-9_]+)\.([a-zA-Z0-9_]+)`') { $accepted["$($Matches[1]).$($Matches[2])"] = $true }
  }
}
$judged = @($rows | Where-Object { $accepted.ContainsKey("$($_.Module).$($_.Func)") })
$rows = @($rows | Where-Object { -not $accepted.ContainsKey("$($_.Module).$($_.Func)") })

"候选重复实现：$($rows.Count) 处（同名 + 函数体 ≥$MinBodyLines 行 + 非单行委托）"
if ($judged.Count -gt 0) { "已判定不做：$($judged.Count) 处（docs/duplicate-accepted.md）" }
""
$rows | ForEach-Object { '{0,-22} {1,-32} body {2,3} 行  (L1: {3})' -f $_.Module, $_.Func, $_.BodyLines, $_.L1 }
""
"按模块汇总："
$rows | Group-Object Module | Sort-Object { $_.Count } -Descending | ForEach-Object {
  '{0,-24} {1,2} 处' -f $_.Name, $_.Count
}
