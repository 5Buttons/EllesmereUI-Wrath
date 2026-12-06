# Mirror all EllesmereUI* addon folders into the game's AddOns directory.
# Usage: powershell -File _dev/deploy.ps1 [-Target <AddOns dir>]
param([string]$Target = "C:\Games\Chromiefresh\Interface\AddOns")

$src = Split-Path -Parent $PSScriptRoot
$failed = $false
# Optional allow-list: only these folders go into the game (modules not ported yet stay out).
$onlyFile = Join-Path $PSScriptRoot "deploy_only.txt"
$only = $null
if (Test-Path $onlyFile) {
    $only = Get-Content $onlyFile | Where-Object { $_ -and -not $_.StartsWith("#") } | ForEach-Object { $_.Trim() }
}
Get-ChildItem $src -Directory -Filter "EllesmereUI*" | Where-Object { -not $only -or $only -contains $_.Name } | ForEach-Object {
    robocopy $_.FullName (Join-Path $Target $_.Name) /MIR /NFL /NDL /NJH /NJS /NP | Out-Null
    if ($LASTEXITCODE -ge 8) { Write-Host "FAILED: $($_.Name)"; $failed = $true }
}
# Remove addon folders that no longer exist in the port (e.g. deleted modules)
Get-ChildItem $Target -Directory -Filter "EllesmereUI*" | Where-Object {
    -not (Test-Path (Join-Path $src $_.Name)) -or ($only -and -not ($only -contains $_.Name))
} | ForEach-Object { Remove-Item $_.FullName -Recurse -Force; Write-Host "removed $($_.Name)" }

if ($failed) { exit 1 } else { Write-Host "deployed to $Target" }
