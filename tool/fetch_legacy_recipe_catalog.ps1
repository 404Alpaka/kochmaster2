param([string]$ProjectUrl, [string]$PublishableKey)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$values = [regex]::Matches((Get-Content -LiteralPath (Join-Path $root 'lib/core/config/app_config.dart') -Raw), "defaultValue: '([^']+)'")
if (-not $ProjectUrl) { $ProjectUrl = $values[0].Groups[1].Value }
if (-not $PublishableKey) { $PublishableKey = $values[1].Groups[1].Value }
if ($PublishableKey.StartsWith('sb_secret_')) { throw 'Nur öffentlichen App-Key verwenden.' }
$catalog = [ordered]@{}
foreach ($table in @('km_recipes', 'km_recipe_ingredients', 'km_recipe_steps')) {
    $rows = [System.Collections.Generic.List[object]]::new()
    for ($offset = 0; ; $offset += 500) {
        $uri = $ProjectUrl.TrimEnd('/') + '/rest/v1/' + $table + '?select=*&limit=500&offset=' + $offset
        $page = Invoke-RestMethod -Uri $uri -Headers @{apikey = $PublishableKey} -TimeoutSec 30
        if ($null -eq $page -or $page.Count -eq 0) { break }
        $rows.AddRange([object[]]$page)
        if ($page.Count -lt 500) { break }
    }
    $catalog[$table] = @($rows.ToArray())
    Write-Output "$table : $($rows.Count) öffentliche Datensätze gelesen."
}
ConvertTo-Json -InputObject $catalog -Depth 30 | Set-Content -LiteralPath (Join-Path $root 'build/legacy-recipe-catalog.json') -Encoding utf8
