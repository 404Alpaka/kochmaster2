param([string]$ProjectUrl,[string]$PublishableKey)
$ErrorActionPreference='Stop'
$values=[regex]::Matches((Get-Content -LiteralPath (Join-Path $PSScriptRoot '../lib/core/config/app_config.dart') -Raw),"defaultValue: '([^']+)'")
if(-not $ProjectUrl){$ProjectUrl=$values[0].Groups[1].Value}
if(-not $PublishableKey){$PublishableKey=$values[1].Groups[1].Value}
if($PublishableKey.StartsWith('sb_secret_')){throw 'Nur öffentlichen App-Key verwenden.'}
# Anonymous probes only; no access token, account contents or real identifiers.
$checks=@(
 @{Name='Menüs laden';Path='household_menu_events?select=id&limit=0'},
 @{Name='Rezeptwünsche laden';Path='household_recipe_wishes?select=recipe_id&limit=0'},
 @{Name='Rezeptstimmen laden';Path='household_recipe_votes?select=recipe_id&limit=0'},
 @{Name='Push-Anmeldungen';Path='household_push_subscriptions?select=id&limit=0'},
 @{Name='Push-Warteschlange';Path='household_push_deliveries?select=id&limit=0'},
 @{Name='Menü speichern';Path='rpc/save_household_menu_event';Body='{"p_household":null,"p_id":"audit","p_data":{},"p_revision":0}'},
 @{Name='Menü entfernen';Path='rpc/remove_household_menu_event';Body='{"p_household":null,"p_id":"audit","p_revision":0}'},
 @{Name='Rezept vorschlagen';Path='rpc/suggest_household_recipe';Body='{"p_household":null,"p_week":"2026-12-07","p_recipe":"audit"}'},
 @{Name='Eigene Daten zurücksetzen';Path='rpc/reset_my_account_data';Body='{"p_revision":0}'},
 @{Name='Eigenes Konto löschen';Path='rpc/delete_my_account';Body='{}'},
 @{Name='Push registrieren';Path='rpc/register_household_push';Body='{"p_device":"audit","p_subscription":{},"p_timezone":"Europe/Berlin"}'},
 @{Name='Push abholen';Path='rpc/claim_household_push';Body='{"p_limit":1}'},
 @{Name='Push abschließen';Path='rpc/finish_household_push';Body='{"p_id":null,"p_lease":null,"p_success":false}'}
)
$results=foreach($check in $checks){
 $request=@{Uri=$ProjectUrl.TrimEnd('/')+'/rest/v1/'+$check.Path;Headers=@{apikey=$PublishableKey};SkipHttpErrorCheck=$true;TimeoutSec=20}
 if($check.ContainsKey('Body')){$request.Method='Post';$request.ContentType='application/json';$request.Body=$check.Body}
 $response=Invoke-WebRequest @request
 $body=if([int]$response.StatusCode -ge 400){$response.Content|ConvertFrom-Json}else{$null}
 [pscustomobject]@{Check=$check.Name;HTTP=[int]$response.StatusCode;Code=$body.code;Message=$body.message}
}
$target=Join-Path $PSScriptRoot '../build/database-api-audit.json'
ConvertTo-Json -InputObject @($results) -Depth 6 | Set-Content -LiteralPath $target -Encoding utf8
$results|Format-Table Check,HTTP,Code -AutoSize
