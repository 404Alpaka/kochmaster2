param([string]$ProjectUrl, [string]$PublishableKey)
$ErrorActionPreference = 'Stop'
$values = [regex]::Matches((Get-Content -LiteralPath (Join-Path $PSScriptRoot '../lib/core/config/app_config.dart') -Raw), "defaultValue: '([^']+)'")
if (-not $ProjectUrl) { $ProjectUrl = $values[0].Groups[1].Value }
if (-not $PublishableKey) { $PublishableKey = $values[1].Groups[1].Value }
if ($PublishableKey.StartsWith('sb_secret_')) { throw 'Nur öffentlichen App-Key verwenden.' }
$rows = [System.Collections.Generic.List[object]]::new()
for ($offset = 0; ; $offset += 200) {
    $uri = $ProjectUrl.TrimEnd('/') + '/rest/v1/recipes?select=*,recipe_ingredients(*,ingredients(name))&is_published=eq.true&deleted_at=is.null&order=id&limit=200&offset=' + $offset
    $page = Invoke-RestMethod -Uri $uri -Headers @{apikey = $PublishableKey} -TimeoutSec 30
    if ($null -eq $page -or $page.Count -eq 0) { break }
    $rows.AddRange([object[]]$page)
    if ($page.Count -lt 200) { break }
}
$directory = Join-Path $PSScriptRoot '../build'
New-Item -ItemType Directory -Force -Path $directory | Out-Null
$target = Join-Path $directory 'recipe-audit-source.json'
ConvertTo-Json -InputObject @($rows.ToArray()) -Depth 30 | Set-Content -LiteralPath $target -Encoding utf8
Write-Output "$($rows.Count) öffentliche Rezepte nach build/recipe-audit-source.json geladen. Keine Daten geändert."
