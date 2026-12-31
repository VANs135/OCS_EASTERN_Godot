# 同步算子印面贴图到 local_assets（不入库）。
#
# 仓库不含扫描算子图（.gitignore 忽略 local_assets），盘面按
#   res://works/<work>/assets/images  →  local_assets/<work>/images
# 的顺序找图。本脚本把各作 VASSAL 图集（文件名与数据里的 faces/文件字段一致）
# 拷进 local_assets，命名与源库保持一致，不重命名、不改尺寸。
#
# 用法（仓库根目录）：
#   pwsh -NoProfile -File tools/sync-counter-art.ps1
#   pwsh -NoProfile -File tools/sync-counter-art.ps1 -SourceRoot "D:\war game\OCS各作数据库"
#   pwsh -NoProfile -File tools/sync-counter-art.ps1 -DryRun
param(
	[string]$SourceRoot = "D:\war game\OCS各作数据库",
	[string]$RepoRoot = "",
	[switch]$DryRun,
	[switch]$Force
)

$ErrorActionPreference = "Stop"
if ($RepoRoot -eq "") {
	$RepoRoot = Split-Path -Parent $PSScriptRoot
}

# 作品 → 源库图集目录（VASSAL images 与数据里的印面文件名逐字一致）。
# 一个作品可以给多个源目录：先到的先拷，后到的只补缺，用于图集被拆成两处（如克里米亚
# 的 app 图集缺件、素材包另有）的情况。
$map = [ordered]@{
	"third-winter" = @("OCS第三个冬天\vmod\images")
	"tfb"          = @("OCS被遗忘的战役\素材\OCS_The_Forgotten_Battles_1_4_0\images")
	"crimea"       = @(
		"OCS克里米亚\素材\Crimea 1_8_0\images",
		"OCS克里米亚\assets\vmod\images"
	)
}

$totalCopied = 0
$totalSkipped = 0
$totalBytes = 0

foreach ($work in $map.Keys) {
	$to = Join-Path $RepoRoot ("local_assets\{0}\images" -f $work)
	if (-not $DryRun) {
		New-Item -ItemType Directory -Force -Path $to | Out-Null
	}
	$copied = 0
	$skipped = 0
	$bytes = 0
	$seen = 0
	foreach ($rel in $map[$work]) {
		$from = Join-Path $SourceRoot $rel
		if (-not (Test-Path -LiteralPath $from)) {
			Write-Host ("[skip] {0}: 源目录不存在 {1}" -f $work, $from)
			continue
		}
		$files = Get-ChildItem -LiteralPath $from -File | Where-Object { $_.Extension -match '^\.(png|jpg|jpeg)$' }
		$seen += $files.Count
		foreach ($file in $files) {
			$target = Join-Path $to $file.Name
			if (-not $Force -and (Test-Path -LiteralPath $target)) {
				$existing = Get-Item -LiteralPath $target
				if ($existing.Length -eq $file.Length) {
					$skipped++
					continue
				}
			}
			if (-not $DryRun) {
				Copy-Item -LiteralPath $file.FullName -Destination $target -Force
			}
			$copied++
			$bytes += $file.Length
		}
	}
	$totalCopied += $copied
	$totalSkipped += $skipped
	$totalBytes += $bytes
	Write-Host ("[ok] {0}: {1} 张，新拷 {2}，跳过 {3}，{4:N1} MB" -f $work, $seen, $copied, $skipped, ($bytes / 1MB))
}

Write-Host ("合计：新拷 {0} 张，跳过 {1}，{2:N1} MB → {3}" -f $totalCopied, $totalSkipped, ($totalBytes / 1MB), (Join-Path $RepoRoot "local_assets"))
if ($DryRun) {
	Write-Host "（DryRun：未写盘）"
}
