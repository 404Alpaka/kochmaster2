param([switch]$ExistingOnly)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$pack = Get-Content -LiteralPath (Join-Path $root 'supabase/data/recipe_enrichment_20261207.json') -Raw | ConvertFrom-Json
$results = foreach ($entry in $pack.recipes) {
    $recipe = $entry.recipe
    $url = $recipe.image_url
    if ($ExistingOnly -and $url.Contains('editorial-20261207-')) { continue }
    if ($url.StartsWith('assets/')) {
        [pscustomobject]@{Id=$recipe.id;Name=$recipe.name;Status=$(if(Test-Path -LiteralPath (Join-Path $root $url)){200}else{404});Type='local asset'}
        continue
    }
    try {
        $response = Invoke-WebRequest -Method Head -Uri $url -TimeoutSec 15 -SkipHttpErrorCheck
        [pscustomobject]@{Id=$recipe.id;Name=$recipe.name;Status=[int]$response.StatusCode;Type=($response.Headers['Content-Type'] -join ',')}
    } catch {
        [pscustomobject]@{Id=$recipe.id;Name=$recipe.name;Status=0;Type=$_.Exception.Message}
    }
}
$results | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $root 'build/recipe-image-checks.json') -Encoding utf8
$failed = @($results | Where-Object { $_.Status -ne 200 })
Write-Output "$(@($results).Count) Bilder geprüft; $($failed.Count) nicht erreichbar."
$failed | Format-Table Name,Status,Type -AutoSize
if ($failed.Count -gt 0) { exit 1 }
