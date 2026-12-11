param([string]$ProjectUrl,[string]$PublishableKey)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$values=[regex]::Matches((Get-Content -LiteralPath (Join-Path $root 'lib/core/config/app_config.dart') -Raw),"defaultValue: '([^']+)'")
if(-not $ProjectUrl){$ProjectUrl=$values[0].Groups[1].Value}
if(-not $PublishableKey){$PublishableKey=$values[1].Groups[1].Value}
if($PublishableKey.StartsWith('sb_secret_')){throw 'Nur öffentlichen App-Key verwenden.'}
$checks=@(
 @{Name='Rezeptfelder';Path='recipes?select=meal_types,adaptation_rules&limit=0';Status=200},
 @{Name='Eigene Profilspeicherung anonym gesperrt';Path='rpc/save_my_household_diner_profile';Status=401;
   Body='{"p_household":null,"p_profile":{},"p_revision":0}'}
)
foreach($check in $checks){
 $request=@{Uri=$ProjectUrl.TrimEnd('/')+'/rest/v1/'+$check.Path;Headers=@{apikey=$PublishableKey};SkipHttpErrorCheck=$true;TimeoutSec=20}
 if($check.Body){$request.Method='Post';$request.ContentType='application/json';$request.Body=$check.Body}
 $response=Invoke-WebRequest @request
 $code=if([int]$response.StatusCode -ge 400){($response.Content|ConvertFrom-Json).code}else{$null}
 if([int]$response.StatusCode -ne $check.Status -or ($check.Status -eq 401 -and $code -ne '42501')){throw "$($check.Name): HTTP $([int]$response.StatusCode), $code"}
 Write-Output "PASS: $($check.Name)"
}
