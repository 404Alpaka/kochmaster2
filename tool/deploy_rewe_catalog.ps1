param(
  [string]$ProjectRef,
  [string]$EnvFile = '.env.market-offers',
  [switch]$Deploy,
  [switch]$StageOnly,
  [switch]$IncludeOffers
)

# Default: local readiness report only. No package install, API requests,
# deployment, database changes or secret output without -Deploy.
$workspacePath = Split-Path -Parent $PSScriptRoot
$settingsPath = if ([IO.Path]::IsPathRooted($EnvFile)) { $EnvFile } else { Join-Path $workspacePath $EnvFile }
if (-not $ProjectRef) {
  $config = Get-Content -LiteralPath (Join-Path $workspacePath 'lib/core/config/app_config.dart') -Raw
  $match = [regex]::Match($config, 'https://([a-z0-9]{20})\.supabase\.co')
  if ($match.Success) { $ProjectRef = $match.Groups[1].Value }
}
if ($ProjectRef -notmatch '^[a-z0-9]{20}$') { throw 'Bitte eine gueltige Supabase-Projektkennung mit -ProjectRef angeben.' }
$localSettings = @{}
if (Test-Path -LiteralPath $settingsPath) {
  foreach ($line in Get-Content -LiteralPath $settingsPath) {
    if ($line -match '^\s*([A-Z_]+)\s*=\s*(.*?)\s*$') {
      $localSettings[$Matches[1]] = $Matches[2].Trim([char[]]@('"', "'"))
    }
  }
}
foreach ($name in @('APISH_KEY', 'REEF_KEY', 'REWE_CATALOG_WORKER_SECRET')) {
  $environmentValue = [Environment]::GetEnvironmentVariable($name)
  if ($environmentValue) { $localSettings[$name] = $environmentValue }
}
$cli = Get-Command supabase -ErrorAction SilentlyContinue
$npx = Get-Command npx.cmd -ErrorAction SilentlyContinue
$missing = @('REEF_KEY' | Where-Object { -not $localSettings[$_] })
$migrationPath = Join-Path $workspacePath 'supabase/migrations/202612080002_rewe_catalog.sql'
$providerCacheMigrationPath = Join-Path $workspacePath 'supabase/migrations/202612090001_market_provider_cache.sql'
if (-not $Deploy) {
  [pscustomobject]@{
    Mode = 'readiness-only'; ProjectRef = $ProjectRef
    ProviderKeyReady = [bool]$localSettings['REEF_KEY']
    ApishKeyReady = [bool]$localSettings['APISH_KEY']
    CliAvailable = [bool]$cli; NpxAvailable = [bool]$npx
    MissingSettings = ($missing -join ', ')
    Migration = $migrationPath
    ProviderCacheMigration = $providerCacheMigrationPath
    Functions = 'rewe-catalog, rewe-catalog-worker'
    DatabaseApplied = 'Nicht durch dieses Skript geprueft'
  } | ConvertTo-Json
  return
}
if ($missing.Count -and -not $StageOnly) { throw 'REEF_KEY fehlt. Bitte lokal hinterlegen; Kunden brauchen keinen eigenen Schluessel. -StageOnly stellt die Infrastruktur mit deaktivierten Importen bereit.' }
if (-not $cli -and -not $npx) { throw 'Supabase CLI oder Node.js/npx wird benoetigt.' }
if (-not $localSettings['REWE_CATALOG_WORKER_SECRET']) {
  $localSettings['REWE_CATALOG_WORKER_SECRET'] = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32)).ToLowerInvariant()
  Add-Content -LiteralPath $settingsPath -Value ("`nREWE_CATALOG_WORKER_SECRET=" + $localSettings['REWE_CATALOG_WORKER_SECRET'])
}
if ($localSettings['REWE_CATALOG_WORKER_SECRET'].Length -lt 32) { throw 'REWE_CATALOG_WORKER_SECRET muss mindestens 32 Zeichen haben.' }
foreach ($name in @('APISH_KEY', 'REEF_KEY', 'REWE_CATALOG_WORKER_SECRET')) {
  if ($localSettings[$name] -and $localSettings[$name] -notmatch '^[A-Za-z0-9_.=\-]+$') {
    throw "Unerwartetes Format fuer $name. Der Wert wird nicht ausgegeben."
  }
}
$cliPath = if ($cli) { $cli.Source } else { $npx.Source }
$cliPrefix = if ($cli) { @() } else { @('--yes', 'supabase') }
function Invoke-CatalogCli {
  param([string[]]$Arguments)
  $diagnosticsFile = [IO.Path]::GetTempFileName()
  try {
    $result = & $cliPath @cliPrefix @Arguments 2> $diagnosticsFile
    if ($LASTEXITCODE -ne 0) {
      $diagnostic = [IO.File]::ReadAllText($diagnosticsFile)
      foreach ($secretValue in $localSettings.Values) {
        if ($secretValue) { $diagnostic = $diagnostic.Replace([string]$secretValue, '[redacted]') }
      }
      $diagnostic = [regex]::Replace($diagnostic, '(?i)(sbp_|sb_secret_)[a-z0-9_.=\-]+|Bearer\s+[a-z0-9_.=\-]+', '[redacted]')
      if ($diagnostic.Length -gt 1200) { $diagnostic = $diagnostic.Substring(0,1200) }
      $step = ($Arguments | Select-Object -First 2) -join ' '
      throw ("Supabase-Schritt '$step' fehlgeschlagen: " + $diagnostic)
    }
    return ($result -join "`n")
  } finally {
    if (Test-Path -LiteralPath $diagnosticsFile) { Remove-Item -LiteralPath $diagnosticsFile -Force }
  }
}
Push-Location -LiteralPath $workspacePath
try {
  $projectList = Invoke-CatalogCli -Arguments @('projects', 'list', '--output', 'json') | ConvertFrom-Json
  if (-not @($projectList | Where-Object { $_.id -eq $ProjectRef }).Count) {
    throw 'Das Zielprojekt ist fuer die lokal angemeldete Supabase-CLI nicht sichtbar.'
  }
  $outputFolder = Join-Path $workspacePath 'build/rewe-catalog-activation'
  New-Item -ItemType Directory -Path $outputFolder -Force | Out-Null
  $secretFile = Join-Path $outputFolder ('secrets-' + [guid]::NewGuid().ToString('N') + '.env')
  $importFlag = if ($StageOnly) { 'false' } else { 'true' }
  $secretLines = @('REWE_CATALOG_IMPORT_ENABLED=' + $importFlag)
  foreach ($name in @('APISH_KEY', 'REEF_KEY', 'REWE_CATALOG_WORKER_SECRET')) {
    if ($localSettings[$name]) { $secretLines += $name + '=' + $localSettings[$name] }
  }
  $sqlSecret = $localSettings['REWE_CATALOG_WORKER_SECRET'].Replace("'", "''")
  $projectUrl = 'https://' + $ProjectRef + '.supabase.co'
  $vaultSql = @'
-- Private generated activation file: contains the worker secret. Do not commit.
-- Apply the exact catalog migration once before running this file.
do $activation$
declare existing uuid;
begin
  select id into existing from vault.secrets where name='rewe_catalog_project_url' limit 1;
  if existing is null then
    perform vault.create_secret('__PROJECT_URL__','rewe_catalog_project_url');
  else
    perform vault.update_secret(existing,'__PROJECT_URL__','rewe_catalog_project_url');
  end if;
  existing := null;
  select id into existing from vault.secrets where name='rewe_catalog_worker_secret' limit 1;
  if existing is null then
    perform vault.create_secret('__WORKER_SECRET__','rewe_catalog_worker_secret');
  else
    perform vault.update_secret(existing,'__WORKER_SECRET__','rewe_catalog_worker_secret');
  end if;
end $activation$;
'@
  $vaultSql = $vaultSql.Replace('__PROJECT_URL__', $projectUrl).Replace('__WORKER_SECRET__', $sqlSecret)
  $cronSql = Get-Content -LiteralPath (Join-Path $workspacePath 'tool/setup_rewe_catalog_cron.sql') -Raw
  $activationPath = Join-Path $outputFolder 'activate.sql'
  $jobActivationSql = "`nselect cron.alter_job(job_id := jobid, active := " + $importFlag + ") from cron.job where jobname in ('zutio-rewe-catalog-worker','zutio-rewe-catalog-refresh');`n"
  [IO.File]::WriteAllText($activationPath, $vaultSql + "`n" + $cronSql + $jobActivationSql, [Text.UTF8Encoding]::new($false))
  try {
    [IO.File]::WriteAllLines($secretFile, $secretLines, [Text.UTF8Encoding]::new($false))
    $null = Invoke-CatalogCli -Arguments @('secrets', 'set', "--remote=$ProjectRef", '--env-file', $secretFile, '--yes')
    $functionNames = @('rewe-catalog', 'rewe-catalog-worker')
    if ($IncludeOffers) { $functionNames += 'market-offers' }
    foreach ($functionName in $functionNames) {
      $null = Invoke-CatalogCli -Arguments @('functions', 'deploy', $functionName, '--project-ref', $ProjectRef, '--use-api', '--yes')
      Write-Host ('Bereitgestellt: ' + $functionName)
    }
  } finally {
    if (Test-Path -LiteralPath $secretFile) { Remove-Item -LiteralPath $secretFile -Force }
  }
  Write-Host ('Datenbankmigration separat pruefen/anwenden: ' + $migrationPath)
  Write-Host ('Gemeinsamer Anbietercache: ' + $providerCacheMigrationPath)
  Write-Host ('Danach private Vault-/Cron-Aktivierung im SQL Editor ausfuehren: ' + $activationPath)
  Write-Host 'Die Datenbank wurde durch dieses Skript nicht veraendert.'
  if ($StageOnly) { Write-Host 'Katalogimporte bleiben deaktiviert, bis REEF_KEY hinterlegt und ohne -StageOnly bereitgestellt wird.' }
} finally {
  Pop-Location
}
