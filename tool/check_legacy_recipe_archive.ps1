param([string]$ProjectUrl, [string]$PublishableKey)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$values = [regex]::Matches((Get-Content -LiteralPath (Join-Path $root 'lib/core/config/app_config.dart') -Raw), "defaultValue: '([^']+)'")
if (-not $ProjectUrl) { $ProjectUrl = $values[0].Groups[1].Value }
if (-not $PublishableKey) { $PublishableKey = $values[1].Groups[1].Value }
if ($PublishableKey.StartsWith('sb_secret_')) { throw 'Nur öffentlichen App-Key verwenden.' }
$checks = @(
    @{Name='Aktiver Rezeptkatalog mit Zusatzangaben';Path='recipes?select=id,description,source_metadata&limit=1';Status=200;Code=$null;Profile='public'},
    @{Name='km_recipes aus öffentlicher API entfernt';Path='km_recipes?select=id&limit=0';Status=404;Code='PGRST205';Profile='public'},
    @{Name='km_recipe_ingredients aus öffentlicher API entfernt';Path='km_recipe_ingredients?select=recipe_id&limit=0';Status=404;Code='PGRST205';Profile='public'},
    @{Name='km_recipe_steps aus öffentlicher API entfernt';Path='km_recipe_steps?select=recipe_id&limit=0';Status=404;Code='PGRST205';Profile='public'},
    @{Name='Archivschema nicht als Data API freigegeben';Path='km_recipes?select=id&limit=0';Status=406;Code='PGRST106';Profile='recipe_archive'}
)
$failed = $false
$results = foreach ($check in $checks) {
    $response = Invoke-WebRequest -Uri ($ProjectUrl.TrimEnd('/')+'/rest/v1/'+$check.Path) -Headers @{apikey=$PublishableKey;'Accept-Profile'=$check.Profile} -SkipHttpErrorCheck -TimeoutSec 20
    $code = if ([int]$response.StatusCode -ge 400) { ($response.Content | ConvertFrom-Json).code } else { $null }
    $ok = [int]$response.StatusCode -eq $check.Status -and $code -eq $check.Code
    if (-not $ok) { $failed = $true }
    [pscustomobject]@{Check=$check.Name;Pass=$ok;Status=[int]$response.StatusCode;Code=$code}
}
$results | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $root 'build/legacy-recipe-archive-api-checks.json') -Encoding utf8
$results | Format-Table -AutoSize
if ($failed) { exit 1 }
